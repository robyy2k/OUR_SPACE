import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';
import 'our_ai_message_model.dart';

/// Resumo rolante de contexto de uma thread da OUR AI (`ai_thread_summaries`).
///
/// IDs oficiais exigidos pelas Firestore Rules:
/// - `'shared'` para Chat Compartilhado (`visibility == 'shared'`, `threadKind == 'shared'`)
/// - `'private_<uid>'` para Chat Individual (`visibility == 'private'`, `threadKind == 'individual'`)
class OurAiThreadSummaryModel {
  const OurAiThreadSummaryModel({
    required this.id,
    required this.coupleId,
    required this.ownerUid,
    required this.visibility,
    required this.threadKind,
    required this.summaryText,
    required this.coveredMessageCount,
    required this.lastMessageCreatedAt,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
  });

  final String id;
  final String coupleId;
  final String ownerUid;
  final VisibilityScope visibility;
  final OurAiThreadKind threadKind;
  final String summaryText;
  final int coveredMessageCount;
  final DateTime lastMessageCreatedAt;
  final String createdBy;
  final DateTime createdAt;
  final String updatedBy;
  final DateTime updatedAt;

  static String resolveDocumentId({
    required OurAiThreadKind threadKind,
    required String ownerUid,
  }) {
    if (threadKind == OurAiThreadKind.shared) return 'shared';
    return 'private_$ownerUid';
  }

  OurAiThreadSummaryModel copyWith({
    String? id,
    String? coupleId,
    String? ownerUid,
    VisibilityScope? visibility,
    OurAiThreadKind? threadKind,
    String? summaryText,
    int? coveredMessageCount,
    DateTime? lastMessageCreatedAt,
    String? createdBy,
    DateTime? createdAt,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return OurAiThreadSummaryModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      ownerUid: ownerUid ?? this.ownerUid,
      visibility: visibility ?? this.visibility,
      threadKind: threadKind ?? this.threadKind,
      summaryText: summaryText ?? this.summaryText,
      coveredMessageCount: coveredMessageCount ?? this.coveredMessageCount,
      lastMessageCreatedAt: lastMessageCreatedAt ?? this.lastMessageCreatedAt,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap({bool useTimestamp = true}) {
    final trimmed = summaryText.trim();
    final safeSummary =
        trimmed.length > 3000 ? trimmed.substring(0, 3000) : trimmed;

    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': ownerUid,
      'visibility': threadKind == OurAiThreadKind.shared
          ? VisibilityScope.shared.firestoreValue
          : VisibilityScope.privateScope.firestoreValue,
      'threadKind': threadKind.firestoreValue,
      'summaryText': safeSummary,
      'coveredMessageCount': coveredMessageCount < 0 ? 0 : coveredMessageCount,
      'lastMessageCreatedAt': useTimestamp
          ? Timestamp.fromDate(lastMessageCreatedAt)
          : lastMessageCreatedAt.toIso8601String(),
      'createdBy': createdBy,
      'createdAt': useTimestamp
          ? Timestamp.fromDate(createdAt)
          : createdAt.toIso8601String(),
      'updatedBy': updatedBy,
      'updatedAt': useTimestamp
          ? Timestamp.fromDate(updatedAt)
          : updatedAt.toIso8601String(),
    };
  }

  factory OurAiThreadSummaryModel.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    final threadKind =
        OurAiThreadKind.fromFirestore(map['threadKind'] as String?);
    return OurAiThreadSummaryModel(
      id: (map['id'] as String?) ?? documentId ?? 'shared',
      coupleId: (map['coupleId'] as String?) ?? '',
      ownerUid: (map['ownerUid'] as String?) ?? '',
      visibility: threadKind == OurAiThreadKind.shared
          ? VisibilityScope.shared
          : VisibilityScope.privateScope,
      threadKind: threadKind,
      summaryText: (map['summaryText'] as String?) ?? '',
      coveredMessageCount: (map['coveredMessageCount'] as num?)?.toInt() ?? 0,
      lastMessageCreatedAt: parseOurAiDateTime(map['lastMessageCreatedAt']),
      createdBy:
          (map['createdBy'] as String?) ?? (map['ownerUid'] as String?) ?? '',
      createdAt: parseOurAiDateTime(map['createdAt']),
      updatedBy:
          (map['updatedBy'] as String?) ?? (map['ownerUid'] as String?) ?? '',
      updatedAt: parseOurAiDateTime(map['updatedAt']),
    );
  }
}
