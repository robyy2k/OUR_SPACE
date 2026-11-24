import {
  GatewayHttpError,
  type AiGeneratedToolCall,
  type AiProviderAdapter,
  type AiProviderResult,
  type AiRespondRequestBody,
  type GatewayEnv,
  type VerifiedCoupleAccess,
  type VerifiedIdentity,
} from './types.ts';

export function getConfiguredModel(env: GatewayEnv): string {
  const mode = (env.AI_PROVIDER_MODE || 'simulated').trim();
  if (mode === 'gemini_live') {
    return (env.GEMINI_MODEL || 'gemini-2.5-flash').trim();
  }
  if (mode === 'openai_live') {
    return (env.OPENAI_MODEL || 'gpt-6-luna').trim();
  }
  return (env.GEMINI_MODEL || env.OPENAI_MODEL || 'gemini-2.5-flash').trim();
}

export function isLiveProviderAllowed(env: GatewayEnv): boolean {
  if (env.ALLOW_LIVE_AI !== undefined) {
    return env.ALLOW_LIVE_AI === 'true';
  }
  return env.ALLOW_LIVE_OPENAI === 'true';
}

function getMaxOutputTokens(env: GatewayEnv): number {
  const n = Number(env.MAX_OUTPUT_TOKENS);
  if (Number.isFinite(n) && n >= 128 && n <= 8192) return Math.trunc(n);
  return 2048;
}

const ALLOWED_GEMINI_SCHEMA_FIELDS = new Set([
  'type',
  'format',
  'description',
  'nullable',
  'enum',
  'items',
  'properties',
  'required',
]);

export function sanitizeUpstreamErrorDetail(
  rawText: string,
  secretToScrub?: string,
): string {
  if (!rawText) return '';
  let text = rawText;
  if (secretToScrub && secretToScrub.trim().length > 4) {
    text = text.split(secretToScrub.trim()).join('[REDACTED]');
  }
  text = text
    .replace(/AIza[A-Za-z0-9_-]{8,}/g, '[REDACTED]')
    .replace(/sk-[A-Za-z0-9_-]{8,}/g, '[REDACTED]')
    .replace(/Bearer\s+[A-Za-z0-9._-]+/gi, 'Bearer [REDACTED]');

  try {
    const parsed = JSON.parse(text) as {
      error?: { status?: string; message?: string; code?: number };
    };
    if (parsed?.error?.message) {
      const statusPrefix = parsed.error.status ? `${parsed.error.status} - ` : '';
      return `${statusPrefix}${parsed.error.message}`.slice(0, 260).trim();
    }
  } catch {
    // Mantém texto plano sanitizado se não for JSON
  }
  return text.replace(/\s+/g, ' ').slice(0, 260).trim();
}

/**
 * Instruções fixas geradas no servidor para preservar a identidade nativa da
 * OUR AI, conhecimento dos módulos e sigilo entre Chat Individual e Casal.
 */
export function buildOurAiServerInstructions(params: {
  request: AiRespondRequestBody;
  identity: VerifiedIdentity;
  couple: VerifiedCoupleAccess;
}): string {
  const { request, couple } = params;
  const memberLabel = (request.context?.partnerName || '').trim() || 'o integrante autenticado';
  const threadDescription =
    request.threadKind === 'shared'
      ? 'CHAT COMPARTILHADO DO CASAL (ambos os integrantes veem esta conversa; proibido expor qualquer dado ou memória privada).'
      : `CHAT INDIVIDUAL PRIVADO (somente ${memberLabel} participa; dados privados do parceiro jamais são acessíveis).`;

  const coupleName = request.context?.coupleName || 'Nosso Espaço';
  const summarySection = request.context?.summaryText
    ? `\nResumo recente da conversa:\n${request.context.summaryText}`
    : '';

  const memoriesSection =
    request.context?.memories && request.context.memories.length > 0
      ? `\nMemórias autorizadas:\n${request.context.memories
          .slice(0, 15)
          .map((m) => `- [${m.category}] ${m.content}`)
          .join('\n')}`
      : '';

  const snapshotSection = request.context?.moduleSnapshot
    ? `\nDados atuais autorizados do aplicativo:\n${JSON.stringify(
        request.context.moduleSnapshot,
      )}`
    : '';

  return [
    'Você é a OUR AI, a inteligência artificial nativa do aplicativo OUR SPACE.',
    `Espaço do casal: "${coupleName}" (${couple.memberUids.length} integrante(s)).`,
    `Modo da conversa: ${threadDescription}`,
    'Módulos do OUR SPACE que você conhece: Início (status ao vivo, contador de dias juntos, datas especiais, guia do parceiro, listas compartilhadas, wishlist com reserva secreta, memórias, linha do tempo, experiências, atividades e roleta de decisões), Finanças (saldos, receitas, despesas, orçamentos, divisão), Metas (individuais, do casal, aportes, prazos), Planejamento (calendário, encontros, tarefas, listas, folgas no calendário, viagens) e Chat do Casal.',
    'Regras de comportamento:',
    '- Converse em Português do Brasil de forma natural, acolhedora, objetiva e sem soar como chatbot corporativo.',
    '- Nunca invente números, valores, eventos, memórias ou execuções: se faltar informação no contexto autorizado, diga com transparência.',
    '- Toda operação de criação, alteração ou exclusão deve gerar uma prévia via ferramenta e aguardar confirmação do usuário antes de ser dada como concluída.',
    '- Para anexos enviados pelo usuário (imagens ou conteúdo extraído localmente de PDFs, planilhas e documentos), interprete apenas o que está visível/extraído com fidelidade e sem inventar trechos ausentes.',
    '- Nunca exiba identificadores internos técnicos (como UID, coupleId, ownerUid ou actorUid) nas respostas visíveis ao usuário.',
    summarySection,
    memoriesSection,
    snapshotSection,
  ]
    .filter((line) => line.length > 0)
    .join('\n');
}

export function buildOpenAiResponsesPayload(params: {
  request: AiRespondRequestBody;
  identity: VerifiedIdentity;
  couple: VerifiedCoupleAccess;
  env: GatewayEnv;
}): Record<string, unknown> {
  const { request, identity, couple, env } = params;
  const model = getConfiguredModel(env);
  const instructions = buildOurAiServerInstructions({ request, identity, couple });

  const inputItems: Array<Record<string, unknown>> = [];
  for (const item of request.history ?? []) {
    if (item.encryptedReasoningContent) {
      inputItems.push({
        type: 'reasoning',
        encrypted_content: item.encryptedReasoningContent,
      });
    }
    if (item.toolCallId && item.toolOutputJson) {
      inputItems.push({
        type: 'function_call_output',
        call_id: item.toolCallId,
        output: item.toolOutputJson,
      });
      continue;
    }
    if (item.toolCallId && item.toolName && item.toolArgumentsJson) {
      inputItems.push({
        type: 'function_call',
        call_id: item.toolCallId,
        name: item.toolName,
        arguments: item.toolArgumentsJson,
      });
      continue;
    }

    const prefix =
      request.threadKind === 'shared' && item.role === 'user' && item.senderName
        ? `[${item.senderName}]: `
        : '';
    inputItems.push({
      role: item.role,
      content: `${prefix}${item.text}`,
    });
  }

  const userContentParts: Array<Record<string, unknown>> = [
    {
      type: 'input_text',
      text: request.userMessage,
    },
  ];

  if (request.imageAttachment) {
    userContentParts.push({
      type: 'input_image',
      image_url: `data:${request.imageAttachment.mimeType};base64,${request.imageAttachment.base64Data}`,
    });
  }

  inputItems.push({
    role: 'user',
    content: userContentParts,
  });

  const payload: Record<string, unknown> = {
    model,
    store: false, // Obrigatório para privacidade stateless e zero persistência em thread OpenAI
    instructions,
    input: inputItems,
    reasoning: {
      effort: request.reasoningEffort ?? 'low',
    },
    max_output_tokens: getMaxOutputTokens(env),
  };

  if (request.tools && request.tools.length > 0) {
    payload.tools = request.tools.map((t) => ({
      type: 'function',
      name: t.name,
      description: t.description,
      parameters: t.parameters,
    }));
  }

  if (request.structuredOutputSchema) {
    payload.text = {
      format: {
        type: 'json_schema',
        name: request.structuredOutputSchema.name,
        strict: request.structuredOutputSchema.strict ?? true,
        schema: request.structuredOutputSchema.schema,
      },
    };
  }

  return payload;
}

interface OpenAiResponsesApiRaw {
  model?: string;
  output_text?: string;
  output?: Array<{
    type?: string;
    role?: string;
    content?: Array<{ type?: string; text?: string }>;
    call_id?: string;
    name?: string;
    arguments?: string;
    encrypted_content?: string;
  }>;
  usage?: {
    input_tokens?: number;
    output_tokens?: number;
    input_tokens_details?: {
      cached_tokens?: number;
    };
    output_tokens_details?: {
      reasoning_tokens?: number;
    };
  };
}

/**
 * Adaptador oficial para OpenAI Responses API (`POST /v1/responses`).
 * Bloqueia qualquer chamada real paga se ALLOW_LIVE_OPENAI !== 'true'.
 */
export class OpenAiResponsesAdapter implements AiProviderAdapter {
  readonly providerName = 'openai_responses' as const;
  private readonly fetchFn: typeof fetch;

  constructor(fetchFn: typeof fetch = (input, init) => globalThis.fetch(input, init)) {
    this.fetchFn = fetchFn;
  }

  async generate(params: {
    request: AiRespondRequestBody;
    identity: VerifiedIdentity;
    couple: VerifiedCoupleAccess;
    env: GatewayEnv;
  }): Promise<AiProviderResult> {
    const { env } = params;
    if (env.ALLOW_LIVE_OPENAI !== 'true') {
      throw new GatewayHttpError(
        403,
        'LIVE_OPENAI_DISABLED',
        'Chamadas reais pagas à OpenAI estão bloqueadas até autorização explícita.',
      );
    }

    const apiKey = (env.OPENAI_API_KEY || '').trim();
    if (!apiKey) {
      throw new GatewayHttpError(
        500,
        'OPENAI_API_KEY_MISSING',
        'Secret OPENAI_API_KEY não configurado no backend.',
      );
    }

    const baseUrl = (env.OPENAI_API_BASE_URL || 'https://api.openai.com/v1').replace(
      /\/+$/,
      '',
    );
    const model = getConfiguredModel(env);
    const payload = buildOpenAiResponsesPayload(params);

    let res: Response;
    try {
      const fetchFn = this.fetchFn;
      res = await fetchFn(`${baseUrl}/responses`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${apiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(25_000),
      });
    } catch (err) {
      if (
        err instanceof Error &&
        (err.name === 'TimeoutError' || err.name === 'AbortError')
      ) {
        throw new GatewayHttpError(
          504,
          'OPENAI_TIMEOUT',
          'A OUR AI demorou mais do que o esperado para responder. Tente novamente em instantes.',
        );
      }
      throw new GatewayHttpError(
        503,
        'OPENAI_NETWORK_ERROR',
        'Não foi possível conectar ao provedor de IA agora. Verifique a conexão e tente novamente.',
      );
    }

    if (!res.ok) {
      // Consome corpo de erro para liberar o stream sem expor detalhes sensíveis/brutos ao cliente.
      await res.text().catch(() => '');
      if (res.status === 401 || res.status === 403) {
        throw new GatewayHttpError(
          502,
          'OPENAI_AUTH_CONFIG_ERROR',
          'A autenticação do provedor de IA não está autorizada no servidor.',
        );
      }
      if (res.status === 404) {
        throw new GatewayHttpError(
          502,
          'OPENAI_MODEL_UNAVAILABLE',
          `O modelo configurado (${model}) não está disponível na conta da OpenAI no momento.`,
        );
      }
      if (res.status === 429) {
        throw new GatewayHttpError(
          503,
          'OPENAI_UPSTREAM_RATE_LIMIT',
          'O serviço de inteligência artificial recebeu muitas requisições simultâneas. Aguarde alguns instantes e tente novamente.',
        );
      }
      throw new GatewayHttpError(
        502,
        'OPENAI_UPSTREAM_ERROR',
        'O serviço de inteligência artificial enfrentou uma instabilidade temporária. Tente novamente em instantes.',
      );
    }

    let json: OpenAiResponsesApiRaw;
    try {
      json = (await res.json()) as OpenAiResponsesApiRaw;
    } catch {
      throw new GatewayHttpError(
        502,
        'OPENAI_INVALID_RESPONSE',
        'O provedor de IA retornou uma resposta em formato inesperado.',
      );
    }

    const textChunks: string[] = [];
    const toolCalls: AiGeneratedToolCall[] = [];
    const encryptedReasoningItems: string[] = [];

    if (typeof json.output_text === 'string' && json.output_text.trim()) {
      textChunks.push(json.output_text.trim());
    }

    for (const item of json.output ?? []) {
      if (item.type === 'reasoning' && typeof item.encrypted_content === 'string') {
        encryptedReasoningItems.push(item.encrypted_content);
      } else if (item.type === 'function_call' && item.call_id && item.name) {
        toolCalls.push({
          callId: item.call_id,
          name: item.name,
          argumentsJson: item.arguments || '{}',
        });
      } else if (
        item.type === 'message' &&
        Array.isArray(item.content) &&
        textChunks.length === 0
      ) {
        for (const c of item.content) {
          if (c.type === 'output_text' && typeof c.text === 'string') {
            textChunks.push(c.text);
          }
        }
      }
    }

    const outputText = textChunks.join('\n').trim();
    if (!outputText && toolCalls.length === 0) {
      throw new GatewayHttpError(
        502,
        'OPENAI_EMPTY_RESPONSE',
        'A OUR AI não conseguiu gerar uma resposta para esta solicitação. Tente reformular sua pergunta.',
      );
    }

    const rawUsage = json.usage ?? {};
    return {
      provider: 'openai_responses',
      model: json.model || model,
      outputText,
      toolCalls,
      encryptedReasoningItems,
      usage: {
        inputTokens: rawUsage.input_tokens ?? 0,
        cachedInputTokens: rawUsage.input_tokens_details?.cached_tokens ?? 0,
        outputTokens: rawUsage.output_tokens ?? 0,
        reasoningTokens: rawUsage.output_tokens_details?.reasoning_tokens ?? 0,
      },
      statelessStored: false,
    };
  }
}

/**
 * Adaptador simulado padrão para a Fase 2 (custo zero, sem chamadas externas pagas).
 * Valida montagem de contexto, diferenciação Individual/Casal e geração de tool calls.
 */
export class SimulatedAiProviderAdapter implements AiProviderAdapter {
  readonly providerName = 'simulated' as const;

  async generate(params: {
    request: AiRespondRequestBody;
    identity: VerifiedIdentity;
    couple: VerifiedCoupleAccess;
    env: GatewayEnv;
  }): Promise<AiProviderResult> {
    const { request, identity, env } = params;
    const model = getConfiguredModel(env);
    const instructions = buildOurAiServerInstructions({
      request,
      identity,
      couple: params.couple,
    });

    const lower = request.userMessage.toLowerCase();
    const toolCalls: AiGeneratedToolCall[] = [];
    let outputText: string;

    if (request.imageAttachment) {
      toolCalls.push({
        callId: `sim_call_${request.clientMessageId}`,
        name: 'propose_day_offs_schedule',
        argumentsJson: JSON.stringify({
          source: 'image_attachment',
          requiresUserConfirmation: true,
          fileName: request.imageAttachment.fileName || 'escala.jpg',
        }),
      });
      outputText =
        '[Simulado • gpt-6-luna] Recebi sua imagem no gateway seguro. Na Fase 5 vamos extrair os dados via OCR/Visão e mostrar uma prévia para confirmação antes de salvar.';
    } else if (lower.includes('folga') && /\d{1,2}/.test(lower)) {
      toolCalls.push({
        callId: `sim_call_${request.clientMessageId}`,
        name: 'propose_day_offs_schedule',
        argumentsJson: JSON.stringify({
          rawText: request.userMessage,
          memberUid: identity.uid,
          requiresUserConfirmation: true,
        }),
      });
      outputText =
        '[Simulado • gpt-6-luna] Identifiquei dias de folga no seu texto. Preparei uma prévia pelo módulo de Planejamento aguardando sua confirmação antes de gravar no calendário.';
    } else if (lower.includes('despesa') || lower.includes('gastei')) {
      toolCalls.push({
        callId: `sim_call_${request.clientMessageId}`,
        name: 'propose_finance_transaction',
        argumentsJson: JSON.stringify({
          rawText: request.userMessage,
          visibility: request.threadKind === 'shared' ? 'shared' : 'private',
          requiresUserConfirmation: true,
        }),
      });
      outputText =
        '[Simulado • gpt-6-luna] Prévia de lançamento financeiro preparada. Nenhuma alteração foi salva no Firestore ainda — confirme no cartão para efetivar.';
    } else if (request.threadKind === 'shared') {
      outputText =
        `[Simulado • Chat Compartilhado] Olá casal! Estou respondendo dentro do espaço autorizado (${request.context?.coupleName || 'Nosso Espaço'}), usando apenas dados e memórias compartilhadas.`;
    } else {
      const memberName = (request.context?.partnerName || '').trim();
      const greeting = memberName ? `Olá, ${memberName}!` : 'Olá!';
      outputText =
        `[Simulado • Chat Individual] ${greeting} Estou no seu espaço privado no OUR SPACE, respeitando seus dados autorizados e sem expor nada ao parceiro.`;
    }

    const estInputTokens = Math.max(250, Math.ceil((instructions.length + request.userMessage.length) / 3.8));
    const estCachedTokens = Math.min(estInputTokens, 180);
    const estOutputTokens = Math.max(40, Math.ceil(outputText.length / 3.5));

    return {
      provider: 'simulated',
      model,
      outputText,
      toolCalls,
      encryptedReasoningItems: [],
      usage: {
        inputTokens: estInputTokens,
        cachedInputTokens: estCachedTokens,
        outputTokens: estOutputTokens,
        reasoningTokens: 0,
      },
      statelessStored: false,
    };
  }
}

export function selectProviderAdapter(
  env: GatewayEnv,
  fetchFn: typeof fetch = fetch,
): AiProviderAdapter {
  const mode = (env.AI_PROVIDER_MODE || 'simulated').trim();
  if (mode === 'gemini_live') {
    if (!isLiveProviderAllowed(env)) {
      throw new GatewayHttpError(
        403,
        'LIVE_AI_DISABLED',
        'Chamadas reais à API Google Gemini estão desativadas na configuração do gateway.',
      );
    }
    return new GeminiGenerateContentAdapter(fetchFn);
  }
  if (mode === 'openai_live') {
    if (!isLiveProviderAllowed(env)) {
      throw new GatewayHttpError(
        403,
        'LIVE_OPENAI_DISABLED',
        'Chamadas reais pagas à OpenAI estão bloqueadas até autorização explícita.',
      );
    }
    return new OpenAiResponsesAdapter(fetchFn);
  }
  if (mode === 'simulated') {
    return new SimulatedAiProviderAdapter();
  }
  throw new GatewayHttpError(
    500,
    'INVALID_AI_PROVIDER_MODE',
    'Modo de provedor de IA inválido na configuração do gateway.',
  );
}

/**
 * Converte recursivamente um JSON Schema Draft-7 para o subconjunto estrito
 * OpenAPI 3.0 aceito por `google.ai.generativelanguage.v1beta.Schema`
 * (removendo `additionalProperties`, `exclusiveMinimum`, `maxLength`, `minimum`,
 * `maximum`, etc., que causam HTTP 400 INVALID_ARGUMENT no parser Protobuf do Gemini).
 */
export function sanitizeGeminiJsonSchema(
  schema: Record<string, unknown>,
): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [key, val] of Object.entries(schema)) {
    if (!ALLOWED_GEMINI_SCHEMA_FIELDS.has(key)) continue;
    if (val === undefined || val === null) continue;

    if (key === 'properties') {
      if (typeof val === 'object' && !Array.isArray(val)) {
        const propsOut: Record<string, unknown> = {};
        for (const [propName, propVal] of Object.entries(
          val as Record<string, unknown>,
        )) {
          if (
            propVal &&
            typeof propVal === 'object' &&
            !Array.isArray(propVal)
          ) {
            propsOut[propName] = sanitizeGeminiJsonSchema(
              propVal as Record<string, unknown>,
            );
          }
        }
        out.properties = propsOut;
      }
      continue;
    }

    if (key === 'items') {
      if (val && typeof val === 'object' && !Array.isArray(val)) {
        out.items = sanitizeGeminiJsonSchema(val as Record<string, unknown>);
      } else if (
        Array.isArray(val) &&
        val.length > 0 &&
        val[0] &&
        typeof val[0] === 'object'
      ) {
        out.items = sanitizeGeminiJsonSchema(val[0] as Record<string, unknown>);
      }
      continue;
    }

    if (key === 'required') {
      if (Array.isArray(val)) {
        const reqList = val.filter(
          (item): item is string =>
            typeof item === 'string' && item.trim().length > 0,
        );
        if (reqList.length > 0) {
          out.required = reqList;
        }
      }
      continue;
    }

    if (key === 'enum') {
      if (Array.isArray(val) && val.length > 0) {
        out.enum = val.map((item) => String(item));
      }
      continue;
    }

    out[key] = val;
  }

  if (
    Array.isArray(out.required) &&
    out.properties &&
    typeof out.properties === 'object'
  ) {
    const propKeys = new Set(
      Object.keys(out.properties as Record<string, unknown>),
    );
    const validReq = (out.required as string[]).filter((r) => propKeys.has(r));
    if (validReq.length > 0) {
      out.required = validReq;
    } else {
      delete out.required;
    }
  } else if (Array.isArray(out.required) && !out.properties) {
    delete out.required;
  }

  return out;
}

function appendGeminiContentTurn(
  contents: Array<{
    role: 'user' | 'model';
    parts: Array<Record<string, unknown>>;
  }>,
  role: 'user' | 'model',
  parts: Array<Record<string, unknown>>,
): void {
  if (parts.length === 0) return;
  if (contents.length === 0 && role === 'model') {
    contents.push({
      role: 'user',
      parts: [{ text: '[Contexto anterior da conversa]' }],
    });
  }
  const prev = contents.at(-1);
  if (prev && prev.role === role) {
    prev.parts.push(...parts);
  } else {
    contents.push({ role, parts: [...parts] });
  }
}

export function buildGeminiGenerateContentPayload(params: {
  request: AiRespondRequestBody;
  identity: VerifiedIdentity;
  couple: VerifiedCoupleAccess;
  env: GatewayEnv;
}): Record<string, unknown> {
  const { request, identity, couple, env } = params;
  const instructions = buildOurAiServerInstructions({ request, identity, couple });

  const contents: Array<{
    role: 'user' | 'model';
    parts: Array<Record<string, unknown>>;
  }> = [];
  for (const item of request.history ?? []) {
    if (item.toolCallId && item.toolName && item.toolArgumentsJson) {
      let parsedArgs: Record<string, unknown> = {};
      try {
        parsedArgs = JSON.parse(item.toolArgumentsJson) as Record<string, unknown>;
      } catch {
        parsedArgs = {};
      }
      appendGeminiContentTurn(contents, 'model', [
        {
          functionCall: {
            name: item.toolName,
            args: parsedArgs,
          },
        },
      ]);
      continue;
    }
    if (item.toolCallId && item.toolOutputJson) {
      let parsedOut: Record<string, unknown> = {};
      try {
        parsedOut = JSON.parse(item.toolOutputJson) as Record<string, unknown>;
      } catch {
        parsedOut = { output: item.toolOutputJson };
      }
      appendGeminiContentTurn(contents, 'user', [
        {
          functionResponse: {
            name: item.toolName || 'tool_result',
            response: parsedOut,
          },
        },
      ]);
      continue;
    }

    const prefix =
      request.threadKind === 'shared' && item.role === 'user' && item.senderName
        ? `[${item.senderName}]: `
        : '';
    const text = `${prefix}${item.text}`.trim();
    if (!text) continue;
    appendGeminiContentTurn(
      contents,
      item.role === 'assistant' ? 'model' : 'user',
      [{ text }],
    );
  }

  const userParts: Array<Record<string, unknown>> = [
    { text: request.userMessage },
  ];

  if (request.imageAttachment) {
    userParts.push({
      inlineData: {
        mimeType: request.imageAttachment.mimeType,
        data: request.imageAttachment.base64Data,
      },
    });
  }

  appendGeminiContentTurn(contents, 'user', userParts);

  const generationConfig: Record<string, unknown> = {
    maxOutputTokens: getMaxOutputTokens(env),
    temperature: 0.4,
  };

  if (request.structuredOutputSchema) {
    generationConfig.responseMimeType = 'application/json';
    generationConfig.responseSchema = sanitizeGeminiJsonSchema(
      request.structuredOutputSchema.schema,
    );
  }

  const payload: Record<string, unknown> = {
    systemInstruction: {
      parts: [{ text: instructions }],
    },
    contents,
    generationConfig,
  };

  if (request.tools && request.tools.length > 0) {
    payload.tools = [
      {
        functionDeclarations: request.tools.map((t) => {
          const sanitizedParams = sanitizeGeminiJsonSchema(t.parameters ?? {});
          const props = sanitizedParams.properties as
            | Record<string, unknown>
            | undefined;
          const hasProps = props && Object.keys(props).length > 0;
          return hasProps
            ? {
                name: t.name,
                description: t.description,
                parameters: sanitizedParams,
              }
            : {
                name: t.name,
                description: t.description,
              };
        }),
      },
    ];
    payload.toolConfig = {
      functionCallingConfig: {
        mode: 'AUTO',
      },
    };
  }

  return payload;
}

interface GeminiGenerateContentRaw {
  modelVersion?: string;
  promptFeedback?: {
    blockReason?: string;
  };
  candidates?: Array<{
    finishReason?: string;
    content?: {
      role?: string;
      parts?: Array<{
        text?: string;
        thought?: boolean;
        functionCall?: {
          id?: string;
          name?: string;
          args?: Record<string, unknown>;
        };
      }>;
    };
  }>;
  usageMetadata?: {
    promptTokenCount?: number;
    cachedContentTokenCount?: number;
    candidatesTokenCount?: number;
    thoughtsTokenCount?: number;
  };
}

/**
 * Adaptador oficial para Google Gemini API (`POST /v1beta/models/{model}:generateContent`).
 * Autenticação exclusivamente via cabeçalho `x-goog-api-key` no Cloudflare Worker.
 */
export class GeminiGenerateContentAdapter implements AiProviderAdapter {
  readonly providerName = 'gemini_generate_content' as const;
  private readonly fetchFn: typeof fetch;

  constructor(fetchFn: typeof fetch = (input, init) => globalThis.fetch(input, init)) {
    this.fetchFn = fetchFn;
  }

  async generate(params: {
    request: AiRespondRequestBody;
    identity: VerifiedIdentity;
    couple: VerifiedCoupleAccess;
    env: GatewayEnv;
  }): Promise<AiProviderResult> {
    const { request, env } = params;
    if (!isLiveProviderAllowed(env)) {
      throw new GatewayHttpError(
        403,
        'LIVE_AI_DISABLED',
        'Chamadas reais à API Google Gemini estão desativadas na configuração do gateway.',
      );
    }

    const apiKey = (env.GEMINI_API_KEY || '').trim();
    if (!apiKey) {
      throw new GatewayHttpError(
        500,
        'GEMINI_API_KEY_MISSING',
        'Secret GEMINI_API_KEY não configurado no Cloudflare Worker.',
      );
    }

    const baseUrl = (
      env.GEMINI_API_BASE_URL ||
      'https://generativelanguage.googleapis.com/v1beta'
    ).replace(/\/+$/, '');
    const primaryModel = (env.GEMINI_MODEL || 'gemini-2.5-flash').trim();
    const payload = buildGeminiGenerateContentPayload(params);

    // Modelo(s) alternativos: usados somente se o primário retornar 404 (indisponível para a chave)
    // ou como destino da única nova tentativa após 503. Vazio => repete o mesmo modelo comprovado.
    const fallbackModels = (env.GEMINI_FALLBACK_MODELS ?? '')
      .split(',')
      .map((m) => m.trim())
      .filter((m) => m.length > 0 && m !== primaryModel);

    const readMs = (raw: string | undefined, min: number, max: number, dflt: number) => {
      const n = Number(raw);
      return Number.isFinite(n) && n >= min && n <= max ? Math.trunc(n) : dflt;
    };
    const totalTimeoutMs = readMs(env.GEMINI_TIMEOUT_MS, 10_000, 120_000, 40_000);
    const attemptTimeoutMs = readMs(env.GEMINI_ATTEMPT_TIMEOUT_MS, 5_000, 60_000, 25_000);
    const backoffMs = readMs(env.GEMINI_RETRY_BACKOFF_MS, 0, 5_000, 900);
    const deadlineMs = Date.now() + totalTimeoutMs;
    // Estritamente no máximo 2 tentativas (1 + 1 retry curto). Nunca retenta após timeout.
    const MAX_ATTEMPTS = 2;

    let model = primaryModel;
    let res: Response | undefined;
    let errBodyText = '';
    let attemptsMade = 0;
    const attemptLog: Array<{ model: string; status: number; ms: number }> = [];
    try {
      const fetchFn = this.fetchFn;
      for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt += 1) {
        const remainingMs = deadlineMs - Date.now();
        if (remainingMs <= 1_000) {
          const timeoutErr = new Error('Gemini overall deadline exceeded');
          timeoutErr.name = 'TimeoutError';
          throw timeoutErr;
        }
        attemptsMade = attempt;
        const attemptStartedAt = Date.now();
        res = await fetchFn(
          `${baseUrl}/models/${encodeURIComponent(model)}:generateContent`,
          {
            method: 'POST',
            headers: {
              'x-goog-api-key': apiKey,
              'Content-Type': 'application/json',
            },
            body: JSON.stringify(payload),
            signal: AbortSignal.timeout(Math.min(remainingMs, attemptTimeoutMs)),
          },
        );
        const attemptMs = Date.now() - attemptStartedAt;
        attemptLog.push({ model, status: res.status, ms: attemptMs });
        if (res.ok) break;

        errBodyText = await res.text().catch(() => '');
        const detail = sanitizeUpstreamErrorDetail(errBodyText, apiKey);
        const isModelMissing = res.status === 404;
        const isTransient =
          res.status === 503 || res.status === 500 || res.status === 502 || res.status === 504;
        let nextModel: string | undefined;
        let switchReason = 'none';
        if (attempt < MAX_ATTEMPTS) {
          if (isModelMissing && fallbackModels.length > 0) {
            nextModel = fallbackModels[0];
            switchReason = 'model_not_found_404';
          } else if (isTransient) {
            const afterBackoffMs = deadlineMs - Date.now() - backoffMs;
            if (afterBackoffMs >= 8_000) {
              nextModel = fallbackModels[0] ?? model;
              switchReason = `transient_${res.status}_short_backoff_retry`;
            } else {
              switchReason = 'transient_no_time_left_for_retry';
            }
          }
        }
        console.log(
          JSON.stringify({
            event: 'gemini_attempt_failed',
            stage: 'gemini_call',
            attempt,
            model,
            upstreamStatus: res.status,
            durationMs: attemptMs,
            detail,
            switchReason,
            nextModel: nextModel ?? null,
          }),
        );
        if (!nextModel) break;
        model = nextModel;
        if (isTransient && backoffMs > 0) {
          await new Promise((resolve) =>
            setTimeout(resolve, backoffMs + Math.floor(Math.random() * 300)),
          );
        }
      }
      if (!res) {
        throw new Error('No response from Gemini provider');
      }
      console.log(
        JSON.stringify({
          event: 'gemini_call_done',
          stage: 'gemini_call',
          attempts: attemptsMade,
          finalModel: model,
          finalStatus: res.status,
          attemptLog,
        }),
      );
    } catch (err) {
      if (
        err instanceof Error &&
        (err.name === 'TimeoutError' || err.name === 'AbortError')
      ) {
        console.log(
          JSON.stringify({
            event: 'gemini_timeout',
            stage: 'gemini_call',
            attempts: attemptsMade,
            model,
            attemptLog,
          }),
        );
        throw new GatewayHttpError(
          504,
          'GEMINI_TIMEOUT',
          `A OUR AI demorou mais do que o esperado para responder (modelo ${model}, tentativa ${attemptsMade}). Tente novamente em instantes.`,
        );
      }
      throw new GatewayHttpError(
        503,
        'GEMINI_NETWORK_ERROR',
        'Não foi possível conectar ao Google Gemini agora. Verifique a conexão e tente novamente.',
      );
    }

    if (!res.ok) {
      const detail = sanitizeUpstreamErrorDetail(errBodyText, apiKey);
      const suffix = ` [Gemini HTTP ${res.status}, modelo ${model}, ${attemptsMade} tentativa(s)${detail ? `: ${detail}` : ''}]`;
      if (res.status === 400) {
        throw new GatewayHttpError(
          502,
          'GEMINI_BAD_REQUEST',
          `A solicitação não pôde ser processada pelo modelo Gemini.${suffix}`,
        );
      }
      if (res.status === 401 || res.status === 403) {
        throw new GatewayHttpError(
          502,
          'GEMINI_AUTH_CONFIG_ERROR',
          `A chave GEMINI_API_KEY não está autorizada ou é inválida no servidor.${suffix}`,
        );
      }
      if (res.status === 404) {
        throw new GatewayHttpError(
          502,
          'GEMINI_MODEL_UNAVAILABLE',
          `O modelo configurado (${model}) não está disponível para esta chave na API Gemini.${suffix}`,
        );
      }
      if (res.status === 429) {
        const isQuota = /RESOURCE_EXHAUSTED|quota/i.test(errBodyText);
        throw new GatewayHttpError(
          503,
          isQuota ? 'GEMINI_QUOTA_EXCEEDED' : 'GEMINI_UPSTREAM_RATE_LIMIT',
          isQuota
            ? `A cota da API Google Gemini foi excedida para este modelo.${suffix}`
            : `O serviço Google Gemini recebeu muitas requisições simultâneas. Aguarde alguns instantes e tente novamente.${suffix}`,
        );
      }
      if (res.status === 503) {
        throw new GatewayHttpError(
          503,
          'GEMINI_OVERLOADED',
          `O modelo Gemini está com alta demanda no Google neste momento (não é falha do aplicativo). Tente novamente em alguns instantes.${suffix}`,
        );
      }
      throw new GatewayHttpError(
        502,
        'GEMINI_UPSTREAM_ERROR',
        `O serviço Google Gemini enfrentou uma instabilidade temporária. Tente novamente em instantes.${suffix}`,
      );
    }

    let json: GeminiGenerateContentRaw;
    try {
      json = (await res.json()) as GeminiGenerateContentRaw;
    } catch {
      throw new GatewayHttpError(
        502,
        'GEMINI_INVALID_RESPONSE',
        'O Google Gemini retornou uma resposta em formato inesperado.',
      );
    }

    if (json.promptFeedback?.blockReason) {
      throw new GatewayHttpError(
        502,
        'GEMINI_SAFETY_BLOCKED',
        'A solicitação foi bloqueada pelos filtros de segurança do provedor. Reformule sua mensagem.',
      );
    }

    const candidate = json.candidates?.[0];
    const parts = candidate?.content?.parts ?? [];
    const textChunks: string[] = [];
    const toolCalls: AiGeneratedToolCall[] = [];

    for (let i = 0; i < parts.length; i += 1) {
      const part = parts[i];
      if (part.thought) continue;
      if (typeof part.text === 'string' && part.text.trim()) {
        textChunks.push(part.text.trim());
      }
      if (part.functionCall && part.functionCall.name) {
        toolCalls.push({
          callId:
            part.functionCall.id ||
            `gemini_call_${request.clientMessageId}_${i + 1}`,
          name: part.functionCall.name,
          argumentsJson: JSON.stringify(part.functionCall.args ?? {}),
        });
      }
    }

    const outputText = textChunks.join('\n').trim();
    const finishReason = candidate?.finishReason || '';
    if (!outputText && toolCalls.length === 0) {
      if (
        finishReason === 'SAFETY' ||
        finishReason === 'RECITATION' ||
        finishReason === 'PROHIBITED_CONTENT' ||
        finishReason === 'BLOCKLIST'
      ) {
        throw new GatewayHttpError(
          502,
          'GEMINI_INCOMPLETE_RESPONSE',
          'A resposta foi interrompida pelas políticas de segurança do modelo. Tente reformular sua pergunta.',
        );
      }
      throw new GatewayHttpError(
        502,
        'GEMINI_EMPTY_RESPONSE',
        'A OUR AI não conseguiu gerar uma resposta completa para esta solicitação. Tente reformular sua pergunta.',
      );
    }

    const usage = json.usageMetadata ?? {};
    return {
      provider: 'gemini_generate_content',
      model: json.modelVersion || model,
      outputText,
      toolCalls,
      encryptedReasoningItems: [],
      usage: {
        inputTokens: usage.promptTokenCount ?? 0,
        cachedInputTokens: usage.cachedContentTokenCount ?? 0,
        outputTokens: usage.candidatesTokenCount ?? 0,
        reasoningTokens: usage.thoughtsTokenCount ?? 0,
      },
      statelessStored: false,
    };
  }
}
