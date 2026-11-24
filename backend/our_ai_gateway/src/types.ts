export type AiThreadKind = 'individual' | 'shared';
export type ReasoningEffort = 'none' | 'low' | 'medium' | 'high';

export interface KvPutOptions {
  expirationTtl?: number;
}

export interface KvStoreAdapter {
  get(key: string): Promise<string | null>;
  put(key: string, value: string, options?: KvPutOptions): Promise<void>;
}

export interface GatewayEnv {
  FIREBASE_PROJECT_ID?: string;
  FIREBASE_PROJECT_NUMBER?: string;
  AI_PROVIDER_MODE?: string; // 'simulated' | 'gemini_live' | 'openai_live'
  ALLOW_LIVE_AI?: string; // 'true' | 'false'
  ALLOW_LIVE_OPENAI?: string; // legado: 'true' | 'false'
  ALLOW_DEV_APP_CHECK_BYPASS?: string; // 'true' apenas em testes locais controlados
  APP_CHECK_ENFORCEMENT_MODE?: string; // 'strict' (default) | 'monitor'
  GEMINI_API_KEY?: string;
  GEMINI_MODEL?: string;
  /** Modelos alternativos (separados por vírgula) usados só se o primário retornar 404/indisponível. */
  GEMINI_FALLBACK_MODELS?: string;
  /** Prazo total (ms) da chamada ao Gemini somando a eventual nova tentativa. Padrão 40000. */
  GEMINI_TIMEOUT_MS?: string;
  /** Prazo máximo (ms) de cada tentativa individual ao Gemini. Padrão 25000. */
  GEMINI_ATTEMPT_TIMEOUT_MS?: string;
  /** Pausa curta (ms) antes da única nova tentativa após 503. Padrão 900. */
  GEMINI_RETRY_BACKOFF_MS?: string;
  GEMINI_API_BASE_URL?: string;
  GEMINI_INPUT_COST_PER_1M?: string;
  GEMINI_CACHED_INPUT_COST_PER_1M?: string;
  GEMINI_OUTPUT_COST_PER_1M?: string;
  OPENAI_API_KEY?: string;
  OPENAI_MODEL?: string;
  OPENAI_API_BASE_URL?: string;
  OPENAI_INPUT_COST_PER_1M?: string;
  OPENAI_CACHED_INPUT_COST_PER_1M?: string;
  OPENAI_OUTPUT_COST_PER_1M?: string;
  USD_TO_BRL_RATE?: string;
  MAX_RPM_PER_UID?: string;
  MAX_DAILY_REQUESTS_PER_UID?: string;
  MAX_DAILY_REQUESTS_PER_COUPLE?: string;
  MONTHLY_BUDGET_BRL?: string;
  MAX_OUTPUT_TOKENS?: string;
  RESERVATION_TTL_MS?: string;
  AI_GATEWAY_KV?: KVNamespace;
  AI_BUDGET_DO?: DurableObjectNamespace;
}

export interface VerifiedIdentity {
  uid: string;
  email?: string;
  authTime?: number;
  rawToken: string;
}

export interface VerifiedAppCheck {
  appId: string;
  bypassed: boolean;
}

export interface VerifiedCoupleAccess {
  coupleId: string;
  memberUids: string[];
  status: string;
}

export interface ChatTurnInputMessage {
  role: 'user' | 'assistant' | 'system';
  senderUid?: string;
  senderName?: string;
  partnerTheme?: 'blue' | 'pink' | 'assistant';
  text: string;
  encryptedReasoningContent?: string;
  toolCallId?: string;
  toolName?: string;
  toolArgumentsJson?: string;
  toolOutputJson?: string;
}

export interface ImageAttachmentInput {
  mimeType: 'image/jpeg' | 'image/png' | 'image/webp' | 'image/gif';
  base64Data: string;
  fileName?: string;
}

export interface ToolDefinitionSpec {
  name: string;
  description: string;
  parameters: Record<string, unknown>;
}

export interface AiRequestContextPayload {
  coupleName?: string;
  partnerName?: string;
  partnerTheme?: 'blue' | 'pink';
  privacyScopeNote?: string;
  /** Lista opcional de marcadores de visibilidade para auditoria defensiva no gateway */
  includedVisibilityScopes?: string[];
  summaryText?: string;
  memories?: Array<{
    visibility: string;
    category: string;
    content: string;
  }>;
  moduleSnapshot?: Record<string, unknown>;
}

export interface AiRespondRequestBody {
  clientMessageId: string;
  coupleId: string;
  threadKind: AiThreadKind;
  userMessage: string;
  history?: ChatTurnInputMessage[];
  context?: AiRequestContextPayload;
  tools?: ToolDefinitionSpec[];
  structuredOutputSchema?: {
    name: string;
    schema: Record<string, unknown>;
    strict?: boolean;
  };
  reasoningEffort?: ReasoningEffort;
  imageAttachment?: ImageAttachmentInput;
}

export interface AiTokenUsage {
  inputTokens: number;
  cachedInputTokens: number;
  outputTokens: number;
  reasoningTokens: number;
}

export interface AiCostBreakdown {
  model: string;
  inputCostUsd: number;
  cachedInputCostUsd: number;
  outputCostUsd: number;
  totalCostUsd: number;
  totalCostBrl: number;
  usdToBrlRate: number;
}

export interface AiGeneratedToolCall {
  callId: string;
  name: string;
  argumentsJson: string;
}

export type AiProviderName =
  | 'simulated'
  | 'gemini_generate_content'
  | 'openai_responses';

export interface AiProviderResult {
  provider: AiProviderName;
  model: string;
  outputText: string;
  toolCalls: AiGeneratedToolCall[];
  encryptedReasoningItems: string[];
  usage: AiTokenUsage;
  statelessStored: false;
}

export interface AiUsageSnapshot {
  dayKey: string;
  monthKey: string;
  uidDailyRequestsUsed: number;
  uidDailyRequestsLimit: number;
  coupleDailyRequestsUsed: number;
  coupleDailyRequestsLimit: number;
  coupleMonthlyRequests: number;
  coupleMonthlyInputTokens: number;
  coupleMonthlyCachedInputTokens: number;
  coupleMonthlyOutputTokens: number;
  coupleMonthlyReasoningTokens: number;
  coupleMonthlyCostUsd: number;
  coupleMonthlyCostBrl: number;
  monthlyBudgetBrl: number;
}

export interface AiRespondResponseBody {
  ok: true;
  idempotentReplay: boolean;
  provider: AiProviderName;
  model: string;
  threadKind: AiThreadKind;
  outputText: string;
  toolCalls: AiGeneratedToolCall[];
  encryptedReasoningItems: string[];
  usage: AiTokenUsage;
  cost: AiCostBreakdown;
  quota: AiUsageSnapshot;
  privacyGuarantee: {
    statelessOpenAiStore: false;
    sharedThreadPrivateFilterActive: boolean;
  };
}

export interface AiProviderAdapter {
  readonly providerName: AiProviderName;
  generate(params: {
    request: AiRespondRequestBody;
    identity: VerifiedIdentity;
    couple: VerifiedCoupleAccess;
    env: GatewayEnv;
  }): Promise<AiProviderResult>;
}

export class GatewayHttpError extends Error {
  readonly status: number;
  readonly code: string;

  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}
