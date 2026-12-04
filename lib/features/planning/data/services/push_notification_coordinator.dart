import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../../../../core/services/firebase_bootstrap_service.dart';
import 'planning_notification_service.dart';

/// Handler em segundo plano para mensagens FCM quando o app não está em foco.
@pragma('vm:entry-point')
Future<void> ourSpaceFirebaseMessagingBackgroundHandler(
  RemoteMessage message,
) async {
  await FirebaseBootstrapService.initialize();
}

/// Coordenador de Push Notifications reais (FCM + Android Notification Channel + Cloud Functions).
/// Funciona em total segurança quando executado em testes unitários sem inicialização Firebase.
class PushNotificationCoordinator {
  PushNotificationCoordinator({
    required this.localNotificationService,
  });

  final PlanningNotificationService localNotificationService;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  String? _boundUid;
  bool _handlerRegistered = false;

  Future<void> initializeForUser({
    required String uid,
    required PlanningNotificationPreferences Function() preferencesReader,
    void Function(RemoteMessage message)? onNotificationReceivedOrOpened,
  }) async {
    if (!FirebaseBootstrapService.isInitialized || uid.isEmpty) return;

    if (!_handlerRegistered) {
      _handlerRegistered = true;
      try {
        FirebaseMessaging.onBackgroundMessage(
          ourSpaceFirebaseMessagingBackgroundHandler,
        );
      } catch (_) {}
    }

    if (_boundUid == uid) return;
    _boundUid = uid;

    try {
      await localNotificationService.createNotificationChannels();
      await localNotificationService.requestNotificationPermission();

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onRegistered.listen((nextToken) {
        if (nextToken.isNotEmpty) {
          _persistDeviceToken(uid: uid, token: nextToken);
        }
      });

      await messaging.register();

      await _foregroundMessageSub?.cancel();
      _foregroundMessageSub = FirebaseMessaging.onMessage.listen((message) async {
        final notif = message.notification;
        final title = notif?.title ?? (message.data['title'] as String?) ?? 'OUR SPACE';
        final body = notif?.body ?? (message.data['body'] as String?) ?? '';
        await localNotificationService.showLocalNotification(
          preferences: preferencesReader(),
          uniqueKey:
              'fcm_${message.messageId ?? DateTime.now().millisecondsSinceEpoch}',
          title: title,
          body: body,
        );
        onNotificationReceivedOrOpened?.call(message);
      });

      await _openedAppSub?.cancel();
      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        onNotificationReceivedOrOpened?.call(message);
      });
    } catch (_) {
      // Em emuladores sem Play Services ou ambiente offline, falha de FCM não bloqueia o app.
    }
  }

  Future<void> _persistDeviceToken({
    required String uid,
    required String token,
  }) async {
    final now = Timestamp.fromDate(DateTime.now());
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'fcmToken': token,
        'fcmUpdatedAt': now,
      }, SetOptions(merge: true));
    } catch (_) {}
    try {
      final tokenDocId = token.hashCode.toRadixString(16);
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('fcm_tokens')
          .doc(tokenDocId)
          .set({
        'userId': uid,
        'token': token,
        'platform': 'android',
        'updatedAt': now,
      });
    } catch (_) {
      // Caso as regras de produção ainda estejam pendentes de publicação, ignora silenciosamente.
    }
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _foregroundMessageSub?.cancel();
    await _openedAppSub?.cancel();
  }
}
