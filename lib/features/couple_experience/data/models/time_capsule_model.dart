import 'package:cloud_firestore/cloud_firestore.dart';

import 'special_date_model.dart';

/// Modelo da Cápsula do Tempo do Casal (`/couples/{coupleId}/time_capsules/{capsuleId}`).
///
/// Enquanto `hoje < unlockDateIso`, a cápsula permanece selada exibindo apenas
/// título, autores e contagem regressiva em dias. Quando a data chega, qualquer
/// integrante do casal pode destrancar e ler.
class TimeCapsuleModel {
  const TimeCapsuleModel({
    required this.id,
    required this.coupleId,
    required this.title,
    required this.message,
    this.photoBase64,
    this.isJoint = true,
    required this.authorUid,
    required this.authorName,
    required this.unlockDateIso,
    this.isUnlocked = false,
    this.unlockedAt,
    this.unlockedByUid,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String coupleId;
  final String title;
  final String message;
  final String? photoBase64;
  final bool isJoint;
  final String authorUid;
  final String authorName;
  final String unlockDateIso; // YYYY-MM-DD
  final bool isUnlocked;
  final DateTime? unlockedAt;
  final String? unlockedByUid;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasSyncedPhoto => photoBase64 != null && photoBase64!.isNotEmpty;

  DateTime? get unlockCivilDate => CivilDateUtils.parseIso(unlockDateIso);

  /// Verdadeiro quando a data civil atual é igual ou posterior a [unlockDateIso].
  bool isReadyToUnlock({DateTime? now}) {
    final target = unlockCivilDate;
    if (target == null) return false;
    final ref = now ?? DateTime.now();
    final todayCivil = DateTime(ref.year, ref.month, ref.day);
    return !todayCivil.isBefore(target);
  }

  /// Dias restantes até a liberação (0 se já chegou ou passou).
  int daysUntilUnlock({DateTime? now}) {
    final target = unlockCivilDate;
    if (target == null) return 0;
    final ref = now ?? DateTime.now();
    final todayCivil = DateTime(ref.year, ref.month, ref.day);
    final diff = CivilDateUtils.daysBetween(todayCivil, target);
    return diff < 0 ? 0 : diff;
  }

  /// Indica se o conteúdo deve permanecer oculto/selado.
  bool isSealed({DateTime? now}) => !isUnlocked || !isReadyToUnlock(now: now);

  TimeCapsuleModel copyWith({
    String? title,
    String? message,
    String? photoBase64,
    bool clearPhotoBase64 = false,
    bool? isJoint,
    String? unlockDateIso,
    bool? isUnlocked,
    DateTime? unlockedAt,
    String? unlockedByUid,
    DateTime? updatedAt,
  }) {
    return TimeCapsuleModel(
      id: id,
      coupleId: coupleId,
      title: title ?? this.title,
      message: message ?? this.message,
      photoBase64:
          clearPhotoBase64 ? null : (photoBase64 ?? this.photoBase64),
      isJoint: isJoint ?? this.isJoint,
      authorUid: authorUid,
      authorName: authorName,
      unlockDateIso: unlockDateIso ?? this.unlockDateIso,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      unlockedAt: unlockedAt ?? this.unlockedAt,
      unlockedByUid: unlockedByUid ?? this.unlockedByUid,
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
      'title': _clampLen(title, 120),
      'message': _clampLen(message, 2500),
      'photoBase64': hasSyncedPhoto ? photoBase64 : null,
      'isJoint': isJoint,
      'authorUid': authorUid,
      'authorName': _clampLen(authorName, 80),
      'unlockDateIso': unlockDateIso.trim(),
      'isUnlocked': isUnlocked,
      'unlockedAt': (isUnlocked && unlockedAt != null)
          ? Timestamp.fromDate(unlockedAt!)
          : null,
      'unlockedByUid': isUnlocked ? unlockedByUid : null,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory TimeCapsuleModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    final createdAt = _parseTs(data['createdAt']) ?? DateTime.now();
    final updatedAt = _parseTs(data['updatedAt']) ?? createdAt;
    final rawPhoto = (data['photoBase64'] as String?)?.trim();
    final rawUnlockedBy = (data['unlockedByUid'] as String?)?.trim();
    return TimeCapsuleModel(
      id: data['id'] as String? ?? docId,
      coupleId: data['coupleId'] as String? ?? '',
      title: data['title'] as String? ?? 'Cápsula do Tempo',
      message: data['message'] as String? ?? '',
      photoBase64: (rawPhoto != null && rawPhoto.isNotEmpty) ? rawPhoto : null,
      isJoint: data['isJoint'] as bool? ?? true,
      authorUid: data['authorUid'] as String? ?? '',
      authorName: data['authorName'] as String? ?? 'Casal',
      unlockDateIso:
          data['unlockDateIso'] as String? ?? CivilDateUtils.formatIso(createdAt),
      isUnlocked: data['isUnlocked'] as bool? ?? false,
      unlockedAt: _parseTs(data['unlockedAt']),
      unlockedByUid:
          (rawUnlockedBy != null && rawUnlockedBy.isNotEmpty)
              ? rawUnlockedBy
              : null,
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
