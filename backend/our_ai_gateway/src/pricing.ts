import type {
  AiCostBreakdown,
  AiRespondRequestBody,
  AiTokenUsage,
  GatewayEnv,
} from './types.ts';

const DEFAULT_MODEL = 'gemini-2.5-flash';
const DEFAULT_INPUT_PER_1M = 0.10;
const DEFAULT_CACHED_INPUT_COST_PER_1M = 0.01;
const DEFAULT_OUTPUT_PER_1M = 0.50;
const DEFAULT_USD_TO_BRL = 6.10;

function parsePositiveNumber(raw: string | undefined, fallback: number): number {
  if (!raw) return fallback;
  const parsed = Number(raw);
  if (!Number.isFinite(parsed) || parsed < 0) return fallback;
  return parsed;
}

function roundCurrency(value: number, decimals = 6): number {
  const factor = 10 ** decimals;
  return Math.round(value * factor) / factor;
}

/**
 * Calcula métricas de tokens e referência de consumo (sem bloquear por teto financeiro).
 */
export function calculateUsageCost(
  usage: AiTokenUsage,
  env: GatewayEnv,
  modelOverride?: string,
): AiCostBreakdown {
  const model = (
    modelOverride ||
    env.GEMINI_MODEL ||
    env.OPENAI_MODEL ||
    DEFAULT_MODEL
  ).trim();
  const inputPer1M = parsePositiveNumber(
    env.GEMINI_INPUT_COST_PER_1M ?? env.OPENAI_INPUT_COST_PER_1M,
    DEFAULT_INPUT_PER_1M,
  );
  const cachedPer1M = parsePositiveNumber(
    env.GEMINI_CACHED_INPUT_COST_PER_1M ?? env.OPENAI_CACHED_INPUT_COST_PER_1M,
    DEFAULT_CACHED_INPUT_COST_PER_1M,
  );
  const outputPer1M = parsePositiveNumber(
    env.GEMINI_OUTPUT_COST_PER_1M ?? env.OPENAI_OUTPUT_COST_PER_1M,
    DEFAULT_OUTPUT_PER_1M,
  );
  const usdToBrlRate = parsePositiveNumber(env.USD_TO_BRL_RATE, DEFAULT_USD_TO_BRL);

  const safeInput = Math.max(0, Math.trunc(usage.inputTokens));
  const safeCached = Math.min(safeInput, Math.max(0, Math.trunc(usage.cachedInputTokens)));
  const nonCachedInput = Math.max(0, safeInput - safeCached);
  const safeOutput = Math.max(0, Math.trunc(usage.outputTokens));
  const safeReasoning = Math.max(0, Math.trunc(usage.reasoningTokens));
  const billableOutput = Math.max(safeOutput, safeReasoning);

  const inputCostUsd = (nonCachedInput / 1_000_000) * inputPer1M;
  const cachedInputCostUsd = (safeCached / 1_000_000) * cachedPer1M;
  const outputCostUsd = (billableOutput / 1_000_000) * outputPer1M;
  const totalCostUsd = inputCostUsd + cachedInputCostUsd + outputCostUsd;
  const totalCostBrl = totalCostUsd * usdToBrlRate;

  return {
    model,
    inputCostUsd: roundCurrency(inputCostUsd, 8),
    cachedInputCostUsd: roundCurrency(cachedInputCostUsd, 8),
    outputCostUsd: roundCurrency(outputCostUsd, 8),
    totalCostUsd: roundCurrency(totalCostUsd, 8),
    totalCostBrl: roundCurrency(totalCostBrl, 6),
    usdToBrlRate,
  };
}

/**
 * Estima o custo máximo conservador de uma requisição antes da chamada paga,
 * considerando 0% de cache, ~2.8 chars/token, teto completo de `MAX_OUTPUT_TOKENS`
 * e reserva adicional caso haja anexo de imagem inline.
 */
export function estimateMaxRequestCostBrl(
  request: AiRespondRequestBody,
  env: GatewayEnv,
): number {
  const payloadChars =
    request.userMessage.length +
    JSON.stringify(request.history ?? []).length +
    JSON.stringify(request.context ?? {}).length +
    JSON.stringify(request.tools ?? []).length +
    JSON.stringify(request.structuredOutputSchema ?? {}).length +
    3200;

  const estMaxInputTokens =
    Math.ceil(payloadChars / 1.6) + 2000 + (request.imageAttachment ? 3500 : 0);

  const maxOutputRaw = Number(env.MAX_OUTPUT_TOKENS);
  const maxOutputTokens =
    Number.isFinite(maxOutputRaw) && maxOutputRaw >= 128
      ? Math.min(Math.trunc(maxOutputRaw), 4096)
      : 1200;

  const worstCase = calculateUsageCost(
    {
      inputTokens: estMaxInputTokens,
      cachedInputTokens: 0,
      outputTokens: maxOutputTokens,
      reasoningTokens: 0,
    },
    env,
  );

  // Margem adicional de 10% sobre o pior caso estimado, arredondada para cima
  return Math.ceil(worstCase.totalCostBrl * 1.1 * 10_000) / 10_000;
}
