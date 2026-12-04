import 'package:cloud_firestore/cloud_firestore.dart';

/// Gatilhos emocionais oficiais para as Cartinhas "Abra Quando...".
enum OpenWhenTrigger {
  hardDay('dia_dificil', 'Abra quando estiver num dia difícil', '🌧️'),
  missingMe('com_saudade', 'Abra quando estiver com saudade', '🥹'),
  wantToSmile('quiser_sorrir', 'Abra quando quiser sorrir', '😊'),
  needToTalk(
    'precisarmos_conversar',
    'Abra quando precisarmos conversar',
    '💬',
  ),
  custom('personalizado', 'Personalizado', '💌');

  const OpenWhenTrigger(this.firestoreValue, this.label, this.emoji);

  final String firestoreValue;
  final String label;
  final String emoji;

  static OpenWhenTrigger fromString(String? raw) {
    return OpenWhenTrigger.values.firstWhere(
      (t) => t.firestoreValue == raw,
      orElse: () => OpenWhenTrigger.custom,
    );
  }
}

/// Modelo de Cartinha "Abra Quando..." (`/couples/{coupleId}/open_when_letters/{letterId}`).
///
/// 100% compatível com o plano gratuito Firebase Spark (fotos opcionais comprimidas
/// via `ImageSyncCodec` em `photoBase64 <= 450000` chars).
class OpenWhenLetterModel {
  const OpenWhenLetterModel({
    required this.id,
    required this.coupleId,
    required this.trigger,
    this.customTitle = '',
    required this.message,
    this.photoBase64,
    this.stampId,
    required this.senderUid,
    required this.senderName,
    required this.recipientUid,
    this.isOpened = false,
    this.openedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String coupleId;
  final OpenWhenTrigger trigger;
  final String customTitle;
  final String message;
  final String? photoBase64;
  final String? stampId;
  final String senderUid;
  final String senderName;
  final String recipientUid;
  final bool isOpened;
  final DateTime? openedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasSyncedPhoto => photoBase64 != null && photoBase64!.isNotEmpty;

  String get displayTitle {
    if (trigger == OpenWhenTrigger.custom && customTitle.trim().isNotEmpty) {
      return customTitle.trim();
    }
    return trigger.label;
  }

  OpenWhenLetterModel copyWith({
    OpenWhenTrigger? trigger,
    String? customTitle,
    String? message,
    String? photoBase64,
    bool clearPhotoBase64 = false,
    String? stampId,
    bool clearStamp = false,
    bool? isOpened,
    DateTime? openedAt,
    DateTime? updatedAt,
  }) {
    return OpenWhenLetterModel(
      id: id,
      coupleId: coupleId,
      trigger: trigger ?? this.trigger,
      customTitle: customTitle ?? this.customTitle,
      message: message ?? this.message,
      photoBase64:
          clearPhotoBase64 ? null : (photoBase64 ?? this.photoBase64),
      stampId: clearStamp ? null : (stampId ?? this.stampId),
      senderUid: senderUid,
      senderName: senderName,
      recipientUid: recipientUid,
      isOpened: isOpened ?? this.isOpened,
      openedAt: openedAt ?? this.openedAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static String _clampLen(String value, int maxLen) {
    final trimmed = value.trim();
    if (trimmed.length <= maxLen) return trimmed;
    return trimmed.substring(0, maxLen);
  }

  Map<String, dynamic> toFirestoreMap({String? coupleIdOverride}) {
    final effectiveCoupleId =
        (coupleIdOverride != null && coupleIdOverride.trim().isNotEmpty)
            ? coupleIdOverride.trim()
            : coupleId.trim();
    return {
      'id': id,
      'coupleId': effectiveCoupleId,
      'trigger': trigger.firestoreValue,
      'customTitle': _clampLen(customTitle, 120),
      'message': _clampLen(message, 2500),
      'photoBase64': hasSyncedPhoto ? photoBase64 : null,
      if (stampId != null && stampId!.trim().isNotEmpty)
        'stampId': _clampLen(stampId!, 40),
      'senderUid': senderUid,
      'senderName': _clampLen(senderName, 80),
      'recipientUid': recipientUid,
      'isOpened': isOpened,
      'openedAt': (isOpened && openedAt != null)
          ? Timestamp.fromDate(openedAt!)
          : null,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory OpenWhenLetterModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    final createdAt = _parseTs(data['createdAt']) ?? DateTime.now();
    final updatedAt = _parseTs(data['updatedAt']) ?? createdAt;
    final rawPhoto = (data['photoBase64'] as String?)?.trim();
    final rawStamp = (data['stampId'] as String?)?.trim();
    return OpenWhenLetterModel(
      id: data['id'] as String? ?? docId,
      coupleId: data['coupleId'] as String? ?? '',
      trigger: OpenWhenTrigger.fromString(data['trigger'] as String?),
      customTitle: data['customTitle'] as String? ?? '',
      message: data['message'] as String? ?? '',
      photoBase64: (rawPhoto != null && rawPhoto.isNotEmpty) ? rawPhoto : null,
      stampId: (rawStamp != null && rawStamp.isNotEmpty) ? rawStamp : null,
      senderUid: data['senderUid'] as String? ?? '',
      senderName: data['senderName'] as String? ?? 'Seu par',
      recipientUid: data['recipientUid'] as String? ?? '',
      isOpened: data['isOpened'] as bool? ?? false,
      openedAt: _parseTs(data['openedAt']),
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  static DateTime? _parseTs(dynamic raw) {
    if (raw == null) return null;
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }
}
