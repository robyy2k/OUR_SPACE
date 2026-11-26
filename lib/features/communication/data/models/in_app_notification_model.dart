import 'package:cloud_firestore/cloud_firestore.dart';

/// Tipos suportados pelo Centro de Notificações Internas do OUR SPACE (Etapa 6).
enum InAppNotificationType {
  newMessage,
  messageReply,
  messageReaction,
  sharedActivity,
  newMemory,
  newSpecialDate,
  newGoal,
  dailyQuestionAnswered,
  coupleUpdate;

  String get firestoreValue {
    switch (this) {
      case InAppNotificationType.newMessage:
        return 'new_message';
      case InAppNotificationType.messageReply:
        return 'message_reply';
      case InAppNotificationType.messageReaction:
        return 'message_reaction';
      case InAppNotificationType.sharedActivity:
        return 'shared_activity';
      case InAppNotificationType.newMemory:
        return 'new_memory';
      case InAppNotificationType.newSpecialDate:
        return 'new_special_date';
      case InAppNotificationType.newGoal:
        return 'new_goal';
      case InAppNotificationType.dailyQuestionAnswered:
        return 'daily_question_answered';
      case InAppNotificationType.coupleUpdate:
        return 'couple_update';
    }
  }

  String get label {
    switch (this) {
      case InAppNotificationType.newMessage:
        return 'Novas mensagens';
      case InAppNotificationType.messageReply:
        return 'Respostas';
      case InAppNotificationType.messageReaction:
        return 'Reações';
      case InAppNotificationType.sharedActivity:
        return 'Atividades compartilhadas';
      case InAppNotificationType.newMemory:
        return 'Novas memórias';
      case InAppNotificationType.newSpecialDate:
        return 'Datas especiais';
      case InAppNotificationType.newGoal:
        return 'Novas metas';
      case InAppNotificationType.dailyQuestionAnswered:
        return 'Pergunta Diária';
      case InAppNotificationType.coupleUpdate:
        return 'Atualizações do casal';
    }
  }

  static InAppNotificationType fromString(String? raw) {
    switch (raw?.trim()) {
      case 'new_message':
        return InAppNotificationType.newMessage;
      case 'message_reply':
        return InAppNotificationType.messageReply;
      case 'message_reaction':
        return InAppNotificationType.messageReaction;
      case 'shared_activity':
        return InAppNotificationType.sharedActivity;
      case 'new_memory':
        return InAppNotificationType.newMemory;
      case 'new_special_date':
        return InAppNotificationType.newSpecialDate;
      case 'new_goal':
        return InAppNotificationType.newGoal;
      case 'daily_question_answered':
        return InAppNotificationType.dailyQuestionAnswered;
      default:
        return InAppNotificationType.coupleUpdate;
    }
  }
}

/// Destino de navegação dentro do aplicativo ao tocar na notificação.
enum NotificationTargetRoute {
  coupleChat,
  memories,
  experiences,
  specialDates,
  planning,
  goals,
  dailyQuestion,
  ourAi;

  String get firestoreValue => name;

  static NotificationTargetRoute fromString(String? raw) {
    for (final v in NotificationTargetRoute.values) {
      if (v.name == raw?.trim()) return v;
    }
    return NotificationTargetRoute.coupleChat;
  }
}

/// Notificação interna do casal (nunca armazena dados privados de terceiros).
class InAppNotificationModel {
  const InAppNotificationModel({
    required this.id,
    required this.recipientUid,
    required this.actorUid,
    required this.actorName,
    required this.type,
    required this.title,
    required this.body,
    required this.dedupKey,
    required this.targetRoute,
    this.targetRecordId,
    this.isRead = false,
    required this.createdAt,
  });

  final String id;
  final String recipientUid;
  final String actorUid;
  final String actorName;
  final InAppNotificationType type;
  final String title;
  final String body;
  final String dedupKey;
  final NotificationTargetRoute targetRoute;
  final String? targetRecordId;
  final bool isRead;
  final DateTime createdAt;

  InAppNotificationModel copyWith({
    bool? isRead,
  }) {
    return InAppNotificationModel(
      id: id,
      recipientUid: recipientUid,
      actorUid: actorUid,
      actorName: actorName,
      type: type,
      title: title,
      body: body,
      dedupKey: dedupKey,
      targetRoute: targetRoute,
      targetRecordId: targetRecordId,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'recipientUid': recipientUid,
        'actorUid': actorUid,
        'actorName': actorName,
        'type': type.firestoreValue,
        'title': title,
        'body': body,
        'dedupKey': dedupKey,
        'targetRoute': targetRoute.firestoreValue,
        'targetRecordId': targetRecordId,
        'isRead': isRead,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  static DateTime _parseDate(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }

  factory InAppNotificationModel.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    return InAppNotificationModel(
      id: id,
      recipientUid: (data['recipientUid'] as String?) ?? '',
      actorUid: (data['actorUid'] as String?) ?? '',
      actorName: (data['actorName'] as String?) ?? 'Parceiro',
      type: InAppNotificationType.fromString(data['type'] as String?),
      title: (data['title'] as String?) ?? '',
      body: (data['body'] as String?) ?? '',
      dedupKey: (data['dedupKey'] as String?) ?? id,
      targetRoute:
          NotificationTargetRoute.fromString(data['targetRoute'] as String?),
      targetRecordId: data['targetRecordId'] as String?,
      isRead: data['isRead'] == true,
      createdAt: _parseDate(data['createdAt']),
    );
  }
}

/// Preferências privadas de notificações por categoria, lembretes locais e presença.
class CommunicationPreferencesModel {
  const CommunicationPreferencesModel({
    this.notifyNewMessage = true,
    this.notifyMessageReply = true,
    this.notifyMessageReaction = true,
    this.notifySharedActivity = true,
    this.notifyNewMemory = true,
    this.notifyNewSpecialDate = true,
    this.notifyCoupleUpdate = true,
    this.deviceLocalRemindersEnabled = true,
    this.showLastActivity = true,
  });

  final bool notifyNewMessage;
  final bool notifyMessageReply;
  final bool notifyMessageReaction;
  final bool notifySharedActivity;
  final bool notifyNewMemory;
  final bool notifyNewSpecialDate;
  final bool notifyCoupleUpdate;
  final bool deviceLocalRemindersEnabled;
  final bool showLastActivity;

  bool isCategoryEnabled(InAppNotificationType type) {
    switch (type) {
      case InAppNotificationType.newMessage:
        return notifyNewMessage;
      case InAppNotificationType.messageReply:
        return notifyMessageReply;
      case InAppNotificationType.messageReaction:
        return notifyMessageReaction;
      case InAppNotificationType.sharedActivity:
        return notifySharedActivity;
      case InAppNotificationType.newMemory:
        return notifyNewMemory;
      case InAppNotificationType.newSpecialDate:
        return notifyNewSpecialDate;
      case InAppNotificationType.newGoal:
      case InAppNotificationType.dailyQuestionAnswered:
      case InAppNotificationType.coupleUpdate:
        return notifyCoupleUpdate;
    }
  }

  CommunicationPreferencesModel copyWith({
    bool? notifyNewMessage,
    bool? notifyMessageReply,
    bool? notifyMessageReaction,
    bool? notifySharedActivity,
    bool? notifyNewMemory,
    bool? notifyNewSpecialDate,
    bool? notifyCoupleUpdate,
    bool? deviceLocalRemindersEnabled,
    bool? showLastActivity,
  }) {
    return CommunicationPreferencesModel(
      notifyNewMessage: notifyNewMessage ?? this.notifyNewMessage,
      notifyMessageReply: notifyMessageReply ?? this.notifyMessageReply,
      notifyMessageReaction:
          notifyMessageReaction ?? this.notifyMessageReaction,
      notifySharedActivity: notifySharedActivity ?? this.notifySharedActivity,
      notifyNewMemory: notifyNewMemory ?? this.notifyNewMemory,
      notifyNewSpecialDate: notifyNewSpecialDate ?? this.notifyNewSpecialDate,
      notifyCoupleUpdate: notifyCoupleUpdate ?? this.notifyCoupleUpdate,
      deviceLocalRemindersEnabled:
          deviceLocalRemindersEnabled ?? this.deviceLocalRemindersEnabled,
      showLastActivity: showLastActivity ?? this.showLastActivity,
    );
  }

  Map<String, dynamic> toFirestoreMap() => {
        'notifyNewMessage': notifyNewMessage,
        'notifyMessageReply': notifyMessageReply,
        'notifyMessageReaction': notifyMessageReaction,
        'notifySharedActivity': notifySharedActivity,
        'notifyNewMemory': notifyNewMemory,
        'notifyNewSpecialDate': notifyNewSpecialDate,
        'notifyCoupleUpdate': notifyCoupleUpdate,
        'deviceLocalRemindersEnabled': deviceLocalRemindersEnabled,
        'showLastActivity': showLastActivity,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  factory CommunicationPreferencesModel.fromFirestore(
    Map<String, dynamic>? data,
  ) {
    if (data == null) return const CommunicationPreferencesModel();
    return CommunicationPreferencesModel(
      notifyNewMessage: data['notifyNewMessage'] != false,
      notifyMessageReply: data['notifyMessageReply'] != false,
      notifyMessageReaction: data['notifyMessageReaction'] != false,
      notifySharedActivity: data['notifySharedActivity'] != false,
      notifyNewMemory: data['notifyNewMemory'] != false,
      notifyNewSpecialDate: data['notifyNewSpecialDate'] != false,
      notifyCoupleUpdate: data['notifyCoupleUpdate'] != false,
      deviceLocalRemindersEnabled: data['deviceLocalRemindersEnabled'] != false,
      showLastActivity: data['showLastActivity'] != false,
    );
  }
}
