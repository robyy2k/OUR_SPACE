import 'package:cloud_firestore/cloud_firestore.dart';

/// Estado de presença calculado com responsabilidade (sem falsos positivos).
enum PresenceStatus {
  online,
  recentlySeen,
  offline,
  hidden,
}

/// Modelo de presença e última atividade controlada do parceiro (Etapa 6).
///
/// Regras de responsabilidade:
/// - Nunca exibe "Online" sem evidência recente (janela máxima de 90 segundos).
/// - Respeita integralmente `showLastActivity == false` (privacidade do usuário).
/// - Atualizações são controladas por throttle para evitar gravações excessivas.
class PartnerPresenceModel {
  const PartnerPresenceModel({
    required this.uid,
    required this.isOnlineFlag,
    required this.lastActiveAt,
    this.showLastActivity = true,
    required this.updatedAt,
  });

  static const Duration onlineFreshnessWindow = Duration(seconds: 90);
  static const Duration recentlySeenWindow = Duration(minutes: 15);
  static const Duration minWriteInterval = Duration(seconds: 30);

  final String uid;
  final bool isOnlineFlag;
  final DateTime lastActiveAt;
  final bool showLastActivity;
  final DateTime updatedAt;

  PresenceStatus effectiveStatus({DateTime? now}) {
    if (!showLastActivity) return PresenceStatus.hidden;
    final ref = now ?? DateTime.now();
    final elapsed = ref.difference(lastActiveAt);
    if (elapsed.isNegative) {
      return isOnlineFlag ? PresenceStatus.online : PresenceStatus.recentlySeen;
    }
    if (isOnlineFlag && elapsed <= onlineFreshnessWindow) {
      return PresenceStatus.online;
    }
    if (elapsed <= recentlySeenWindow) {
      return PresenceStatus.recentlySeen;
    }
    return PresenceStatus.offline;
  }

  String formattedLabel({DateTime? now}) {
    final status = effectiveStatus(now: now);
    switch (status) {
      case PresenceStatus.hidden:
        return 'Última atividade oculta';
      case PresenceStatus.online:
        return 'Online agora';
      case PresenceStatus.recentlySeen:
        return 'Visto recentemente';
      case PresenceStatus.offline:
        final ref = now ?? DateTime.now();
        final sameDay = ref.year == lastActiveAt.year &&
            ref.month == lastActiveAt.month &&
            ref.day == lastActiveAt.day;
        final hh = lastActiveAt.hour.toString().padLeft(2, '0');
        final mm = lastActiveAt.minute.toString().padLeft(2, '0');
        if (sameDay) {
          return 'Última atividade hoje às $hh:$mm';
        }
        final dd = lastActiveAt.day.toString().padLeft(2, '0');
        final mo = lastActiveAt.month.toString().padLeft(2, '0');
        return 'Última atividade em $dd/$mo às $hh:$mm';
    }
  }

  PartnerPresenceModel copyWith({
    bool? isOnlineFlag,
    DateTime? lastActiveAt,
    bool? showLastActivity,
    DateTime? updatedAt,
  }) {
    return PartnerPresenceModel(
      uid: uid,
      isOnlineFlag: isOnlineFlag ?? this.isOnlineFlag,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
      showLastActivity: showLastActivity ?? this.showLastActivity,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() => {
        'uid': uid,
        'isOnlineFlag': isOnlineFlag,
        'lastActiveAt': Timestamp.fromDate(lastActiveAt),
        'showLastActivity': showLastActivity,
        'updatedAt': Timestamp.fromDate(updatedAt),
      };

  static DateTime _parseDate(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }

  factory PartnerPresenceModel.fromFirestore(
    String uid,
    Map<String, dynamic> data,
  ) {
    return PartnerPresenceModel(
      uid: uid,
      isOnlineFlag: data['isOnlineFlag'] == true,
      lastActiveAt: _parseDate(data['lastActiveAt']),
      showLastActivity: data['showLastActivity'] != false,
      updatedAt: _parseDate(data['updatedAt']),
    );
  }
}
