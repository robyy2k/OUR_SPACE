const { onSchedule } = require('firebase-functions/v2/scheduler');
const { onDocumentWritten } = require('firebase-functions/v2/firestore');
const admin = require('firebase-admin');

admin.initializeApp();
const db = admin.firestore();
const messaging = admin.messaging();

const EVENT_MARKER = '||OSP4:';
const EVAL_REQ_MARKER = '||OSEQ5:';
const EVAL_RESP_MARKER = '||OSER5:';
const NOTIF_MARKER = '||OSN5:';

function parseMetaJson(notes, marker) {
  if (typeof notes !== 'string') return {};
  const idx = notes.indexOf(marker);
  if (idx < 0) return {};
  try {
    return JSON.parse(notes.slice(idx + marker.length).trim()) || {};
  } catch (_) {
    return {};
  }
}

function formatDayKey(date) {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'America/Sao_Paulo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(date);
}

function buildSaoPauloDateTime(dateKey, totalMinutes, addExtraDay = false) {
  const baseMid = new Date(`${dateKey}T00:00:00-03:00`);
  if (addExtraDay) {
    baseMid.setUTCDate(baseMid.getUTCDate() + 1);
  }
  const h = Math.floor(totalMinutes / 60) % 24;
  const m = totalMinutes % 60;
  return new Date(baseMid.getTime() + (h * 60 + m) * 60 * 1000);
}

async function getTokensForUids(uids) {
  const tokens = [];
  for (const uid of uids) {
    if (!uid) continue;
    const snap = await db.collection('users').doc(uid).collection('fcm_tokens').get();
    for (const docSnap of snap.docs) {
      const token = docSnap.get('token');
      if (typeof token === 'string' && token.length > 0) {
        tokens.push({ uid, token, ref: docSnap.ref });
      }
    }
  }
  return tokens;
}

async function sendFcmToUsers(uids, { title, body, data = {} }) {
  const tokenRecords = await getTokensForUids(uids);
  if (tokenRecords.length === 0) return 0;

  const uniqueTokens = [...new Set(tokenRecords.map((r) => r.token))];
  const response = await messaging.sendEachForMulticast({
    tokens: uniqueTokens,
    notification: { title, body },
    data: Object.fromEntries(
      Object.entries(data).map(([k, v]) => [String(k), String(v)])
    ),
    android: {
      priority: 'high',
      notification: {
        channelId: 'our_space_planning_channel',
      },
    },
  });

  // Limpa tokens inválidos/expirados automaticamente
  const invalidTokens = new Set();
  response.responses.forEach((res, idx) => {
    if (!res.success && res.error) {
      const code = res.error.code || '';
      if (
        code.includes('registration-token-not-registered') ||
        code.includes('invalid-registration-token')
      ) {
        invalidTokens.add(uniqueTokens[idx]);
      }
    }
  });
  for (const rec of tokenRecords) {
    if (invalidTokens.has(rec.token)) {
      await rec.ref.delete().catch(() => {});
    }
  }
  return response.successCount;
}

/**
 * Executa a cada 5 minutos no servidor Firebase mesmo com os dois celulares fechados.
 * 1) Identifica encontros compartilhados encerrados -> cria solicitação evalreq_ e envia FCM.
 * 2) Verifica lembretes configurados para parceiros que ainda não avaliaram.
 */
exports.checkEndedEncountersAndNotify = onSchedule(
  {
    schedule: 'every 5 minutes',
    timeZone: 'America/Sao_Paulo',
  },
  async () => {
    const now = new Date();
    const nowTs = admin.firestore.Timestamp.fromDate(now);
    const couplesSnap = await db
      .collection('couples')
      .where('status', '==', 'complete')
      .get();

    for (const coupleDoc of couplesSnap.docs) {
      const coupleId = coupleDoc.id;
      const memberUids = Array.isArray(coupleDoc.get('memberUids'))
        ? coupleDoc.get('memberUids')
        : [];
      if (memberUids.length === 0) continue;

      const eventsCol = db.collection('couples').doc(coupleId).collection('calendar_events');
      const encounterSnap = await eventsCol
        .where('visibility', '==', 'shared')
        .where('eventType', '==', 'Encontro')
        .get();

      for (const evDoc of encounterSnap.docs) {
        if (evDoc.id.startsWith('evalreq_') || evDoc.id.startsWith('evalresp_')) continue;
        const evData = evDoc.data();
        const meta = parseMetaJson(evData.notes, EVENT_MARKER);
        if (meta.canc === true) continue;

        const rawEventDate = evData.eventDate?.toDate ? evData.eventDate.toDate() : null;
        if (!rawEventDate) continue;

        const dateKey = formatDayKey(rawEventDate);
        const startMin = typeof meta.startMin === 'number' ? meta.startMin : 19 * 60;
        const endMin = typeof meta.endMin === 'number' ? meta.endMin : startMin + 120;
        const startDate = buildSaoPauloDateTime(dateKey, startMin, false);
        const endDate = buildSaoPauloDateTime(dateKey, endMin, endMin < startMin);

        const ageHours = (now.getTime() - endDate.getTime()) / (1000 * 60 * 60);
        if (ageHours < 0 || ageHours > 24 * 30) continue;

        const evalReqId = `evalreq_${evDoc.id}_${dateKey}`;
        const evalReqRef = eventsCol.doc(evalReqId);
        const existingReq = await evalReqRef.get();

        if (!existingReq.exists) {
          const payload = {
            eventId: evDoc.id,
            occKey: dateKey,
            title: evData.title || 'Encontro',
            loc: meta.loc || '',
            startIso: startDate.toISOString(),
            endIso: endDate.toISOString(),
            parts: memberUids,
            subs: [],
            remUids: memberUids,
            remHours: 6,
            lastRemIso: null,
            notifIso: now.toISOString(),
          };
          await evalReqRef.set({
            id: evalReqId,
            coupleId,
            ownerUid: evData.ownerUid || memberUids[0],
            title: `Avaliar: ${evData.title || 'Encontro'}`.slice(0, 120),
            notes: `${evData.title || 'Encontro'}${EVAL_REQ_MARKER}${JSON.stringify(payload)}`,
            eventType: 'encounter_eval_req',
            eventDate: nowTs,
            visibility: 'shared',
            createdBy: evData.ownerUid || memberUids[0],
            createdAt: nowTs,
            updatedBy: evData.ownerUid || memberUids[0],
            updatedAt: nowTs,
          });

          await sendFcmToUsers(memberUids, {
            title: 'Como foi nosso encontro?',
            body: `O encontro "${evData.title}" terminou! Conte como você se sentiu.`,
            data: {
              type: 'encounter_eval_request',
              coupleId,
              evalReqId,
              eventId: evDoc.id,
            },
          });
        } else {
          const reqData = existingReq.data();
          const reqMeta = parseMetaJson(reqData.notes, EVAL_REQ_MARKER);
          const subs = Array.isArray(reqMeta.subs) ? reqMeta.subs : [];
          const remUids = Array.isArray(reqMeta.remUids) ? reqMeta.remUids : [];
          const remHours = typeof reqMeta.remHours === 'number' ? reqMeta.remHours : 6;
          const missingUids = memberUids.filter(
            (u) => !subs.includes(u) && remUids.includes(u)
          );
          if (missingUids.length > 0 && reqMeta.subs?.length < 2) {
            const lastRem = reqMeta.lastRemIso ? new Date(reqMeta.lastRemIso) : startDate;
            const elapsedHrs = (now.getTime() - lastRem.getTime()) / (1000 * 60 * 60);
            if (elapsedHrs >= remHours) {
              reqMeta.lastRemIso = now.toISOString();
              await evalReqRef.update({
                notes: `${reqMeta.title || 'Encontro'}${EVAL_REQ_MARKER}${JSON.stringify(reqMeta)}`,
                updatedAt: nowTs,
              });
              await sendFcmToUsers(missingUids, {
                title: 'Lembrete: Como foi nosso encontro?',
                body: `Sua avaliação sobre "${reqMeta.title || 'nosso encontro'}" ainda está pendente.`,
                data: {
                  type: 'encounter_eval_reminder',
                  coupleId,
                  evalReqId,
                },
              });
            }
          }
        }
      }
    }
  }
);

/**
 * Gatilho em tempo real no Firestore quando uma avaliação individual é salva ou
 * quando uma solicitação de notificação é criada.
 */
exports.onCalendarEventArtifactWritten = onDocumentWritten(
  'couples/{coupleId}/calendar_events/{docId}',
  async (event) => {
    const coupleId = event.params.coupleId;
    const docId = event.params.docId;
    const afterSnap = event.data?.after;
    if (!afterSnap || !afterSnap.exists) return;

    const data = afterSnap.data();
    const coupleSnap = await db.collection('couples').doc(coupleId).get();
    const memberUids = Array.isArray(coupleSnap.get('memberUids'))
      ? coupleSnap.get('memberUids')
      : [];

    // Caso 1: Avaliação individual enviada (evalresp_)
    if (docId.startsWith('evalresp_')) {
      const respMeta = parseMetaJson(data.notes, EVAL_RESP_MARKER);
      const authorUid = respMeta.authorUid || data.ownerUid;
      const encounterKey = respMeta.encounterKey;
      if (!encounterKey || !authorUid) return;

      const eventsCol = db.collection('couples').doc(coupleId).collection('calendar_events');
      const reqId = `evalreq_${encounterKey}`;
      const reqRef = eventsCol.doc(reqId);
      const reqSnap = await reqRef.get();
      if (!reqSnap.exists) return;

      const reqData = reqSnap.data();
      const reqMeta = parseMetaJson(reqData.notes, EVAL_REQ_MARKER);
      const subs = new Set(Array.isArray(reqMeta.subs) ? reqMeta.subs : []);
      const wasAdded = !subs.has(authorUid);
      subs.add(authorUid);

      const nowTs = admin.firestore.Timestamp.now();
      if (wasAdded) {
        reqMeta.subs = [...subs];
        await reqRef.update({
          notes: `${reqMeta.title || 'Encontro'}${EVAL_REQ_MARKER}${JSON.stringify(reqMeta)}`,
          updatedAt: nowTs,
        });
      }

      const otherUids = memberUids.filter((u) => u !== authorUid);
      if (subs.size < 2 && wasAdded && otherUids.length > 0) {
        await sendFcmToUsers(otherUids, {
          title: 'Seu par já avaliou o encontro!',
          body: `Envie sua avaliação de "${reqMeta.title || 'Encontro'}" para ver a média e os destaques em comum.`,
          data: {
            type: 'partner_submitted_eval',
            coupleId,
            evalReqId: reqId,
          },
        });
      } else if (subs.size >= 2) {
        // Destranca ambas as respostas seladas no servidor para visualização mútua
        const batch = db.batch();
        for (const uid of memberUids) {
          const rRef = eventsCol.doc(`evalresp_${encounterKey}_${uid}`);
          const rSnap = await rRef.get();
          if (rSnap.exists && rSnap.get('visibility') === 'private') {
            batch.update(rRef, {
              visibility: 'individual_transparent',
              updatedAt: nowTs,
            });
          }
        }
        await batch.commit();

        if (wasAdded) {
          await sendFcmToUsers(memberUids, {
            title: 'Avaliação do encontro completa!',
            body: `Ambos responderam sobre "${reqMeta.title || 'nosso encontro'}". Confira a média e o que vocês mais gostaram!`,
            data: {
              type: 'encounter_eval_unlocked',
              coupleId,
              evalReqId: reqId,
            },
          });
        }
      }
      return;
    }

    // Caso 2: Solicitação explícita de notificação entre integrantes (notif_)
    if (docId.startsWith('notif_') && !event.data.before?.exists) {
      const notifMeta = parseMetaJson(data.notes, NOTIF_MARKER);
      if (notifMeta.dispatched === true) return;
      const targetUids = Array.isArray(notifMeta.targetUids) && notifMeta.targetUids.length > 0
        ? notifMeta.targetUids
        : memberUids.filter((u) => u !== data.ownerUid);

      if (targetUids.length > 0) {
        await sendFcmToUsers(targetUids, {
          title: notifMeta.title || data.title || 'OUR SPACE',
          body: notifMeta.body || '',
          data: {
            type: notifMeta.kind || 'planning_notification',
            coupleId,
            refId: notifMeta.refId || '',
          },
        });
        notifMeta.dispatched = true;
        await afterSnap.ref.update({
          notes: `${notifMeta.body || ''}${NOTIF_MARKER}${JSON.stringify(notifMeta)}`,
          updatedAt: admin.firestore.Timestamp.now(),
        });
      }
    }
  }
);
