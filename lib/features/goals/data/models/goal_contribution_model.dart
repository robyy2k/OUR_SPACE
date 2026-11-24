import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';

/// Operação financeira em uma Meta (Aporte/Depósito ou Retirada).
class GoalContributionModel {
  GoalContributionModel({
    required this.id,
    required this.goalId,
    required this.coupleId,
    required this.amount,
    required this.isWithdrawal,
    required this.authorUid,
    this.authorName = '',
    required this.operationDate,
    required this.description,
    AuditMetadata? audit,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : audit = audit ??
            AuditMetadata(
              ownerUid: authorUid,
              createdBy: authorUid,
              updatedBy: authorUid,
              createdAt: createdAt ?? operationDate,
              updatedAt: updatedAt ?? operationDate,
              visibility: VisibilityScope.shared,
            );

  final String id;
  final String goalId;
  final String coupleId;
  final double amount;
  final bool isWithdrawal;
  final String authorUid;
  final String authorName;
  final DateTime operationDate;
  final String description;
  final AuditMetadata audit;

  /// Valor líquido com sinal (+ para aporte, - para retirada).
  double get signedAmount => isWithdrawal ? -amount : amount;

  String get formattedDate {
    final d = operationDate.day.toString().padLeft(2, '0');
    final m = operationDate.month.toString().padLeft(2, '0');
    final y = operationDate.year;
    return '$d/$m/$y';
  }

  /// Verifica se o usuário autenticado é o autor da operação.
  bool canUserModify(String userUid) {
    return authorUid == userUid || audit.ownerUid == userUid;
  }

  GoalContributionModel copyWith({
    double? amount,
    bool? isWithdrawal,
    String? authorUid,
    String? authorName,
    DateTime? operationDate,
    String? description,
    AuditMetadata? audit,
    DateTime? updatedAt,
  }) {
    final nextAuthor = authorUid ?? this.authorUid;
    return GoalContributionModel(
      id: id,
      goalId: goalId,
      coupleId: coupleId,
      amount: amount ?? this.amount,
      isWithdrawal: isWithdrawal ?? this.isWithdrawal,
      authorUid: nextAuthor,
      authorName: authorName ?? this.authorName,
      operationDate: operationDate ?? this.operationDate,
      description: description ?? this.description,
      audit: audit ??
          this.audit.copyWithUpdate(
            updatedBy: nextAuthor,
            updatedAt: updatedAt ?? DateTime.now(),
          ),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'goalId': goalId,
      'coupleId': coupleId,
      'ownerUid': audit.ownerUid,
      'amount': amount,
      'isWithdrawal': isWithdrawal,
      'authorUid': authorUid,
      'authorName': authorName,
      'operationDate': operationDate.toIso8601String(),
      'description': description.trim(),
      'visibility': audit.visibility.firestoreValue,
      'createdBy': audit.createdBy,
      'createdAt': audit.createdAt.toIso8601String(),
      'updatedBy': audit.updatedBy,
      'updatedAt': audit.updatedAt.toIso8601String(),
    };
  }

  Map<String, dynamic> toFirestoreSubcollectionMap() {
    return {
      'id': id,
      'goalId': goalId,
      'coupleId': coupleId,
      'ownerUid': audit.ownerUid,
      'amount': amount,
      'isWithdrawal': isWithdrawal,
      'authorUid': authorUid,
      'authorName': authorName,
      'operationDate': Timestamp.fromDate(operationDate),
      'description': description.trim(),
      'visibility': audit.visibility.firestoreValue,
      'createdBy': audit.createdBy,
      'createdAt': Timestamp.fromDate(audit.createdAt),
      'updatedBy': audit.updatedBy,
      'updatedAt': Timestamp.fromDate(audit.updatedAt),
    };
  }

  factory GoalContributionModel.fromMap(
    Map<String, dynamic> map, {
    required String fallbackGoalId,
    required String fallbackCoupleId,
    required String fallbackOwnerUid,
  }) {
    final ownerUid = map['ownerUid'] as String? ?? fallbackOwnerUid;
    final authorUid = map['authorUid'] as String? ?? ownerUid;
    return GoalContributionModel(
      id: map['id'] as String? ?? '',
      goalId: map['goalId'] as String? ?? fallbackGoalId,
      coupleId: map['coupleId'] as String? ?? fallbackCoupleId,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      isWithdrawal: map['isWithdrawal'] as bool? ?? false,
      authorUid: authorUid,
      authorName: map['authorName'] as String? ?? authorUid,
      operationDate: _parseDate(map['operationDate']),
      description: map['description'] as String? ?? '',
      audit: AuditMetadata(
        ownerUid: ownerUid,
        createdBy: map['createdBy'] as String? ?? ownerUid,
        updatedBy: map['updatedBy'] as String? ?? ownerUid,
        createdAt: _parseDate(map['createdAt']),
        updatedAt: _parseDate(map['updatedAt']),
        visibility: VisibilityScope.fromFirestore(
          map['visibility'] as String? ?? 'shared',
        ),
      ),
    );
  }

  static DateTime _parseDate(dynamic val) {
    if (val is Timestamp) return val.toDate();
    if (val is DateTime) return val;
    if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
    return DateTime.now();
  }
}
