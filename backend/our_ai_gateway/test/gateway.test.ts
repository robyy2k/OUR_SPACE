import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createLocalJWKSet, exportJWK, generateKeyPair, SignJWT } from 'jose';
import type { JWK } from 'jose';

import { createGatewayHandler } from '../src/index.ts';
import { InMemoryKvAdapter } from '../src/kv.ts';
import {
  calculateUsageCost,
  estimateMaxRequestCostBrl,
} from '../src/pricing.ts';
import {
  GeminiGenerateContentAdapter,
  sanitizeGeminiJsonSchema,
  OpenAiResponsesAdapter,
  buildGeminiGenerateContentPayload,
  buildOpenAiResponsesPayload,
  selectProviderAdapter,
} from '../src/provider.ts';
import { createFirestoreCoupleVerifier } from '../src/couple_guard.ts';
import type { GatewayEnv } from '../src/types.ts';
import { createPersistentSqliteDoHarness } from './sqlite_do_harness.ts';

async function createCryptoFixture() {
  const authPair = await generateKeyPair('RS256');
  const appCheckPair = await generateKeyPair('RS256');
  const intruderPair = await generateKeyPair('RS256');

  const authPubJwk = (await exportJWK(authPair.publicKey)) as JWK;
  authPubJwk.kid = 'auth-kid-1';
  authPubJwk.alg = 'RS256';
  authPubJwk.use = 'sig';

  const appCheckPubJwk = (await exportJWK(appCheckPair.publicKey)) as JWK;
  appCheckPubJwk.kid = 'appcheck-kid-1';
  appCheckPubJwk.alg = 'RS256';
  appCheckPubJwk.use = 'sig';

  const authKeyResolver = createLocalJWKSet({ keys: [authPubJwk] });
  const appCheckKeyResolver = createLocalJWKSet({ keys: [appCheckPubJwk] });

  async function mintIdToken(opts?: {
    uid?: string;
    aud?: string;
    iss?: string;
    expSecondsFromNow?: number;
    signWithIntruder?: boolean;
  }): Promise<string> {
    const uid = opts?.uid ?? 'uid_bruno';
    const aud = opts?.aud ?? 'our-space-20d65';
    const iss = opts?.iss ?? `https://securetoken.google.com/${aud}`;
    const expOffset = opts?.expSecondsFromNow ?? 3600;
    const nowSec = Math.floor(Date.now() / 1000);

    return new SignJWT({ auth_time: nowSec - 60, email: `${uid}@ourspace.app` })
      .setProtectedHeader({
        alg: 'RS256',
        kid: opts?.signWithIntruder ? 'intruder-kid' : 'auth-kid-1',
      })
      .setSubject(uid)
      .setIssuer(iss)
      .setAudience(aud)
      .setIssuedAt(nowSec)
      .setExpirationTime(nowSec + expOffset)
      .sign(opts?.signWithIntruder ? intruderPair.privateKey : authPair.privateKey);
  }

  async function mintAppCheckToken(opts?: {
    projectNumber?: string;
    appId?: string;
    signWithIntruder?: boolean;
  }): Promise<string> {
    const projNum = opts?.projectNumber ?? '1073744183431';
    const appId = opts?.appId ?? '1:1073744183431:android:903d0c50faec1c4b4b7822';
    const nowSec = Math.floor(Date.now() / 1000);

    return new SignJWT({})
      .setProtectedHeader({
        alg: 'RS256',
        kid: opts?.signWithIntruder ? 'intruder-kid' : 'appcheck-kid-1',
      })
      .setSubject(appId)
      .setIssuer(`https://firebaseappcheck.googleapis.com/${projNum}`)
      .setAudience(`projects/${projNum}`)
      .setIssuedAt(nowSec)
      .setExpirationTime(nowSec + 3600)
      .sign(
        opts?.signWithIntruder
          ? intruderPair.privateKey
          : appCheckPair.privateKey,
      );
  }

  return {
    authKeyResolver,
    appCheckKeyResolver,
    mintIdToken,
    mintAppCheckToken,
  };
}

function baseEnv(overrides?: Partial<GatewayEnv>): GatewayEnv {
  return {
    FIREBASE_PROJECT_ID: 'our-space-20d65',
    FIREBASE_PROJECT_NUMBER: '1073744183431',
    AI_PROVIDER_MODE: 'simulated',
    ALLOW_LIVE_OPENAI: 'false',
    OPENAI_MODEL: 'gpt-6-luna',
    OPENAI_INPUT_COST_PER_1M: '0.10',
    OPENAI_CACHED_INPUT_COST_PER_1M: '0.01',
    OPENAI_OUTPUT_COST_PER_1M: '0.50',
    USD_TO_BRL_RATE: '5.59',
    MAX_RPM_PER_UID: '4',
    MAX_DAILY_REQUESTS_PER_UID: '15',
    MAX_DAILY_REQUESTS_PER_COUPLE: '25',
    MONTHLY_BUDGET_BRL: '40.00',
    ...overrides,
  };
}

test('1. Health endpoint confirma modo simulado, modelo gpt-6-luna e zero segredos expostos', async () => {
  const handler = createGatewayHandler();
  const res = await handler(
    new Request('https://gateway.example.com/health', { method: 'GET' }),
    baseEnv({ OPENAI_API_KEY: 'sk-should-never-appear' }),
  );
  assert.equal(res.status, 200);
  const text = await res.text();
  assert.equal(text.includes('sk-should-never-appear'), false);
  const json = JSON.parse(text);
  assert.equal(json.ok, true);
  assert.equal(json.mode, 'simulated');
  assert.equal(json.model, 'gpt-6-luna');
  assert.equal(json.liveOpenAiEnabled, false);
});

test('2. Validacao criptografica RS256 de Firebase ID Token e App Check rejeita falsificacoes e expirados', async (t) => {
  const crypto = await createCryptoFixture();
  const kv = new InMemoryKvAdapter();
  const doHarness = createPersistentSqliteDoHarness();
  t.after(() => doHarness.cleanup());
  const handler = createGatewayHandler({
    authVerifiers: {
      authKeyResolver: crypto.authKeyResolver,
      appCheckKeyResolver: crypto.appCheckKeyResolver,
    },
    coupleVerifier: async ({ coupleId }) => ({
      coupleId,
      memberUids: ['uid_bruno', 'uid_ana'],
      status: 'complete',
    }),
    kvFactory: () => kv,
    budgetNamespaceFactory: () => doHarness.namespace,
  });

  const validAppCheck = await crypto.mintAppCheckToken();
  const validIdToken = await crypto.mintIdToken({ uid: 'uid_bruno' });
  const expiredIdToken = await crypto.mintIdToken({ expSecondsFromNow: -120 });
  const forgedIdToken = await crypto.mintIdToken({ signWithIntruder: true });
  const wrongAudIdToken = await crypto.mintIdToken({ aud: 'outro-projeto' });
  const forgedAppCheck = await crypto.mintAppCheckToken({ signWithIntruder: true });

  const makePost = (headers: Record<string, string>) =>
    handler(
      new Request('https://gateway.example.com/v1/our-ai/respond', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', ...headers },
        body: JSON.stringify({
          clientMessageId: 'msg_auth_check_01',
          coupleId: 'couple_1',
          threadKind: 'individual',
          userMessage: 'Oi OUR AI!',
        }),
      }),
      baseEnv(),
    );

  // Sem Authorization
  assert.equal((await makePost({ 'X-Firebase-AppCheck': validAppCheck })).status, 401);
  // Expirado
  assert.equal(
    (await makePost({
      Authorization: `Bearer ${expiredIdToken}`,
      'X-Firebase-AppCheck': validAppCheck,
    })).status,
    401,
  );
  // Assinatura adulterada
  assert.equal(
    (await makePost({
      Authorization: `Bearer ${forgedIdToken}`,
      'X-Firebase-AppCheck': validAppCheck,
    })).status,
    401,
  );
  // Audience de outro projeto
  assert.equal(
    (await makePost({
      Authorization: `Bearer ${wrongAudIdToken}`,
      'X-Firebase-AppCheck': validAppCheck,
    })).status,
    401,
  );
  // Sem App Check
  assert.equal(
    (await makePost({ Authorization: `Bearer ${validIdToken}` })).status,
    401,
  );
  // App Check falsificado
  assert.equal(
    (await makePost({
      Authorization: `Bearer ${validIdToken}`,
      'X-Firebase-AppCheck': forgedAppCheck,
    })).status,
    401,
  );
  // Token + App Check válidos
  const okRes = await makePost({
    Authorization: `Bearer ${validIdToken}`,
    'X-Firebase-AppCheck': validAppCheck,
  });
  assert.equal(okRes.status, 200);
  const okBody = (await okRes.json()) as Record<string, any>;
  assert.equal(String(okBody.outputText).includes('uid_bruno'), false);
  assert.equal(String(okBody.outputText).toLowerCase().includes('uid'), false);
  assert.equal(String(okBody.outputText).includes('couple_1'), false);
});

test('3. Autorizacao real via Firestore REST bloqueia nao-membros e protege sigilo do chat compartilhado', async (t) => {
  const crypto = await createCryptoFixture();
  const kv = new InMemoryKvAdapter();
  const doHarness = createPersistentSqliteDoHarness();
  t.after(() => doHarness.cleanup());

  // Simula resposta oficial da Firestore REST API usando o token do chamador
  const firestoreVerifier = createFirestoreCoupleVerifier(async (input, init) => {
    const auth = (init?.headers as Record<string, string>)?.Authorization || '';
    if (auth.includes('INTRUDER_TOKEN')) {
      return new Response(JSON.stringify({ error: { code: 403, message: 'PERMISSION_DENIED' } }), {
        status: 403,
      });
    }
    assert.ok(String(input).includes('/documents/couples/couple_real'));
    return new Response(
      JSON.stringify({
        fields: {
          status: { stringValue: 'complete' },
          memberUids: {
            arrayValue: {
              values: [{ stringValue: 'uid_bruno' }, { stringValue: 'uid_ana' }],
            },
          },
        },
      }),
      { status: 200 },
    );
  });

  const handler = createGatewayHandler({
    authVerifiers: {
      authKeyResolver: crypto.authKeyResolver,
      appCheckKeyResolver: crypto.appCheckKeyResolver,
    },
    coupleVerifier: firestoreVerifier,
    kvFactory: () => kv,
    budgetNamespaceFactory: () => doHarness.namespace,
  });

  const appCheck = await crypto.mintAppCheckToken();
  const brunoToken = await crypto.mintIdToken({ uid: 'uid_bruno' });
  const intruderToken = await crypto.mintIdToken({ uid: 'uid_carlos' });

  // 3A. Intruso não listado em memberUids -> 403
  const intruderRes = await handler(
    new Request('https://gateway.example.com/v1/our-ai/respond', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${intruderToken}`,
        'X-Firebase-AppCheck': appCheck,
      },
      body: JSON.stringify({
        clientMessageId: 'msg_intruder_01',
        coupleId: 'couple_real',
        threadKind: 'shared',
        userMessage: 'Quero ver as finanças desse casal.',
      }),
    }),
    baseEnv(),
  );
  assert.equal(intruderRes.status, 403);

  // 3B. Chat compartilhado tentando enviar memória ou dado privado -> 403 PRIVACY_BOUNDARY_VIOLATION
  const leakAttempt = await handler(
    new Request('https://gateway.example.com/v1/our-ai/respond', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${brunoToken}`,
        'X-Firebase-AppCheck': appCheck,
      },
      body: JSON.stringify({
        clientMessageId: 'msg_privacy_leak_01',
        coupleId: 'couple_real',
        threadKind: 'shared',
        userMessage: 'Sugira um jantar',
        context: {
          memories: [
            {
              visibility: 'private',
              category: 'finance_rule',
              content: 'Segredo privado do Bruno',
            },
          ],
        },
      }),
    }),
    baseEnv(),
  );
  assert.equal(leakAttempt.status, 403);
  const leakJson = (await leakAttempt.json()) as Record<string, any>;
  assert.equal(leakJson.error.code, 'PRIVACY_BOUNDARY_VIOLATION');

  // 3C. Chat compartilhado autorizado com dados estritamente compartilhados -> 200
  const okShared = await handler(
    new Request('https://gateway.example.com/v1/our-ai/respond', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${brunoToken}`,
        'X-Firebase-AppCheck': appCheck,
      },
      body: JSON.stringify({
        clientMessageId: 'msg_shared_ok_01',
        coupleId: 'couple_real',
        threadKind: 'shared',
        userMessage: 'Minha folga será nos dias 12, 15 e 18 de novembro.',
        context: {
          coupleName: 'Nosso Espaço',
          includedVisibilityScopes: ['shared', 'individual_transparent'],
          memories: [
            {
              visibility: 'shared',
              category: 'routine',
              content: 'Preferimos cafés tranquilos',
            },
          ],
        },
      }),
    }),
    baseEnv(),
  );
  assert.equal(okShared.status, 200);
  const okJson = (await okShared.json()) as Record<string, any>;
  assert.equal(okJson.privacyGuarantee.sharedThreadPrivateFilterActive, true);
  assert.equal(okJson.privacyGuarantee.statelessOpenAiStore, false);
  assert.equal(okJson.toolCalls[0].name, 'propose_day_offs_schedule');
});

test('4. Rate limits, idempotencia, teto do casal, orcamento R$ 40 e consulta de consumo', async (t) => {
  const crypto = await createCryptoFixture();
  let fakeNowMs = new Date('2026-11-10T15:00:00-03:00').getTime();
  const kv = new InMemoryKvAdapter(() => fakeNowMs);
  const doHarness = createPersistentSqliteDoHarness();
  t.after(() => doHarness.cleanup());

  const handler = createGatewayHandler({
    authVerifiers: {
      authKeyResolver: crypto.authKeyResolver,
      appCheckKeyResolver: crypto.appCheckKeyResolver,
    },
    coupleVerifier: async ({ coupleId }) => ({
      coupleId,
      memberUids: ['uid_bruno', 'uid_ana'],
      status: 'complete',
    }),
    kvFactory: () => kv,
    budgetNamespaceFactory: () => doHarness.namespace,
    nowFn: () => new Date(fakeNowMs),
  });

  const appCheck = await crypto.mintAppCheckToken();
  const brunoToken = await crypto.mintIdToken({ uid: 'uid_bruno' });
  const anaToken = await crypto.mintIdToken({ uid: 'uid_ana' });
  const env = baseEnv({
    MAX_RPM_PER_UID: '2',
    MAX_DAILY_REQUESTS_PER_UID: '3',
    MAX_DAILY_REQUESTS_PER_COUPLE: '4',
  });

  const sendMsg = (token: string, clientMessageId: string) =>
    handler(
      new Request('https://gateway.example.com/v1/our-ai/respond', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
          'X-Firebase-AppCheck': appCheck,
        },
        body: JSON.stringify({
          clientMessageId,
          coupleId: 'couple_quota',
          threadKind: 'individual',
          userMessage: 'Resumo rápido das nossas metas.',
        }),
      }),
      env,
    );

  // 1ª chamada do Bruno -> 200 (1/3 UID, 1/4 Casal)
  const r1 = await sendMsg(brunoToken, 'idem_fixed_01');
  assert.equal(r1.status, 200);
  const j1 = (await r1.json()) as Record<string, any>;
  assert.equal(j1.idempotentReplay, false);
  assert.equal(j1.quota.uidDailyRequestsUsed, 1);

  // Retry com MESMO clientMessageId -> replay idempotente (não consome cota nem RPM extra!)
  const r1Replay = await sendMsg(brunoToken, 'idem_fixed_01');
  assert.equal(r1Replay.status, 200);
  const j1Replay = (await r1Replay.json()) as Record<string, any>;
  assert.equal(j1Replay.idempotentReplay, true);
  assert.equal(j1Replay.quota.uidDailyRequestsUsed, 1);

  // 2ª chamada no mesmo minuto -> 200 (2/2 RPM)
  assert.equal((await sendMsg(brunoToken, 'idem_fixed_02')).status, 200);

  // 3ª chamada no mesmo minuto -> bloqueada pelo burst RPM (429 RATE_LIMIT_BURST)
  const rBurst = await sendMsg(brunoToken, 'idem_fixed_03');
  assert.equal(rBurst.status, 429);
  assert.equal(((await rBurst.json()) as Record<string, any>).error.code, 'RATE_LIMIT_BURST');

  // Avança 65 segundos -> passa burst e atinge 3ª do dia para Bruno; 4ª do Bruno bate teto diário UID
  fakeNowMs += 65_000;
  assert.equal((await sendMsg(brunoToken, 'idem_fixed_04')).status, 200);
  const rUidCap = await sendMsg(brunoToken, 'idem_fixed_05');
  assert.equal(rUidCap.status, 429);
  assert.equal(((await rUidCap.json()) as Record<string, any>).error.code, 'DAILY_UID_QUOTA_EXCEEDED');

  // Ana ainda tem cota pessoal, faz 1 chamada (4/4 Casal) e a próxima dela esbarra no teto do casal
  assert.equal((await sendMsg(anaToken, 'idem_ana_01')).status, 200);
  const rCoupleCap = await sendMsg(anaToken, 'idem_ana_02');
  assert.equal(rCoupleCap.status, 429);
  assert.equal(((await rCoupleCap.json()) as Record<string, any>).error.code, 'DAILY_COUPLE_QUOTA_EXCEEDED');

  // Consulta GET /v1/our-ai/usage confirma contadores consolidados
  const usageRes = await handler(
    new Request('https://gateway.example.com/v1/our-ai/usage?coupleId=couple_quota', {
      method: 'GET',
      headers: {
        Authorization: `Bearer ${anaToken}`,
        'X-Firebase-AppCheck': appCheck,
      },
    }),
    env,
  );
  assert.equal(usageRes.status, 200);
  const usageJson = (await usageRes.json()) as Record<string, any>;
  assert.equal(usageJson.usage.coupleDailyRequestsUsed, 4);
  assert.equal(usageJson.usage.coupleMonthlyRequests, 4);
  assert.ok(usageJson.usage.coupleMonthlyCostBrl > 0);
});

test('5. Precificacao gpt-6-luna e adaptador OpenAI Responses API (store: false, tools, imagem e bloqueio de chamadas pagas)', async () => {
  // 5A. Cálculo oficial gpt-6-luna ($0.10/1M input, $0.01/1M cached, $0.50/1M output)
  const cost = calculateUsageCost(
    {
      inputTokens: 10000,
      cachedInputTokens: 4000,
      outputTokens: 1000,
      reasoningTokens: 200,
    },
    baseEnv(),
  );
  assert.equal(cost.model, 'gpt-6-luna');
  assert.equal(cost.inputCostUsd, 0.0006);
  assert.equal(cost.cachedInputCostUsd, 0.00004);
  assert.equal(cost.outputCostUsd, 0.0005);
  assert.equal(cost.totalCostUsd, 0.00114);
  assert.equal(cost.totalCostBrl, 0.006373);

  // 5B. Bloqueio rígido quando ALLOW_LIVE_OPENAI !== 'true'
  const blockedAdapter = new OpenAiResponsesAdapter(async () => {
    throw new Error('Nunca deveria chamar fetch quando ALLOW_LIVE_OPENAI=false!');
  });
  await assert.rejects(
    () =>
      blockedAdapter.generate({
        request: {
          clientMessageId: 'req_block_01',
          coupleId: 'c1',
          threadKind: 'individual',
          userMessage: 'Oi',
        },
        identity: { uid: 'uid_bruno', rawToken: 'tok' },
        couple: { coupleId: 'c1', memberUids: ['uid_bruno'], status: 'complete' },
        env: baseEnv({ ALLOW_LIVE_OPENAI: 'false', OPENAI_API_KEY: 'sk-test' }),
      }),
    /bloqueadas até autorização/,
  );

  // 5C. Verificação do contrato OpenAI Responses API com fetch mockado (custo zero!)
  let capturedUrl = '';
  let capturedAuthHeader = '';
  let capturedPayload: Record<string, unknown> = {};

  const mockAdapter = new OpenAiResponsesAdapter(async (url, init) => {
    capturedUrl = String(url);
    capturedAuthHeader = (init?.headers as Record<string, string>).Authorization;
    capturedPayload = JSON.parse(String(init?.body));

    return new Response(
      JSON.stringify({
        model: 'gpt-6-luna',
        output: [
          { type: 'reasoning', encrypted_content: 'enc_blob_123' },
          {
            type: 'function_call',
            call_id: 'call_dayoff_99',
            name: 'propose_day_offs_schedule',
            arguments: '{"dates":["2026-11-12","2026-11-15"]}',
          },
          {
            type: 'message',
            content: [{ type: 'output_text', text: 'Preparei suas folgas para confirmar.' }],
          },
        ],
        usage: {
          input_tokens: 3200,
          output_tokens: 450,
          input_tokens_details: { cached_tokens: 1200 },
          output_tokens_details: { reasoning_tokens: 90 },
        },
      }),
      { status: 200 },
    );
  });

  const result = await mockAdapter.generate({
    request: {
      clientMessageId: 'req_openai_01',
      coupleId: 'c1',
      threadKind: 'individual',
      userMessage: 'Interprete minha escala anexada.',
      reasoningEffort: 'low',
      imageAttachment: {
        mimeType: 'image/jpeg',
        base64Data: 'QUJDRA==',
        fileName: 'escala.jpg',
      },
      tools: [
        {
          name: 'propose_day_offs_schedule',
          description: 'Gera prévia de folgas no calendário',
          parameters: { type: 'object', properties: {} },
        },
      ],
    },
    identity: { uid: 'uid_bruno', rawToken: 'tok' },
    couple: { coupleId: 'c1', memberUids: ['uid_bruno', 'uid_ana'], status: 'complete' },
    env: baseEnv({
      AI_PROVIDER_MODE: 'openai_live',
      ALLOW_LIVE_OPENAI: 'true',
      OPENAI_API_KEY: 'sk-secret-mock',
    }),
  });

  assert.equal(capturedUrl, 'https://api.openai.com/v1/responses');
  assert.equal(capturedAuthHeader, 'Bearer sk-secret-mock');
  assert.equal(capturedPayload.model, 'gpt-6-luna');
  assert.equal(capturedPayload.store, false);
  assert.equal(result.statelessStored, false);
  assert.equal(result.toolCalls[0].name, 'propose_day_offs_schedule');
  assert.deepEqual(result.encryptedReasoningItems, ['enc_blob_123']);
  assert.equal(result.usage.cachedInputTokens, 1200);
  assert.equal(result.usage.reasoningTokens, 90);

  // Confirma payload stateless com image_url inline
  const builtPayload = buildOpenAiResponsesPayload({
    request: {
      clientMessageId: 'req_img_01',
      coupleId: 'c1',
      threadKind: 'shared',
      userMessage: 'Leia esta foto',
      imageAttachment: { mimeType: 'image/png', base64Data: 'QUJD' },
    },
    identity: { uid: 'uid_bruno', rawToken: 'tok' },
    couple: { coupleId: 'c1', memberUids: ['uid_bruno', 'uid_ana'], status: 'complete' },
    env: baseEnv(),
  });
  assert.equal(builtPayload.store, false);
  const lastInput = (builtPayload.input as Array<Record<string, unknown>>).at(-1)!;
  const contentParts = lastInput.content as Array<Record<string, unknown>>;
  assert.equal(contentParts[1].type, 'input_image');
  assert.equal(contentParts[1].image_url, 'data:image/png;base64,QUJD');
});

test('6. Live OpenAI gpt-6-luna (HTTP mockado): health, payload stateless, tools, anexos, erros e zero vazamento de segredo', async (t) => {
  const crypto = await createCryptoFixture();
  const kv = new InMemoryKvAdapter();
  const doHarness = createPersistentSqliteDoHarness();
  t.after(() => doHarness.cleanup());
  const appCheck = await crypto.mintAppCheckToken();
  const brunoToken = await crypto.mintIdToken({ uid: 'uid_bruno' });
  const fakeSecret = 'sk-mock-secret-never-leak-999';

  let mockBehavior:
    | 'ok_text_and_tool'
    | 'timeout'
    | 'http_401'
    | 'http_404'
    | 'http_429'
    | 'empty_output' = 'ok_text_and_tool';
  let capturedOpenAiPayload: Record<string, unknown> = {};

  const mockOpenAiFetch: typeof fetch = async (_url, init) => {
    if (mockBehavior === 'timeout') {
      const err = new Error('The operation timed out');
      err.name = 'TimeoutError';
      throw err;
    }
    if (mockBehavior === 'http_401') {
      return new Response(
        JSON.stringify({
          error: { message: `Invalid key ${fakeSecret}`, type: 'invalid_request_error' },
        }),
        { status: 401 },
      );
    }
    if (mockBehavior === 'http_404') {
      return new Response('model not found', { status: 404 });
    }
    if (mockBehavior === 'http_429') {
      return new Response('rate limit exceeded', { status: 429 });
    }
    if (mockBehavior === 'empty_output') {
      return new Response(
        JSON.stringify({
          model: 'gpt-6-luna',
          output: [],
          usage: { input_tokens: 100, output_tokens: 1 },
        }),
        { status: 200 },
      );
    }

    capturedOpenAiPayload = JSON.parse(String(init?.body));
    return new Response(
      JSON.stringify({
        model: 'gpt-6-luna',
        output: [
          {
            type: 'function_call',
            call_id: 'call_exp_1',
            name: 'create_finance_expense',
            arguments: JSON.stringify({
              title: 'Almoço',
              amount: 50,
              categoryName: 'Alimentação',
            }),
          },
          {
            type: 'message',
            content: [
              {
                type: 'output_text',
                text: 'Preparei uma prévia da despesa de R$ 50,00 em Alimentação para você confirmar.',
              },
            ],
          },
        ],
        usage: {
          input_tokens: 2400,
          output_tokens: 180,
          input_tokens_details: { cached_tokens: 400 },
          output_tokens_details: { reasoning_tokens: 20 },
        },
      }),
      { status: 200 },
    );
  };

  const handler = createGatewayHandler({
    authVerifiers: {
      authKeyResolver: crypto.authKeyResolver,
      appCheckKeyResolver: crypto.appCheckKeyResolver,
    },
    coupleVerifier: async ({ coupleId }) => ({
      coupleId,
      memberUids: ['uid_bruno', 'uid_ana'],
      status: 'complete',
    }),
    kvFactory: () => kv,
    budgetNamespaceFactory: () => doHarness.namespace,
    providerFactory: (env) => {
      if (env.AI_PROVIDER_MODE === 'openai_live' && env.ALLOW_LIVE_OPENAI !== 'true') {
        // Usa o caminho real de selectProviderAdapter via erro esperado
        return new OpenAiResponsesAdapter(mockOpenAiFetch);
      }
      if (env.AI_PROVIDER_MODE === 'openai_live') {
        return new OpenAiResponsesAdapter(mockOpenAiFetch);
      }
      throw new Error('Expected openai_live env');
    },
  });

  const liveEnv = baseEnv({
    AI_PROVIDER_MODE: 'openai_live',
    ALLOW_LIVE_OPENAI: 'true',
    USD_TO_BRL_RATE: '6.10',
    OPENAI_API_KEY: fakeSecret,
    MAX_RPM_PER_UID: '20',
    MAX_DAILY_REQUESTS_PER_UID: '30',
  });

  // 6A. Health reflete modo ativo somente quando ambas flags estão ligadas
  const hLive = await (
    await handler(new Request('https://gateway.example.com/health'), liveEnv)
  ).json() as Record<string, any>;
  assert.equal(hLive.mode, 'openai_live');
  assert.equal(hLive.model, 'gpt-6-luna');
  assert.equal(hLive.liveOpenAiEnabled, true);

  const hBlocked = await (
    await handler(
      new Request('https://gateway.example.com/health'),
      baseEnv({ AI_PROVIDER_MODE: 'openai_live', ALLOW_LIVE_OPENAI: 'false' }),
    )
  ).json() as Record<string, any>;
  assert.equal(hBlocked.liveOpenAiEnabled, false);

  // 6B. Requisição completa com anexo de texto extraído, imagem e tool call
  const postReq = (msgId: string, overrideEnv = liveEnv) =>
    handler(
      new Request('https://gateway.example.com/v1/our-ai/respond', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${brunoToken}`,
          'X-Firebase-AppCheck': appCheck,
        },
        body: JSON.stringify({
          clientMessageId: msgId,
          coupleId: 'couple_live_1',
          threadKind: 'individual',
          userMessage: 'Registre uma despesa de R$ 50 com alimentação baseada na nota.',
          context: {
            coupleName: 'Bruno & Ana',
            partnerName: 'Bruno',
            moduleSnapshot: {
              finance: { sharedBalance: 1200, monthlyExpenseTotal: 350 },
              recentAttachments: [
                {
                  id: 'att_1',
                  fileName: 'nota_almoco.pdf',
                  kind: 'pdf',
                  extractedTextSnippet: 'Restaurante Bom Sabor Total R$ 50,00',
                },
              ],
            },
          },
          imageAttachment: {
            mimeType: 'image/jpeg',
            base64Data: 'QUJDRA==',
            fileName: 'cupom.jpg',
          },
          tools: [
            {
              name: 'create_finance_expense',
              description: 'Cria prévia de despesa',
              parameters: { type: 'object', properties: {} },
            },
          ],
        }),
      }),
      overrideEnv,
    );

  const okRes = await postReq('live_msg_01');
  assert.equal(okRes.status, 200);
  const okJson = (await okRes.json()) as Record<string, any>;
  assert.equal(okJson.provider, 'openai_responses');
  assert.equal(okJson.model, 'gpt-6-luna');
  assert.equal(okJson.privacyGuarantee.statelessOpenAiStore, false);
  assert.equal(capturedOpenAiPayload.store, false);
  assert.equal(capturedOpenAiPayload.model, 'gpt-6-luna');
  assert.ok(String(capturedOpenAiPayload.instructions).includes('Restaurante Bom Sabor'));
  assert.equal(okJson.toolCalls[0].name, 'create_finance_expense');
  assert.equal(okJson.usage.inputTokens, 2400);
  assert.equal(okJson.usage.cachedInputTokens, 400);
  assert.equal(okJson.usage.outputTokens, 180);
  assert.equal(okJson.quota.coupleMonthlyRequests, 1);
  assert.equal(okJson.quota.coupleDailyRequestsUsed, 1);
  assert.ok(okJson.cost.usdToBrlRate === 6.1);

  // 6C. Erro HTTP 401/404/429 nunca vaza fakeSecret e devolve mensagem amigável + rollback de cota diária
  for (const mode of ['http_401', 'http_404', 'http_429', 'empty_output'] as const) {
    mockBehavior = mode;
    const errRes = await postReq(`live_err_${mode}`);
    const errText = await errRes.text();
    assert.ok(errRes.status >= 500 && errRes.status <= 503);
    assert.equal(errText.includes(fakeSecret), false);
    const parsedErr = JSON.parse(errText) as Record<string, any>;
    assert.ok(String(parsedErr.error.message).length > 10);
  }
  const usageAfterUpstreamErrors = (await (
    await handler(
      new Request('https://gateway.example.com/v1/our-ai/usage?coupleId=couple_live_1', {
        headers: {
          Authorization: `Bearer ${brunoToken}`,
          'X-Firebase-AppCheck': appCheck,
        },
      }),
      liveEnv,
    )
  ).json()) as Record<string, any>;
  assert.equal(usageAfterUpstreamErrors.usage.coupleDailyRequestsUsed, 1);

  // 6D. Timeout retorna 504 amigável sem vazar segredo
  mockBehavior = 'timeout';
  const timeoutRes = await postReq('live_timeout_01');
  assert.equal(timeoutRes.status, 504);
  const timeoutJson = (await timeoutRes.json()) as Record<string, any>;
  assert.equal(timeoutJson.error.code, 'OPENAI_TIMEOUT');
  assert.equal(JSON.stringify(timeoutJson).includes(fakeSecret), false);

  // 6E. Bloqueio quando ALLOW_LIVE_OPENAI !== 'true' ou sem OPENAI_API_KEY
  assert.throws(
    () =>
      selectProviderAdapter(
        baseEnv({ AI_PROVIDER_MODE: 'openai_live', ALLOW_LIVE_OPENAI: 'false' }),
      ),
    /Chamadas reais pagas à OpenAI estão bloqueadas/,
  );

  const disabledRes = await postReq(
    'live_disabled_01',
    baseEnv({
      AI_PROVIDER_MODE: 'openai_live',
      ALLOW_LIVE_OPENAI: 'false',
      OPENAI_API_KEY: fakeSecret,
      MAX_RPM_PER_UID: '20',
      MAX_DAILY_REQUESTS_PER_UID: '30',
    }),
  );
  assert.equal(disabledRes.status, 403);
  assert.equal(((await disabledRes.json()) as Record<string, any>).error.code, 'LIVE_OPENAI_DISABLED');

  const noKeyRes = await postReq(
    'live_nokey_01',
    baseEnv({
      AI_PROVIDER_MODE: 'openai_live',
      ALLOW_LIVE_OPENAI: 'true',
      OPENAI_API_KEY: '',
      MAX_RPM_PER_UID: '20',
      MAX_DAILY_REQUESTS_PER_UID: '30',
    }),
  );
  assert.equal(noKeyRes.status, 500);
  assert.equal(((await noKeyRes.json()) as Record<string, any>).error.code, 'OPENAI_API_KEY_MISSING');
});

test('7. Durable Object SQLite obrigatorio: bloqueio sem DO, sem bloqueio por orcamento mensal R$ 40 e controle tecnico concorrente', async (t) => {
  const crypto = await createCryptoFixture();
  const fakeNow = new Date('2026-11-11T16:00:00-03:00');
  const kv = new InMemoryKvAdapter(() => fakeNow.getTime());
  const harness = createPersistentSqliteDoHarness();
  t.after(() => harness.cleanup());

  const appCheck = await crypto.mintAppCheckToken();
  const makeTokens = async (count: number) =>
    Promise.all(
      Array.from({ length: count }, (_, i) =>
        crypto.mintIdToken({ uid: `uid_user_${i}` }),
      ),
    );
  const tokens = await makeTokens(26);

  let aiCallCount = 0;

  const mockGemini = new GeminiGenerateContentAdapter(async () => {
    aiCallCount += 1;
    await new Promise((r) => setTimeout(r, 50));
    return new Response(
      JSON.stringify({
        modelVersion: 'gemini-2.5-flash',
        candidates: [
          {
            finishReason: 'STOP',
            content: {
              role: 'model',
              parts: [{ text: 'Resposta Gemini serializada pelo Durable Object.' }],
            },
          },
        ],
        usageMetadata: {
          promptTokenCount: 4500,
          candidatesTokenCount: 1150,
          cachedContentTokenCount: 0,
        },
      }),
      { status: 200 },
    );
  });

  const envLive = baseEnv({
    AI_PROVIDER_MODE: 'gemini_live',
    ALLOW_LIVE_AI: 'true',
    GEMINI_API_KEY: 'AIzaSyTestDoKey',
    GEMINI_MODEL: 'gemini-2.5-flash',
    MAX_RPM_PER_UID: '50',
    MAX_DAILY_REQUESTS_PER_UID: '50',
    MAX_DAILY_REQUESTS_PER_COUPLE: '5',
  });

  // 7A. Sem binding AI_BUDGET_DO falha fechado (500 BUDGET_COORDINATOR_MISSING)
  const handlerWithoutDo = createGatewayHandler({
    authVerifiers: {
      authKeyResolver: crypto.authKeyResolver,
      appCheckKeyResolver: crypto.appCheckKeyResolver,
    },
    coupleVerifier: async ({ coupleId, identity }) => ({
      coupleId,
      memberUids: [identity.uid],
      status: 'complete',
    }),
    kvFactory: () => kv,
    providerFactory: () => mockGemini,
    nowFn: () => fakeNow,
  });
  const missingDoRes = await handlerWithoutDo(
    new Request('https://gateway.example.com/v1/our-ai/respond', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokens[0]}`,
        'X-Firebase-AppCheck': appCheck,
      },
      body: JSON.stringify({
        clientMessageId: 'no_do_fail_01',
        coupleId: 'couple_a',
        threadKind: 'individual',
        userMessage: 'Oi OUR AI!',
      }),
    }),
    envLive,
  );
  assert.equal(missingDoRes.status, 500);
  assert.equal(
    ((await missingDoRes.json()) as Record<string, any>).error.code,
    'BUDGET_COORDINATOR_MISSING',
  );
  assert.equal(aiCallCount, 0);

  const handler = createGatewayHandler({
    authVerifiers: {
      authKeyResolver: crypto.authKeyResolver,
      appCheckKeyResolver: crypto.appCheckKeyResolver,
    },
    coupleVerifier: async ({ coupleId, identity }) => ({
      coupleId,
      memberUids: [identity.uid],
      status: 'complete',
    }),
    kvFactory: () => kv,
    budgetNamespaceFactory: () => harness.namespace,
    providerFactory: () => mockGemini,
    nowFn: () => fakeNow,
  });

  const sendReq = (token: string, coupleId: string, msgId: string) =>
    handler(
      new Request('https://gateway.example.com/v1/our-ai/respond', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
          'X-Firebase-AppCheck': appCheck,
        },
        body: JSON.stringify({
          clientMessageId: msgId,
          coupleId,
          threadKind: 'individual',
          userMessage: 'Oi OUR AI!',
        }),
      }),
      envLive,
    );

  // 7B. Gasto mensal acumulado ALTO (ex.: R$ 500,00 > antigo teto de R$ 40,00) NÃO bloqueia chamadas!
  harness.db
    .prepare(
      `INSERT OR REPLACE INTO project_monthly_usage
       (month_key, request_count, input_tokens, cached_input_tokens, output_tokens, reasoning_tokens, cost_nano_usd, cost_micro_brl, updated_at_ms)
       VALUES (?, 5000, 10000000, 0, 10000000, 0, 8000000000, ?, ?)`,
    )
    .run('2026-11', 500_000_000, fakeNow.getTime());

  const [pair1, pair2] = await Promise.all([
    sendReq(tokens[0], 'couple_a', 'pair_unblocked_01'),
    sendReq(tokens[1], 'couple_a', 'pair_unblocked_02'),
  ]);
  assert.deepEqual([pair1.status, pair2.status], [200, 200]);
  assert.equal(aiCallCount, 2);

  // 7C. Controle técnico anti-abuso (MAX_DAILY_REQUESTS_PER_COUPLE = 5) continua ativo em rajada concorrente!
  const burstResponses = await Promise.all(
    Array.from({ length: 10 }, (_, i) =>
      sendReq(tokens[i + 2], 'couple_a', `burst_10_msg_${i}`),
    ),
  );

  const okResponses = burstResponses.filter((r) => r.status === 200);
  const deniedResponses = burstResponses.filter((r) => r.status === 429);
  // Já tínhamos 2 chamadas em couple_a, então cabem exatamente mais 3 (total 5/dia) e 7 são barradas por DAILY_COUPLE_QUOTA_EXCEEDED
  assert.equal(okResponses.length, 3);
  assert.equal(deniedResponses.length, 7);
  for (const denied of deniedResponses) {
    assert.equal(
      ((await denied.json()) as Record<string, any>).error.code,
      'DAILY_COUPLE_QUOTA_EXCEEDED',
    );
  }

  const postBurstRaw = harness.inspectRawDb();
  assert.equal(postBurstRaw.reservationRows.length, 0);
});

test('8. DO SQLite: liberacao em falha/timeout da OpenAI e idempotencia concorrente e sequencial', async (t) => {
  const crypto = await createCryptoFixture();
  const fakeNow = new Date('2026-11-11T17:00:00-03:00');
  const kv = new InMemoryKvAdapter(() => fakeNow.getTime());
  const harness = createPersistentSqliteDoHarness();
  t.after(() => harness.cleanup());

  const appCheck = await crypto.mintAppCheckToken();
  const brunoToken = await crypto.mintIdToken({ uid: 'uid_bruno' });
  const anaToken = await crypto.mintIdToken({ uid: 'uid_ana' });

  let mode: 'fail_502' | 'timeout' | 'slow_ok' = 'fail_502';
  let openAiCalls = 0;

  const adapter = new OpenAiResponsesAdapter(async () => {
    openAiCalls += 1;
    if (mode === 'fail_502') {
      return new Response('upstream bad gateway', { status: 502 });
    }
    if (mode === 'timeout') {
      const err = new Error('Timed out');
      err.name = 'TimeoutError';
      throw err;
    }
    await new Promise((r) => setTimeout(r, 45));
    return new Response(
      JSON.stringify({
        model: 'gpt-6-luna',
        output_text: 'Ok após liberação e com idempotência.',
        usage: {
          input_tokens: 3000,
          output_tokens: 1000,
          input_tokens_details: { cached_tokens: 0 },
          output_tokens_details: { reasoning_tokens: 0 },
        },
      }),
      { status: 200 },
    );
  });

  const handler = createGatewayHandler({
    authVerifiers: {
      authKeyResolver: crypto.authKeyResolver,
      appCheckKeyResolver: crypto.appCheckKeyResolver,
    },
    coupleVerifier: async ({ coupleId }) => ({
      coupleId,
      memberUids: ['uid_bruno', 'uid_ana'],
      status: 'complete',
    }),
    kvFactory: () => kv,
    budgetNamespaceFactory: () => harness.namespace,
    providerFactory: () => adapter,
    nowFn: () => fakeNow,
  });

  const liveEnv = baseEnv({
    AI_PROVIDER_MODE: 'openai_live',
    ALLOW_LIVE_OPENAI: 'true',
    OPENAI_API_KEY: 'sk-test-release',
    USD_TO_BRL_RATE: '6.10',
    MONTHLY_BUDGET_BRL: '40.00',
    MAX_RPM_PER_UID: '20',
    MAX_DAILY_REQUESTS_PER_UID: '15',
    MAX_DAILY_REQUESTS_PER_COUPLE: '25',
  });

  const estBrl = estimateMaxRequestCostBrl(
    {
      clientMessageId: 'est_rel_01',
      coupleId: 'couple_rel',
      threadKind: 'individual',
      userMessage: 'Oi OUR AI!',
    },
    liveEnv,
  );
  const capMicro = 40_000_000;
  // Deixa espaço para APENAS 1 requisição de cada vez!
  const onlyOneLeftMicro = Math.floor(Math.ceil(estBrl * 1_000_000) * 1.4);
  harness.db
    .prepare(
      `INSERT INTO project_monthly_usage
       (month_key, request_count, input_tokens, cached_input_tokens, output_tokens, reasoning_tokens, cost_nano_usd, cost_micro_brl, updated_at_ms)
       VALUES ('2026-11', 500, 1000000, 0, 1000000, 0, 655000000, ?, ?)`,
    )
    .run(capMicro - onlyOneLeftMicro, fakeNow.getTime());

  const post = (token: string, msgId: string) =>
    handler(
      new Request('https://gateway.example.com/v1/our-ai/respond', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
          'X-Firebase-AppCheck': appCheck,
        },
        body: JSON.stringify({
          clientMessageId: msgId,
          coupleId: 'couple_rel',
          threadKind: 'individual',
          userMessage: 'Oi OUR AI!',
        }),
      }),
      liveEnv,
    );

  // 8A. Falha 502 após reserva libera saldo E estorna cota diária
  mode = 'fail_502';
  const failRes = await post(brunoToken, 'fail_rel_01');
  assert.equal(failRes.status, 502);
  assert.equal(harness.inspectRawDb().reservationRows.length, 0);

  // 8B. Timeout 504 após reserva TAMBÉM libera reserva de orçamento (não trava saldo restante!)
  mode = 'timeout';
  const timeoutRes = await post(brunoToken, 'timeout_rel_01');
  assert.equal(timeoutRes.status, 504);
  assert.equal(harness.inspectRawDb().reservationRows.length, 0);

  // 8C. Saldo liberado ainda aceita chamada bem-sucedida; concorrência com MESMO clientMessageId bloqueia duplicidade em voo
  mode = 'slow_ok';
  const callsBeforeIdemRace = openAiCalls;
  const [dup1, dup2] = await Promise.all([
    post(anaToken, 'idem_same_msg_01'),
    post(anaToken, 'idem_same_msg_01'),
  ]);
  assert.deepEqual([dup1.status, dup2.status].sort(), [200, 409]);
  assert.equal(openAiCalls - callsBeforeIdemRace, 1);

  // Repetição sequencial com MESMO clientMessageId devolve cache idempotente do SQLite com custo 0 extra
  const replay = await post(anaToken, 'idem_same_msg_01');
  assert.equal(replay.status, 200);
  const replayBody = (await replay.json()) as Record<string, any>;
  assert.equal(replayBody.idempotentReplay, true);
  assert.equal(openAiCalls - callsBeforeIdemRace, 1);

  // Sem teto financeiro mensal: nova requisição real continua sendo permitida!
  const afterPrevCap = await post(brunoToken, 'after_cap_allowed_01');
  assert.equal(afterPrevCap.status, 200);
});

test('9. DO SQLite: persistencia apos reinicializacao do DO, virada de mes e orcamento global vs casal', async (t) => {
  const crypto = await createCryptoFixture();
  let fakeNow = new Date('2026-11-30T23:55:00-03:00');
  const kv = new InMemoryKvAdapter(() => fakeNow.getTime());

  let harness = createPersistentSqliteDoHarness();
  t.after(() => harness.cleanup());

  const appCheck = await crypto.mintAppCheckToken();
  const brunoToken = await crypto.mintIdToken({ uid: 'uid_bruno' });
  const anaToken = await crypto.mintIdToken({ uid: 'uid_ana' });
  const carlosToken = await crypto.mintIdToken({ uid: 'uid_carlos' });

  let openAiCalls = 0;
  const makeAdapter = () =>
    new OpenAiResponsesAdapter(async () => {
      openAiCalls += 1;
      return new Response(
        JSON.stringify({
          model: 'gpt-6-luna',
          output_text: 'Persistido com segurança no Durable Object.',
          usage: {
            input_tokens: 1000,
            output_tokens: 100,
            input_tokens_details: { cached_tokens: 0 },
            output_tokens_details: { reasoning_tokens: 0 },
          },
        }),
        { status: 200 },
      );
    });

  const makeHandler = (ns: DurableObjectNamespace) =>
    createGatewayHandler({
      authVerifiers: {
        authKeyResolver: crypto.authKeyResolver,
        appCheckKeyResolver: crypto.appCheckKeyResolver,
      },
      coupleVerifier: async ({ coupleId, identity }) => ({
        coupleId,
        memberUids: [identity.uid],
        status: 'complete',
      }),
      kvFactory: () => kv,
      budgetNamespaceFactory: () => ns,
      providerFactory: () => makeAdapter(),
      nowFn: () => fakeNow,
    });

  const liveEnv = baseEnv({
    AI_PROVIDER_MODE: 'openai_live',
    ALLOW_LIVE_OPENAI: 'true',
    OPENAI_API_KEY: 'sk-test-restart',
    USD_TO_BRL_RATE: '6.10',
    MONTHLY_BUDGET_BRL: '40.00',
    MAX_RPM_PER_UID: '20',
  });

  const sendWith = (
    h: ReturnType<typeof makeHandler>,
    token: string,
    coupleId: string,
    msgId: string,
  ) =>
    h(
      new Request('https://gateway.example.com/v1/our-ai/respond', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
          'X-Firebase-AppCheck': appCheck,
        },
        body: JSON.stringify({
          clientMessageId: msgId,
          coupleId,
          threadKind: 'individual',
          userMessage: 'Oi OUR AI!',
        }),
      }),
      liveEnv,
    );

  // DO #1 grava chamadas reais + simula gasto acumulado global entre dois casais (28.00 + 11.999 = 39.999 BRL)
  const h1 = makeHandler(harness.namespace);
  assert.equal((await sendWith(h1, brunoToken, 'couple_1', 'nov_msg_persist_01')).status, 200);
  assert.equal((await sendWith(h1, anaToken, 'couple_2', 'nov_msg_persist_02')).status, 200);

  // Insere saldo global = R$ 39,999 (couple_1 = R$ 28,00 e couple_2 = R$ 11,999 — cada um < R$ 40, soma ≈ R$ 40)
  // e uma reserva órfã expirada simulando queda abrupta antes do restart
  harness.db
    .prepare(
      `UPDATE couple_monthly_usage SET cost_micro_brl = 28000000 WHERE month_key = '2026-11' AND couple_id = 'couple_1'`,
    )
    .run();
  harness.db
    .prepare(
      `UPDATE couple_monthly_usage SET cost_micro_brl = 11999000 WHERE month_key = '2026-11' AND couple_id = 'couple_2'`,
    )
    .run();
  harness.db
    .prepare(
      `UPDATE project_monthly_usage SET cost_micro_brl = 39999000 WHERE month_key = '2026-11'`,
    )
    .run();
  harness.db
    .prepare(
      `INSERT INTO budget_reservations
       (reservation_id, month_key, couple_id, uid, client_message_id, reserved_micro_brl, status, created_at_ms, expires_at_ms)
       VALUES ('orphan_crash_1', '2026-11', 'couple_1', 'uid_bruno', 'crash_01', 5000, 'active', ?, ?)`,
    )
    .run(fakeNow.getTime() - 120_000, fakeNow.getTime() - 10_000);

  // Fecha totalmente DO #1 e reinicia DO #2 abrindo o MESMO banco SQLite em disco!
  harness.close();
  harness = harness.reopenCoordinator(liveEnv);
  const h2 = makeHandler(harness.namespace);

  // 9A. Após reinicialização: idempotência continua funcionando em disco sem chamar OpenAI!
  const callsAtRestart = openAiCalls;
  const replayAfterRestart = await sendWith(h2, brunoToken, 'couple_1', 'nov_msg_persist_01');
  assert.equal(replayAfterRestart.status, 200);
  assert.equal(
    ((await replayAfterRestart.json()) as Record<string, any>).idempotentReplay,
    true,
  );
  assert.equal(openAiCalls, callsAtRestart);

  // Consulta /usage confirma manutenção do histórico do casal e limpeza da reserva órfã expirada
  const usageCouple1 = (await (
    await h2(
      new Request('https://gateway.example.com/v1/our-ai/usage?coupleId=couple_1', {
        headers: {
          Authorization: `Bearer ${brunoToken}`,
          'X-Firebase-AppCheck': appCheck,
        },
      }),
      liveEnv,
    )
  ).json()) as Record<string, any>;
  assert.equal(usageCouple1.usage.coupleMonthlyCostBrl, 28);
  assert.equal(harness.inspectRawDb().reservationRows.length, 0);

  // Sem bloqueio de orçamento mensal: todos os casais continuam operando normalmente!
  for (const [tok, cid, mid] of [
    [brunoToken, 'couple_1', 'nov_allowed_c1'],
    [anaToken, 'couple_2', 'nov_allowed_c2'],
    [carlosToken, 'couple_3', 'nov_allowed_c3'],
  ] as const) {
    const allowed = await sendWith(h2, tok, cid, mid);
    assert.equal(allowed.status, 200);
  }
  assert.equal(openAiCalls, callsAtRestart + 3);

  // 9B. Virada de mês (2026-12-01 00:05 BRT): dezembro abre nova contabilização mantendo histórico de novembro
  fakeNow = new Date('2026-12-01T00:05:00-03:00');
  const decC1 = await sendWith(h2, brunoToken, 'couple_1', 'dec_ok_c1');
  const decC2 = await sendWith(h2, anaToken, 'couple_2', 'dec_ok_c2');
  assert.equal(decC1.status, 200);
  assert.equal(decC2.status, 200);

  const rawAfterRollover = harness.inspectRawDb();
  const novRow = rawAfterRollover.projectRows.find((r) => r.month_key === '2026-11');
  const decRow = rawAfterRollover.projectRows.find((r) => r.month_key === '2026-12');
  assert.ok(novRow && Number(novRow.cost_micro_brl) >= 39_999_000);
  assert.ok(decRow && Number(decRow.request_count) === 2);
});

test('10. Auditoria financeira extrema: expiracao antes/durante OpenAI, falha no /commit, custo real > estimado, DO offline, payload gigante e UTC vs BRT', async (t) => {
  const crypto = await createCryptoFixture();
  let fakeNowMs = new Date('2026-12-01T01:30:00Z').getTime(); // 2026-11-30 22:30 BRT (janela UTC vs BRT)
  const kv = new InMemoryKvAdapter(() => fakeNowMs);
  const harness = createPersistentSqliteDoHarness();
  t.after(() => harness.cleanup());

  const appCheck = await crypto.mintAppCheckToken();
  const brunoToken = await crypto.mintIdToken({ uid: 'uid_bruno' });
  const anaToken = await crypto.mintIdToken({ uid: 'uid_ana' });

  let adapterBehavior:
    | 'ok'
    | 'advance_past_expiry_during_call'
    | 'overrun_cost' = 'ok';
  let openAiCalls = 0;

  const adapter = new OpenAiResponsesAdapter(async () => {
    openAiCalls += 1;
    if (adapterBehavior === 'advance_past_expiry_during_call') {
      // Simula chamada OpenAI demorando além do TTL curto de reserva enquanto outra req poda a expirada
      fakeNowMs += 5_000;
      await new Promise((r) => setTimeout(r, 15));
    }
    if (adapterBehavior === 'overrun_cost') {
      // Simula provedor devolvendo tokens muito acima do reservado
      return new Response(
        JSON.stringify({
          model: 'gpt-6-luna',
          output_text: 'Resposta inesperadamente longa.',
          usage: {
            input_tokens: 200_000,
            output_tokens: 4_000,
            input_tokens_details: { cached_tokens: 0 },
            output_tokens_details: { reasoning_tokens: 0 },
          },
        }),
        { status: 200 },
      );
    }
    return new Response(
      JSON.stringify({
        model: 'gpt-6-luna',
        output_text: 'Resposta padrão auditada.',
        usage: {
          input_tokens: 1200,
          output_tokens: 150,
          input_tokens_details: { cached_tokens: 0 },
          output_tokens_details: { reasoning_tokens: 0 },
        },
      }),
      { status: 200 },
    );
  });

  // 10A. Proxy DO configurável para simular falha transitória ou permanente no /commit e indisponibilidade total
  let failCommitCount = 0;
  let forceDoOffline = false;
  let wrappedNs: DurableObjectNamespace = {
    idFromName: (n) => harness.namespace.idFromName(n),
    getByName: (n) => harness.namespace.getByName(n),
    get: (id) => {
      const realStub = harness.namespace.get(id);
      return {
        fetch: async (input: RequestInfo | URL, init?: RequestInit) => {
          if (forceDoOffline) {
            throw new Error('DO unreachable');
          }
          const urlStr = typeof input === 'string' ? input : input instanceof URL ? input.toString() : input.url;
          if (urlStr.endsWith('/commit') && failCommitCount > 0) {
            failCommitCount -= 1;
            return new Response(JSON.stringify({ error: { code: 'TRANSIENT_DO', message: 'Transient' } }), {
              status: 503,
            });
          }
          return realStub.fetch(input, init);
        },
      } as unknown as DurableObjectStub;
    },
  } as unknown as DurableObjectNamespace;

  const handler = createGatewayHandler({
    authVerifiers: {
      authKeyResolver: crypto.authKeyResolver,
      appCheckKeyResolver: crypto.appCheckKeyResolver,
    },
    coupleVerifier: async ({ coupleId }) => ({
      coupleId,
      memberUids: ['uid_bruno', 'uid_ana'],
      status: 'complete',
    }),
    kvFactory: () => kv,
    budgetNamespaceFactory: () => wrappedNs,
    providerFactory: () => adapter,
    nowFn: () => new Date(fakeNowMs),
  });

  const liveEnv = baseEnv({
    AI_PROVIDER_MODE: 'openai_live',
    ALLOW_LIVE_OPENAI: 'true',
    OPENAI_API_KEY: 'sk-test-extreme-audit',
    USD_TO_BRL_RATE: '6.10',
    MONTHLY_BUDGET_BRL: '40.00',
    MAX_RPM_PER_UID: '30',
    MAX_DAILY_REQUESTS_PER_UID: '30',
    MAX_DAILY_REQUESTS_PER_COUPLE: '60',
    RESERVATION_TTL_MS: '1000',
  });

  const post = (token: string, msgId: string, extraBody?: Record<string, unknown>) =>
    handler(
      new Request('https://gateway.example.com/v1/our-ai/respond', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
          'X-Firebase-AppCheck': appCheck,
        },
        body: JSON.stringify({
          clientMessageId: msgId,
          coupleId: 'couple_audit',
          threadKind: 'individual',
          userMessage: 'Teste auditoria financeira.',
          ...extraBody,
        }),
      }),
      liveEnv,
    );

  // Confirma que 2026-12-01T01:30:00Z ainda usa monthKey brasileiro 2026-11
  const utcWindowRes = await post(brunoToken, 'utc_brt_msg_01');
  assert.equal(utcWindowRes.status, 200);
  assert.equal(((await utcWindowRes.json()) as Record<string, any>).quota.monthKey, '2026-11');

  // 10B. Limite de tamanho para context e tools bloqueia abuso de prompt em couple_guard.ts
  const hugeCtxRes = await post(brunoToken, 'huge_ctx_msg_01', {
    context: { moduleSnapshot: { blob: 'x'.repeat(50_000) } },
  });
  assert.equal(hugeCtxRes.status, 400);
  assert.equal(((await hugeCtxRes.json()) as Record<string, any>).error.code, 'CONTEXT_TOO_LARGE');

  const hugeToolsRes = await post(brunoToken, 'huge_tools_msg_01', {
    tools: [{ name: 't', description: 'd'.repeat(50_000), parameters: {} }],
  });
  assert.equal(hugeToolsRes.status, 400);
  assert.equal(((await hugeToolsRes.json()) as Record<string, any>).error.code, 'TOOLS_TOO_LARGE');

  // 10C. Falha transitória única no /commit é recuperada por retry idempotente sem cobrança dupla
  failCommitCount = 1;
  const retryCommitRes = await post(brunoToken, 'commit_retry_01');
  assert.equal(retryCommitRes.status, 200);
  const rowsAfterRetryCommit = harness.inspectRawDb();
  assert.equal(rowsAfterRetryCommit.projectRows[0].request_count, 2);

  // 10D. Falha permanente no /commit (todos os 3 retries falham) retorna 503 e MANTÉM a reserva ativa por segurança!
  failCommitCount = 10;
  const failCommitPermRes = await post(brunoToken, 'commit_perm_fail_01');
  assert.equal(failCommitPermRes.status, 503);
  assert.equal(
    ((await failCommitPermRes.json()) as Record<string, any>).error.code,
    'BUDGET_COMMIT_FAILED',
  );
  assert.equal(harness.inspectRawDb().reservationRows.length, 1);
  failCommitCount = 0;

  // Avança relógio para expirar reserva órfã acima e testar DO indisponível
  fakeNowMs += 2_000;
  forceDoOffline = true;
  const callsBeforeOffline = openAiCalls;
  const offlineDoRes = await post(brunoToken, 'do_offline_msg_01');
  assert.equal(offlineDoRes.status, 503);
  assert.equal(
    ((await offlineDoRes.json()) as Record<string, any>).error.code,
    'BUDGET_COORDINATOR_UNAVAILABLE',
  );
  assert.equal(openAiCalls, callsBeforeOffline);
  forceDoOffline = false;

  // 10E. Reserva expirada durante chamada lenta da OpenAI + resposta tardia: /commit ainda contabiliza custo real
  adapterBehavior = 'advance_past_expiry_during_call';
  const reqSlow = post(brunoToken, 'late_expiry_msg_01');
  // Enquanto reqSlow avança 5s no adapter, outra requisição poda reservas expiradas após a reserva dela
  await new Promise((r) => setTimeout(r, 5));
  const pruneTriggerRes = await post(anaToken, 'prune_trigger_01');
  assert.equal(pruneTriggerRes.status, 200);
  const slowRes = await reqSlow;
  assert.equal(slowRes.status, 200);
  adapterBehavior = 'ok';

  // 10F. Provedor devolve consumo alto acima de R$ 40: consumo é contabilizado e NÃO bloqueia próximas chamadas!
  const capMicro = 40_000_000;
  harness.db
    .prepare(`UPDATE project_monthly_usage SET cost_micro_brl = ? WHERE month_key = '2026-11'`)
    .run(capMicro - 100_000);
  adapterBehavior = 'overrun_cost';
  const overrunRes = await post(brunoToken, 'overrun_cost_01');
  assert.equal(overrunRes.status, 200);
  adapterBehavior = 'ok';

  const projectCostAfterOverrun = Number(harness.inspectRawDb().projectRows[0].cost_micro_brl);
  assert.ok(projectCostAfterOverrun > capMicro);
  const allowedAfterOverrun = await post(anaToken, 'after_overrun_allowed_01');
  assert.equal(allowedAfterOverrun.status, 200);
});

test('11. Google Gemini (gemini-2.5-flash v1beta): health, generateContent, functionCalling, anexos, erros e zero vazamento de GEMINI_API_KEY', async (t) => {
  const crypto = await createCryptoFixture();
  const kv = new InMemoryKvAdapter();
  const harness = createPersistentSqliteDoHarness();
  t.after(() => harness.cleanup());

  const fakeGeminiSecret = 'AIzaSySecretKeyNeverLeak999';
  let capturedUrl = '';
  let capturedApiKeyHeader = '';
  let capturedBody: Record<string, any> = {};
  let geminiMode:
    | 'ok'
    | 'http_401'
    | 'http_429'
    | 'safety_blocked'
    | 'timeout' = 'ok';

  const geminiAdapter = new GeminiGenerateContentAdapter(async (url, init) => {
    capturedUrl = String(url);
    capturedApiKeyHeader =
      (init?.headers as Record<string, string>)['x-goog-api-key'] || '';
    capturedBody = JSON.parse(String(init?.body));

    if (geminiMode === 'http_401') {
      return new Response(
        JSON.stringify({ error: { message: `Invalid key ${fakeGeminiSecret}` } }),
        { status: 401 },
      );
    }
    if (geminiMode === 'http_429') {
      return new Response('Resource exhausted', { status: 429 });
    }
    if (geminiMode === 'safety_blocked') {
      return new Response(
        JSON.stringify({ promptFeedback: { blockReason: 'SAFETY' } }),
        { status: 200 },
      );
    }
    if (geminiMode === 'timeout') {
      const err = new Error('Timed out');
      err.name = 'TimeoutError';
      throw err;
    }

    return new Response(
      JSON.stringify({
        modelVersion: 'gemini-2.5-flash',
        candidates: [
          {
            finishReason: 'STOP',
            content: {
              role: 'model',
              parts: [
                {
                  text: 'Preparei a atividade romântica para vocês confirmarem.',
                },
                {
                  functionCall: {
                    name: 'create_couple_activity',
                    args: {
                      title: 'Jantar à luz de velas',
                      category: 'encontros_romanticos',
                    },
                  },
                },
              ],
            },
          },
        ],
        usageMetadata: {
          promptTokenCount: 1850,
          cachedContentTokenCount: 300,
          candidatesTokenCount: 140,
          thoughtsTokenCount: 45,
        },
      }),
      { status: 200 },
    );
  });

  const handler = createGatewayHandler({
    authVerifiers: {
      authKeyResolver: crypto.authKeyResolver,
      appCheckKeyResolver: crypto.appCheckKeyResolver,
    },
    coupleVerifier: async ({ coupleId }) => ({
      coupleId,
      memberUids: ['uid_bruno', 'uid_ana'],
      status: 'complete',
    }),
    kvFactory: () => kv,
    budgetNamespaceFactory: () => harness.namespace,
    providerFactory: (env) =>
      env.AI_PROVIDER_MODE === 'gemini_live' &&
      env.ALLOW_LIVE_AI === 'true' &&
      env.GEMINI_API_KEY
        ? geminiAdapter
        : selectProviderAdapter(env),
  });

  const geminiEnv = baseEnv({
    AI_PROVIDER_MODE: 'gemini_live',
    ALLOW_LIVE_AI: 'true',
    GEMINI_API_KEY: fakeGeminiSecret,
    GEMINI_MODEL: 'gemini-2.5-flash',
    MAX_RPM_PER_UID: '30',
    MAX_DAILY_REQUESTS_PER_UID: '50',
    MAX_DAILY_REQUESTS_PER_COUPLE: '80',
  });

  // 11A. /health confirma gemini_live e gemini-2.5-flash sem expor GEMINI_API_KEY
  const healthRes = await handler(
    new Request('https://gateway.example.com/health'),
    geminiEnv,
  );
  const healthText = await healthRes.text();
  assert.equal(healthText.includes(fakeGeminiSecret), false);
  const healthJson = JSON.parse(healthText);
  assert.equal(healthJson.mode, 'gemini_live');
  assert.equal(healthJson.model, 'gemini-2.5-flash');
  assert.equal(healthJson.liveAiEnabled, true);
  assert.equal(healthJson.liveGeminiEnabled, true);

  // 11B. Chamada autenticada para /v1/our-ai/respond usa v1beta/models/gemini-2.5-flash:generateContent
  const appCheck = await crypto.mintAppCheckToken();
  const brunoToken = await crypto.mintIdToken({ uid: 'uid_bruno' });

  const postGemini = (msgId: string, envOverride = geminiEnv) =>
    handler(
      new Request('https://gateway.example.com/v1/our-ai/respond', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${brunoToken}`,
          'X-Firebase-AppCheck': appCheck,
        },
        body: JSON.stringify({
          clientMessageId: msgId,
          coupleId: 'couple_gemini_1',
          threadKind: 'shared',
          userMessage: 'Sugira e crie uma atividade romântica para hoje.',
          context: {
            coupleName: 'Bruno & Ana',
            includedVisibilityScopes: ['shared'],
            memories: [
              {
                visibility: 'shared',
                category: 'preference',
                content: 'Adoramos comida italiana',
              },
            ],
          },
          tools: [
            {
              name: 'create_couple_activity',
              description: 'Cria prévia de atividade do casal',
              parameters: {
                type: 'object',
                properties: {
                  title: { type: 'string' },
                  category: { type: 'string' },
                },
                required: ['title'],
                additionalProperties: false,
              },
            },
          ],
        }),
      }),
      envOverride,
    );

  const okRes = await postGemini('gem_msg_01');
  assert.equal(okRes.status, 200);
  const okJson = (await okRes.json()) as Record<string, any>;
  assert.equal(okJson.provider, 'gemini_generate_content');
  assert.equal(okJson.model, 'gemini-2.5-flash');
  assert.ok(
    capturedUrl.endsWith('/v1beta/models/gemini-2.5-flash:generateContent'),
  );
  assert.equal(capturedUrl.includes(fakeGeminiSecret), false);
  assert.equal(capturedApiKeyHeader, fakeGeminiSecret);
  // Verifica que additionalProperties foi removido do schema enviado ao Gemini
  assert.equal(
    capturedBody.tools[0].functionDeclarations[0].parameters
      .additionalProperties,
    undefined,
  );
  assert.equal(okJson.toolCalls.length, 1);
  assert.equal(okJson.toolCalls[0].name, 'create_couple_activity');
  assert.equal(okJson.usage.inputTokens, 1850);
  assert.equal(okJson.usage.cachedInputTokens, 300);
  assert.equal(okJson.usage.outputTokens, 140);
  assert.equal(okJson.usage.reasoningTokens, 45);

  // 11C. Erros 401, 429, safety_blocked e timeout retornam erros claros sem vazar GEMINI_API_KEY
  for (const mode of ['http_401', 'http_429', 'safety_blocked', 'timeout'] as const) {
    geminiMode = mode;
    const errRes = await postGemini(`gem_err_${mode}`);
    const errText = await errRes.text();
    assert.equal(errText.includes(fakeGeminiSecret), false);
    assert.ok(errRes.status >= 500 && errRes.status <= 504);
  }

  // 11D. Sem GEMINI_API_KEY retorna 500 GEMINI_API_KEY_MISSING
  const noKeyRes = await postGemini(
    'gem_nokey_01',
    baseEnv({
      AI_PROVIDER_MODE: 'gemini_live',
      ALLOW_LIVE_AI: 'true',
      GEMINI_API_KEY: '',
      MAX_RPM_PER_UID: '30',
    }),
  );
  assert.equal(noKeyRes.status, 500);
  assert.equal(
    ((await noKeyRes.json()) as Record<string, any>).error.code,
    'GEMINI_API_KEY_MISSING',
  );

  // 11E. APP_CHECK_ENFORCEMENT_MODE = 'monitor': aceita usuario autenticado durante cooldown de App Check, mas rejeita token App Check falsificado
  geminiMode = 'ok';
  const monitorEnv = baseEnv({
    AI_PROVIDER_MODE: 'gemini_live',
    ALLOW_LIVE_AI: 'true',
    GEMINI_API_KEY: fakeGeminiSecret,
    GEMINI_MODEL: 'gemini-2.5-flash',
    APP_CHECK_ENFORCEMENT_MODE: 'monitor',
    MAX_RPM_PER_UID: '30',
  });

  const monitorCooldownRes = await handler(
    new Request('https://gateway.example.com/v1/our-ai/respond', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${brunoToken}`,
        'X-Firebase-AppCheck-Status': 'cooldown_or_unprovisioned',
      },
      body: JSON.stringify({
        clientMessageId: 'gem_monitor_cooldown_01',
        coupleId: 'couple_gemini_1',
        threadKind: 'individual',
        userMessage: 'Teste durante cooldown de Play Integrity em APK sideloaded.',
      }),
    }),
    monitorEnv,
  );
  assert.equal(monitorCooldownRes.status, 200);

  const forgedAppCheck = await crypto.mintAppCheckToken({ signWithIntruder: true });
  const monitorForgedRes = await handler(
    new Request('https://gateway.example.com/v1/our-ai/respond', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${brunoToken}`,
        'X-Firebase-AppCheck': forgedAppCheck,
      },
      body: JSON.stringify({
        clientMessageId: 'gem_monitor_forged_01',
        coupleId: 'couple_gemini_1',
        threadKind: 'individual',
        userMessage: 'Tentativa com App Check falsificado.',
      }),
    }),
    monitorEnv,
  );
  assert.equal(monitorForgedRes.status, 401);
  assert.equal(
    ((await monitorForgedRes.json()) as Record<string, any>).error.code,
    'APP_CHECK_REJECTED',
  );
});


test('12. Schemas das 45 ferramentas: sanitizacao Gemini remove campos JSON Schema nao suportados (causa do HTTP 400) e erro upstream e identificavel', async () => {
  const sanitized = sanitizeGeminiJsonSchema({
    type: 'object',
    properties: {
      amount: { type: 'number', exclusiveMinimum: 0, minimum: 1, maximum: 9 },
      content: { type: 'string', maxLength: 280 },
      cat: { type: 'string', enum: ['a', 'b'] },
      dates: { type: 'array', items: { type: 'string' } },
    },
    required: ['amount', 'inexistente'],
    additionalProperties: false,
  });
  const json = JSON.stringify(sanitized);
  for (const bad of ['exclusiveMinimum', 'minimum', 'maximum', 'maxLength', 'additionalProperties', 'inexistente']) {
    assert.equal(json.includes(bad), false, bad);
  }
  assert.deepEqual((sanitized as Record<string, any>).required, ['amount']);
  assert.deepEqual((sanitized as Record<string, any>).properties.cat.enum, ['a', 'b']);

  const adapter = new GeminiGenerateContentAdapter(async () =>
    new Response(
      JSON.stringify({
        error: { status: 'INVALID_ARGUMENT', message: 'Unknown name "foo" key AIzaSyFAKEFAKEFAKE123' },
      }),
      { status: 400 },
    ),
  );
  await assert.rejects(
    () =>
      adapter.generate({
        request: { clientMessageId: 'diag_err_0001', coupleId: 'c1', threadKind: 'individual', userMessage: 'Oi' },
        identity: { uid: 'u1', rawToken: 't' },
        couple: { coupleId: 'c1', memberUids: ['u1'], status: 'complete' },
        env: baseEnv({ AI_PROVIDER_MODE: 'gemini_live', ALLOW_LIVE_AI: 'true', GEMINI_API_KEY: 'AIzaSySECRETKEY999' }),
      }),
    (err: any) => {
      assert.equal(err.code, 'GEMINI_BAD_REQUEST');
      assert.ok(err.message.includes('HTTP 400'));
      assert.ok(err.message.includes('INVALID_ARGUMENT'));
      assert.equal(err.message.includes('AIzaSy'), false);
      return true;
    },
  );
});

test('13. Timeout Gemini: cadeia limitada, prazo total, sem retry apos timeout, reserva liberada e timings por etapa', async (t) => {
  const crypto = await createCryptoFixture();
  const kv = new InMemoryKvAdapter();
  const harness = createPersistentSqliteDoHarness();
  t.after(() => harness.cleanup());

  const calls: string[] = [];
  let mode: 'fallback_ok' | 'hang' | 'overload_503' = 'fallback_ok';
  const adapter = new GeminiGenerateContentAdapter(async (url, init) => {
    calls.push(String(url));
    if (mode === 'overload_503') {
      return new Response(
        JSON.stringify({
          error: {
            code: 503,
            status: 'UNAVAILABLE',
            message: 'This model is currently experiencing high demand. Spikes in demand are usually temporary.',
          },
        }),
        { status: 503 },
      );
    }
    if (mode === 'hang') {
      return new Promise<Response>((_resolve, reject) => {
        // AbortSignal.timeout usa timer "unref": mantém o event loop vivo durante o teste
        const keepAlive = setTimeout(() => {}, 15_000);
        (init?.signal as AbortSignal).addEventListener('abort', () => {
          clearTimeout(keepAlive);
          const e = new Error('aborted');
          e.name = 'TimeoutError';
          reject(e);
        });
      });
    }
    if (String(url).includes('gemini-2.5-flash:')) {
      return new Response(
        JSON.stringify({ error: { status: 'NOT_FOUND', message: 'no longer available to new users' } }),
        { status: 404 },
      );
    }
    return new Response(
      JSON.stringify({
        modelVersion: 'gemini-3.5-flash-lite',
        candidates: [{ finishReason: 'STOP', content: { role: 'model', parts: [{ text: 'Ola!' }] } }],
        usageMetadata: { promptTokenCount: 100, candidatesTokenCount: 5 },
      }),
      { status: 200 },
    );
  });

  const handler = createGatewayHandler({
    authVerifiers: { authKeyResolver: crypto.authKeyResolver, appCheckKeyResolver: crypto.appCheckKeyResolver },
    coupleVerifier: async ({ coupleId }) => ({ coupleId, memberUids: ['uid_bruno', 'uid_ana'], status: 'complete' }),
    kvFactory: () => kv,
    budgetNamespaceFactory: () => harness.namespace,
    providerFactory: () => adapter,
  });
  const appCheck = await crypto.mintAppCheckToken();
  const token = await crypto.mintIdToken({ uid: 'uid_bruno' });
  const env = baseEnv({
    AI_PROVIDER_MODE: 'gemini_live',
    ALLOW_LIVE_AI: 'true',
    GEMINI_API_KEY: 'AIzaSyTimeoutKey',
    GEMINI_MODEL: 'gemini-2.5-flash',
    GEMINI_FALLBACK_MODELS: 'gemini-3.5-flash-lite,gemini-3.5-flash,outro-modelo-extra',
    GEMINI_TIMEOUT_MS: '10000',
    MAX_RPM_PER_UID: '30',
    MAX_DAILY_REQUESTS_PER_UID: '50',
    MAX_DAILY_REQUESTS_PER_COUPLE: '80',
  });
  const post = (id: string) =>
    handler(
      new Request('https://gateway.example.com/v1/our-ai/respond', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Firebase-AppCheck': appCheck },
        body: JSON.stringify({ clientMessageId: id, coupleId: 'couple_timeout', threadKind: 'individual', userMessage: 'Oi' }),
      }),
      env,
    );

  // 13A. 404 no primario -> fallback para flash-lite (cadeia limitada a 3 tentativas) + timings
  const ok = await post('timeout_msg_ok_01');
  assert.equal(ok.status, 200);
  const okJson = (await ok.json()) as Record<string, any>;
  assert.equal(calls.length, 2);
  assert.ok(calls[1].includes('gemini-3.5-flash-lite:'));
  for (const k of ['authMs', 'prepareMs', 'geminiMs', 'processMs', 'totalMs']) {
    assert.equal(typeof okJson.timings[k], 'number', k);
  }
  assert.ok(typeof okJson.requestId === 'string');

  // 13B. Timeout: sem retry em outro modelo, GEMINI_TIMEOUT, e reserva tecnica liberada
  mode = 'hang';
  calls.length = 0;
  const started = Date.now();
  const slow = await handler(
    new Request('https://gateway.example.com/v1/our-ai/respond', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Firebase-AppCheck': appCheck },
      body: JSON.stringify({ clientMessageId: 'timeout_msg_slow_01', coupleId: 'couple_timeout', threadKind: 'individual', userMessage: 'Oi' }),
    }),
    { ...env, GEMINI_TIMEOUT_MS: '10000' },
  );
  assert.equal(slow.status, 504);
  assert.equal(((await slow.json()) as Record<string, any>).error.code, 'GEMINI_TIMEOUT');
  assert.equal(calls.length, 1);
  assert.ok(Date.now() - started >= 9000);
  assert.equal(harness.inspectRawDb().reservationRows.length, 0);

  // 13C. HTTP 503 (sobrecarga temporaria): faz no maximo 1 retry curto e retorna 503 GEMINI_OVERLOADED sem virar timeout de 60s
  mode = 'overload_503';
  calls.length = 0;
  const overloadRes = await handler(
    new Request('https://gateway.example.com/v1/our-ai/respond', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Firebase-AppCheck': appCheck },
      body: JSON.stringify({ clientMessageId: 'timeout_msg_503_01', coupleId: 'couple_timeout', threadKind: 'individual', userMessage: 'Oi' }),
    }),
    {
      ...env,
      GEMINI_MODEL: 'gemini-3.5-flash-lite',
      GEMINI_FALLBACK_MODELS: '',
      GEMINI_RETRY_BACKOFF_MS: '50',
      GEMINI_TIMEOUT_MS: '20000',
    },
  );
  assert.equal(overloadRes.status, 503);
  const overloadJson = (await overloadRes.json()) as Record<string, any>;
  assert.equal(overloadJson.error.code, 'GEMINI_OVERLOADED');
  assert.ok(String(overloadJson.error.message).includes('HTTP 503'));
  assert.ok(String(overloadJson.error.message).includes('UNAVAILABLE'));
  assert.equal(calls.length, 2);
  assert.equal(harness.inspectRawDb().reservationRows.length, 0);
});
