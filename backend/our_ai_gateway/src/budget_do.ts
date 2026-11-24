import {
  GatewayHttpError,
  type AiCostBreakdown,
  type AiRespondResponseBody,
  type AiTokenUsage,
  type AiUsageSnapshot,
  type GatewayEnv,
} from './types.ts';

export const GLOBAL_BUDGET_DO_NAME = 'our-space-global-budget-v1';

const MICRO_BRL_PER_BRL = 1_000_000;
const NANO_USD_PER_USD = 100_000_000;

function toMicroBrlCeil(brl: number): number {
  if (!Number.isFinite(brl) || brl <= 0) return 0;
  return Math.ceil(brl * MICRO_BRL_PER_BRL);
}

function toMicroBrlRound(brl: number): number {
  if (!Number.isFinite(brl) || brl <= 0) return 0;
  return Math.round(brl * MICRO_BRL_PER_BRL);
}

function toNanoUsdRound(usd: number): number {
  if (!Number.isFinite(usd) || usd <= 0) return 0;
  return Math.round(usd * NANO_USD_PER_USD);
}

function fromMicroBrl(micro: number): number {
  return Math.round((micro / MICRO_BRL_PER_BRL) * 10_000) / 10_000;
}

function fromNanoUsd(nano: number): number {
  return Math.round((nano / NANO_USD_PER_USD) * 1_000_000) / 1_000_000;
}

export interface DoIdempotencyCheckInput {
  coupleId: string;
  uid: string;
  clientMessageId: string;
  nowMs: number;
}

export interface DoReserveInput {
  coupleId: string;
  uid: string;
  clientMessageId: string;
  dayKey: string;
  monthKey: string;
  estimatedMaxCostBrl: number;
  monthlyBudgetBrl: number;
  maxUidDaily: number;
  maxCoupleDaily: number;
  nowMs: number;
  reservationTtlMs?: number;
}

export interface DoCommitInput {
  reservationId: string;
  coupleId: string;
  uid: string;
  clientMessageId: string;
  dayKey: string;
  monthKey: string;
  maxUidDaily: number;
  maxCoupleDaily: number;
  monthlyBudgetBrl: number;
  usage: AiTokenUsage;
  cost: AiCostBreakdown;
  responseBase: Omit<AiRespondResponseBody, 'quota'>;
  nowMs: number;
  idempotencyTtlMs?: number;
}

export interface DoReleaseInput {
  reservationId: string;
  coupleId: string;
  uid: string;
  dayKey: string;
  rollbackDailyCount: boolean;
  nowMs: number;
}

export interface DoUsageQueryInput {
  coupleId: string;
  uid: string;
  dayKey: string;
  monthKey: string;
  maxUidDaily: number;
  maxCoupleDaily: number;
  monthlyBudgetBrl: number;
  nowMs: number;
}

export interface BudgetLedgerSnapshot {
  monthKey: string;
  projectMonthlyRequests: number;
  projectMonthlyCostUsd: number;
  projectMonthlyCostBrl: number;
  projectReservedBrl: number;
  activeReservationCount: number;
  monthlyBudgetBrl: number;
}

export type DoReserveResult =
  | {
      kind: 'idempotent_replay';
      response: AiRespondResponseBody;
    }
  | {
      kind: 'reserved';
      reservationId: string;
      reservedBrl: number;
      expiresAtMs: number;
      ttlMs: number;
      dayKey: string;
      monthKey: string;
      uidDailyLimit: number;
      coupleDailyLimit: number;
      monthlyBudgetBrl: number;
    };

function doJson(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
}

/**
 * Durable Object com SQLite transacional para coordenação global atômica do
 * orçamento mensal da OUR AI (R$ 40,00), reservas de pior caso, conciliação
 * após resposta da OpenAI, contabilização por casal e idempotência.
 *
 * Compatível com Cloudflare Workers Free Tier (`new_sqlite_classes`).
 */
export class OurAiBudgetCoordinator implements DurableObject {
  private readonly storage: DurableObjectStorage;
  private readonly sql: SqlStorage;
  private schemaReady = false;
  private reservationSeq = 0;

  constructor(state: DurableObjectState, _env: GatewayEnv) {
    this.storage = state.storage;
    this.sql = state.storage.sql;
    this.ensureSchema();
  }

  private ensureSchema(): void {
    if (this.schemaReady) return;
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS project_monthly_usage (
        month_key TEXT PRIMARY KEY,
        request_count INTEGER NOT NULL DEFAULT 0,
        input_tokens INTEGER NOT NULL DEFAULT 0,
        cached_input_tokens INTEGER NOT NULL DEFAULT 0,
        output_tokens INTEGER NOT NULL DEFAULT 0,
        reasoning_tokens INTEGER NOT NULL DEFAULT 0,
        cost_nano_usd INTEGER NOT NULL DEFAULT 0,
        cost_micro_brl INTEGER NOT NULL DEFAULT 0,
        updated_at_ms INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS couple_monthly_usage (
        month_key TEXT NOT NULL,
        couple_id TEXT NOT NULL,
        request_count INTEGER NOT NULL DEFAULT 0,
        input_tokens INTEGER NOT NULL DEFAULT 0,
        cached_input_tokens INTEGER NOT NULL DEFAULT 0,
        output_tokens INTEGER NOT NULL DEFAULT 0,
        reasoning_tokens INTEGER NOT NULL DEFAULT 0,
        cost_nano_usd INTEGER NOT NULL DEFAULT 0,
        cost_micro_brl INTEGER NOT NULL DEFAULT 0,
        updated_at_ms INTEGER NOT NULL,
        PRIMARY KEY (month_key, couple_id)
      );

      CREATE TABLE IF NOT EXISTS budget_reservations (
        reservation_id TEXT PRIMARY KEY,
        month_key TEXT NOT NULL,
        couple_id TEXT NOT NULL,
        uid TEXT NOT NULL,
        client_message_id TEXT NOT NULL,
        reserved_micro_brl INTEGER NOT NULL,
        status TEXT NOT NULL,
        created_at_ms INTEGER NOT NULL,
        expires_at_ms INTEGER NOT NULL
      );

      CREATE INDEX IF NOT EXISTS idx_reservations_month_status
        ON budget_reservations (month_key, status, expires_at_ms);

      CREATE INDEX IF NOT EXISTS idx_reservations_inflight_msg
        ON budget_reservations (couple_id, uid, client_message_id, status, expires_at_ms);

      CREATE TABLE IF NOT EXISTS daily_counters (
        scope_key TEXT PRIMARY KEY,
        used_count INTEGER NOT NULL DEFAULT 0,
        updated_at_ms INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS idempotent_responses (
        idem_key TEXT PRIMARY KEY,
        month_key TEXT NOT NULL,
        response_json TEXT NOT NULL,
        created_at_ms INTEGER NOT NULL,
        expires_at_ms INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS committed_reservations (
        reservation_id TEXT PRIMARY KEY,
        month_key TEXT NOT NULL,
        response_json TEXT NOT NULL,
        committed_at_ms INTEGER NOT NULL,
        expires_at_ms INTEGER NOT NULL
      );
    `);
    this.schemaReady = true;
  }

  private pruneExpired(nowMs: number): void {
    this.sql.exec(
      'DELETE FROM budget_reservations WHERE expires_at_ms <= ?',
      nowMs,
    );
    this.sql.exec(
      'DELETE FROM idempotent_responses WHERE expires_at_ms <= ?',
      nowMs,
    );
    this.sql.exec(
      'DELETE FROM committed_reservations WHERE expires_at_ms <= ?',
      nowMs,
    );
  }

  private readCounter(scopeKey: string): number {
    const rows = this.sql
      .exec<{ used_count: number }>(
        'SELECT used_count FROM daily_counters WHERE scope_key = ?',
        scopeKey,
      )
      .toArray();
    return rows.length > 0 ? Number(rows[0].used_count) || 0 : 0;
  }

  private incrementCounter(scopeKey: string, nowMs: number): number {
    const next = this.readCounter(scopeKey) + 1;
    this.sql.exec(
      `INSERT INTO daily_counters (scope_key, used_count, updated_at_ms)
       VALUES (?, ?, ?)
       ON CONFLICT(scope_key) DO UPDATE SET
         used_count = excluded.used_count,
         updated_at_ms = excluded.updated_at_ms`,
      scopeKey,
      next,
      nowMs,
    );
    return next;
  }

  private decrementCounter(scopeKey: string, nowMs: number): void {
    const cur = this.readCounter(scopeKey);
    if (cur <= 0) return;
    this.sql.exec(
      `UPDATE daily_counters
       SET used_count = ?, updated_at_ms = ?
       WHERE scope_key = ?`,
      Math.max(0, cur - 1),
      nowMs,
      scopeKey,
    );
  }

  private readMonthlyRow(
    table: 'project_monthly_usage' | 'couple_monthly_usage',
    monthKey: string,
    coupleId?: string,
  ): {
    requestCount: number;
    inputTokens: number;
    cachedInputTokens: number;
    outputTokens: number;
    reasoningTokens: number;
    costNanoUsd: number;
    costMicroBrl: number;
  } {
    const query =
      table === 'project_monthly_usage'
        ? 'SELECT request_count, input_tokens, cached_input_tokens, output_tokens, reasoning_tokens, cost_nano_usd, cost_micro_brl FROM project_monthly_usage WHERE month_key = ?'
        : 'SELECT request_count, input_tokens, cached_input_tokens, output_tokens, reasoning_tokens, cost_nano_usd, cost_micro_brl FROM couple_monthly_usage WHERE month_key = ? AND couple_id = ?';

    const rows = (
      table === 'project_monthly_usage'
        ? this.sql.exec(query, monthKey)
        : this.sql.exec(query, monthKey, coupleId)
    ).toArray() as Array<Record<string, number>>;

    if (rows.length === 0) {
      return {
        requestCount: 0,
        inputTokens: 0,
        cachedInputTokens: 0,
        outputTokens: 0,
        reasoningTokens: 0,
        costNanoUsd: 0,
        costMicroBrl: 0,
      };
    }

    const r = rows[0];
    return {
      requestCount: Number(r.request_count) || 0,
      inputTokens: Number(r.input_tokens) || 0,
      cachedInputTokens: Number(r.cached_input_tokens) || 0,
      outputTokens: Number(r.output_tokens) || 0,
      reasoningTokens: Number(r.reasoning_tokens) || 0,
      costNanoUsd: Number(r.cost_nano_usd) || 0,
      costMicroBrl: Number(r.cost_micro_brl) || 0,
    };
  }

  private readReservedMicroBrl(monthKey: string, coupleId?: string): {
    reservedMicroBrl: number;
    activeCount: number;
  } {
    const rows = (
      coupleId
        ? this.sql.exec<{ total: number; cnt: number }>(
            `SELECT COALESCE(SUM(reserved_micro_brl), 0) AS total, COUNT(*) AS cnt
             FROM budget_reservations
             WHERE month_key = ? AND couple_id = ? AND status = 'active'`,
            monthKey,
            coupleId,
          )
        : this.sql.exec<{ total: number; cnt: number }>(
            `SELECT COALESCE(SUM(reserved_micro_brl), 0) AS total, COUNT(*) AS cnt
             FROM budget_reservations
             WHERE month_key = ? AND status = 'active'`,
            monthKey,
          )
    ).toArray();

    return {
      reservedMicroBrl: rows.length > 0 ? Number(rows[0].total) || 0 : 0,
      activeCount: rows.length > 0 ? Number(rows[0].cnt) || 0 : 0,
    };
  }

  private readIdempotentResponse(
    coupleId: string,
    uid: string,
    clientMessageId: string,
    nowMs: number,
  ): AiRespondResponseBody | null {
    const idemKey = `${coupleId}:${uid}:${clientMessageId}`;
    const rows = this.sql
      .exec<{ response_json: string }>(
        `SELECT response_json
         FROM idempotent_responses
         WHERE idem_key = ? AND expires_at_ms > ?`,
        idemKey,
        nowMs,
      )
      .toArray();

    if (rows.length === 0) return null;
    try {
      const parsed = JSON.parse(rows[0].response_json) as AiRespondResponseBody;
      return { ...parsed, idempotentReplay: true };
    } catch {
      return null;
    }
  }

  private handleIdempotencyCheck(input: DoIdempotencyCheckInput): Response {
    const cached = this.storage.transactionSync(() => {
      this.ensureSchema();
      this.pruneExpired(input.nowMs);
      return this.readIdempotentResponse(
        input.coupleId,
        input.uid,
        input.clientMessageId,
        input.nowMs,
      );
    });

    if (cached) {
      return doJson(200, { hit: true, response: cached });
    }
    return doJson(200, { hit: false });
  }

  private handleReserve(input: DoReserveInput): Response {
    const outcome = this.storage.transactionSync(():
      | { status: 200; body: DoReserveResult }
      | { status: 409 | 429; code: string; message: string } => {
      this.ensureSchema();
      this.pruneExpired(input.nowMs);

      const cached = this.readIdempotentResponse(
        input.coupleId,
        input.uid,
        input.clientMessageId,
        input.nowMs,
      );
      if (cached) {
        return {
          status: 200,
          body: { kind: 'idempotent_replay', response: cached },
        };
      }

      const inflightDup = this.sql
        .exec<{ reservation_id: string }>(
          `SELECT reservation_id
           FROM budget_reservations
           WHERE couple_id = ? AND uid = ? AND client_message_id = ?
             AND status = 'active' AND expires_at_ms > ?
           LIMIT 1`,
          input.coupleId,
          input.uid,
          input.clientMessageId,
          input.nowMs,
        )
        .toArray();
      if (inflightDup.length > 0) {
        return {
          status: 409,
          code: 'DUPLICATE_REQUEST_IN_FLIGHT',
          message:
            'Esta solicitação já está em andamento. Aguarde alguns segundos antes de reenviar.',
        };
      }

      const uidKey = `uid:${input.coupleId}:${input.uid}:${input.dayKey}`;
      const coupleKey = `couple:${input.coupleId}:${input.dayKey}`;
      const uidUsed = this.readCounter(uidKey);
      if (uidUsed >= input.maxUidDaily) {
        return {
          status: 429,
          code: 'DAILY_UID_QUOTA_EXCEEDED',
          message: `Limite diário individual atingido (${input.maxUidDaily} solicitações por dia).`,
        };
      }

      const coupleUsed = this.readCounter(coupleKey);
      if (coupleUsed >= input.maxCoupleDaily) {
        return {
          status: 429,
          code: 'DAILY_COUPLE_QUOTA_EXCEEDED',
          message: `Limite diário compartilhado do casal atingido (${input.maxCoupleDaily} solicitações por dia).`,
        };
      }

      const reserveMicro = toMicroBrlCeil(input.estimatedMaxCostBrl);
      // Sem bloqueio financeiro mensal: o Durable Object mantém apenas controle
      // técnico de requisições diárias, prevenção contra chamadas duplicadas
      // concorrentes (in-flight) e idempotência.

      this.incrementCounter(uidKey, input.nowMs);
      this.incrementCounter(coupleKey, input.nowMs);

      this.reservationSeq += 1;
      const reservationId = `${input.monthKey}:${input.coupleId}:${input.uid}:${input.clientMessageId}:${input.nowMs}:${this.reservationSeq}`;
      const ttlMs = input.reservationTtlMs ?? 180_000;
      const expiresAtMs = input.nowMs + ttlMs;

      this.sql.exec(
        `INSERT INTO budget_reservations (
           reservation_id, month_key, couple_id, uid, client_message_id,
           reserved_micro_brl, status, created_at_ms, expires_at_ms
         ) VALUES (?, ?, ?, ?, ?, ?, 'active', ?, ?)`,
        reservationId,
        input.monthKey,
        input.coupleId,
        input.uid,
        input.clientMessageId,
        reserveMicro,
        input.nowMs,
        expiresAtMs,
      );

      return {
        status: 200,
        body: {
          kind: 'reserved',
          reservationId,
          reservedBrl: fromMicroBrl(reserveMicro),
          expiresAtMs,
          ttlMs,
          dayKey: input.dayKey,
          monthKey: input.monthKey,
          uidDailyLimit: input.maxUidDaily,
          coupleDailyLimit: input.maxCoupleDaily,
          monthlyBudgetBrl: input.monthlyBudgetBrl,
        },
      };
    });

    if (outcome.status !== 200) {
      return doJson(outcome.status, {
        ok: false,
        error: {
          code: outcome.code,
          message: outcome.message,
        },
      });
    }
    return doJson(200, outcome.body as unknown as Record<string, unknown>);
  }

  private handleCommit(input: DoCommitInput): Response {
    const committed = this.storage.transactionSync(() => {
      this.ensureSchema();

      // Idempotência do próprio /commit: evita dupla contabilização em retentativas de rede DO <-> Worker
      if (input.reservationId) {
        const alreadyCommitted = this.sql
          .exec<{ response_json: string }>(
            'SELECT response_json FROM committed_reservations WHERE reservation_id = ?',
            input.reservationId,
          )
          .toArray();
        if (alreadyCommitted.length > 0) {
          const parsed = JSON.parse(
            alreadyCommitted[0].response_json,
          ) as AiRespondResponseBody;
          return {
            quota: parsed.quota,
            responseBody: parsed,
            duplicateCommitIgnored: true,
            lateCommitAfterExpiry: false,
          };
        }
      }

      const activeRes = this.sql
        .exec<{ reservation_id: string }>(
          'SELECT reservation_id FROM budget_reservations WHERE reservation_id = ? AND expires_at_ms > ?',
          input.reservationId,
          input.nowMs,
        )
        .toArray();
      const lateCommitAfterExpiry = activeRes.length === 0;

      this.pruneExpired(input.nowMs);

      // Remove a reserva temporária e consolida o gasto real de forma atômica
      this.sql.exec(
        'DELETE FROM budget_reservations WHERE reservation_id = ?',
        input.reservationId,
      );

      const actualNanoUsd = toNanoUsdRound(input.cost.totalCostUsd);
      const actualMicroBrl = toMicroBrlRound(input.cost.totalCostBrl);

      this.sql.exec(
        `INSERT INTO project_monthly_usage (
           month_key, request_count, input_tokens, cached_input_tokens,
           output_tokens, reasoning_tokens, cost_nano_usd, cost_micro_brl, updated_at_ms
         ) VALUES (?, 1, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(month_key) DO UPDATE SET
           request_count = project_monthly_usage.request_count + 1,
           input_tokens = project_monthly_usage.input_tokens + excluded.input_tokens,
           cached_input_tokens = project_monthly_usage.cached_input_tokens + excluded.cached_input_tokens,
           output_tokens = project_monthly_usage.output_tokens + excluded.output_tokens,
           reasoning_tokens = project_monthly_usage.reasoning_tokens + excluded.reasoning_tokens,
           cost_nano_usd = project_monthly_usage.cost_nano_usd + excluded.cost_nano_usd,
           cost_micro_brl = project_monthly_usage.cost_micro_brl + excluded.cost_micro_brl,
           updated_at_ms = excluded.updated_at_ms`,
        input.monthKey,
        input.usage.inputTokens,
        input.usage.cachedInputTokens,
        input.usage.outputTokens,
        input.usage.reasoningTokens,
        actualNanoUsd,
        actualMicroBrl,
        input.nowMs,
      );

      this.sql.exec(
        `INSERT INTO couple_monthly_usage (
           month_key, couple_id, request_count, input_tokens, cached_input_tokens,
           output_tokens, reasoning_tokens, cost_nano_usd, cost_micro_brl, updated_at_ms
         ) VALUES (?, ?, 1, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(month_key, couple_id) DO UPDATE SET
           request_count = couple_monthly_usage.request_count + 1,
           input_tokens = couple_monthly_usage.input_tokens + excluded.input_tokens,
           cached_input_tokens = couple_monthly_usage.cached_input_tokens + excluded.cached_input_tokens,
           output_tokens = couple_monthly_usage.output_tokens + excluded.output_tokens,
           reasoning_tokens = couple_monthly_usage.reasoning_tokens + excluded.reasoning_tokens,
           cost_nano_usd = couple_monthly_usage.cost_nano_usd + excluded.cost_nano_usd,
           cost_micro_brl = couple_monthly_usage.cost_micro_brl + excluded.cost_micro_brl,
           updated_at_ms = excluded.updated_at_ms`,
        input.monthKey,
        input.coupleId,
        input.usage.inputTokens,
        input.usage.cachedInputTokens,
        input.usage.outputTokens,
        input.usage.reasoningTokens,
        actualNanoUsd,
        actualMicroBrl,
        input.nowMs,
      );

      const uidDailyUsed = this.readCounter(
        `uid:${input.coupleId}:${input.uid}:${input.dayKey}`,
      );
      const coupleDailyUsed = this.readCounter(
        `couple:${input.coupleId}:${input.dayKey}`,
      );
      const coupleRow = this.readMonthlyRow(
        'couple_monthly_usage',
        input.monthKey,
        input.coupleId,
      );

      const quota: AiUsageSnapshot = {
        dayKey: input.dayKey,
        monthKey: input.monthKey,
        uidDailyRequestsUsed: uidDailyUsed,
        uidDailyRequestsLimit: input.maxUidDaily,
        coupleDailyRequestsUsed: coupleDailyUsed,
        coupleDailyRequestsLimit: input.maxCoupleDaily,
        coupleMonthlyRequests: coupleRow.requestCount,
        coupleMonthlyInputTokens: coupleRow.inputTokens,
        coupleMonthlyCachedInputTokens: coupleRow.cachedInputTokens,
        coupleMonthlyOutputTokens: coupleRow.outputTokens,
        coupleMonthlyReasoningTokens: coupleRow.reasoningTokens,
        coupleMonthlyCostUsd: fromNanoUsd(coupleRow.costNanoUsd),
        coupleMonthlyCostBrl: fromMicroBrl(coupleRow.costMicroBrl),
        monthlyBudgetBrl: input.monthlyBudgetBrl,
      };

      const fullResponse: AiRespondResponseBody = {
        ...input.responseBase,
        quota,
      };

      const idemKey = `${input.coupleId}:${input.uid}:${input.clientMessageId}`;
      const idemTtlMs = input.idempotencyTtlMs ?? 300_000;
      const serializedFull = JSON.stringify(fullResponse);
      this.sql.exec(
        `INSERT INTO idempotent_responses (
           idem_key, month_key, response_json, created_at_ms, expires_at_ms
         ) VALUES (?, ?, ?, ?, ?)
         ON CONFLICT(idem_key) DO UPDATE SET
           response_json = excluded.response_json,
           created_at_ms = excluded.created_at_ms,
           expires_at_ms = excluded.expires_at_ms`,
        idemKey,
        input.monthKey,
        serializedFull,
        input.nowMs,
        input.nowMs + idemTtlMs,
      );

      if (input.reservationId) {
        this.sql.exec(
          `INSERT OR IGNORE INTO committed_reservations (
             reservation_id, month_key, response_json, committed_at_ms, expires_at_ms
           ) VALUES (?, ?, ?, ?, ?)`,
          input.reservationId,
          input.monthKey,
          serializedFull,
          input.nowMs,
          input.nowMs + 86_400_000,
        );
      }

      return {
        quota,
        responseBody: fullResponse,
        duplicateCommitIgnored: false,
        lateCommitAfterExpiry,
      };
    });

    return doJson(200, {
      ok: true,
      quota: committed.quota,
      responseBody: committed.responseBody,
      duplicateCommitIgnored: committed.duplicateCommitIgnored,
      lateCommitAfterExpiry: committed.lateCommitAfterExpiry,
    });
  }

  private handleRelease(input: DoReleaseInput): Response {
    const released = this.storage.transactionSync(() => {
      this.ensureSchema();
      const existing = this.sql
        .exec<{ reservation_id: string }>(
          'SELECT reservation_id FROM budget_reservations WHERE reservation_id = ?',
          input.reservationId,
        )
        .toArray();
      if (existing.length === 0) {
        return false;
      }

      this.sql.exec(
        'DELETE FROM budget_reservations WHERE reservation_id = ?',
        input.reservationId,
      );
      if (input.rollbackDailyCount) {
        this.decrementCounter(
          `uid:${input.coupleId}:${input.uid}:${input.dayKey}`,
          input.nowMs,
        );
        this.decrementCounter(
          `couple:${input.coupleId}:${input.dayKey}`,
          input.nowMs,
        );
      }
      return true;
    });

    return doJson(200, { ok: true, released });
  }

  private handleUsageQuery(input: DoUsageQueryInput): Response {
    const result = this.storage.transactionSync(() => {
      this.ensureSchema();
      this.pruneExpired(input.nowMs);

      const uidDailyUsed = this.readCounter(
        `uid:${input.coupleId}:${input.uid}:${input.dayKey}`,
      );
      const coupleDailyUsed = this.readCounter(
        `couple:${input.coupleId}:${input.dayKey}`,
      );
      const coupleRow = this.readMonthlyRow(
        'couple_monthly_usage',
        input.monthKey,
        input.coupleId,
      );
      const projectRow = this.readMonthlyRow(
        'project_monthly_usage',
        input.monthKey,
      );
      const projectReserved = this.readReservedMicroBrl(input.monthKey);

      const usage: AiUsageSnapshot = {
        dayKey: input.dayKey,
        monthKey: input.monthKey,
        uidDailyRequestsUsed: uidDailyUsed,
        uidDailyRequestsLimit: input.maxUidDaily,
        coupleDailyRequestsUsed: coupleDailyUsed,
        coupleDailyRequestsLimit: input.maxCoupleDaily,
        coupleMonthlyRequests: coupleRow.requestCount,
        coupleMonthlyInputTokens: coupleRow.inputTokens,
        coupleMonthlyCachedInputTokens: coupleRow.cachedInputTokens,
        coupleMonthlyOutputTokens: coupleRow.outputTokens,
        coupleMonthlyReasoningTokens: coupleRow.reasoningTokens,
        coupleMonthlyCostUsd: fromNanoUsd(coupleRow.costNanoUsd),
        coupleMonthlyCostBrl: fromMicroBrl(coupleRow.costMicroBrl),
        monthlyBudgetBrl: input.monthlyBudgetBrl,
      };

      const ledger: BudgetLedgerSnapshot = {
        monthKey: input.monthKey,
        projectMonthlyRequests: projectRow.requestCount,
        projectMonthlyCostUsd: fromNanoUsd(projectRow.costNanoUsd),
        projectMonthlyCostBrl: fromMicroBrl(projectRow.costMicroBrl),
        projectReservedBrl: fromMicroBrl(projectReserved.reservedMicroBrl),
        activeReservationCount: projectReserved.activeCount,
        monthlyBudgetBrl: input.monthlyBudgetBrl,
      };

      return { usage, ledger };
    });

    return doJson(200, { ok: true, usage: result.usage, ledger: result.ledger });
  }

  async fetch(request: Request): Promise<Response> {
    if (request.method !== 'POST') {
      return doJson(405, {
        ok: false,
        error: { code: 'METHOD_NOT_ALLOWED', message: 'Use POST.' },
      });
    }

    const url = new URL(request.url);
    const body = (await request.json()) as Record<string, unknown>;

    switch (url.pathname) {
      case '/idempotency':
        return this.handleIdempotencyCheck(
          body as unknown as DoIdempotencyCheckInput,
        );
      case '/reserve':
        return this.handleReserve(body as unknown as DoReserveInput);
      case '/commit':
        return this.handleCommit(body as unknown as DoCommitInput);
      case '/release':
        return this.handleRelease(body as unknown as DoReleaseInput);
      case '/usage':
        return this.handleUsageQuery(body as unknown as DoUsageQueryInput);
      default:
        return doJson(404, {
          ok: false,
          error: { code: 'DO_ROUTE_NOT_FOUND', message: 'Ação DO desconhecida.' },
        });
    }
  }
}

/**
 * Helper cliente no Worker para invocar a instância global do Durable Object.
 */
export function resolveGlobalBudgetStub(
  env: GatewayEnv,
  overrideNamespace?: DurableObjectNamespace,
): DurableObjectStub {
  const ns = overrideNamespace ?? env.AI_BUDGET_DO;
  if (!ns) {
    throw new GatewayHttpError(
      500,
      'BUDGET_COORDINATOR_MISSING',
      'Coordenador transacional de orçamento (Durable Object) não configurado no Worker.',
    );
  }
  const id = ns.idFromName(GLOBAL_BUDGET_DO_NAME);
  return ns.get(id);
}

export async function callBudgetCoordinator<T>(
  stub: DurableObjectStub,
  path: string,
  payload: unknown,
): Promise<T> {
  let res: Response;
  try {
    res = await stub.fetch(`https://budget-coordinator${path}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
  } catch {
    throw new GatewayHttpError(
      503,
      'BUDGET_COORDINATOR_UNAVAILABLE',
      'Coordenador de orçamento temporariamente indisponível. Tente novamente em instantes.',
    );
  }

  let data: Record<string, unknown>;
  try {
    data = (await res.json()) as Record<string, unknown>;
  } catch {
    throw new GatewayHttpError(
      503,
      'BUDGET_COORDINATOR_UNAVAILABLE',
      'Resposta inválida do coordenador transacional de orçamento.',
    );
  }

  if (!res.ok) {
    const err = (data.error as { code?: string; message?: string }) ?? {};
    throw new GatewayHttpError(
      res.status,
      err.code || 'BUDGET_COORDINATOR_ERROR',
      err.message || 'Falha na coordenação transacional de orçamento.',
    );
  }
  return data as T;
}
