import 'package:cloud_firestore/cloud_firestore.dart';

/// Perfil individual de um integrante do OUR SPACE (`/users/{uid}`).
class UserProfileModel {
  const UserProfileModel({
    required this.uid,
    required this.displayName,
    required this.email,
    this.photoUrl,
    this.coupleId,
    required this.partnerTheme,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
  });

  final String uid;
  final String displayName;
  final String email;
  final String? photoUrl;
  final String? coupleId;
  final String partnerTheme; // 'blue' ou 'pink'
  final String createdBy;
  final DateTime createdAt;
  final String updatedBy;
  final DateTime updatedAt;

  bool get isBlueTheme => partnerTheme == 'blue';

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'OS';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length.clamp(1, 2)).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Map<String, dynamic> toFirestoreCreateMap() {
    final now = Timestamp.fromDate(createdAt);
    return {
      'uid': uid,
      'displayName': displayName,
      'email': email,
      'photoUrl': photoUrl,
      'coupleId': coupleId,
      'partnerTheme': partnerTheme,
      'createdBy': createdBy,
      'createdAt': now,
      'updatedBy': updatedBy,
      'updatedAt': now,
    };
  }

  factory UserProfileModel.fromFirestore(Map<String, dynamic> data) {
    return UserProfileModel(
      uid: data['uid'] as String? ?? '',
      displayName: data['displayName'] as String? ?? 'Integrante',
      email: data['email'] as String? ?? '',
      photoUrl: data['photoUrl'] as String?,
      coupleId: data['coupleId'] as String?,
      partnerTheme: data['partnerTheme'] as String? ?? 'blue',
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
