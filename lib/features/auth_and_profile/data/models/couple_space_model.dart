import 'package:cloud_firestore/cloud_firestore.dart';

/// Modelo do Espaço Privado do Casal (`/couples/{coupleId}`).
/// Estritamente limitado a 2 integrantes (`memberUids.length <= 2`).
class CoupleSpaceModel {
  const CoupleSpaceModel({
    required this.coupleId,
    required this.name,
    required this.ownerUid,
    this.partnerUid,
    required this.memberUids,
    this.activeInviteCode,
    required this.status,
    this.nextJointDayOff,
    this.relationshipStartDate,
    this.syncPoints,
    this.availableSyncPoints,
    this.pointsRebasedTo40v132 = false,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
  });

  final String coupleId;
  final String name;
  final String ownerUid;
  final String? partnerUid;
  final List<String> memberUids;
  final String? activeInviteCode;
  final String status; // 'waiting_partner' ou 'complete'
  final String? nextJointDayOff;
  final String? relationshipStartDate; // YYYY-MM-DD (data civil, sem fuso)
  final int? syncPoints;
  final int? availableSyncPoints;
  final bool pointsRebasedTo40v132;
  final String createdBy;
  final DateTime createdAt;
  final String updatedBy;
  final DateTime updatedAt;

  bool get isComplete => memberUids.length == 2 && status == 'complete';

  CoupleSpaceModel copyWith({
    String? coupleId,
    String? name,
    String? ownerUid,
    String? partnerUid,
    List<String>? memberUids,
    String? activeInviteCode,
    String? status,
    String? nextJointDayOff,
    String? relationshipStartDate,
    bool clearRelationshipStartDate = false,
    String? createdBy,
    DateTime? createdAt,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return CoupleSpaceModel(
      coupleId: coupleId ?? this.coupleId,
      name: name ?? this.name,
      ownerUid: ownerUid ?? this.ownerUid,
      partnerUid: partnerUid ?? this.partnerUid,
      memberUids: memberUids ?? this.memberUids,
      activeInviteCode: activeInviteCode ?? this.activeInviteCode,
      status: status ?? this.status,
      nextJointDayOff: nextJointDayOff ?? this.nextJointDayOff,
      relationshipStartDate: clearRelationshipStartDate
          ? null
          : (relationshipStartDate ?? this.relationshipStartDate),
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreCreateMap() {
    final ts = Timestamp.fromDate(createdAt);
    return {
      'coupleId': coupleId,
      'name': name,
      'ownerUid': ownerUid,
      'partnerUid': partnerUid,
      'memberUids': memberUids,
      'activeInviteCode': activeInviteCode,
      'status': status,
      'nextJointDayOff': nextJointDayOff,
      'createdBy': createdBy,
      'createdAt': ts,
      'updatedBy': updatedBy,
      'updatedAt': ts,
    };
  }

  factory CoupleSpaceModel.fromFirestore(Map<String, dynamic> data) {
    return CoupleSpaceModel(
      coupleId: data['coupleId'] as String? ?? '',
      name: data['name'] as String? ?? 'Nosso Espaço',
      ownerUid: data['ownerUid'] as String? ?? '',
      partnerUid: data['partnerUid'] as String?,
      memberUids: List<String>.from(data['memberUids'] as List? ?? const []),
      activeInviteCode: data['activeInviteCode'] as String?,
      status: data['status'] as String? ?? 'waiting_partner',
      nextJointDayOff: data['nextJointDayOff'] as String?,
      relationshipStartDate: data['relationshipStartDate'] as String?,
      syncPoints: (data['syncPoints'] as num?)?.toInt(),
      availableSyncPoints: (data['availableSyncPoints'] as num?)?.toInt(),
      pointsRebasedTo40v132: data['pointsRebasedTo40_v132'] as bool? ?? false,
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
