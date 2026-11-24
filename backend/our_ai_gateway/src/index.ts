import {
  verifyFirebaseAppCheckToken,
  verifyFirebaseIdToken,
  type AuthVerifiers,
} from './auth.ts';
import {
  createFirestoreCoupleVerifier,
  validateAndSanitizeAiRequest,
  type CoupleVerifierFn,
} from './couple_guard.ts';
import { CloudflareKvAdapter, InMemoryKvAdapter } from './kv.ts';
import { calculateUsageCost, estimateMaxRequestCostBrl } from './pricing.ts';
import {
  getConfiguredModel,
  isLiveProviderAllowed,
  selectProviderAdapter,
} from './provider.ts';
import {
  precheckQuotaAndIdempotency,
  readCurrentUsageSnapshot,
  recordCompletedUsage,
  releaseFailedQuotaReservation,
} from './rate_limit.ts';
import {
  GatewayHttpError,
  type AiProviderAdapter,
  type AiRespondResponseBody,
  type GatewayEnv,
  type KvStoreAdapter,
} from './types.ts';

export { OurAiBudgetCoordinator } from './budget_do.ts';

export interface GatewayDependencies {
  authVerifiers?: AuthVerifiers;
  coupleVerifier?: CoupleVerifierFn;
  kvFactory?: (env: GatewayEnv) => KvStoreAdapter;
  budgetNamespaceFactory?: (env: GatewayEnv) => DurableObjectNamespace;
  providerFactory?: (env: GatewayEnv) => AiProviderAdapter;
  nowFn?: () => Date;
}

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Access-Control-Allow-Headers':
    'Content-Type, Authorization, X-Firebase-AppCheck',
};

function jsonResponse(
  status: number,
  body: Record<string, unknown>,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      ...CORS_HEADERS,
    },
  });
}

const fallbackMemoryKv = new InMemoryKvAdapter();

function resolveKv(env: GatewayEnv, deps?: GatewayDependencies): KvStoreAdapter {
  if (deps?.kvFactory) return deps.kvFactory(env);
  if (env.AI_GATEWAY_KV) return new CloudflareKvAdapter(env.AI_GATEWAY_KV);
  return fallbackMemoryKv;
}

/**
 * Cria o handler Web-Standard portável (`Request -> Response`) do Edge Gateway
 * da OUR AI. Executa nativamente no Cloudflare Workers Free Tier e pode ser
 * portado sem reescrita para outros runtimes compatíveis com Fetch/WebCrypto.
 */
export function createGatewayHandler(deps?: GatewayDependencies) {
  const defaultCoupleVerifier = createFirestoreCoupleVerifier();

  return async function handleRequest(
    request: Request,
    env: GatewayEnv,
  ): Promise<Response> {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const url = new URL(request.url);
    const pathname = url.pathname.replace(/\/+$/, '') || '/';
    const requestId = crypto.randomUUID();
    const t0 = Date.now();
    const timings: Record<string, number> = {};
    let stageMark = t0;
    const mark = (name: string) => {
      const n = Date.now();
      timings[name] = n - stageMark;
      stageMark = n;
    };

    try {
      // 1. Health check mínimo sem vazar variáveis confidenciais
      if (request.method === 'GET' && pathname === '/health') {
        const mode = (env.AI_PROVIDER_MODE || 'simulated').trim();
        const liveAllowed = isLiveProviderAllowed(env);
        const liveEnabled =
          (mode === 'gemini_live' || mode === 'openai_live') && liveAllowed;
        return jsonResponse(200, {
          ok: true,
          service: 'our-space-ai-gateway',
          runtime: 'web-standard',
          mode,
          model: getConfiguredModel(env),
          liveAiEnabled: liveEnabled,
          liveGeminiEnabled: mode === 'gemini_live' && liveAllowed,
          liveOpenAiEnabled: liveEnabled,
          firebaseProjectId: (env.FIREBASE_PROJECT_ID || 'our-space-20d65').trim(),
        });
      }

      // 2. Endpoints autenticados exigem Firebase ID Token + Firebase App Check
      const identity = await verifyFirebaseIdToken(
        request.headers.get('Authorization'),
        env,
        deps?.authVerifiers,
      );
      await verifyFirebaseAppCheckToken(
        request.headers.get('X-Firebase-AppCheck'),
        env,
        deps?.authVerifiers,
      );
      mark('authMs');

      const kv = resolveKv(env, deps);
      const budgetNamespace = deps?.budgetNamespaceFactory
        ? deps.budgetNamespaceFactory(env)
        : env.AI_BUDGET_DO;
      const now = deps?.nowFn ? deps.nowFn() : new Date();
      const projectId = (env.FIREBASE_PROJECT_ID || 'our-space-20d65').trim();
      const coupleVerifier = deps?.coupleVerifier ?? defaultCoupleVerifier;

      // 3. Consulta de cota/consumo do casal via Durable Object SQLite
      if (request.method === 'GET' && pathname === '/v1/our-ai/usage') {
        const coupleId = (url.searchParams.get('coupleId') || '').trim();
        const couple = await coupleVerifier({ projectId, coupleId, identity });
        const { usage } = await readCurrentUsageSnapshot({
          coupleId: couple.coupleId,
          uid: identity.uid,
          env,
          budgetNamespace,
          now,
        });
        return jsonResponse(200, { ok: true, usage });
      }

      // 4. Processamento principal de mensagem/ferramenta OUR AI
      if (request.method === 'POST' && pathname === '/v1/our-ai/respond') {
        let rawBody: unknown;
        try {
          rawBody = await request.json();
        } catch {
          throw new GatewayHttpError(
            400,
            'INVALID_JSON',
            'Corpo da requisição precisa ser JSON válido.',
          );
        }

        const sanitized = validateAndSanitizeAiRequest(rawBody, identity.uid, env);

        // Confirma no Firestore REST (com token do próprio usuário) que ele pertence ao casal
        const couple = await coupleVerifier({
          projectId,
          coupleId: sanitized.coupleId,
          identity,
        });

        // Verifica idempotência, burst e reserva atômica global de cota/orçamento no Durable Object SQLite
        const estimatedMaxCostBrl = estimateMaxRequestCostBrl(sanitized, env);
        const precheck = await precheckQuotaAndIdempotency({
          kv,
          coupleId: couple.coupleId,
          uid: identity.uid,
          clientMessageId: sanitized.clientMessageId,
          env,
          budgetNamespace,
          now,
          estimatedMaxCostBrl,
        });

        if (precheck.cachedResponse) {
          return jsonResponse(
            200,
            precheck.cachedResponse as unknown as Record<string, unknown>,
          );
        }

        mark('prepareMs');
        let aiResult;
        try {
          const checkNowMs = (deps?.nowFn ? deps.nowFn() : new Date()).getTime();
          if (
            precheck.reservationExpiresAtMs !== undefined &&
            checkNowMs >= precheck.reservationExpiresAtMs
          ) {
            throw new GatewayHttpError(
              504,
              'RESERVATION_WINDOW_EXPIRED',
              'A janela da reserva expirou antes de chamar o provedor de IA. Tente novamente.',
            );
          }

          const adapter = deps?.providerFactory
            ? deps.providerFactory(env)
            : selectProviderAdapter(env);

          aiResult = await adapter.generate({
            request: sanitized,
            identity,
            couple,
            env,
          });
        } catch (err) {
          mark('geminiMs');
          const rollbackDailyCount = !(
            err instanceof GatewayHttpError &&
            (err.code === 'OPENAI_TIMEOUT' || err.code === 'GEMINI_TIMEOUT')
          );
          try {
            await releaseFailedQuotaReservation({
              coupleId: couple.coupleId,
              uid: identity.uid,
              precheck,
              rollbackDailyCount,
              env,
              budgetNamespace,
              now: deps?.nowFn ? deps.nowFn() : new Date(),
            });
          } catch {
            // Preserva erro original do provedor; TTL da reserva garante liberação automática
          }
          mark('releaseMs');
          throw err;
        }
        mark('geminiMs');

        const cost = calculateUsageCost(aiResult.usage, env, aiResult.model);
        const responseBase: Omit<AiRespondResponseBody, 'quota'> = {
          ok: true,
          idempotentReplay: false,
          provider: aiResult.provider,
          model: aiResult.model,
          threadKind: sanitized.threadKind,
          outputText: aiResult.outputText,
          toolCalls: aiResult.toolCalls,
          encryptedReasoningItems: aiResult.encryptedReasoningItems,
          usage: aiResult.usage,
          cost,
          privacyGuarantee: {
            statelessOpenAiStore: false,
            sharedThreadPrivateFilterActive: sanitized.threadKind === 'shared',
          },
        };

        const { responseBody } = await recordCompletedUsage({
          coupleId: couple.coupleId,
          uid: identity.uid,
          clientMessageId: sanitized.clientMessageId,
          precheck,
          usage: aiResult.usage,
          cost,
          responseBase,
          env,
          budgetNamespace,
          now,
        });

        mark('processMs');
        timings.totalMs = Date.now() - t0;
        console.log(
          JSON.stringify({
            event: 'respond_ok',
            requestId,
            model: aiResult.model,
            toolsJsonChars: JSON.stringify(sanitized.tools ?? []).length,
            toolsCount: sanitized.tools?.length ?? 0,
            historyItems: sanitized.history?.length ?? 0,
            timings,
          }),
        );
        return jsonResponse(200, {
          ...(responseBody as unknown as Record<string, unknown>),
          requestId,
          timings,
        });
      }

      throw new GatewayHttpError(404, 'ROUTE_NOT_FOUND', 'Rota não encontrada.');
    } catch (err) {
      if (err instanceof GatewayHttpError) {
        console.log(
          JSON.stringify({
            event: 'gateway_error',
            requestId,
            path: pathname,
            status: err.status,
            code: err.code,
            timings: { ...timings, totalMs: Date.now() - t0 },
          }),
        );
        return jsonResponse(err.status, {
          ok: false,
          requestId,
          error: {
            code: err.code,
            message: err.message,
          },
        });
      }
      console.log(
        JSON.stringify({
          event: 'gateway_error',
          requestId,
          path: pathname,
          status: 500,
          code: 'INTERNAL_GATEWAY_ERROR',
        }),
      );
      return jsonResponse(500, {
        ok: false,
        requestId,
        error: {
          code: 'INTERNAL_GATEWAY_ERROR',
          message: 'Erro interno inesperado no gateway da OUR AI.',
        },
      });
    }
  };
}

const defaultHandler = createGatewayHandler();

export default {
  async fetch(
    request: Request,
    env: GatewayEnv,
    _ctx?: ExecutionContext,
  ): Promise<Response> {
    return defaultHandler(request, env);
  },
};
