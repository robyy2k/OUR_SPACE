import {
  GatewayHttpError,
  type AiRespondRequestBody,
  type ChatTurnInputMessage,
  type GatewayEnv,
  type VerifiedCoupleAccess,
  type VerifiedIdentity,
} from './types.ts';

const ALLOWED_IMAGE_MIMES = new Set([
  'image/jpeg',
  'image/png',
  'image/webp',
  'image/gif',
]);
const MAX_MESSAGE_CHARS = 4000;
const MAX_COMBINED_HISTORY_CHARS = 28000;
const MAX_HISTORY_EXTRA_CHARS = 24000;
const MAX_CONTEXT_JSON_CHARS = 48000;
const MAX_TOOLS_JSON_CHARS = 48000;
const MAX_SCHEMA_JSON_CHARS = 8000;
const MAX_HISTORY_ITEMS = 24;
const MAX_IMAGE_BASE64_CHARS = 1_500_000;

export type CoupleVerifierFn = (params: {
  projectId: string;
  coupleId: string;
  identity: VerifiedIdentity;
}) => Promise<VerifiedCoupleAccess>;

interface FirestoreStringValue {
  stringValue?: string;
}

interface FirestoreRestDocument {
  fields?: {
    memberUids?: {
      arrayValue?: {
        values?: FirestoreStringValue[];
      };
    };
    status?: FirestoreStringValue;
  };
}

/**
 * Valida pertencimento real do usuário autenticado ao casal usando a Firestore REST API
 * com o próprio Bearer token do usuário (sem service account / Admin SDK e mantendo o Spark).
 * As Firestore Rules garantem no servidor Google que não-membros recebem 403 Permission Denied.
 */
export function createFirestoreCoupleVerifier(
  fetchFn: typeof fetch = fetch,
): CoupleVerifierFn {
  return async ({ projectId, coupleId, identity }) => {
    const cleanCoupleId = coupleId.trim();
    if (!cleanCoupleId || !/^[A-Za-z0-9_-]{3,80}$/.test(cleanCoupleId)) {
      throw new GatewayHttpError(
        400,
        'INVALID_COUPLE_ID',
        'Identificador de casal inválido.',
      );
    }

    const url =
      `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(projectId)}` +
      `/databases/(default)/documents/couples/${encodeURIComponent(cleanCoupleId)}`;

    let res: Response;
    try {
      res = await fetchFn(url, {
        method: 'GET',
        headers: {
          Authorization: `Bearer ${identity.rawToken}`,
        },
        signal: AbortSignal.timeout(8000),
      });
    } catch {
      throw new GatewayHttpError(
        503,
        'FIRESTORE_AUTHZ_UNAVAILABLE',
        'Não foi possível validar o acesso do casal no Firestore.',
      );
    }

    if (res.status === 401 || res.status === 403 || res.status === 404) {
      throw new GatewayHttpError(
        403,
        'NOT_COUPLE_MEMBER',
        'Usuário não autorizado a acessar este espaço do casal.',
      );
    }
    if (!res.ok) {
      throw new GatewayHttpError(
        502,
        'FIRESTORE_AUTHZ_ERROR',
        `Erro ao consultar autorização do casal no Firestore (${res.status}).`,
      );
    }

    const doc = (await res.json()) as FirestoreRestDocument;
    const rawMembers = doc.fields?.memberUids?.arrayValue?.values ?? [];
    const memberUids = rawMembers
      .map((item) => item.stringValue?.trim() || '')
      .filter((uid) => uid.length > 0);
    const status = doc.fields?.status?.stringValue?.trim() || 'unknown';

    if (!memberUids.includes(identity.uid) || memberUids.length > 2) {
      throw new GatewayHttpError(
        403,
        'NOT_COUPLE_MEMBER',
        'Acesso negado: conta autenticada não pertence a este casal.',
      );
    }

    return {
      coupleId: cleanCoupleId,
      memberUids,
      status,
    };
  };
}

function containsPrivateMarkers(node: unknown, depth = 0): boolean {
  if (depth > 12 || node === null || node === undefined) return false;
  if (Array.isArray(node)) {
    return node.some((item) => containsPrivateMarkers(item, depth + 1));
  }
  if (typeof node === 'object') {
    const record = node as Record<string, unknown>;
    const vis = record.visibility;
    const scope = record.scope;
    if (vis === 'private' || scope === 'private') {
      return true;
    }
    for (const val of Object.values(record)) {
      if (containsPrivateMarkers(val, depth + 1)) {
        return true;
      }
    }
  }
  return false;
}

/**
 * Valida estrutura, limites de tamanho e barreira rígida de privacidade antes de
 * acionar o adaptador de IA.
 */
export function validateAndSanitizeAiRequest(
  raw: unknown,
  verifiedUid: string,
  _env?: GatewayEnv,
): AiRespondRequestBody {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    throw new GatewayHttpError(400, 'INVALID_BODY', 'Corpo JSON inválido.');
  }

  const body = raw as Record<string, unknown>;
  const clientMessageId =
    typeof body.clientMessageId === 'string' ? body.clientMessageId.trim() : '';
  if (!/^[A-Za-z0-9_-]{8,80}$/.test(clientMessageId)) {
    throw new GatewayHttpError(
      400,
      'INVALID_CLIENT_MESSAGE_ID',
      'clientMessageId inválido (mín. 8 caracteres alfanuméricos/_/-).',
    );
  }

  const coupleId = typeof body.coupleId === 'string' ? body.coupleId.trim() : '';
  if (!/^[A-Za-z0-9_-]{3,80}$/.test(coupleId)) {
    throw new GatewayHttpError(400, 'INVALID_COUPLE_ID', 'coupleId inválido.');
  }

  const threadKind = body.threadKind;
  if (threadKind !== 'individual' && threadKind !== 'shared') {
    throw new GatewayHttpError(
      400,
      'INVALID_THREAD_KIND',
      'threadKind deve ser "individual" ou "shared".',
    );
  }

  const userMessage =
    typeof body.userMessage === 'string' ? body.userMessage.trim() : '';
  if (!userMessage || userMessage.length > MAX_MESSAGE_CHARS) {
    throw new GatewayHttpError(
      400,
      'INVALID_USER_MESSAGE',
      `userMessage deve ter entre 1 e ${MAX_MESSAGE_CHARS} caracteres.`,
    );
  }

  // Barreira rígida no chat compartilhado contra vazamento de dados privados
  if (threadKind === 'shared' && body.context && typeof body.context === 'object') {
    const ctx = body.context as Record<string, unknown>;
    const scopes = Array.isArray(ctx.includedVisibilityScopes)
      ? ctx.includedVisibilityScopes
      : [];
    if (scopes.includes('private')) {
      throw new GatewayHttpError(
        403,
        'PRIVACY_BOUNDARY_VIOLATION',
        'Chat compartilhado não pode incluir escopo "private".',
      );
    }

    const memories = Array.isArray(ctx.memories) ? ctx.memories : [];
    for (const mem of memories) {
      if (
        mem &&
        typeof mem === 'object' &&
        (mem as Record<string, unknown>).visibility === 'private'
      ) {
        throw new GatewayHttpError(
          403,
          'PRIVACY_BOUNDARY_VIOLATION',
          'Memórias privadas não podem entrar no contexto do chat compartilhado.',
        );
      }
    }

    if (containsPrivateMarkers(ctx.moduleSnapshot)) {
      throw new GatewayHttpError(
        403,
        'PRIVACY_BOUNDARY_VIOLATION',
        'Dados marcados como "private" são bloqueados no chat compartilhado.',
      );
    }
  }

  const rawHistory = Array.isArray(body.history) ? body.history : [];
  if (rawHistory.length > MAX_HISTORY_ITEMS) {
    throw new GatewayHttpError(
      400,
      'HISTORY_LIMIT_EXCEEDED',
      `Histórico excede o máximo permitido (${MAX_HISTORY_ITEMS} mensagens).`,
    );
  }

  let totalTextLen = userMessage.length;
  let totalExtraHistoryChars = 0;
  const sanitizedHistory: ChatTurnInputMessage[] = rawHistory.map((item) => {
    if (!item || typeof item !== 'object') {
      throw new GatewayHttpError(400, 'INVALID_HISTORY_ITEM', 'Item de histórico inválido.');
    }
    const msg = item as Record<string, unknown>;
    const rawRole = msg.role;
    if (rawRole !== 'user' && rawRole !== 'assistant' && rawRole !== 'system') {
      throw new GatewayHttpError(400, 'INVALID_HISTORY_ROLE', 'Role de histórico inválido.');
    }
    const role: ChatTurnInputMessage['role'] = rawRole;
    const text = typeof msg.text === 'string' ? msg.text : '';
    totalTextLen += text.length;

    const senderUid =
      typeof msg.senderUid === 'string' ? msg.senderUid : undefined;
    // Em chat individual, o autor humano só pode ser o próprio UID verificado
    if (
      threadKind === 'individual' &&
      role === 'user' &&
      senderUid &&
      senderUid !== verifiedUid
    ) {
      throw new GatewayHttpError(
        403,
        'INDIVIDUAL_THREAD_IDENTITY_MISMATCH',
        'Histórico individual não pode atribuir mensagens humanas a outro integrante.',
      );
    }

    const rawTheme = msg.partnerTheme;
    const partnerTheme: ChatTurnInputMessage['partnerTheme'] =
      rawTheme === 'blue' || rawTheme === 'pink' || rawTheme === 'assistant'
        ? rawTheme
        : undefined;

    return {
      role,
      senderUid,
      senderName:
        typeof msg.senderName === 'string' ? msg.senderName.slice(0, 80) : undefined,
      partnerTheme,
      text,
      encryptedReasoningContent:
        typeof msg.encryptedReasoningContent === 'string'
          ? (() => {
              totalExtraHistoryChars += msg.encryptedReasoningContent.length;
              return msg.encryptedReasoningContent;
            })()
          : undefined,
      toolCallId:
        typeof msg.toolCallId === 'string' ? msg.toolCallId : undefined,
      toolName: typeof msg.toolName === 'string' ? msg.toolName : undefined,
      toolArgumentsJson:
        typeof msg.toolArgumentsJson === 'string'
          ? (() => {
              totalExtraHistoryChars += msg.toolArgumentsJson.length;
              return msg.toolArgumentsJson;
            })()
          : undefined,
      toolOutputJson:
        typeof msg.toolOutputJson === 'string'
          ? (() => {
              totalExtraHistoryChars += msg.toolOutputJson.length;
              return msg.toolOutputJson;
            })()
          : undefined,
    };
  });

  if (
    totalTextLen > MAX_COMBINED_HISTORY_CHARS ||
    totalExtraHistoryChars > MAX_HISTORY_EXTRA_CHARS
  ) {
    throw new GatewayHttpError(
      400,
      'PROMPT_TOO_LARGE',
      'Contexto da conversa excede o limite de segurança por requisição.',
    );
  }

  let imageAttachment: AiRespondRequestBody['imageAttachment'];
  if (body.imageAttachment !== undefined && body.imageAttachment !== null) {
    if (typeof body.imageAttachment !== 'object') {
      throw new GatewayHttpError(400, 'INVALID_IMAGE', 'Anexo de imagem inválido.');
    }
    const img = body.imageAttachment as Record<string, unknown>;
    const mimeType = typeof img.mimeType === 'string' ? img.mimeType : '';
    const base64Data = typeof img.base64Data === 'string' ? img.base64Data.trim() : '';
    if (!ALLOWED_IMAGE_MIMES.has(mimeType)) {
      throw new GatewayHttpError(
        400,
        'UNSUPPORTED_IMAGE_MIME',
        'Formato de imagem não suportado (use JPEG, PNG, WebP ou GIF).',
      );
    }
    if (!base64Data || base64Data.length > MAX_IMAGE_BASE64_CHARS) {
      throw new GatewayHttpError(
        400,
        'IMAGE_TOO_LARGE',
        'Imagem comprimida excede o limite máximo permitido.',
      );
    }
    imageAttachment = {
      mimeType: mimeType as 'image/jpeg' | 'image/png' | 'image/webp' | 'image/gif',
      base64Data,
      fileName: typeof img.fileName === 'string' ? img.fileName.slice(0, 120) : undefined,
    };
  }

  const reasoningEffortRaw = body.reasoningEffort;
  const reasoningEffort =
    reasoningEffortRaw === 'none' ||
    reasoningEffortRaw === 'low' ||
    reasoningEffortRaw === 'medium' ||
    reasoningEffortRaw === 'high'
      ? reasoningEffortRaw
      : 'low';

  const validatedContext =
    body.context && typeof body.context === 'object'
      ? (body.context as AiRespondRequestBody['context'])
      : undefined;
  if (validatedContext && JSON.stringify(validatedContext).length > MAX_CONTEXT_JSON_CHARS) {
    throw new GatewayHttpError(
      400,
      'CONTEXT_TOO_LARGE',
      'Snapshot de contexto excede o limite máximo permitido.',
    );
  }

  const validatedTools = Array.isArray(body.tools)
    ? (body.tools as AiRespondRequestBody['tools'])
    : undefined;
  if (validatedTools && JSON.stringify(validatedTools).length > MAX_TOOLS_JSON_CHARS) {
    throw new GatewayHttpError(
      400,
      'TOOLS_TOO_LARGE',
      'Lista de ferramentas excede o limite máximo permitido.',
    );
  }

  const validatedSchema =
    body.structuredOutputSchema && typeof body.structuredOutputSchema === 'object'
      ? (body.structuredOutputSchema as AiRespondRequestBody['structuredOutputSchema'])
      : undefined;
  if (validatedSchema && JSON.stringify(validatedSchema).length > MAX_SCHEMA_JSON_CHARS) {
    throw new GatewayHttpError(
      400,
      'SCHEMA_TOO_LARGE',
      'Esquema de resposta excede o limite máximo permitido.',
    );
  }

  return {
    clientMessageId,
    coupleId,
    threadKind,
    userMessage,
    history: sanitizedHistory,
    context: validatedContext,
    tools: validatedTools,
    structuredOutputSchema: validatedSchema,
    reasoningEffort,
    imageAttachment,
  };
}
