import {
  callBudgetCoordinator,
  resolveGlobalBudgetStub,
  type BudgetLedgerSnapshot,
  type DoCommitInput,
  type DoIdempotencyCheckInput,
  type DoReleaseInput,
  type DoReserveInput,
  type DoReserveResult,
  type DoUsageQueryInput,
} from './budget_do.ts';
import {
  GatewayHttpError,
  type AiCostBreakdown,
  type AiRespondResponseBody,
  type AiTokenUsage,
  type AiUsageSnapshot,
  type GatewayEnv,
  type KvStoreAdapter,
} from './types.ts';

function parseIntLimit(raw: string | undefined, fallback: number): number {
  const n = Number(raw);
  return Number.isFinite(n) && n > 0 ? Math.trunc(n) : fallback;
}

function parseOptionalBudgetLimit(raw: string | undefined): number {
  if (!raw) return 0;
  const n = Number(raw);
  return Number.isFinite(n) && n > 0 ? n : 0;
}

export function getSaoPauloDayKey(now: Date = new Date()): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'America/Sao_Paulo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(now);
}

export function getSaoPauloMonthKey(now: Date = new Date()): string {
  return getSaoPauloDayKey(now).slice(0, 7);
}

async function readInt(kv: KvStoreAdapter, key: string): Promise<number> {
  const raw = await kv.get(key);
  if (!raw) return 0;
  const parsed = Number(raw);
  return Number.isFinite(parsed) && parsed >= 0 ? Math.trunc(parsed) : 0;
}

/**
 * Workers KV permanece restrito ao limite de rajada por minuto (RPM),
 * que não exige atomicidade global. Nunca é autoridade para orçamento.
 */
export async function enforceEdgeRpmRateLimit(params: {
  kv: KvStoreAdapter;
  uid: string;
  env: GatewayEnv;
  now?: Date;
}): Promise<void> {
  const now = params.now ?? new Date();
  const maxRpm = parseIntLimit(params.env.MAX_RPM_PER_UID, 4);
  const minuteBucket = Math.floor(now.getTime() / 60_000);
  const rpmKey = `rpm:${params.uid}:${minuteBucket}`;
  const rpmUsed = await readInt(params.kv, rpmKey);
  if (rpmUsed >= maxRpm) {
    throw new GatewayHttpError(
      429,
      'RATE_LIMIT_BURST',
      `Muitas solicitações seguidas. Aguarde alguns segundos (máx. ${maxRpm}/min).`,
    );
  }
  await params.kv.put(rpmKey, String(rpmUsed + 1), { expirationTtl: 90 });
}

export interface QuotaPrecheckResult {
  cachedResponse?: AiRespondResponseBody;
  reservationId?: string;
  reservedBrl?: number;
  reservationExpiresAtMs?: number;
  reservationTtlMs?: number;
  dayKey: string;
  monthKey: string;
  uidDailyLimit: number;
  coupleDailyLimit: number;
  monthlyBudgetBrl: number;
}

export async function precheckQuotaAndIdempotency(params: {
  kv: KvStoreAdapter;
  coupleId: string;
  uid: string;
  clientMessageId: string;
  env: GatewayEnv;
  budgetNamespace?: DurableObjectNamespace;
  now?: Date;
  estimatedMaxCostBrl?: number;
}): Promise<QuotaPrecheckResult> {
  const { kv, coupleId, uid, clientMessageId, env, budgetNamespace } = params;
  const now = params.now ?? new Date();
  const nowMs = now.getTime();
  const dayKey = getSaoPauloDayKey(now);
  const monthKey = getSaoPauloMonthKey(now);
  const stub = resolveGlobalBudgetStub(env, budgetNamespace);

  // 1. Consulta idempotência autoritativa no Durable Object SQLite antes de gastar RPM
  const idemCheck = await callBudgetCoordinator<{
    hit: boolean;
    response?: AiRespondResponseBody;
  }>(stub, '/idempotency', {
    coupleId,
    uid,
    clientMessageId,
    nowMs,
  } satisfies DoIdempotencyCheckInput);

  if (idemCheck.hit && idemCheck.response) {
    return {
      cachedResponse: { ...idemCheck.response, idempotentReplay: true },
      dayKey,
      monthKey,
      uidDailyLimit: 0,
      coupleDailyLimit: 0,
      monthlyBudgetBrl: 0,
    };
  }

  // 2. Proteção de rajada por minuto em Workers KV
  await enforceEdgeRpmRateLimit({ kv, uid, env, now });

  // 3. Reserva atômica global de cota diária e idempotência no Durable Object SQLite
  // (Sem bloqueio financeiro mensal: monthlyBudgetBrl = 0 significa ilimitado)
  const uidDailyLimit = parseIntLimit(env.MAX_DAILY_REQUESTS_PER_UID, 15);
  const coupleDailyLimit = parseIntLimit(env.MAX_DAILY_REQUESTS_PER_COUPLE, 25);
  const monthlyBudgetBrl = parseOptionalBudgetLimit(env.MONTHLY_BUDGET_BRL);
  const reservationTtlMs = parseIntLimit(env.RESERVATION_TTL_MS, 180_000);

  const reserveResult = await callBudgetCoordinator<DoReserveResult>(
    stub,
    '/reserve',
    {
      coupleId,
      uid,
      clientMessageId,
      dayKey,
      monthKey,
      estimatedMaxCostBrl: Math.max(0, params.estimatedMaxCostBrl ?? 0),
      monthlyBudgetBrl,
      maxUidDaily: uidDailyLimit,
      maxCoupleDaily: coupleDailyLimit,
      nowMs,
      reservationTtlMs,
    } satisfies DoReserveInput,
  );

  if (reserveResult.kind === 'idempotent_replay') {
    return {
      cachedResponse: { ...reserveResult.response, idempotentReplay: true },
      dayKey,
      monthKey,
      uidDailyLimit,
      coupleDailyLimit,
      monthlyBudgetBrl,
    };
  }

  return {
    reservationId: reserveResult.reservationId,
    reservedBrl: reserveResult.reservedBrl,
    reservationExpiresAtMs: reserveResult.expiresAtMs,
    reservationTtlMs: reserveResult.ttlMs,
    dayKey: reserveResult.dayKey,
    monthKey: reserveResult.monthKey,
    uidDailyLimit: reserveResult.uidDailyLimit,
    coupleDailyLimit: reserveResult.coupleDailyLimit,
    monthlyBudgetBrl: reserveResult.monthlyBudgetBrl,
  };
}

export async function recordCompletedUsage(params: {
  coupleId: string;
  uid: string;
  clientMessageId: string;
  precheck: QuotaPrecheckResult;
  usage: AiTokenUsage;
  cost: AiCostBreakdown;
  responseBase: Omit<AiRespondResponseBody, 'quota'>;
  env: GatewayEnv;
  budgetNamespace?: DurableObjectNamespace;
  now?: Date;
}): Promise<{
  quota: AiUsageSnapshot;
  responseBody: AiRespondResponseBody;
  lateCommitAfterExpiry?: boolean;
}> {
  const {
    coupleId,
    uid,
    clientMessageId,
    precheck,
    usage,
    cost,
    responseBase,
    env,
    budgetNamespace,
  } = params;
  const nowMs = (params.now ?? new Date()).getTime();
  const stub = resolveGlobalBudgetStub(env, budgetNamespace);
  const payload: DoCommitInput = {
    reservationId: precheck.reservationId || '',
    coupleId,
    uid,
    clientMessageId,
    dayKey: precheck.dayKey,
    monthKey: precheck.monthKey,
    maxUidDaily: precheck.uidDailyLimit,
    maxCoupleDaily: precheck.coupleDailyLimit,
    monthlyBudgetBrl: precheck.monthlyBudgetBrl,
    usage,
    cost,
    responseBase,
    nowMs,
  };

  for (let attempt = 0; attempt < 3; attempt += 1) {
    try {
      return await callBudgetCoordinator<{
        quota: AiUsageSnapshot;
        responseBody: AiRespondResponseBody;
        lateCommitAfterExpiry?: boolean;
      }>(stub, '/commit', payload);
    } catch {
      if (attempt < 2) {
        await new Promise((r) => setTimeout(r, 15 * (attempt + 1)));
      }
    }
  }

  throw new GatewayHttpError(
    503,
    'BUDGET_COMMIT_FAILED',
    'Não foi possível consolidar o consumo da resposta agora. A reserva de proteção permanece ativa.',
  );
}

export async function releaseFailedQuotaReservation(params: {
  coupleId: string;
  uid: string;
  precheck: QuotaPrecheckResult;
  rollbackDailyCount: boolean;
  env: GatewayEnv;
  budgetNamespace?: DurableObjectNamespace;
  now?: Date;
}): Promise<void> {
  const { coupleId, uid, precheck, rollbackDailyCount, env, budgetNamespace } = params;
  if (precheck.cachedResponse || !precheck.reservationId) return;

  const nowMs = (params.now ?? new Date()).getTime();
  const stub = resolveGlobalBudgetStub(env, budgetNamespace);
  await callBudgetCoordinator<{ ok: boolean; released: boolean }>(
    stub,
    '/release',
    {
      reservationId: precheck.reservationId,
      coupleId,
      uid,
      dayKey: precheck.dayKey,
      rollbackDailyCount,
      nowMs,
    } satisfies DoReleaseInput,
  );
}

export async function readCurrentUsageSnapshot(params: {
  coupleId: string;
  uid: string;
  env: GatewayEnv;
  budgetNamespace?: DurableObjectNamespace;
  now?: Date;
}): Promise<{ usage: AiUsageSnapshot; ledger: BudgetLedgerSnapshot }> {
  const now = params.now ?? new Date();
  const dayKey = getSaoPauloDayKey(now);
  const monthKey = getSaoPauloMonthKey(now);
  const uidDailyLimit = parseIntLimit(params.env.MAX_DAILY_REQUESTS_PER_UID, 15);
  const coupleDailyLimit = parseIntLimit(
    params.env.MAX_DAILY_REQUESTS_PER_COUPLE,
    25,
  );
  const monthlyBudgetBrl = parseOptionalBudgetLimit(params.env.MONTHLY_BUDGET_BRL);

  const stub = resolveGlobalBudgetStub(params.env, params.budgetNamespace);
  return callBudgetCoordinator<{
    usage: AiUsageSnapshot;
    ledger: BudgetLedgerSnapshot;
  }>(stub, '/usage', {
    coupleId: params.coupleId,
    uid: params.uid,
    dayKey,
    monthKey,
    maxUidDaily: uidDailyLimit,
    maxCoupleDaily: coupleDailyLimit,
    monthlyBudgetBrl,
    nowMs: now.getTime(),
  } satisfies DoUsageQueryInput);
}
