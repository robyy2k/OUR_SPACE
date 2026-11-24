import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/couple_chat_message_model.dart';
import '../models/in_app_notification_model.dart';
import '../models/partner_presence_model.dart';

/// Repositório Firestore da Etapa 6 — Chat do Casal, Presença e Notificações Internas.
///
/// Compatível com Firebase Spark:
/// - Consultas paginadas com `limit` para evitar leituras excessivas.
/// - Sem Firebase Storage e sem Cloud Functions.
class CommunicationRepository {
  CommunicationRepository({this.firestore});

  final FirebaseFirestore? firestore;

  FirebaseFirestore get _db => firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _messagesRef(String coupleId) =>
      _db.collection('couples').doc(coupleId).collection('couple_chat_messages');

  CollectionReference<Map<String, dynamic>> _presenceRef(String coupleId) =>
      _db.collection('couples').doc(coupleId).collection('partner_presence');

  CollectionReference<Map<String, dynamic>> _notificationsRef(String coupleId) =>
      _db.collection('couples').doc(coupleId).collection('in_app_notifications');

  DocumentReference<Map<String, dynamic>> _prefsRef(String uid) => _db
      .collection('users')
      .doc(uid)
      .collection('preferences')
      .doc('communication_prefs');

  // ===========================================================================
  // CHAT DO CASAL (TEMPO REAL + PAGINAÇÃO)
  // ===========================================================================

  Stream<List<CoupleChatMessageModel>> watchLatestMessages({
    required String coupleId,
    int limit = 40,
  }) {
    return _messagesRef(coupleId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => CoupleChatMessageModel.fromFirestore(d.id, d.data()))
          .toList(growable: false);
      return list.reversed.toList(growable: false);
    });
  }

  Future<List<CoupleChatMessageModel>> fetchOlderMessages({
    required String coupleId,
    required DateTime beforeCreatedAt,
    int limit = 30,
  }) async {
    final snap = await _messagesRef(coupleId)
        .orderBy('createdAt', descending: true)
        .startAfter([Timestamp.fromDate(beforeCreatedAt)])
        .limit(limit)
        .get();
    final list = snap.docs
        .map((d) => CoupleChatMessageModel.fromFirestore(d.id, d.data()))
        .toList(growable: false);
    return list.reversed.toList(growable: false);
  }

  Future<void> saveMessage({
    required String coupleId,
    required CoupleChatMessageModel message,
  }) async {
    await _messagesRef(coupleId)
        .doc(message.id)
        .set(message.toFirestoreMap(), SetOptions(merge: false));
  }

  Future<void> updateMessageInteraction({
    required String coupleId,
    required String messageId,
    Map<String, String>? reactions,
    List<String>? favoritedByUids,
    List<String>? readByUids,
  }) async {
    final payload = <String, dynamic>{};
    if (reactions != null) payload['reactions'] = reactions;
    if (favoritedByUids != null) payload['favoritedByUids'] = favoritedByUids;
    if (readByUids != null) payload['readByUids'] = readByUids;
    if (payload.isEmpty) return;
    await _messagesRef(coupleId).doc(messageId).update(payload);
  }

  Future<void> deleteMessage({
    required String coupleId,
    required String messageId,
  }) async {
    await _messagesRef(coupleId).doc(messageId).delete();
  }

  // ===========================================================================
  // PRESENÇA RESPONSÁVEL
  // ===========================================================================

  Stream<Map<String, PartnerPresenceModel>> watchCouplePresence({
    required String coupleId,
  }) {
    return _presenceRef(coupleId).snapshots().map((snap) {
      final map = <String, PartnerPresenceModel>{};
      for (final doc in snap.docs) {
        map[doc.id] = PartnerPresenceModel.fromFirestore(doc.id, doc.data());
      }
      return map;
    });
  }

  Future<void> upsertPresence({
    required String coupleId,
    required PartnerPresenceModel presence,
  }) async {
    await _presenceRef(coupleId)
        .doc(presence.uid)
        .set(presence.toFirestoreMap(), SetOptions(merge: false));
  }

  // ===========================================================================
  // NOTIFICAÇÕES INTERNAS & PREFERÊNCIAS
  // ===========================================================================

  Stream<List<InAppNotificationModel>> watchNotifications({
    required String coupleId,
    required String recipientUid,
    int limit = 50,
  }) {
    return _notificationsRef(coupleId)
        .where('recipientUid', isEqualTo: recipientUid)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => InAppNotificationModel.fromFirestore(d.id, d.data()))
              .toList(growable: false),
        );
  }

  Future<void> saveNotification({
    required String coupleId,
    required InAppNotificationModel notification,
  }) async {
    await _notificationsRef(coupleId)
        .doc(notification.id)
        .set(notification.toFirestoreMap(), SetOptions(merge: false));
  }

  Future<void> markNotificationRead({
    required String coupleId,
    required String notificationId,
  }) async {
    await _notificationsRef(coupleId)
        .doc(notificationId)
        .update({'isRead': true});
  }

  Future<void> deleteNotification({
    required String coupleId,
    required String notificationId,
  }) async {
    await _notificationsRef(coupleId).doc(notificationId).delete();
  }

  Stream<CommunicationPreferencesModel> watchPreferences(String uid) {
    return _prefsRef(uid).snapshots().map(
          (snap) => CommunicationPreferencesModel.fromFirestore(snap.data()),
        );
  }

  Future<void> savePreferences({
    required String uid,
    required CommunicationPreferencesModel preferences,
  }) async {
    await _prefsRef(uid)
        .set(preferences.toFirestoreMap(), SetOptions(merge: true));
  }
}
