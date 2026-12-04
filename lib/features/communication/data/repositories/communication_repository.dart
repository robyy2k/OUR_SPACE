import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/services/linux_firestore_rest_client.dart';
import '../../../../core/utils/platform_runtime.dart';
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
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/couple_chat_messages')
          .map((docs) {
        final list = docs
            .map((d) => CoupleChatMessageModel.fromFirestore('${d['id'] ?? ''}', d))
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        if (list.length > limit) {
          return list.sublist(list.length - limit);
        }
        return list;
      });
    }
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
    if (isLinuxDesktopRuntime) {
      final docs = await LinuxFirestoreRestClient.instance
          .listCollection('couples/$coupleId/couple_chat_messages');
      final list = docs
          .map((d) => CoupleChatMessageModel.fromFirestore('${d['id'] ?? ''}', d))
          .where((m) => m.createdAt.isBefore(beforeCreatedAt))
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (list.length > limit) {
        return list.sublist(list.length - limit);
      }
      return list;
    }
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
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/couple_chat_messages/${message.id}',
        message.toFirestoreMap(),
      );
      return;
    }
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
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/couple_chat_messages/$messageId',
        payload,
        updateMaskFields: payload.keys.toList(),
      );
      return;
    }
    await _messagesRef(coupleId).doc(messageId).update(payload);
  }

  Future<void> deleteMessage({
    required String coupleId,
    required String messageId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/couple_chat_messages/$messageId',
      );
      return;
    }
    await _messagesRef(coupleId).doc(messageId).delete();
  }

  // ===========================================================================
  // PRESENÇA RESPONSÁVEL
  // ===========================================================================

  Stream<Map<String, PartnerPresenceModel>> watchCouplePresence({
    required String coupleId,
  }) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/partner_presence')
          .map((docs) {
        final map = <String, PartnerPresenceModel>{};
        for (final doc in docs) {
          final id = '${doc['id'] ?? doc['uid'] ?? ''}';
          if (id.isNotEmpty) {
            map[id] = PartnerPresenceModel.fromFirestore(id, doc);
          }
        }
        return map;
      });
    }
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
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/partner_presence/${presence.uid}',
        presence.toFirestoreMap(),
      );
      return;
    }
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
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/in_app_notifications')
          .map((docs) {
        final list = docs
            .map((d) => InAppNotificationModel.fromFirestore('${d['id'] ?? ''}', d))
            .where((n) => n.recipientUid == recipientUid)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        if (list.length > limit) return list.sublist(0, limit);
        return list;
      });
    }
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
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/in_app_notifications/${notification.id}',
        notification.toFirestoreMap(),
      );
      return;
    }
    await _notificationsRef(coupleId)
        .doc(notification.id)
        .set(notification.toFirestoreMap(), SetOptions(merge: false));
  }

  Future<void> markNotificationRead({
    required String coupleId,
    required String notificationId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/in_app_notifications/$notificationId',
        {'isRead': true},
        updateMaskFields: const ['isRead'],
      );
      return;
    }
    await _notificationsRef(coupleId)
        .doc(notificationId)
        .update({'isRead': true});
  }

  Future<void> deleteNotification({
    required String coupleId,
    required String notificationId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/in_app_notifications/$notificationId',
      );
      return;
    }
    await _notificationsRef(coupleId).doc(notificationId).delete();
  }

  Stream<CommunicationPreferencesModel> watchPreferences(String uid) {
    if (isLinuxDesktopRuntime) {
      return Stream.fromFuture(
        LinuxFirestoreRestClient.instance
            .getDocument('users/$uid/preferences/communication_prefs'),
      ).map((data) => CommunicationPreferencesModel.fromFirestore(data));
    }
    return _prefsRef(uid).snapshots().map(
          (snap) => CommunicationPreferencesModel.fromFirestore(snap.data()),
        );
  }

  Future<void> savePreferences({
    required String uid,
    required CommunicationPreferencesModel preferences,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'users/$uid/preferences/communication_prefs',
        preferences.toFirestoreMap(),
      );
      return;
    }
    await _prefsRef(uid)
        .set(preferences.toFirestoreMap(), SetOptions(merge: true));
  }
}
