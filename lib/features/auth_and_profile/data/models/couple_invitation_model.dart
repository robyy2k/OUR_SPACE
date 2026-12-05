import 'package:cloud_firestore/cloud_firestore.dart';

/// Modelo de Convite Seguro de Uso Único (`/invitations/{code}`).
class CoupleInvitationModel {
  const CoupleInvitationModel({
    required this.code,
    required this.coupleId,
    required this.coupleName,
    required this.creatorName,
    this.targetEmail,
    required this.status,
    this.usedBy,
    this.usedAt,
    required this.expiresAt,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
  });

  final String code;
  final String coupleId;
  final String coupleName;
  final String creatorName;
  final String? targetEmail;
  final String status; // 'pending', 'accepted', 'revoked'
  final String? usedBy;
  final DateTime? usedAt;
  final DateTime expiresAt;
  final String createdBy;
  final DateTime createdAt;
  final String updatedBy;
  final DateTime updatedAt;

  bool get isExpired => DateTime.now().isAfter(expiresAt);
  bool get isPendingAndValid => status == 'pending' && !isExpired;

  Map<String, dynamic> toFirestoreCreateMap() {
    final ts = Timestamp.fromDate(createdAt);
    return {
      'code': code,
      'coupleId': coupleId,
      'coupleName': coupleName,
      'creatorName': creatorName,
      'targetEmail': targetEmail,
      'status': status,
      'usedBy': usedBy,
      'usedAt': usedAt != null ? Timestamp.fromDate(usedAt!) : null,
      'expiresAt': Timestamp.fromDate(expiresAt),
      'createdBy': createdBy,
      'createdAt': ts,
      'updatedBy': updatedBy,
      'updatedAt': ts,
    };
  }

  factory CoupleInvitationModel.fromFirestore(Map<String, dynamic> data) {
    return CoupleInvitationModel(
      code: data['code'] as String? ?? '',
      coupleId: data['coupleId'] as String? ?? '',
      coupleName: data['coupleName'] as String? ?? 'Nosso Espaço',
      creatorName: data['creatorName'] as String? ?? '',
      targetEmail: data['targetEmail'] as String?,
      status: data['status'] as String? ?? 'pending',
      usedBy: data['usedBy'] as String?,
      usedAt: data['usedAt'] != null ? _parseDate(data['usedAt']) : null,
      expiresAt: _parseDate(data['expiresAt']),
      createdBy: data['createdBy'] as String? ?? '',
      createdAt: _parseDate(data['createdAt']),
      updatedBy: data['updatedBy'] as String? ?? '',
      updatedAt: _parseDate(data['updatedAt']),
    );
  }

  static DateTime _parseDate(dynamic val) {
    if (val is Timestamp) return val.toDate();
    if (val is DateTime) return val;
    if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
    return DateTime.now();
  }
}

/// Vínculo formal de integrante do casal (`/couple_members/{coupleId}_{userId}`).
class CoupleMemberModel {
  const CoupleMemberModel({
    required this.coupleId,
    required this.userId,
    required this.role,
    required this.displayName,
    required this.partnerTheme,
    this.avatarBase64,
    this.characterConfig,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
  });

  final String coupleId;
  final String userId;
  final String role; // 'creator' ou 'partner'
  final String displayName;
  final String partnerTheme;
  final String? avatarBase64;
  final Map<String, dynamic>? characterConfig;
  final String createdBy;
  final DateTime createdAt;
  final String updatedBy;
  final DateTime updatedAt;

  Map<String, dynamic> toFirestoreCreateMap() {
    final ts = Timestamp.fromDate(createdAt);
    final normalizedAvatar =
        (avatarBase64 != null && avatarBase64!.trim().isNotEmpty)
            ? avatarBase64!.trim()
            : null;
    return {
      'coupleId': coupleId,
      'userId': userId,
      'role': role,
      'displayName': displayName,
      'partnerTheme': partnerTheme,
      'avatarBase64': ?normalizedAvatar,
      if (characterConfig != null) 'characterConfig': characterConfig,
      'createdBy': createdBy,
      'createdAt': ts,
      'updatedBy': updatedBy,
      'updatedAt': ts,
    };
  }

  factory CoupleMemberModel.fromFirestore(Map<String, dynamic> data) {
    final rawAvatar = (data['avatarBase64'] as String?)?.trim();
    return CoupleMemberModel(
      coupleId: data['coupleId'] as String? ?? '',
      userId: data['userId'] as String? ?? '',
      role: data['role'] as String? ?? 'partner',
      displayName: data['displayName'] as String? ?? 'Integrante',
      partnerTheme: data['partnerTheme'] as String? ?? 'blue',
      avatarBase64:
          (rawAvatar != null && rawAvatar.isNotEmpty) ? rawAvatar : null,
      characterConfig: data['characterConfig'] is Map
          ? Map<String, dynamic>.from(data['characterConfig'] as Map)
          : null,
      createdBy: data['createdBy'] as String? ?? '',
      createdAt: CoupleInvitationModel._parseDate(data['createdAt']),
      updatedBy: data['updatedBy'] as String? ?? '',
      updatedAt: CoupleInvitationModel._parseDate(data['updatedAt']),
    );
  }
}
