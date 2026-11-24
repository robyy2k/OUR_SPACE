import { test, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  deleteDoc,
  collection,
  query,
  where,
  writeBatch,
  runTransaction,
  Timestamp,
} from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rulesPath = path.resolve(__dirname, '../firestore.rules');

let testEnv;

const nowTs = () => Timestamp.now();
const futureTs = (minutes = 60) =>
  Timestamp.fromMillis(Date.now() + minutes * 60 * 1000);
const pastTs = (minutes = 60) =>
  Timestamp.fromMillis(Date.now() - minutes * 60 * 1000);

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'our-space-20d65',
    firestore: {
      rules: fs.readFileSync(rulesPath, 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

after(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

// Helper: Cadastra perfil inicial válido para um usuário
async function registerUserProfile(uid, displayName, email, theme = 'blue') {
  const ctx = testEnv.authenticatedContext(uid, { email });
  const db = ctx.firestore();
  const ts = nowTs();
  await assertSucceeds(
    setDoc(doc(db, 'users', uid), {
      uid,
      displayName,
      email,
      photoUrl: null,
      coupleId: null,
      partnerTheme: theme,
      createdBy: uid,
      createdAt: ts,
      updatedBy: uid,
      updatedAt: ts,
    })
  );
  return db;
}

// Helper: Cria espaço do casal atomicamente pelo 1º integrante
async function createCoupleAtomically(db, uid, displayName, coupleId, coupleName) {
  const ts = nowTs();
  const batch = writeBatch(db);

  batch.set(doc(db, 'couples', coupleId), {
    coupleId,
    name: coupleName,
    ownerUid: uid,
    partnerUid: null,
    memberUids: [uid],
    activeInviteCode: null,
    status: 'waiting_partner',
    nextJointDayOff: null,
    createdBy: uid,
    createdAt: ts,
    updatedBy: uid,
    updatedAt: ts,
  });

  batch.set(doc(db, 'couple_members', `${coupleId}_${uid}`), {
    coupleId,
    userId: uid,
    role: 'creator',
    displayName,
    partnerTheme: 'blue',
    createdBy: uid,
    createdAt: ts,
    updatedBy: uid,
    updatedAt: ts,
  });

  batch.update(doc(db, 'users', uid), {
    coupleId,
    updatedBy: uid,
    updatedAt: ts,
  });

  await assertSucceeds(batch.commit());
}

// Helper: Gera convite atômico pelo criador do casal
async function createInviteAtomically(
  db,
  creatorUid,
  creatorName,
  coupleId,
  coupleName,
  inviteCode,
  targetEmail = null,
  expiresAt = futureTs(60)
) {
  const ts = nowTs();
  const batch = writeBatch(db);

  batch.set(doc(db, 'invitations', inviteCode), {
    code: inviteCode,
    coupleId,
    coupleName,
    creatorName,
    targetEmail,
    status: 'pending',
    usedBy: null,
    usedAt: null,
    expiresAt,
    createdBy: creatorUid,
    createdAt: ts,
    updatedBy: creatorUid,
    updatedAt: ts,
  });

  batch.update(doc(db, 'couples', coupleId), {
    activeInviteCode: inviteCode,
    updatedBy: creatorUid,
    updatedAt: ts,
  });

  await assertSucceeds(batch.commit());
}

test('1. Isolamento de leitura de couples: terceiros NAO podem ler casal com 1 ou 2 membros', async () => {
  const dbA = await registerUserProfile('userA', 'Alice', 'alice@test.com', 'blue');
  const dbB = await registerUserProfile('userB', 'Bruno', 'bruno@test.com', 'pink');
  const unauthDb = testEnv.unauthenticatedContext().firestore();

  await createCoupleAtomically(dbA, 'userA', 'Alice', 'couple_01', 'Nosso Espaço');

  // Criador consegue ler
  await assertSucceeds(getDoc(doc(dbA, 'couples', 'couple_01')));

  // Usuário autenticado que NÃO pertence ao casal é bloqueado mesmo quando há apenas 1 integrante!
  await assertFails(getDoc(doc(dbB, 'couples', 'couple_01')));

  // Usuário não autenticado é bloqueado
  await assertFails(getDoc(doc(unauthDb, 'couples', 'couple_01')));
});

test('2. Protecao de invitations: proibe listagem/enumeracao por terceiros, respeita validade e targetEmail', async () => {
  const dbA = await registerUserProfile('userA', 'Alice', 'alice@test.com', 'blue');
  const dbB = await registerUserProfile('userB', 'Bruno', 'bruno@test.com', 'pink');
  const dbC = await registerUserProfile('userC', 'Carlos', 'carlos@test.com', 'blue');

  await createCoupleAtomically(dbA, 'userA', 'Alice', 'couple_01', 'Nosso Espaço');

  const inviteCode = 'INVITE_SECRET_987654';
  await createInviteAtomically(
    dbA,
    'userA',
    'Alice',
    'couple_01',
    'Nosso Espaço',
    inviteCode,
    'bruno@test.com'
  );

  // Terceiro (userB ou userC) tentando listar todos os convites da coleção é BLOQUEADO
  await assertFails(getDocs(collection(dbB, 'invitations')));
  await assertFails(getDocs(collection(dbC, 'invitations')));

  // O próprio criador pode listar apenas os convites criados por ele mesmo
  await assertSucceeds(
    getDocs(query(collection(dbA, 'invitations'), where('createdBy', '==', 'userA')))
  );

  // userC (e-mail diferente do targetEmail) NÃO consegue ler o convite mesmo sabendo o código!
  await assertFails(getDoc(doc(dbC, 'invitations', inviteCode)));

  // userB (destinatário autorizado em targetEmail) consegue ler o convite via get pelo código exato
  await assertSucceeds(getDoc(doc(dbB, 'invitations', inviteCode)));
});

test('3. Bloqueio de entrada sem convite valido e prevencao de escalonamento de privilegios', async () => {
  const dbA = await registerUserProfile('userA', 'Alice', 'alice@test.com', 'blue');
  const dbB = await registerUserProfile('userB', 'Bruno', 'bruno@test.com', 'pink');

  await createCoupleAtomically(dbA, 'userA', 'Alice', 'couple_01', 'Nosso Espaço');

  const ts = nowTs();

  // Tentativa 1: userB tenta se adicionar diretamente em couples.memberUids sem convite ativo -> FALHA
  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_01'), {
      partnerUid: 'userB',
      memberUids: ['userA', 'userB'],
      activeInviteCode: null,
      status: 'complete',
      updatedBy: 'userB',
      updatedAt: ts,
    })
  );

  // Tentativa 2: userB tenta alterar o próprio users/userB.coupleId sem estar em couples.memberUids -> FALHA
  await assertFails(
    updateDoc(doc(dbB, 'users', 'userB'), {
      coupleId: 'couple_01',
      updatedBy: 'userB',
      updatedAt: ts,
    })
  );

  // Tentativa 3: userB tenta criar um documento couple_members falsificando vínculo -> FALHA
  await assertFails(
    setDoc(doc(dbB, 'couple_members', 'couple_01_userB'), {
      coupleId: 'couple_01',
      userId: 'userB',
      role: 'partner',
      displayName: 'Bruno',
      partnerTheme: 'pink',
      createdBy: 'userB',
      createdAt: ts,
      updatedBy: 'userB',
      updatedAt: ts,
    })
  );
});

test('4. Vinculacao atomica por convite, uso unico, concorrencia e bloqueio estrito do 3o integrante', async () => {
  const dbA = await registerUserProfile('userA', 'Alice', 'alice@test.com', 'blue');
  const dbB = await registerUserProfile('userB', 'Bruno', 'bruno@test.com', 'pink');
  const dbC = await registerUserProfile('userC', 'Carlos', 'carlos@test.com', 'blue');

  await createCoupleAtomically(dbA, 'userA', 'Alice', 'couple_01', 'Nosso Espaço');

  const inviteCode = 'INVITE_TOKEN_ABCDEF1234';
  await createInviteAtomically(
    dbA,
    'userA',
    'Alice',
    'couple_01',
    'Nosso Espaço',
    inviteCode,
    null
  );

  const attemptJoinWithInvite = async (db, uid, displayName) => {
    const ts = nowTs();
    const batch = writeBatch(db);

    batch.update(doc(db, 'invitations', inviteCode), {
      status: 'accepted',
      usedBy: uid,
      usedAt: ts,
      updatedBy: uid,
      updatedAt: ts,
    });

    batch.update(doc(db, 'couples', 'couple_01'), {
      partnerUid: uid,
      memberUids: ['userA', uid],
      activeInviteCode: null,
      status: 'complete',
      updatedBy: uid,
      updatedAt: ts,
    });

    batch.set(doc(db, 'couple_members', `couple_01_${uid}`), {
      coupleId: 'couple_01',
      userId: uid,
      role: 'partner',
      displayName,
      partnerTheme: 'pink',
      createdBy: uid,
      createdAt: ts,
      updatedBy: uid,
      updatedAt: ts,
    });

    batch.update(doc(db, 'users', uid), {
      coupleId: 'couple_01',
      updatedBy: uid,
      updatedAt: ts,
    });

    return batch.commit();
  };

  // Dispara tentativas concorrentes de userB e userC para o mesmo convite!
  const results = await Promise.allSettled([
    attemptJoinWithInvite(dbB, 'userB', 'Bruno'),
    attemptJoinWithInvite(dbC, 'userC', 'Carlos'),
  ]);

  const succeeded = results.filter((r) => r.status === 'fulfilled');
  const rejected = results.filter((r) => r.status === 'rejected');

  assert.equal(succeeded.length, 1, 'Apenas um usuário pode consumir o convite');
  assert.equal(rejected.length, 1, 'O usuário concorrente deve ser bloqueado');

  const coupleSnap = await assertSucceeds(getDoc(doc(dbA, 'couples', 'couple_01')));
  assert.equal(coupleSnap.data().memberUids.length, 2);

  // Tentativa de gerar novo convite quando já existem 2 membros -> FALHA
  await assertFails(
    setDoc(doc(dbA, 'invitations', 'EXTRA_INVITE_999999'), {
      code: 'EXTRA_INVITE_999999',
      coupleId: 'couple_01',
      coupleName: 'Nosso Espaço',
      creatorName: 'Alice',
      targetEmail: null,
      status: 'pending',
      usedBy: null,
      usedAt: null,
      expiresAt: futureTs(60),
      createdBy: 'userA',
      createdAt: nowTs(),
      updatedBy: 'userA',
      updatedAt: nowTs(),
    })
  );
});

test('5. Privacidade rigorosa (shared, individual_transparent, private) e protecao de subcolecoes/campos', async () => {
  const dbA = await registerUserProfile('userA', 'Alice', 'alice@test.com', 'blue');
  const dbB = await registerUserProfile('userB', 'Bruno', 'bruno@test.com', 'pink');

  await createCoupleAtomically(dbA, 'userA', 'Alice', 'couple_01', 'Nosso Espaço');
  const inviteCode = 'INVITE_JOIN_55667788';
  await createInviteAtomically(dbA, 'userA', 'Alice', 'couple_01', 'Nosso Espaço', inviteCode);

  const joinTs = nowTs();
  const joinBatch = writeBatch(dbB);
  joinBatch.update(doc(dbB, 'invitations', inviteCode), {
    status: 'accepted',
    usedBy: 'userB',
    usedAt: joinTs,
    updatedBy: 'userB',
    updatedAt: joinTs,
  });
  joinBatch.update(doc(dbB, 'couples', 'couple_01'), {
    partnerUid: 'userB',
    memberUids: ['userA', 'userB'],
    activeInviteCode: null,
    status: 'complete',
    updatedBy: 'userB',
    updatedAt: joinTs,
  });
  joinBatch.set(doc(dbB, 'couple_members', 'couple_01_userB'), {
    coupleId: 'couple_01',
    userId: 'userB',
    role: 'partner',
    displayName: 'Bruno',
    partnerTheme: 'pink',
    createdBy: 'userB',
    createdAt: joinTs,
    updatedBy: 'userB',
    updatedAt: joinTs,
  });
  joinBatch.update(doc(dbB, 'users', 'userB'), {
    coupleId: 'couple_01',
    updatedBy: 'userB',
    updatedAt: joinTs,
  });
  await assertSucceeds(joinBatch.commit());

  // Tentativa de gravar em subcoleção arbitrária não autorizada -> FALHA
  await assertFails(
    setDoc(doc(dbA, 'couples', 'couple_01', 'colecao_secreta_invalida', 'doc1'), {
      ownerUid: 'userA',
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: nowTs(),
      updatedBy: 'userA',
      updatedAt: nowTs(),
    })
  );

  // userA cria 3 transações: shared, individual_transparent e private
  const ts = nowTs();
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_01', 'transactions', 'tx_shared'), {
      id: 'tx_shared',
      coupleId: 'couple_01',
      ownerUid: 'userA',
      title: 'Mercado do Mês',
      category: 'Alimentação',
      amount: 600,
      isIncome: false,
      transactionDate: ts,
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_01', 'transactions', 'tx_transparent'), {
      id: 'tx_transparent',
      coupleId: 'couple_01',
      ownerUid: 'userA',
      title: 'Salário Alice',
      category: 'Receita',
      amount: 5000,
      isIncome: true,
      transactionDate: ts,
      visibility: 'individual_transparent',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_01', 'transactions', 'tx_private'), {
      id: 'tx_private',
      coupleId: 'couple_01',
      ownerUid: 'userA',
      title: 'Presente Surpresa Bruno',
      category: 'Presente',
      amount: 350,
      isIncome: false,
      transactionDate: ts,
      visibility: 'private',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  await assertSucceeds(getDoc(doc(dbB, 'couples', 'couple_01', 'transactions', 'tx_shared')));
  await assertSucceeds(getDoc(doc(dbB, 'couples', 'couple_01', 'transactions', 'tx_transparent')));

  // userB é ESTRITAMENTE BLOQUEADO ao tentar ler o item 'private' de userA!
  await assertFails(getDoc(doc(dbB, 'couples', 'couple_01', 'transactions', 'tx_private')));

  // userB fazendo query sem filtro é BLOQUEADO!
  await assertFails(getDocs(collection(dbB, 'couples', 'couple_01', 'transactions')));

  // userB fazendo query com filtro de visibilidade autorizada tem SUCESSO!
  const allowedQuery = query(
    collection(dbB, 'couples', 'couple_01', 'transactions'),
    where('visibility', 'in', ['shared', 'individual_transparent'])
  );
  const snapB = await assertSucceeds(getDocs(allowedQuery));
  assert.equal(snapB.size, 2);

  // userB NÃO pode editar nem deletar o item individual_transparent de userA
  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_01', 'transactions', 'tx_transparent'), {
      amount: 9999,
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );
  await assertFails(deleteDoc(doc(dbB, 'couples', 'couple_01', 'transactions', 'tx_transparent')));

  // userB pode atualizar item 'shared' registrando seu updatedBy, mas NÃO pode mudar visibilidade
  await assertSucceeds(
    updateDoc(doc(dbB, 'couples', 'couple_01', 'transactions', 'tx_shared'), {
      amount: 650,
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );

  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_01', 'transactions', 'tx_shared'), {
      visibility: 'private',
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );

  // userB NÃO pode alterar seu papel em couple_members de 'partner' para 'creator'
  await assertFails(
    updateDoc(doc(dbB, 'couple_members', 'couple_01_userB'), {
      role: 'creator',
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );
});

test('6. Bloqueio de convites expirados/revogados e imutabilidade + privacidade de activity_logs', async () => {
  const dbA = await registerUserProfile('userA', 'Alice', 'alice@test.com', 'blue');
  const dbB = await registerUserProfile('userB', 'Bruno', 'bruno@test.com', 'pink');

  await createCoupleAtomically(dbA, 'userA', 'Alice', 'couple_01', 'Nosso Espaço');

  // Injeta no banco um convite já expirado usando withSecurityRulesDisabled
  const expiredCode = 'INVITE_EXPIRED_00001111';
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    const ts = nowTs();
    await setDoc(doc(adminDb, 'invitations', expiredCode), {
      code: expiredCode,
      coupleId: 'couple_01',
      coupleName: 'Nosso Espaço',
      creatorName: 'Alice',
      targetEmail: null,
      status: 'pending',
      usedBy: null,
      usedAt: null,
      expiresAt: pastTs(10),
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    });
    await updateDoc(doc(adminDb, 'couples', 'couple_01'), {
      activeInviteCode: expiredCode,
    });
  });

  // userB NÃO pode ler nem consumir um convite expirado
  await assertFails(getDoc(doc(dbB, 'invitations', expiredCode)));

  const expBatch = writeBatch(dbB);
  const ts = nowTs();
  expBatch.update(doc(dbB, 'invitations', expiredCode), {
    status: 'accepted',
    usedBy: 'userB',
    usedAt: ts,
    updatedBy: 'userB',
    updatedAt: ts,
  });
  expBatch.update(doc(dbB, 'couples', 'couple_01'), {
    partnerUid: 'userB',
    memberUids: ['userA', 'userB'],
    activeInviteCode: null,
    status: 'complete',
    updatedBy: 'userB',
    updatedAt: ts,
  });
  expBatch.set(doc(dbB, 'couple_members', 'couple_01_userB'), {
    coupleId: 'couple_01',
    userId: 'userB',
    role: 'partner',
    displayName: 'Bruno',
    partnerTheme: 'pink',
    createdBy: 'userB',
    createdAt: ts,
    updatedBy: 'userB',
    updatedAt: ts,
  });
  expBatch.update(doc(dbB, 'users', 'userB'), {
    coupleId: 'couple_01',
    updatedBy: 'userB',
    updatedAt: ts,
  });
  await assertFails(expBatch.commit());

  // userA registra um activity_log 'private' e um 'shared'
  await assertSucceeds(
    setDoc(doc(dbA, 'activity_logs', 'log_private_1'), {
      id: 'log_private_1',
      coupleId: 'couple_01',
      ownerUid: 'userA',
      actionTitle: 'Criou item privado',
      moduleName: 'Finanças',
      visibility: 'private',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  // Nem mesmo o próprio autor pode editar ou apagar um activity_log (auditoria imutável)
  await assertFails(
    updateDoc(doc(dbA, 'activity_logs', 'log_private_1'), {
      actionTitle: 'Tentativa de adulterar histórico',
      updatedBy: 'userA',
      updatedAt: nowTs(),
    })
  );
  await assertFails(deleteDoc(doc(dbA, 'activity_logs', 'log_private_1')));
});


// ============================================================================
// SUÍTE 7: Etapa 2 Módulo Financeiro (finance_categories, finance_budgets e transactions)
// ============================================================================
test('7. Etapa 2 Modulo Financeiro: categorias editaveis, orcamentos mensais e bloqueio de terceiros', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    const ts = nowTs();
    await setDoc(doc(adminDb, 'couples', 'couple_fin'), {
      coupleId: 'couple_fin',
      name: 'Casal Finanças',
      ownerUid: 'userA',
      partnerUid: 'userB',
      memberUids: ['userA', 'userB'],
      activeInviteCode: null,
      status: 'complete',
      nextJointDayOff: null,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userB',
      updatedAt: ts,
    });
  });

  const dbA = testEnv.authenticatedContext('userA', { email: 'ana@test.com' }).firestore();
  const dbB = testEnv.authenticatedContext('userB', { email: 'bruno@test.com' }).firestore();
  const dbC = testEnv.authenticatedContext('userC', { email: 'carlos@test.com' }).firestore();
  const ts = nowTs();

  // 7.1 Criacao e atualizacao de categoria financeira pelo casal
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_fin', 'finance_categories', 'cat_pets'), {
      id: 'cat_pets',
      coupleId: 'couple_fin',
      ownerUid: 'userA',
      name: 'Pets & Veterinário',
      iconKey: 'pets',
      colorHex: '#4DB6AC',
      isDefault: false,
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  // Parceiro B pode ler e atualizar categoria shared
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_fin', 'finance_categories', 'cat_pets'))
  );
  await assertSucceeds(
    updateDoc(doc(dbB, 'couples', 'couple_fin', 'finance_categories', 'cat_pets'), {
      name: 'Pets & Cuidados',
      iconKey: 'pets',
      colorHex: '#397BFA',
      visibility: 'shared',
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );

  // Terceiro (userC) bloqueado de ler ou criar categorias
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_fin', 'finance_categories', 'cat_pets'))
  );

  // 7.2 Criacao e atualizacao de orcamento mensal (finance_budgets)
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_fin', 'finance_budgets', '2026-11'), {
      id: '2026-11',
      coupleId: 'couple_fin',
      ownerUid: 'userA',
      monthKey: '2026-11',
      overallMonthlyLimit: 4000,
      categoryLimits: { Alimentação: 1200, Moradia: 1800 },
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_fin', 'finance_budgets', '2026-11'))
  );
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_fin', 'finance_budgets', '2026-11'))
  );
});

// ============================================================================
// SUÍTE 8: Etapa 3 Sistema Completo de Metas (goals, contributions, goal_categories)
// ============================================================================
test('8. Etapa 3 Sistema de Metas: criacao, aportes, privacidade estrita e bloqueio de valores invalidos', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    const ts = nowTs();
    await setDoc(doc(adminDb, 'couples', 'couple_goals'), {
      coupleId: 'couple_goals',
      name: 'Casal Metas',
      ownerUid: 'userA',
      partnerUid: 'userB',
      memberUids: ['userA', 'userB'],
      activeInviteCode: null,
      status: 'complete',
      nextJointDayOff: null,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userB',
      updatedAt: ts,
    });
  });

  const dbA = testEnv.authenticatedContext('userA', { email: 'ana@test.com' }).firestore();
  const dbB = testEnv.authenticatedContext('userB', { email: 'bruno@test.com' }).firestore();
  const dbC = testEnv.authenticatedContext('userC', { email: 'carlos@test.com' }).firestore();
  const ts = nowTs();

  // 8.1 Criacao de meta compartilhada valida
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_goals', 'goals', 'goal_shared_1'), {
      id: 'goal_shared_1',
      coupleId: 'couple_goals',
      ownerUid: 'userA',
      title: 'Viagem Europa',
      subtitle: 'Meta conjunta||OSG3:{"cat":"Viagens"}',
      currentAmount: 1500,
      targetAmount: 12000,
      deadline: '20/12/2027',
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  // Parceiro B pode ler e aportar/atualizar meta compartilhada
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_goals', 'goals', 'goal_shared_1'))
  );
  await assertSucceeds(
    updateDoc(doc(dbB, 'couples', 'couple_goals', 'goals', 'goal_shared_1'), {
      currentAmount: 2500,
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );

  // Bloqueia atualizacao que deixe saldo negativo na meta
  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_goals', 'goals', 'goal_shared_1'), {
      currentAmount: -100,
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );

  // 8.2 Subcolecao contributions em meta compartilhada
  await assertSucceeds(
    setDoc(
      doc(dbB, 'couples', 'couple_goals', 'goals', 'goal_shared_1', 'contributions', 'c_1'),
      {
        id: 'c_1',
        goalId: 'goal_shared_1',
        coupleId: 'couple_goals',
        authorUid: 'userB',
        authorName: 'Bruno',
        amount: 1000,
        isWithdrawal: false,
        description: 'Aporte mensal',
        operationDate: ts,
        createdAt: ts,
        updatedAt: ts,
      }
    )
  );

  // Bloqueia aporte com valor <= 0
  await assertFails(
    setDoc(
      doc(dbB, 'couples', 'couple_goals', 'goals', 'goal_shared_1', 'contributions', 'c_invalid'),
      {
        id: 'c_invalid',
        goalId: 'goal_shared_1',
        coupleId: 'couple_goals',
        authorUid: 'userB',
        authorName: 'Bruno',
        amount: 0,
        isWithdrawal: false,
        description: 'Invalido',
        operationDate: ts,
        createdAt: ts,
        updatedAt: ts,
      }
    )
  );

  // 8.3 Meta individual_transparent: B pode ler, mas NAO pode editar nem excluir
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_goals', 'goals', 'goal_transp_1'), {
      id: 'goal_transp_1',
      coupleId: 'couple_goals',
      ownerUid: 'userA',
      title: 'Notebook Estudos',
      subtitle: 'Meta individual transparente',
      currentAmount: 800,
      targetAmount: 4500,
      deadline: '10/10/2027',
      visibility: 'individual_transparent',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_goals', 'goals', 'goal_transp_1'))
  );
  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_goals', 'goals', 'goal_transp_1'), {
      currentAmount: 1000,
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );

  // 8.4 Meta private: B NAO pode ler nem editar
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_goals', 'goals', 'goal_priv_1'), {
      id: 'goal_priv_1',
      coupleId: 'couple_goals',
      ownerUid: 'userA',
      title: 'Surpresa Aliança',
      subtitle: 'Meta secreta',
      currentAmount: 500,
      targetAmount: 3000,
      deadline: '12/06/2027',
      visibility: 'private',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertFails(
    getDoc(doc(dbB, 'couples', 'couple_goals', 'goals', 'goal_priv_1'))
  );
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_goals', 'goals', 'goal_shared_1'))
  );

  // 8.5 Categorias personalizadas de metas (goal_categories)
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_goals', 'goal_categories', 'gcat_casamento'), {
      id: 'gcat_casamento',
      coupleId: 'couple_goals',
      ownerUid: 'userA',
      name: 'Casamento',
      iconKey: 'gifts',
      colorHex: '#F078B5',
      isDefault: false,
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_goals', 'goal_categories', 'gcat_casamento'))
  );
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_goals', 'goal_categories', 'gcat_casamento'))
  );
});

// ============================================================================
// SUITE 9: ETAPA 4 — PLANEJAMENTO COMPLETO DO CASAL (EVENTOS, TAREFAS, ESCALAS, LISTAS E VIAGENS)
// ============================================================================
test('Suite 9: Planejamento Completo do Casal — Eventos, Tarefas, Escalas (work_shifts), Listas e Viagens com shared, individual_transparent e private', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    const ts = nowTs();
    await setDoc(doc(adminDb, 'couples', 'couple_plan'), {
      coupleId: 'couple_plan',
      name: 'Casal Planejamento',
      ownerUid: 'userA',
      partnerUid: 'userB',
      memberUids: ['userA', 'userB'],
      activeInviteCode: null,
      status: 'complete',
      nextJointDayOff: null,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userB',
      updatedAt: ts,
    });
  });

  const dbA = testEnv.authenticatedContext('userA', { email: 'userA@ourspace.app' }).firestore();
  const dbB = testEnv.authenticatedContext('userB', { email: 'userB@ourspace.app' }).firestore();
  const dbC = testEnv.authenticatedContext('userC', { email: 'userC@ourspace.app' }).firestore();
  const ts = nowTs();

  // 9.1 Evento compartilhado (calendar_events): A cria, B pode ler e atualizar, C bloqueado
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_plan', 'calendar_events', 'ev_shared_1'), {
      id: 'ev_shared_1',
      coupleId: 'couple_plan',
      ownerUid: 'userA',
      title: 'Jantar de Aniversario de Namoro',
      notes: 'Reserva confirmada||OSP4:{"rec":"monthly","rem":60}',
      eventType: 'Encontro',
      eventDate: ts,
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_plan', 'calendar_events', 'ev_shared_1'))
  );
  await assertSucceeds(
    updateDoc(doc(dbB, 'couples', 'couple_plan', 'calendar_events', 'ev_shared_1'), {
      notes: 'Reserva confirmada às 20h30||OSP4:{"rec":"monthly","rem":60}',
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_plan', 'calendar_events', 'ev_shared_1'))
  );

  // 9.2 Evento privado: A cria, B NAO pode ler nem editar
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_plan', 'calendar_events', 'ev_priv_1'), {
      id: 'ev_priv_1',
      coupleId: 'couple_plan',
      ownerUid: 'userA',
      title: 'Comprar Presente Surpresa',
      notes: 'Segredo',
      eventType: 'Outros',
      eventDate: ts,
      visibility: 'private',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertFails(
    getDoc(doc(dbB, 'couples', 'couple_plan', 'calendar_events', 'ev_priv_1'))
  );

  // 9.3 Tarefa compartilhada e individual_transparent (tasks)
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_plan', 'tasks', 'task_shared_1'), {
      id: 'task_shared_1',
      coupleId: 'couple_plan',
      ownerUid: 'userA',
      title: 'Reservar hotel da viagem',
      isCompleted: false,
      dueDate: ts,
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    updateDoc(doc(dbB, 'couples', 'couple_plan', 'tasks', 'task_shared_1'), {
      isCompleted: true,
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );

  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_plan', 'tasks', 'task_transp_1'), {
      id: 'task_transp_1',
      coupleId: 'couple_plan',
      ownerUid: 'userA',
      title: 'Renovar CNH',
      isCompleted: false,
      dueDate: ts,
      visibility: 'individual_transparent',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_plan', 'tasks', 'task_transp_1'))
  );
  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_plan', 'tasks', 'task_transp_1'), {
      isCompleted: true,
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );

  // 9.4 Escalas de Trabalho (work_shifts) e Viagens (trips)
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_plan', 'work_shifts', 'shift_a_1'), {
      id: 'shift_a_1',
      coupleId: 'couple_plan',
      ownerUid: 'userA',
      memberUid: 'userA',
      memberName: 'Ana',
      shiftType: 'work',
      startTimeMinutes: 480,
      endTimeMinutes: 1020,
      breakDurationMinutes: 60,
      shiftDate: ts,
      notes: 'Turno diurno',
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_plan', 'work_shifts', 'shift_a_1'))
  );
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_plan', 'work_shifts', 'shift_a_1'))
  );

  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_plan', 'trips', 'trip_1'), {
      id: 'trip_1',
      coupleId: 'couple_plan',
      ownerUid: 'userA',
      name: 'Fim de Semana na Serra',
      destination: 'Gramado',
      departureDate: ts,
      returnDate: ts,
      plannedBudget: 2400,
      notes: 'Roteiro na folga conjunta',
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_plan', 'trips', 'trip_1'))
  );
});

// ============================================================================
// SUITE 10: CORRECAO DO SALVAMENTO, CALENDARIO DE FOLGAS & REGISTRO DE HISTORICO
// ============================================================================
test('Suite 10: Leitura segura de doc inexistente por membro (sem falso permission-denied), salvamento de folgas + historico e isolamento entre casais', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    const ts = nowTs();
    await setDoc(doc(adminDb, 'couples', 'couple_dayoff'), {
      coupleId: 'couple_dayoff',
      name: 'Casal Folgas',
      ownerUid: 'userA',
      partnerUid: 'userB',
      memberUids: ['userA', 'userB'],
      activeInviteCode: null,
      status: 'complete',
      nextJointDayOff: null,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userB',
      updatedAt: ts,
    });
  });

  const dbA = testEnv.authenticatedContext('userA', { email: 'userA@ourspace.app' }).firestore();
  const dbB = testEnv.authenticatedContext('userB', { email: 'userB@ourspace.app' }).firestore();
  const dbC = testEnv.authenticatedContext('userC', { email: 'userC@ourspace.app' }).firestore();
  const ts = nowTs();

  // 10.1 Membro pode verificar existencia de doc inexistente sem gerar PERMISSION_DENIED; terceiro é bloqueado
  const nonExistentSnap = await assertSucceeds(
    getDoc(doc(dbA, 'couples', 'couple_dayoff', 'calendar_events', 'shift_userA_2026-11-12'))
  );
  if (nonExistentSnap.exists()) {
    throw new Error('Documento inexistente nao deveria retornar exists=true');
  }
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_dayoff', 'calendar_events', 'shift_userA_2026-11-12'))
  );

  // 10.2 Salvamento em lote de folgas no calendario mensal + historico + notificacao
  const batch = writeBatch(dbA);
  batch.set(doc(dbA, 'couples', 'couple_dayoff', 'calendar_events', 'shift_userA_2026-11-12'), {
    id: 'shift_userA_2026-11-12',
    coupleId: 'couple_dayoff',
    ownerUid: 'userA',
    title: 'Folga • Ana (2026-11-12)',
    notes: '||OSW4:{"memberUid":"userA","shiftType":"dayOff","sourceType":"calendar_dayoff"}',
    eventType: 'work_shift',
    eventDate: ts,
    visibility: 'shared',
    createdBy: 'userA',
    createdAt: ts,
    updatedBy: 'userA',
    updatedAt: ts,
  });
  batch.set(doc(dbA, 'couples', 'couple_dayoff', 'calendar_events', 'dofh_1'), {
    id: 'dofh_1',
    coupleId: 'couple_dayoff',
    ownerUid: 'userA',
    title: 'Folgas (2026-11) • Ana',
    notes: 'Ana: +1 folga\n||OSDH5:{"memberUid":"userA","added":["2026-11-12"]}',
    eventType: 'dayoff_history',
    eventDate: ts,
    visibility: 'shared',
    createdBy: 'userA',
    createdAt: ts,
    updatedBy: 'userA',
    updatedAt: ts,
  });
  await assertSucceeds(batch.commit());

  // Parceiro B lê em tempo real; terceiro C continua bloqueado
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_dayoff', 'calendar_events', 'shift_userA_2026-11-12'))
  );
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_dayoff', 'calendar_events', 'dofh_1'))
  );
});

// ============================================================================
// SUITE 11: AVALIACAO POS-ENCONTRO ("COMO FOI NOSSO ENCONTRO?"), TOKENS FCM E NOTIFICACOES
// ============================================================================
test('Suite 11: Avaliacoes independentes e sigilosas antes do envio mutuo, FCM tokens exclusivos e notificacoes seguras', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    const ts = nowTs();
    await setDoc(doc(adminDb, 'couples', 'couple_eval'), {
      coupleId: 'couple_eval',
      name: 'Casal Avaliacao',
      ownerUid: 'userA',
      partnerUid: 'userB',
      memberUids: ['userA', 'userB'],
      activeInviteCode: null,
      status: 'complete',
      nextJointDayOff: null,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userB',
      updatedAt: ts,
    });
  });

  const dbA = testEnv.authenticatedContext('userA', { email: 'userA@ourspace.app' }).firestore();
  const dbB = testEnv.authenticatedContext('userB', { email: 'userB@ourspace.app' }).firestore();
  const dbC = testEnv.authenticatedContext('userC', { email: 'userC@ourspace.app' }).firestore();
  const ts = nowTs();

  // 11.1 Tokens FCM: somente o proprio usuario grava e le seus tokens
  await assertSucceeds(
    setDoc(doc(dbA, 'users', 'userA', 'fcm_tokens', 'tok_a1'), {
      userId: 'userA',
      token: 'fcm_token_a_123',
      updatedAt: ts,
    })
  );
  await assertFails(
    getDoc(doc(dbB, 'users', 'userA', 'fcm_tokens', 'tok_a1'))
  );
  await assertFails(
    setDoc(doc(dbB, 'users', 'userA', 'fcm_tokens', 'tok_forged'), {
      userId: 'userA',
      token: 'forged',
      updatedAt: ts,
    })
  );

  // 11.2 Subcoleção encounter_evaluations: A responde individual_transparent -> B NÃO consegue ler antes de enviar a sua!
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_eval', 'encounter_evaluations', 'enc1_userA'), {
      id: 'enc1_userA',
      coupleId: 'couple_eval',
      ownerUid: 'userA',
      encounterKey: 'enc1',
      authorUid: 'userA',
      rating: 5,
      whatLikedMost: 'Jantar incrível',
      visibility: 'individual_transparent',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  // B tentando ler a resposta de A ANTES de enviar a própria -> BLOQUEADO!
  await assertFails(
    getDoc(doc(dbB, 'couples', 'couple_eval', 'encounter_evaluations', 'enc1_userA'))
  );

  // B tentando falsificar avaliação como se fosse A -> BLOQUEADO!
  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_eval', 'encounter_evaluations', 'enc1_userA'), {
      rating: 1,
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );

  // B envia sua própria avaliação independente -> Agora AMBOS podem ler um do outro, mas NINGUÉM altera a do outro!
  await assertSucceeds(
    setDoc(doc(dbB, 'couples', 'couple_eval', 'encounter_evaluations', 'enc1_userB'), {
      id: 'enc1_userB',
      coupleId: 'couple_eval',
      ownerUid: 'userB',
      encounterKey: 'enc1',
      authorUid: 'userB',
      rating: 4,
      whatLikedMost: 'Conversa leve',
      visibility: 'individual_transparent',
      createdBy: 'userB',
      createdAt: ts,
      updatedBy: 'userB',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_eval', 'encounter_evaluations', 'enc1_userA'))
  );
  await assertSucceeds(
    getDoc(doc(dbA, 'couples', 'couple_eval', 'encounter_evaluations', 'enc1_userB'))
  );
  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_eval', 'encounter_evaluations', 'enc1_userA'), {
      rating: 2,
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_eval', 'encounter_evaluations', 'enc1_userA'))
  );

  // 11.3 Notificações push na subcoleção notification_requests
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_eval', 'notification_requests', 'nr_1'), {
      id: 'nr_1',
      coupleId: 'couple_eval',
      ownerUid: 'userA',
      title: 'Como foi nosso encontro?',
      body: 'O encontro terminou!',
      visibility: 'shared',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertFails(
    setDoc(doc(dbC, 'couples', 'couple_eval', 'notification_requests', 'nr_intruder'), {
      id: 'nr_intruder',
      coupleId: 'couple_eval',
      ownerUid: 'userC',
      title: 'Spam',
      body: 'Intruder',
      visibility: 'shared',
      createdBy: 'userC',
      createdAt: ts,
      updatedBy: 'userC',
      updatedAt: ts,
    })
  );

  // 11.4 Fluxo transacional real em calendar_events (evalreq_ + evalresp_ Spark/unlock)
  const reqId = 'evalreq_evt1_2026-11-10';
  const respAId = 'evalresp_evt1_2026-11-10_userA';
  const respBId = 'evalresp_evt1_2026-11-10_userB';
  const reqRefA = doc(dbA, 'couples', 'couple_eval', 'calendar_events', reqId);
  const respRefA = doc(dbA, 'couples', 'couple_eval', 'calendar_events', respAId);
  const reqRefB = doc(dbB, 'couples', 'couple_eval', 'calendar_events', reqId);
  const respRefB = doc(dbB, 'couples', 'couple_eval', 'calendar_events', respBId);

  // A cria evalreq + sua evalresp privada dentro de runTransaction
  await assertSucceeds(
    runTransaction(dbA, async (tx) => {
      const reqSnap = await tx.get(reqRefA);
      const respSnap = await tx.get(respRefA);
      assert.equal(reqSnap.exists(), false);
      assert.equal(respSnap.exists(), false);
      tx.set(reqRefA, {
        id: reqId,
        coupleId: 'couple_eval',
        ownerUid: 'userA',
        title: 'Avaliar: Jantar',
        notes: 'Jantar\n||OSEQ5:{"subs":["userA"],"parts":["userA","userB"]}',
        eventType: 'encounter_eval_req',
        eventDate: ts,
        visibility: 'shared',
        createdBy: 'userA',
        createdAt: ts,
        updatedBy: 'userA',
        updatedAt: ts,
      });
      tx.set(respRefA, {
        id: respAId,
        coupleId: 'couple_eval',
        ownerUid: 'userA',
        title: 'Avaliação • Ana (5★)',
        notes: 'Amei\n||OSER5:{"authorUid":"userA","rating":5}',
        eventType: 'encounter_eval_resp',
        eventDate: ts,
        visibility: 'private',
        createdBy: 'userA',
        createdAt: ts,
        updatedBy: 'userA',
        updatedAt: ts,
      });
    })
  );

  // B lê evalreq compartilhado, mas continua impedido de ler evalresp privado de A
  await assertSucceeds(getDoc(reqRefB));
  await assertFails(
    getDoc(doc(dbB, 'couples', 'couple_eval', 'calendar_events', respAId))
  );

  // B envia sua resposta em runTransaction atualizando evalreq e criando evalresp individual_transparent
  await assertSucceeds(
    runTransaction(dbB, async (tx) => {
      const reqSnap = await tx.get(reqRefB);
      const respSnap = await tx.get(respRefB);
      assert.equal(reqSnap.exists(), true);
      assert.equal(respSnap.exists(), false);
      tx.update(reqRefB, {
        title: 'Avaliar: Jantar',
        notes: 'Jantar\n||OSEQ5:{"subs":["userA","userB"],"parts":["userA","userB"]}',
        eventType: 'encounter_eval_req',
        eventDate: ts,
        visibility: 'shared',
        updatedBy: 'userB',
        updatedAt: nowTs(),
      });
      tx.set(respRefB, {
        id: respBId,
        coupleId: 'couple_eval',
        ownerUid: 'userB',
        title: 'Avaliação • Bruno (4★)',
        notes: 'Muito bom\n||OSER5:{"authorUid":"userB","rating":4}',
        eventType: 'encounter_eval_resp',
        eventDate: ts,
        visibility: 'individual_transparent',
        createdBy: 'userB',
        createdAt: ts,
        updatedBy: 'userB',
        updatedAt: ts,
      });
    })
  );

  // No plano Spark, A destranca sua própria evalresp (private -> individual_transparent) e B passa a ler;
  // B continua bloqueado de editar ou excluir a resposta de A.
  await assertSucceeds(
    updateDoc(respRefA, {
      title: 'Avaliação • Ana (5★)',
      notes: 'Amei\n||OSER5:{"authorUid":"userA","rating":5}',
      eventType: 'encounter_eval_resp',
      eventDate: ts,
      visibility: 'individual_transparent',
      updatedBy: 'userA',
      updatedAt: nowTs(),
    })
  );
  await assertSucceeds(
    getDoc(doc(dbB, 'couples', 'couple_eval', 'calendar_events', respAId))
  );
  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_eval', 'calendar_events', respAId), {
      notes: 'Adulterado',
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );
});

// ============================================================================
// SUITE 12: OUR AI — CHATS INDIVIDUAL E COMPARTILHADO + RESUMOS (FASE 2)
// ============================================================================
test('Suite 12: OUR AI — Isolamento total do chat individual, chat compartilhado do casal e imutabilidade do historico', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    const ts = nowTs();
    await setDoc(doc(adminDb, 'couples', 'couple_ai'), {
      coupleId: 'couple_ai',
      name: 'Casal OUR AI',
      ownerUid: 'userA',
      partnerUid: 'userB',
      memberUids: ['userA', 'userB'],
      activeInviteCode: null,
      status: 'complete',
      nextJointDayOff: null,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userB',
      updatedAt: ts,
    });
  });

  const dbA = testEnv.authenticatedContext('userA', { email: 'userA@ourspace.app' }).firestore();
  const dbB = testEnv.authenticatedContext('userB', { email: 'userB@ourspace.app' }).firestore();
  const dbC = testEnv.authenticatedContext('userC', { email: 'userC@ourspace.app' }).firestore();
  const ts = nowTs();

  // 12.1 Chat Individual: userA cria mensagem privada; userB e userC não leem, não listam nem modificam
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_ai', 'ai_private_messages', 'priv_m1'), {
      id: 'priv_m1',
      coupleId: 'couple_ai',
      ownerUid: 'userA',
      visibility: 'private',
      threadKind: 'individual',
      senderUid: 'userA',
      senderRole: 'partner_pink',
      senderName: 'Ana',
      text: 'Quero organizar uma surpresa de aniversário sem ele ver.',
      replyToMessageId: null,
      attachmentJson: null,
      pendingActionJson: '{"tool":"propose_planning_event"}',
      actionStatus: 'pending',
      tokenUsageJson: '{"input":120,"output":45}',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  // Dono lista suas próprias mensagens privadas
  await assertSucceeds(
    getDocs(
      query(
        collection(dbA, 'couples', 'couple_ai', 'ai_private_messages'),
        where('ownerUid', '==', 'userA'),
        where('visibility', '==', 'private')
      )
    )
  );

  // Parceiro B NÃO consegue ler, listar sem filtro, consultar userA ou alterar
  await assertFails(
    getDoc(doc(dbB, 'couples', 'couple_ai', 'ai_private_messages', 'priv_m1'))
  );
  await assertFails(
    getDocs(collection(dbB, 'couples', 'couple_ai', 'ai_private_messages'))
  );
  await assertFails(
    getDocs(
      query(
        collection(dbB, 'couples', 'couple_ai', 'ai_private_messages'),
        where('ownerUid', '==', 'userA'),
        where('visibility', '==', 'private')
      )
    )
  );
  await assertFails(
    deleteDoc(doc(dbB, 'couples', 'couple_ai', 'ai_private_messages', 'priv_m1'))
  );

  // Bloqueia tentativa de criar mensagem em ai_private_messages com visibility='shared'
  await assertFails(
    setDoc(doc(dbA, 'couples', 'couple_ai', 'ai_private_messages', 'priv_bad_vis'), {
      id: 'priv_bad_vis',
      coupleId: 'couple_ai',
      ownerUid: 'userA',
      visibility: 'shared',
      threadKind: 'individual',
      senderUid: 'userA',
      senderRole: 'partner_pink',
      senderName: 'Ana',
      text: 'Tentativa inválida',
      replyToMessageId: null,
      attachmentJson: null,
      pendingActionJson: null,
      actionStatus: null,
      tokenUsageJson: null,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  // Dono pode apenas atualizar actionStatus/pendingActionJson, mas não reescrever texto histórico
  await assertSucceeds(
    updateDoc(doc(dbA, 'couples', 'couple_ai', 'ai_private_messages', 'priv_m1'), {
      actionStatus: 'confirmed',
      updatedBy: 'userA',
      updatedAt: nowTs(),
    })
  );
  await assertFails(
    updateDoc(doc(dbA, 'couples', 'couple_ai', 'ai_private_messages', 'priv_m1'), {
      text: 'Texto adulterado',
      updatedBy: 'userA',
      updatedAt: nowTs(),
    })
  );

  // 12.2 Chat Compartilhado: userA e userB conversam e confirmam ações; userC bloqueado; texto histórico imutável
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_ai', 'ai_shared_messages', 'sh_m1'), {
      id: 'sh_m1',
      coupleId: 'couple_ai',
      ownerUid: 'userA',
      visibility: 'shared',
      threadKind: 'shared',
      senderUid: 'our_ai',
      senderRole: 'assistant',
      senderName: 'OUR AI',
      aiRequested: true,
      text: 'Encontrei folga em comum neste domingo! Deseja agendar o encontro?',
      replyToMessageId: null,
      attachmentJson: null,
      pendingActionJson: '{"tool":"propose_planning_event","status":"pending"}',
      actionStatus: 'pending',
      tokenUsageJson: '{"input":320,"output":88}',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    getDocs(
      query(
        collection(dbB, 'couples', 'couple_ai', 'ai_shared_messages'),
        where('visibility', '==', 'shared')
      )
    )
  );
  await assertSucceeds(
    updateDoc(doc(dbB, 'couples', 'couple_ai', 'ai_shared_messages', 'sh_m1'), {
      actionStatus: 'confirmed',
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );
  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_ai', 'ai_shared_messages', 'sh_m1'), {
      tokenUsageJson: '{"input":0,"output":0}',
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_ai', 'ai_shared_messages', 'sh_m1'))
  );

  // 12.3 Resumos de thread: private_userA isolado vs shared compartilhado
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_ai', 'ai_thread_summaries', 'private_userA'), {
      id: 'private_userA',
      coupleId: 'couple_ai',
      ownerUid: 'userA',
      visibility: 'private',
      threadKind: 'individual',
      summaryText: 'Ana planeja presente surpresa em novembro.',
      coveredMessageCount: 10,
      lastMessageCreatedAt: ts,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertFails(
    getDoc(doc(dbB, 'couples', 'couple_ai', 'ai_thread_summaries', 'private_userA'))
  );
  await assertSucceeds(
    setDoc(doc(dbB, 'couples', 'couple_ai', 'ai_thread_summaries', 'shared'), {
      id: 'shared',
      coupleId: 'couple_ai',
      ownerUid: 'userB',
      visibility: 'shared',
      threadKind: 'shared',
      summaryText: 'Casal definiu orçamento mensal de lazer.',
      coveredMessageCount: 15,
      lastMessageCreatedAt: ts,
      createdBy: 'userB',
      createdAt: ts,
      updatedBy: 'userB',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    getDoc(doc(dbA, 'couples', 'couple_ai', 'ai_thread_summaries', 'shared'))
  );
});

// ============================================================================
// SUITE 13: OUR AI — MEMORIAS INDIVIDUAIS/COMPARTILHADAS E USO MENSAL (FASE 2)
// ============================================================================
test('Suite 13: OUR AI — Segregacao das 3 memorias (anti-contaminacao) e contabilizacao monotonica de tokens/custos', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    const ts = nowTs();
    await setDoc(doc(adminDb, 'couples', 'couple_mem'), {
      coupleId: 'couple_mem',
      name: 'Casal Memorias',
      ownerUid: 'userA',
      partnerUid: 'userB',
      memberUids: ['userA', 'userB'],
      activeInviteCode: null,
      status: 'complete',
      nextJointDayOff: null,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userB',
      updatedAt: ts,
    });
  });

  const dbA = testEnv.authenticatedContext('userA', { email: 'userA@ourspace.app' }).firestore();
  const dbB = testEnv.authenticatedContext('userB', { email: 'userB@ourspace.app' }).firestore();
  const dbC = testEnv.authenticatedContext('userC', { email: 'userC@ourspace.app' }).firestore();
  const ts = nowTs();

  // 13.1 Memória privada: apenas do dono e obrigatoriamente vinda de conversa individual
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_mem', 'ai_memories_private', 'mem_a1'), {
      id: 'mem_a1',
      coupleId: 'couple_mem',
      ownerUid: 'userA',
      visibility: 'private',
      category: 'preference',
      content: 'Prefiro guardar 20% extras antes de sugerir presentes caros.',
      sourceThreadKind: 'individual',
      isPinned: true,
      confidence: 0.95,
      lastUsedAt: ts,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertFails(
    getDoc(doc(dbB, 'couples', 'couple_mem', 'ai_memories_private', 'mem_a1'))
  );
  await assertFails(
    getDocs(collection(dbB, 'couples', 'couple_mem', 'ai_memories_private'))
  );
  await assertFails(
    setDoc(doc(dbA, 'couples', 'couple_mem', 'ai_memories_private', 'mem_bad_src'), {
      id: 'mem_bad_src',
      coupleId: 'couple_mem',
      ownerUid: 'userA',
      visibility: 'private',
      category: 'routine',
      content: 'Origem compartilhada não deve gravar como privada.',
      sourceThreadKind: 'shared',
      isPinned: false,
      confidence: 0.8,
      lastUsedAt: ts,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  // 13.2 Memória compartilhada do casal: ambos podem editar/corrigir; terceiros bloqueados; limite 280 chars
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_mem', 'ai_memories_shared', 'mem_sh1'), {
      id: 'mem_sh1',
      coupleId: 'couple_mem',
      ownerUid: 'userA',
      visibility: 'shared',
      category: 'routine',
      content: 'Preferimos passeios tranquilos e cafés especiais nas folgas.',
      sourceThreadKind: 'shared',
      isPinned: true,
      confidence: 0.9,
      lastUsedAt: ts,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    updateDoc(doc(dbB, 'couples', 'couple_mem', 'ai_memories_shared', 'mem_sh1'), {
      content: 'Preferimos passeios tranquilos, praia e cafés especiais nas folgas.',
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );
  await assertFails(
    getDoc(doc(dbC, 'couples', 'couple_mem', 'ai_memories_shared', 'mem_sh1'))
  );
  await assertFails(
    setDoc(doc(dbA, 'couples', 'couple_mem', 'ai_memories_shared', 'mem_too_long'), {
      id: 'mem_too_long',
      coupleId: 'couple_mem',
      ownerUid: 'userA',
      visibility: 'shared',
      category: 'routine',
      content: 'A'.repeat(281),
      sourceThreadKind: 'shared',
      isPinned: false,
      confidence: 0.5,
      lastUsedAt: ts,
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );

  // 13.3 Contabilização mensal: monotônica (não reduzível) e não deletável
  await assertSucceeds(
    setDoc(doc(dbA, 'couples', 'couple_mem', 'ai_usage_monthly', '2026-11'), {
      id: '2026-11',
      coupleId: 'couple_mem',
      ownerUid: 'userA',
      visibility: 'shared',
      monthKey: '2026-11',
      requestCount: 1,
      inputTokens: 4000,
      cachedInputTokens: 1200,
      outputTokens: 600,
      reasoningTokens: 120,
      estimatedCostUsd: 0.000592,
      estimatedCostBrl: 0.0033,
      byMemberJson: '{"userA":1}',
      lastModelUsed: 'gpt-6-luna',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
  await assertSucceeds(
    updateDoc(doc(dbB, 'couples', 'couple_mem', 'ai_usage_monthly', '2026-11'), {
      requestCount: 2,
      inputTokens: 7800,
      cachedInputTokens: 2800,
      outputTokens: 1100,
      reasoningTokens: 200,
      estimatedCostUsd: 0.0012,
      estimatedCostBrl: 0.0067,
      byMemberJson: '{"userA":1,"userB":1}',
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );
  // Bloqueia tentativa de reduzir ou zerar contadores e deletar uso
  await assertFails(
    updateDoc(doc(dbB, 'couples', 'couple_mem', 'ai_usage_monthly', '2026-11'), {
      requestCount: 0,
      updatedBy: 'userB',
      updatedAt: nowTs(),
    })
  );
  await assertFails(
    deleteDoc(doc(dbA, 'couples', 'couple_mem', 'ai_usage_monthly', '2026-11'))
  );
  await assertFails(
    setDoc(doc(dbA, 'couples', 'couple_mem', 'ai_usage_monthly', 'bad_month'), {
      id: 'bad_month',
      coupleId: 'couple_mem',
      ownerUid: 'userA',
      visibility: 'shared',
      monthKey: 'bad_month',
      requestCount: 1,
      inputTokens: 10,
      cachedInputTokens: 0,
      outputTokens: 10,
      reasoningTokens: 0,
      estimatedCostUsd: 0.0001,
      estimatedCostBrl: 0.0005,
      byMemberJson: '{}',
      lastModelUsed: 'gpt-6-luna',
      createdBy: 'userA',
      createdAt: ts,
      updatedBy: 'userA',
      updatedAt: ts,
    })
  );
});
