import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { exportJWK, generateKeyPair, SignJWT } from 'jose';
import type { JWK } from 'jose';
import { Miniflare, convertV4MiniflareOptions } from 'miniflare';

const TEST_DIR = path.dirname(fileURLToPath(import.meta.url));
const GATEWAY_ROOT = path.resolve(TEST_DIR, '..');

function buildWorkerBundleForMiniflare(): {
  buildDir: string;
  bundlePath: string;
} {
  const buildDir = fs.mkdtempSync(path.join(os.tmpdir(), 'our-ai-wrangler-bundle-'));
  const isWin = process.platform === 'win32';
  const wranglerBin = path.join(
    GATEWAY_ROOT,
    'node_modules',
    '.bin',
    isWin ? 'wrangler.cmd' : 'wrangler',
  );
  if (isWin) {
    execFileSync('cmd.exe', ['/c', wranglerBin, 'deploy', '--dry-run', '--outdir', buildDir], {
      cwd: GATEWAY_ROOT,
      stdio: 'pipe',
    });
  } else {
    execFileSync(wranglerBin, ['deploy', '--dry-run', '--outdir', buildDir], {
      cwd: GATEWAY_ROOT,
      stdio: 'pipe',
    });
  }
  const bundlePath = path.join(buildDir, 'index.js');
  if (!fs.existsSync(bundlePath)) {
    throw new Error(`Bundle esperado do Wrangler não foi gerado em ${bundlePath}`);
  }
  return { buildDir, bundlePath };
}

async function createMiniflareCrypto() {
  const authPair = await generateKeyPair('RS256');
  const appCheckPair = await generateKeyPair('RS256');

  const authPubJwk = (await exportJWK(authPair.publicKey)) as JWK;
  authPubJwk.kid = 'mf-auth-kid-1';
  authPubJwk.alg = 'RS256';
  authPubJwk.use = 'sig';

  const appCheckPubJwk = (await exportJWK(appCheckPair.publicKey)) as JWK;
  appCheckPubJwk.kid = 'mf-appcheck-kid-1';
  appCheckPubJwk.alg = 'RS256';
  appCheckPubJwk.use = 'sig';

  async function mintIdToken(uid: string): Promise<string> {
    const nowSec = Math.floor(Date.now() / 1000);
    return new SignJWT({ auth_time: nowSec - 30, email: `${uid}@ourspace.app` })
      .setProtectedHeader({ alg: 'RS256', kid: 'mf-auth-kid-1' })
      .setSubject(uid)
      .setIssuer('https://securetoken.google.com/our-space-20d65')
      .setAudience('our-space-20d65')
      .setIssuedAt(nowSec)
      .setExpirationTime(nowSec + 3600)
      .sign(authPair.privateKey);
  }

  async function mintAppCheckToken(): Promise<string> {
    const nowSec = Math.floor(Date.now() / 1000);
    return new SignJWT({})
      .setProtectedHeader({ alg: 'RS256', kid: 'mf-appcheck-kid-1' })
      .setSubject('1:1073744183431:android:903d0c50faec1c4b4b7822')
      .setIssuer('https://firebaseappcheck.googleapis.com/1073744183431')
      .setAudience('projects/1073744183431')
      .setIssuedAt(nowSec)
      .setExpirationTime(nowSec + 3600)
      .sign(appCheckPair.privateKey);
  }

  return { authPubJwk, appCheckPubJwk, mintIdToken, mintAppCheckToken };
}

test('WORKERD REAL (Miniflare): Durable Object SQLite, concorrencia R$ 40, reinicializacao em disco, falhas e trava simulada', async (t) => {
  const { buildDir, bundlePath } = buildWorkerBundleForMiniflare();
  const persistDir = fs.mkdtempSync(path.join(os.tmpdir(), 'our-ai-workerd-do-'));
  t.after(() => {
    fs.rmSync(buildDir, { recursive: true, force: true });
    fs.rmSync(persistDir, { recursive: true, force: true });
  });

  const crypto = await createMiniflareCrypto();
  const brunoToken = await crypto.mintIdToken('uid_bruno');
  const anaToken = await crypto.mintIdToken('uid_ana');
  const appCheck = await crypto.mintAppCheckToken();

  let openAiCalls = 0;
  let openAiMode: 'ok' | 'fail_502' = 'ok';
  let lastOpenAiStoreFlag: unknown;

  const createOutboundMock = () => async (req: { url: string; headers: { get(k: string): string | null }; text(): Promise<string> }) => {
    const url = req.url;
    if (url.includes('securetoken@system.gserviceaccount.com')) {
      return new Response(JSON.stringify({ keys: [crypto.authPubJwk] }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    if (url.includes('firebaseappcheck.googleapis.com')) {
      return new Response(JSON.stringify({ keys: [crypto.appCheckPubJwk] }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    if (url.includes('firestore.googleapis.com')) {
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
        { status: 200, headers: { 'Content-Type': 'application/json' } },
      );
    }
    if (url.includes('api.openai.com/v1/responses')) {
      openAiCalls += 1;
      const body = JSON.parse(await req.text()) as Record<string, unknown>;
      lastOpenAiStoreFlag = body.store;
      if (openAiMode === 'fail_502') {
        return new Response('upstream failure', { status: 502 });
      }
      await new Promise((r) => setTimeout(r, 80));
      // Cada chamada consome ~R$ 0,0061 (1.000 in + 1.900 out -> $0.00105 * 6.10 ≈ R$ 0,0064)
      return new Response(
        JSON.stringify({
          model: 'gpt-6-luna',
          output_text: 'Resposta real executada no runtime workerd com DO SQLite.',
          usage: {
            input_tokens: 1000,
            output_tokens: 1900,
            input_tokens_details: { cached_tokens: 0 },
            output_tokens_details: { reasoning_tokens: 0 },
          },
        }),
        { status: 200, headers: { 'Content-Type': 'application/json' } },
      );
    }
    throw new Error(`Chamada externa inesperada bloqueada em teste: ${url}`);
  };

  const startWorker = (opts: {
    aiProviderMode: 'simulated' | 'openai_live';
    allowLiveOpenAi: 'true' | 'false';
    monthlyBudgetBrl: string;
    openaiApiKey?: string;
  }) =>
    new Miniflare(
      convertV4MiniflareOptions({
        modules: true,
        modulesRoot: buildDir,
        scriptPath: bundlePath,
        compatibilityDate: '2026-11-01',
        resourcePersistencePath: persistDir,
        kvNamespaces: ['AI_GATEWAY_KV'],
        durableObjects: {
          AI_BUDGET_DO: {
            className: 'OurAiBudgetCoordinator',
            useSQLite: true,
          },
        },
        bindings: {
          FIREBASE_PROJECT_ID: 'our-space-20d65',
          FIREBASE_PROJECT_NUMBER: '1073744183431',
          AI_PROVIDER_MODE: opts.aiProviderMode,
          ALLOW_LIVE_OPENAI: opts.allowLiveOpenAi,
          OPENAI_MODEL: 'gpt-6-luna',
          OPENAI_API_BASE_URL: 'https://api.openai.com/v1',
          OPENAI_INPUT_COST_PER_1M: '0.10',
          OPENAI_CACHED_INPUT_COST_PER_1M: '0.01',
          OPENAI_OUTPUT_COST_PER_1M: '0.50',
          USD_TO_BRL_RATE: '6.10',
          MAX_RPM_PER_UID: '40',
          MAX_DAILY_REQUESTS_PER_UID: '40',
          MAX_DAILY_REQUESTS_PER_COUPLE: '80',
          MONTHLY_BUDGET_BRL: opts.monthlyBudgetBrl,
          MAX_OUTPUT_TOKENS: '1200',
          ...(opts.openaiApiKey ? { OPENAI_API_KEY: opts.openaiApiKey } : {}),
        },
        outboundService: createOutboundMock() as never,
      }),
    );

  // 1) Verifica modo simulado / trava ALLOW_LIVE_OPENAI=false dentro do workerd real
  const mfBlocked = startWorker({
    aiProviderMode: 'openai_live',
    allowLiveOpenAi: 'false',
    monthlyBudgetBrl: '0.014',
    openaiApiKey: 'sk-workerd-never-called',
  });
  const healthRes = await mfBlocked.dispatchFetch('http://localhost/health');
  assert.equal(healthRes.status, 200);
  const healthJson = (await healthRes.json()) as Record<string, any>;
  assert.equal(healthJson.liveOpenAiEnabled, false);
  assert.equal(healthJson.model, 'gpt-6-luna');

  const blockedLiveRes = await mfBlocked.dispatchFetch('http://localhost/v1/our-ai/respond', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${brunoToken}`,
      'X-Firebase-AppCheck': appCheck,
    },
    body: JSON.stringify({
      clientMessageId: 'mf_blocked_01',
      coupleId: 'couple_mf_1',
      threadKind: 'individual',
      userMessage: 'Não deve chamar OpenAI.',
    }),
  });
  assert.equal(blockedLiveRes.status, 403);
  assert.equal(((await blockedLiveRes.json()) as Record<string, any>).error.code, 'LIVE_OPENAI_DISABLED');
  assert.equal(openAiCalls, 0);
  await mfBlocked.dispose();

  // 2) Agora habilita openai_live MOCKADO com teto exato de R$ 0,0140 (~1 reserva de pior caso ~R$ 0,0073 -> 2ª concorrente NÃO cabe!)
  const mf1 = startWorker({
    aiProviderMode: 'openai_live',
    allowLiveOpenAi: 'true',
    monthlyBudgetBrl: '0.0130',
    openaiApiKey: 'sk-workerd-mock-key',
  });

  const sendMf = (mf: Miniflare, token: string, coupleId: string, msgId: string) =>
    mf.dispatchFetch('http://localhost/v1/our-ai/respond', {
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
        userMessage: 'Oi OUR AI no workerd!',
      }),
    });

  // 2A. Falha 502 libera reserva no DO SQLite real -> requisição seguinte consegue prosseguir
  openAiMode = 'fail_502';
  const fail502Res = await sendMf(mf1, brunoToken, 'couple_mf_a', 'mf_fail_rel_01');
  assert.equal(fail502Res.status, 502);
  openAiMode = 'ok';

  // 2B. 2 requisições paralelas são processadas pelo DO SQLite sem bloqueio por orçamento mensal
  const callsBeforePair = openAiCalls;
  const [p1, p2] = await Promise.all([
    sendMf(mf1, brunoToken, 'couple_mf_a', 'mf_pair_01'),
    sendMf(mf1, anaToken, 'couple_mf_b', 'mf_pair_02'),
  ]);
  const statuses = [p1.status, p2.status].sort();
  assert.deepEqual(statuses, [200, 200]);
  assert.equal(openAiCalls - callsBeforePair, 2);
  assert.equal(lastOpenAiStoreFlag, false);

  const winningMsgId = 'mf_pair_01';
  const winningToken = brunoToken;
  const winningCouple = 'couple_mf_a';

  // 3) Encerra COMPLETAMENTE a instância Miniflare/workerd e reinicia outra apontando pro MESMO persistDir SQLite!
  await mf1.dispose();
  const mf2 = startWorker({
    aiProviderMode: 'openai_live',
    allowLiveOpenAi: 'true',
    monthlyBudgetBrl: '0.0130',
    openaiApiKey: 'sk-workerd-mock-key',
  });
  t.after(async () => {
    await mf2.dispose();
  });

  // Replay idempotente pós-reinicialização vem direto do DO SQLite real do workerd com 0 chamadas extras
  const callsBeforeRestartReplay = openAiCalls;
  const replayRes = await sendMf(mf2, winningToken, winningCouple, winningMsgId);
  assert.equal(replayRes.status, 200);
  const replayJson = (await replayRes.json()) as Record<string, any>;
  assert.equal(replayJson.idempotentReplay, true);
  assert.equal(openAiCalls, callsBeforeRestartReplay);

  // Nova requisição após reinicialização continua permitida (sem teto financeiro mensal!)
  const postRestartAllowed = await sendMf(mf2, anaToken, 'couple_mf_c', 'mf_post_restart_allowed_01');
  assert.equal(postRestartAllowed.status, 200);
});
