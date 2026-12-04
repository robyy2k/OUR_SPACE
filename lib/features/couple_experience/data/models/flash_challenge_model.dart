import 'package:cloud_firestore/cloud_firestore.dart';

/// Desafio Relâmpago (24h) do casal (`/couples/{coupleId}/flash_challenges/{challengeId}`).
class FlashChallengeModel {
  const FlashChallengeModel({
    required this.id,
    required this.coupleId,
    required this.title,
    required this.createdByUid,
    required this.createdAt,
    required this.expiresAt,
    this.isCompleted = false,
    this.completedByUid,
    this.completedAt,
    this.isCustom = false,
  });

  final String id;
  final String coupleId;
  final String title;
  final String createdByUid;
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool isCompleted;
  final String? completedByUid;
  final DateTime? completedAt;
  final bool isCustom;

  static const List<String> catalog = [
    'Mandar um áudio cantando um trecho da música de vocês',
    'Deixar um elogio inesperado no meio do turno',
    'Escolher juntos uma foto favorita da semana',
    'Preparar uma surpresa simples no próximo encontro',
    'Enviar uma foto de algo que te lembrou o outro hoje',
    'Trocar 3 coisas pelas quais vocês são gratos hoje',
  ];

  bool isExpiredAt(DateTime now) => now.isAfter(expiresAt);

  Duration remainingAt(DateTime now) {
    final diff = expiresAt.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  FlashChallengeModel copyWith({
    bool? isCompleted,
    String? completedByUid,
    DateTime? completedAt,
  }) {
    return FlashChallengeModel(
      id: id,
      coupleId: coupleId,
      title: title,
      createdByUid: createdByUid,
      createdAt: createdAt,
      expiresAt: expiresAt,
      isCompleted: isCompleted ?? this.isCompleted,
      completedByUid: completedByUid ?? this.completedByUid,
      completedAt: completedAt ?? this.completedAt,
      isCustom: isCustom,
    );
  }

  Map<String, dynamic> toFirestoreMap({String? coupleIdOverride}) {
    return {
      'id': id,
      'coupleId': coupleIdOverride ?? coupleId,
      'title': title.trim(),
      'createdByUid': createdByUid,
      'createdAt': Timestamp.fromDate(createdAt),
      'expiresAt': Timestamp.fromDate(expiresAt),
      'isCompleted': isCompleted,
      'completedByUid': completedByUid,
      'completedAt':
          completedAt != null ? Timestamp.fromDate(completedAt!) : null,
      'isCustom': isCustom,
    };
  }

  Map<String, dynamic> toRestMap({String? coupleIdOverride}) {
    return {
      'id': id,
      'coupleId': coupleIdOverride ?? coupleId,
      'title': title.trim(),
      'createdByUid': createdByUid,
      'createdAt': createdAt,
      'expiresAt': expiresAt,
      'isCompleted': isCompleted,
      'completedByUid': completedByUid,
      'completedAt': completedAt,
      'isCustom': isCustom,
    };
  }

  static DateTime _parseDate(dynamic raw, DateTime fallback) {
    if (raw is DateTime) return raw;
    if (raw is Timestamp) return raw.toDate();
    if (raw is String) return DateTime.tryParse(raw) ?? fallback;
    return fallback;
  }

  factory FlashChallengeModel.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    final now = DateTime.now();
    return FlashChallengeModel(
      id: (data['id'] as String?) ?? id,
      coupleId: (data['coupleId'] as String?) ?? '',
      title: (data['title'] as String?) ?? '',
      createdByUid: (data['createdByUid'] as String?) ?? '',
      createdAt: _parseDate(data['createdAt'], now),
      expiresAt:
          _parseDate(data['expiresAt'], now.add(const Duration(hours: 24))),
      isCompleted: (data['isCompleted'] as bool?) ?? false,
      completedByUid: data['completedByUid'] as String?,
      completedAt: data['completedAt'] != null
          ? _parseDate(data['completedAt'], now)
          : null,
      isCustom: (data['isCustom'] as bool?) ?? false,
    );
  }
}
