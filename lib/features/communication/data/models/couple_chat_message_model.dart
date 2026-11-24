import 'package:cloud_firestore/cloud_firestore.dart';

/// Estado local de envio de uma mensagem no Chat do Casal.
enum ChatDeliveryStatus {
  sending,
  sent,
  failed,
}

/// Tipo de conteúdo já existente do OUR SPACE compartilhado por referência no chat.
enum SharedContentRefType {
  memory,
  activity,
  specialDate;

  String get firestoreValue {
    switch (this) {
      case SharedContentRefType.memory:
        return 'memory';
      case SharedContentRefType.activity:
        return 'activity';
      case SharedContentRefType.specialDate:
        return 'special_date';
    }
  }

  String get label {
    switch (this) {
      case SharedContentRefType.memory:
        return 'Memória';
      case SharedContentRefType.activity:
        return 'Atividade';
      case SharedContentRefType.specialDate:
        return 'Data Especial';
    }
  }

  static SharedContentRefType fromString(String? raw) {
    switch (raw?.trim()) {
      case 'memory':
        return SharedContentRefType.memory;
      case 'activity':
        return SharedContentRefType.activity;
      case 'special_date':
        return SharedContentRefType.specialDate;
      default:
        return SharedContentRefType.memory;
    }
  }
}

/// Referência leve a um documento original (sem duplicar registros).
class SharedContentReference {
  const SharedContentReference({
    required this.type,
    required this.refId,
    required this.title,
    this.subtitle = '',
  });

  final SharedContentRefType type;
  final String refId;
  final String title;
  final String subtitle;

  Map<String, dynamic> toMap() => {
        'type': type.firestoreValue,
        'refId': refId,
        'title': title,
        'subtitle': subtitle,
      };

  factory SharedContentReference.fromMap(Map<String, dynamic> map) {
    return SharedContentReference(
      type: SharedContentRefType.fromString(map['type'] as String?),
      refId: (map['refId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      subtitle: (map['subtitle'] as String?) ?? '',
    );
  }
}

/// Mensagem em tempo real do Chat do Casal (Etapa 6).
class CoupleChatMessageModel {
  const CoupleChatMessageModel({
    required this.id,
    required this.senderUid,
    required this.senderName,
    required this.text,
    required this.createdAt,
    this.editedAt,
    this.isDeleted = false,
    this.replyToMessageId,
    this.replyToSenderName,
    this.replyToPreview,
    this.reactions = const {},
    this.favoritedByUids = const [],
    this.readByUids = const [],
    this.sharedContent,
    this.deliveryStatus = ChatDeliveryStatus.sent,
  });

  final String id;
  final String senderUid;
  final String senderName;
  final String text;
  final DateTime createdAt;
  final DateTime? editedAt;
  final bool isDeleted;
  final String? replyToMessageId;
  final String? replyToSenderName;
  final String? replyToPreview;
  final Map<String, String> reactions;
  final List<String> favoritedByUids;
  final List<String> readByUids;
  final SharedContentReference? sharedContent;
  final ChatDeliveryStatus deliveryStatus;

  bool get isEdited => editedAt != null;

  bool isReadBy(String uid) => readByUids.contains(uid);

  bool isReadByOtherThanSender() =>
      readByUids.any((uid) => uid != senderUid);

  bool isFavoritedBy(String uid) => favoritedByUids.contains(uid);

  CoupleChatMessageModel copyWith({
    String? id,
    String? senderUid,
    String? senderName,
    String? text,
    DateTime? createdAt,
    DateTime? editedAt,
    bool? isDeleted,
    String? replyToMessageId,
    String? replyToSenderName,
    String? replyToPreview,
    Map<String, String>? reactions,
    List<String>? favoritedByUids,
    List<String>? readByUids,
    SharedContentReference? sharedContent,
    ChatDeliveryStatus? deliveryStatus,
  }) {
    return CoupleChatMessageModel(
      id: id ?? this.id,
      senderUid: senderUid ?? this.senderUid,
      senderName: senderName ?? this.senderName,
      text: text ?? this.text,
      createdAt: createdAt ?? this.createdAt,
      editedAt: editedAt ?? this.editedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
      replyToSenderName: replyToSenderName ?? this.replyToSenderName,
      replyToPreview: replyToPreview ?? this.replyToPreview,
      reactions: reactions ?? this.reactions,
      favoritedByUids: favoritedByUids ?? this.favoritedByUids,
      readByUids: readByUids ?? this.readByUids,
      sharedContent: sharedContent ?? this.sharedContent,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
    );
  }

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'senderUid': senderUid,
        'senderName': senderName,
        'text': text,
        'createdAt': Timestamp.fromDate(createdAt),
        'editedAt': editedAt != null ? Timestamp.fromDate(editedAt!) : null,
        'isDeleted': isDeleted,
        'replyToMessageId': replyToMessageId,
        'replyToSenderName': replyToSenderName,
        'replyToPreview': replyToPreview,
        'reactions': reactions,
        'favoritedByUids': favoritedByUids,
        'readByUids': readByUids,
        'sharedContent': sharedContent?.toMap(),
      };

  static DateTime _parseDate(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }

  static DateTime? _parseNullableDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  factory CoupleChatMessageModel.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    final rawReactions = data['reactions'];
    final reactions = <String, String>{};
    if (rawReactions is Map) {
      for (final entry in rawReactions.entries) {
        reactions[entry.key.toString()] = entry.value.toString();
      }
    }

    final rawFavs = data['favoritedByUids'];
    final favs = rawFavs is List
        ? rawFavs.map((e) => e.toString()).toList(growable: false)
        : const <String>[];

    final rawReads = data['readByUids'];
    final reads = rawReads is List
        ? rawReads.map((e) => e.toString()).toList(growable: false)
        : const <String>[];

    final rawShared = data['sharedContent'];
    final shared = rawShared is Map
        ? SharedContentReference.fromMap(Map<String, dynamic>.from(rawShared))
        : null;

    return CoupleChatMessageModel(
      id: id,
      senderUid: (data['senderUid'] as String?) ?? '',
      senderName: (data['senderName'] as String?) ?? 'Integrante',
      text: (data['text'] as String?) ?? '',
      createdAt: _parseDate(data['createdAt']),
      editedAt: _parseNullableDate(data['editedAt']),
      isDeleted: data['isDeleted'] == true,
      replyToMessageId: data['replyToMessageId'] as String?,
      replyToSenderName: data['replyToSenderName'] as String?,
      replyToPreview: data['replyToPreview'] as String?,
      reactions: reactions,
      favoritedByUids: favs,
      readByUids: reads,
      sharedContent: shared,
      deliveryStatus: ChatDeliveryStatus.sent,
    );
  }
}
