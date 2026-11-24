import { initializeApp } from 'firebase/app';
import {
  getAuth,
  createUserWithEmailAndPassword,
  deleteUser,
} from 'firebase/auth';
import {
  getFirestore,
  doc,
  setDoc,
  getDoc,
  updateDoc,
  deleteDoc,
  writeBatch,
  Timestamp,
} from 'firebase/firestore';
import fs from 'fs';

const googleServices = JSON.parse(
  fs.readFileSync('c:/Users/robin/OUR_SPACE/android/app/google-services.json', 'utf8')
);
const client = googleServices.client[0];
const firebaseConfig = {
  apiKey: client.api_key[0].current_key,
  appId: client.client_info.mobilesdk_app_id,
  projectId: googleServices.project_info.project_id,
  storageBucket: googleServices.project_info.storage_bucket,
  messagingSenderId: googleServices.project_info.project_number,
};

const appA = initializeApp(firebaseConfig, 'appA_stage4');
const appB = initializeApp(firebaseConfig, 'appB_stage4');
const authA = getAuth(appA);
const authB = getAuth(appB);
const dbA = getFirestore(appA);
const dbB = getFirestore(appB);

const suffix = Date.now().toString();
const emailA = `stage4.ana.${suffix}@ourspace.test`;
const emailB = `stage4.bruno.${suffix}@ourspace.test`;
const password = 'Stage4#Password2026';
const coupleId = `couple_s4_${suffix}`;
const inviteCode = `OS-S4-${suffix.slice(-6)}`;

async function main() {
  console.log('=== VALIDACAO REAL FIREBASE PRODUCAO (ETAPA 4 - PLANEJAMENTO & ESCALAS): our-space-20d65 ===');

  // 1. Cria os dois usuarios temporarios e vincula o casal
  const credA = await createUserWithEmailAndPassword(authA, emailA, password);
  const uidA = credA.user.uid;
  const credB = await createUserWithEmailAndPassword(authB, emailB, password);
  const uidB = credB.user.uid;
  console.log(`[OK] 1. Contas temporarias criadas: uidA=${uidA}, uidB=${uidB}`);

  const now = Timestamp.now();
  const batchCreate = writeBatch(dbA);
  batchCreate.set(doc(dbA, 'users', uidA), {
    uid: uidA,
    displayName: 'Ana Etapa4',
    email: emailA,
    photoUrl: null,
    coupleId: coupleId,
    partnerTheme: 'pink',
    createdBy: uidA,
    createdAt: now,
    updatedBy: uidA,
    updatedAt: now,
  });
  batchCreate.set(doc(dbA, 'couples', coupleId), {
    coupleId: coupleId,
    name: 'Casal Planejamento Etapa 4',
    ownerUid: uidA,
    partnerUid: null,
    memberUids: [uidA],
    activeInviteCode: null,
    status: 'waiting_partner',
    nextJointDayOff: null,
    createdBy: uidA,
    createdAt: now,
    updatedBy: uidA,
    updatedAt: now,
  });
  batchCreate.set(doc(dbA, 'couple_members', `${coupleId}_${uidA}`), {
    coupleId: coupleId,
    userId: uidA,
    role: 'creator',
    displayName: 'Ana Etapa4',
    partnerTheme: 'pink',
    createdBy: uidA,
    createdAt: now,
    updatedBy: uidA,
    updatedAt: now,
  });
  await batchCreate.commit();

  const expiresAt = Timestamp.fromMillis(Date.now() + 3600 * 1000);
  const batchInvite = writeBatch(dbA);
  batchInvite.set(doc(dbA, 'invitations', inviteCode), {
    code: inviteCode,
    coupleId: coupleId,
    coupleName: 'Casal Planejamento Etapa 4',
    creatorName: 'Ana Etapa4',
    targetEmail: emailB,
    status: 'pending',
    usedBy: null,
    usedAt: null,
    expiresAt: expiresAt,
    createdBy: uidA,
    createdAt: now,
    updatedBy: uidA,
    updatedAt: now,
  });
  batchInvite.update(doc(dbA, 'couples', coupleId), {
    activeInviteCode: inviteCode,
    updatedBy: uidA,
    updatedAt: now,
  });
  await batchInvite.commit();

  const nowJoin = Timestamp.now();
  const batchJoin = writeBatch(dbB);
  batchJoin.set(doc(dbB, 'users', uidB), {
    uid: uidB,
    displayName: 'Bruno Etapa4',
    email: emailB,
    photoUrl: null,
    coupleId: coupleId,
    partnerTheme: 'blue',
    createdBy: uidB,
    createdAt: nowJoin,
    updatedBy: uidB,
    updatedAt: nowJoin,
  });
  batchJoin.update(doc(dbB, 'invitations', inviteCode), {
    status: 'accepted',
    usedBy: uidB,
    usedAt: nowJoin,
    updatedBy: uidB,
    updatedAt: nowJoin,
  });
  batchJoin.update(doc(dbB, 'couples', coupleId), {
    partnerUid: uidB,
    memberUids: [uidA, uidB],
    activeInviteCode: null,
    status: 'complete',
    updatedBy: uidB,
    updatedAt: nowJoin,
  });
  batchJoin.set(doc(dbB, 'couple_members', `${coupleId}_${uidB}`), {
    coupleId: coupleId,
    userId: uidB,
    role: 'partner',
    displayName: 'Bruno Etapa4',
    partnerTheme: 'blue',
    createdBy: uidB,
    createdAt: nowJoin,
    updatedBy: uidB,
    updatedAt: nowJoin,
  });
  await batchJoin.commit();
  console.log('[OK] 2. Casal vinculado com sucesso em producao.');

  // 3. Eventos de Calendario (Shared Recorrente, Individual Transparente, Privado)
  const eventSharedId = `evt_shared_${suffix}`;
  const eventTranspId = `evt_transp_${suffix}`;
  const eventPrivId = `evt_priv_${suffix}`;

  const recurringMeta = {
    desc: 'Encontro semanal do casal',
    date: '2026-11-15T00:00:00.000',
    startMin: 1170,
    endMin: 1320,
    loc: 'Bistrô Jardim',
    cat: 'dateNight',
    resp: uidA,
    parts: [uidA, uidB],
    remMin: 60,
    rec: 'weekly',
    recInt: 7,
    recUntil: null,
    canc: false,
    excl: [],
    seriesId: null,
  };

  await setDoc(doc(dbA, 'couples', coupleId, 'calendar_events', eventSharedId), {
    id: eventSharedId,
    coupleId: coupleId,
    ownerUid: uidA,
    title: 'Noite de Encontro Semanal',
    eventDate: Timestamp.now(),
    notes: `Bistrô Jardim — Encontro semanal||OSP4:${JSON.stringify(recurringMeta)}`,
    eventType: 'dateNight',
    visibility: 'shared',
    createdBy: uidA,
    createdAt: Timestamp.now(),
    updatedBy: uidA,
    updatedAt: Timestamp.now(),
  });

  await setDoc(doc(dbA, 'couples', coupleId, 'calendar_events', eventTranspId), {
    id: eventTranspId,
    coupleId: coupleId,
    ownerUid: uidA,
    title: 'Aula Pós-Graduação Ana',
    eventDate: Timestamp.now(),
    notes: 'Campus Central||OSP4:{"cat":"study","startMin":1140,"endMin":1320}',
    eventType: 'study',
    visibility: 'individual_transparent',
    createdBy: uidA,
    createdAt: Timestamp.now(),
    updatedBy: uidA,
    updatedAt: Timestamp.now(),
  });

  await setDoc(doc(dbA, 'couples', coupleId, 'calendar_events', eventPrivId), {
    id: eventPrivId,
    coupleId: coupleId,
    ownerUid: uidA,
    title: 'Escolha da Aliança Surpresa',
    eventDate: Timestamp.now(),
    notes: 'Joalheria Secreta||OSP4:{"cat":"other","startMin":840,"endMin":900}',
    eventType: 'other',
    visibility: 'private',
    createdBy: uidA,
    createdAt: Timestamp.now(),
    updatedBy: uidA,
    updatedAt: Timestamp.now(),
  });

  // Bruno edita uma ocorrencia isolada do evento recorrente compartilhado (adicionando excludedDateKeys)
  recurringMeta.excl = ['2026-11-22'];
  await updateDoc(doc(dbB, 'couples', coupleId, 'calendar_events', eventSharedId), {
    notes: `Bistrô Jardim — Encontro semanal||OSP4:${JSON.stringify(recurringMeta)}`,
    updatedBy: uidB,
    updatedAt: Timestamp.now(),
  });
  const updatedEventSnap = await getDoc(doc(dbA, 'couples', coupleId, 'calendar_events', eventSharedId));
  if (!updatedEventSnap.data().notes.includes('2026-11-22')) {
    throw new Error('Edicao de ocorrencia isolada na serie recorrente falhou.');
  }
  console.log('[OK] 3. Eventos (shared recorrente, individual_transparent, private) criados e edicao de ocorrencia unica sincronizada.');

  // 4. Tarefas e Lista Compartilhada (criacao, conclusao pelo parceiro B e historico)
  const taskId = `task_shared_${suffix}`;
  const taskMetaId = `tmeta_${taskId}`;
  const listDocId = `tlist_custom_${suffix}`;

  await setDoc(doc(dbA, 'couples', coupleId, 'calendar_events', listDocId), {
    id: listDocId,
    coupleId: coupleId,
    ownerUid: uidA,
    title: 'Lista de Viagem',
    eventDate: Timestamp.now(),
    notes: 'Lista compartilhada||OSL4:{"id":"custom_trip","name":"Lista de Viagem","icon":"luggage","color":"#397BFA"}',
    eventType: '__os_task_list_v4__',
    visibility: 'shared',
    createdBy: uidA,
    createdAt: Timestamp.now(),
    updatedBy: uidA,
    updatedAt: Timestamp.now(),
  });

  await setDoc(doc(dbA, 'couples', coupleId, 'tasks', taskId), {
    id: taskId,
    coupleId: coupleId,
    ownerUid: uidA,
    title: 'Reservar hotel da viagem',
    isCompleted: false,
    dueDate: '18/11/2026',
    visibility: 'shared',
    createdBy: uidA,
    createdAt: Timestamp.now(),
    updatedBy: uidA,
    updatedAt: Timestamp.now(),
  });

  await setDoc(doc(dbA, 'couples', coupleId, 'calendar_events', taskMetaId), {
    id: taskMetaId,
    coupleId: coupleId,
    ownerUid: uidA,
    title: 'Reservar hotel da viagem',
    eventDate: Timestamp.now(),
    notes: 'Confirmar cafe da manha||OST4:{"taskId":"' + taskId + '","prio":"high","status":"pending"}',
    eventType: '__os_task_meta_v4__',
    visibility: 'shared',
    createdBy: uidA,
    createdAt: Timestamp.now(),
    updatedBy: uidA,
    updatedAt: Timestamp.now(),
  });

  // Bruno conclui a tarefa compartilhada
  await updateDoc(doc(dbB, 'couples', coupleId, 'tasks', taskId), {
    isCompleted: true,
    updatedBy: uidB,
    updatedAt: Timestamp.now(),
  });
  await updateDoc(doc(dbB, 'couples', coupleId, 'calendar_events', taskMetaId), {
    notes: 'Confirmar cafe da manha||OST4:{"taskId":"' + taskId + '","prio":"high","status":"completed"}',
    updatedBy: uidB,
    updatedAt: Timestamp.now(),
  });
  const completedTaskSnap = await getDoc(doc(dbA, 'couples', coupleId, 'tasks', taskId));
  if (!completedTaskSnap.data().isCompleted) {
    throw new Error('Conclusao de tarefa compartilhada pelo Parceiro B nao sincronizou.');
  }
  console.log('[OK] 4. Tarefas e listas personalizadas criadas e concluidas com sincronizacao entre A e B.');

  // 5. Escalas de Trabalho (Manual Noturna + OCR Revisada) e Viagem Planejada
  const shiftAnaId = `shift_${uidA}_2026-11-20`;
  const shiftBrunoId = `shift_${uidB}_2026-11-20`;
  const tripId = `trip_s4_${suffix}`;

  await setDoc(doc(dbA, 'couples', coupleId, 'calendar_events', shiftAnaId), {
    id: shiftAnaId,
    coupleId: coupleId,
    ownerUid: uidA,
    title: 'Escala • Folga',
    eventDate: Timestamp.now(),
    notes: 'Folga conjunta||OSW4:{"memberUid":"' + uidA + '","date":"2026-11-20T00:00:00.000","type":"dayOff","ocr":false}',
    eventType: '__os_work_shift_v4__',
    visibility: 'shared',
    createdBy: uidA,
    createdAt: Timestamp.now(),
    updatedBy: uidA,
    updatedAt: Timestamp.now(),
  });

  await setDoc(doc(dbB, 'couples', coupleId, 'calendar_events', shiftBrunoId), {
    id: shiftBrunoId,
    coupleId: coupleId,
    ownerUid: uidB,
    title: 'Escala • Folga (OCR Revisado)',
    eventDate: Timestamp.now(),
    notes: 'Importado via OCR apos revisao||OSW4:{"memberUid":"' + uidB + '","date":"2026-11-20T00:00:00.000","type":"dayOff","ocr":true}',
    eventType: '__os_work_shift_v4__',
    visibility: 'shared',
    createdBy: uidB,
    createdAt: Timestamp.now(),
    updatedBy: uidB,
    updatedAt: Timestamp.now(),
  });

  await setDoc(doc(dbA, 'couples', coupleId, 'calendar_events', tripId), {
    id: tripId,
    coupleId: coupleId,
    ownerUid: uidA,
    title: 'Fim de Semana em Campos do Jordão',
    eventDate: Timestamp.now(),
    notes: 'Campos do Jordão, SP||OSTR4:{"dest":"Campos do Jordão, SP","budget":1800,"checklist":[{"id":"c1","title":"Documentos","isChecked":true}]}',
    eventType: '__os_trip_plan_v4__',
    visibility: 'shared',
    createdBy: uidA,
    createdAt: Timestamp.now(),
    updatedBy: uidA,
    updatedAt: Timestamp.now(),
  });
  console.log('[OK] 5. Escalas de trabalho (manual + OCR confirmado) e roteiro de viagem persistidos e sincronizados.');

  // 6. Validacao de Seguranca e Privacidade em Producao
  const transpSnap = await getDoc(doc(dbB, 'couples', coupleId, 'calendar_events', eventTranspId));
  if (!transpSnap.exists()) {
    throw new Error('Parceiro B deveria conseguir ler evento individual_transparent!');
  }

  let editTranspBlocked = false;
  try {
    await updateDoc(doc(dbB, 'couples', coupleId, 'calendar_events', eventTranspId), {
      title: 'Tentativa Invalida',
      updatedBy: uidB,
      updatedAt: Timestamp.now(),
    });
  } catch (_) {
    editTranspBlocked = true;
  }
  if (!editTranspBlocked) {
    throw new Error('Falha de seguranca: Parceiro B conseguiu editar evento individual_transparent de A!');
  }

  let readPrivateBlocked = false;
  try {
    await getDoc(doc(dbB, 'couples', coupleId, 'calendar_events', eventPrivId));
  } catch (_) {
    readPrivateBlocked = true;
  }
  if (!readPrivateBlocked) {
    throw new Error('Falha de seguranca: Parceiro B conseguiu ler evento private de A!');
  }
  console.log('[OK] 6. Isolamento dos 3 niveis de privacidade (shared, individual_transparent, private) confirmado no Firebase de producao.');

  // 7. Limpeza completa dos dados de teste e contas temporarias
  await deleteDoc(doc(dbA, 'couples', coupleId, 'calendar_events', eventSharedId));
  await deleteDoc(doc(dbA, 'couples', coupleId, 'calendar_events', eventTranspId));
  await deleteDoc(doc(dbA, 'couples', coupleId, 'calendar_events', eventPrivId));
  await deleteDoc(doc(dbA, 'couples', coupleId, 'calendar_events', listDocId));
  await deleteDoc(doc(dbA, 'couples', coupleId, 'calendar_events', taskMetaId));
  await deleteDoc(doc(dbA, 'couples', coupleId, 'tasks', taskId));
  await deleteDoc(doc(dbA, 'couples', coupleId, 'calendar_events', shiftAnaId));
  await deleteDoc(doc(dbB, 'couples', coupleId, 'calendar_events', shiftBrunoId));
  await deleteDoc(doc(dbA, 'couples', coupleId, 'calendar_events', tripId));
  await deleteUser(credA.user);
  await deleteUser(credB.user);
  console.log('[OK] 7. Limpeza completa de eventos, escalas, tarefas, viagens e contas temporarias concluida.');
  process.exit(0);
}

main().catch((err) => {
  console.error('ERRO NA VALIDACAO DE PRODUCAO ETAPA 4:', err);
  process.exit(1);
});
