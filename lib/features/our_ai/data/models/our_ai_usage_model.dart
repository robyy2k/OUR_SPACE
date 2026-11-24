import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';
import 'our_ai_message_model.dart';

/// Consumo acumulado individual de um integrante dentro do mês.
class OurAiMemberUsage {
  const OurAiMemberUsage({
    required this.requests,
    required this.inputTokens,
    required this.outputTokens,
    required this.estimatedCostBrl,
  });

  final int requests;
  final int inputTokens;
  final int outputTokens;
  final double estimatedCostBrl;

  Map<String, dynamic> toJson() => {
        'requests': requests,
        'inputTokens': inputTokens,
        'outputTokens': outputTokens,
        'estimatedCostBrl': estimatedCostBrl,
      };

  factory OurAiMemberUsage.fromJson(Map<String, dynamic> json) {
    return OurAiMemberUsage(
      requests: (json['requests'] as num?)?.toInt() ?? 0,
      inputTokens: (json['inputTokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['outputTokens'] as num?)?.toInt() ?? 0,
      estimatedCostBrl: (json['estimatedCostBrl'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Snapshot de cota diária e orçamento mensal retornado pelo Cloudflare Gateway.
class OurAiQuotaSnapshot {
  const OurAiQuotaSnapshot({
    required this.dayKey,
    required this.monthKey,
    required this.uidDailyRequestsUsed,
    required this.uidDailyRequestsLimit,
    required this.coupleDailyRequestsUsed,
    required this.coupleDailyRequestsLimit,
    required this.coupleMonthlyRequests,
    required this.coupleMonthlyInputTokens,
    required this.coupleMonthlyCachedInputTokens,
    required this.coupleMonthlyOutputTokens,
    required this.coupleMonthlyReasoningTokens,
    required this.coupleMonthlyCostUsd,
    required this.coupleMonthlyCostBrl,
    required this.monthlyBudgetBrl,
  });

  final String dayKey;
  final String monthKey;
  final int uidDailyRequestsUsed;
  final int uidDailyRequestsLimit;
  final int coupleDailyRequestsUsed;
  final int coupleDailyRequestsLimit;
  final int coupleMonthlyRequests;
  final int coupleMonthlyInputTokens;
  final int coupleMonthlyCachedInputTokens;
  final int coupleMonthlyOutputTokens;
  final int coupleMonthlyReasoningTokens;
  final double coupleMonthlyCostUsd;
  final double coupleMonthlyCostBrl;
  final double monthlyBudgetBrl;

  factory OurAiQuotaSnapshot.fromJson(Map<String, dynamic> json) {
    return OurAiQuotaSnapshot(
      dayKey: (json['dayKey'] as String?) ?? '',
      monthKey: (json['monthKey'] as String?) ?? '',
      uidDailyRequestsUsed: (json['uidDailyRequestsUsed'] as num?)?.toInt() ?? 0,
      uidDailyRequestsLimit:
          (json['uidDailyRequestsLimit'] as num?)?.toInt() ?? 15,
      coupleDailyRequestsUsed:
          (json['coupleDailyRequestsUsed'] as num?)?.toInt() ?? 0,
      coupleDailyRequestsLimit:
          (json['coupleDailyRequestsLimit'] as num?)?.toInt() ?? 25,
      coupleMonthlyRequests:
          (json['coupleMonthlyRequests'] as num?)?.toInt() ?? 0,
      coupleMonthlyInputTokens:
          (json['coupleMonthlyInputTokens'] as num?)?.toInt() ?? 0,
      coupleMonthlyCachedInputTokens:
          (json['coupleMonthlyCachedInputTokens'] as num?)?.toInt() ?? 0,
      coupleMonthlyOutputTokens:
          (json['coupleMonthlyOutputTokens'] as num?)?.toInt() ?? 0,
      coupleMonthlyReasoningTokens:
          (json['coupleMonthlyReasoningTokens'] as num?)?.toInt() ?? 0,
      coupleMonthlyCostUsd:
          (json['coupleMonthlyCostUsd'] as num?)?.toDouble() ?? 0,
      coupleMonthlyCostBrl:
          (json['coupleMonthlyCostBrl'] as num?)?.toDouble() ?? 0,
      monthlyBudgetBrl: (json['monthlyBudgetBrl'] as num?)?.toDouble() ?? 40.0,
    );
  }
}

/// Modelo oficial de contabilização mensal (`ai_usage_monthly/{YYYY-MM}`)
/// compatível com as Firestore Rules monotônicas da Fase 2.
class OurAiUsageModel {
  const OurAiUsageModel({
    required this.id,
    required this.coupleId,
    required this.ownerUid,
    required this.monthKey,
    required this.requestCount,
    required this.inputTokens,
    required this.cachedInputTokens,
    required this.outputTokens,
    required this.reasoningTokens,
    required this.estimatedCostUsd,
    required this.estimatedCostBrl,
    required this.byMember,
    required this.lastModelUsed,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
  });

  final String id;
  final String coupleId;
  final String ownerUid;
  final String monthKey;
  final int requestCount;
  final int inputTokens;
  final int cachedInputTokens;
  final int outputTokens;
  final int reasoningTokens;
  final double estimatedCostUsd;
  final double estimatedCostBrl;
  final Map<String, OurAiMemberUsage> byMember;
  final String lastModelUsed;
  final String createdBy;
  final DateTime createdAt;
  final String updatedBy;
  final DateTime updatedAt;

  static String formatMonthKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  factory OurAiUsageModel.empty({
    required String coupleId,
    required String ownerUid,
    required String monthKey,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    return OurAiUsageModel(
      id: monthKey,
      coupleId: coupleId,
      ownerUid: ownerUid,
      monthKey: monthKey,
      requestCount: 0,
      inputTokens: 0,
      cachedInputTokens: 0,
      outputTokens: 0,
      reasoningTokens: 0,
      estimatedCostUsd: 0,
      estimatedCostBrl: 0,
      byMember: const {},
      lastModelUsed: 'gpt-6-luna',
      createdBy: ownerUid,
      createdAt: ts,
      updatedBy: ownerUid,
      updatedAt: ts,
    );
  }

  OurAiUsageModel accumulate({
    required String actorUid,
    required OurAiTokenUsage delta,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final updatedMembers = Map<String, OurAiMemberUsage>.from(byMember);
    final prev = updatedMembers[actorUid];
    updatedMembers[actorUid] = OurAiMemberUsage(
      requests: (prev?.requests ?? 0) + 1,
      inputTokens: (prev?.inputTokens ?? 0) + delta.inputTokens,
      outputTokens: (prev?.outputTokens ?? 0) + delta.outputTokens,
      estimatedCostBrl: (prev?.estimatedCostBrl ?? 0) + delta.estimatedCostBrl,
    );

    return OurAiUsageModel(
      id: monthKey,
      coupleId: coupleId,
      ownerUid: ownerUid,
      monthKey: monthKey,
      requestCount: requestCount + 1,
      inputTokens: inputTokens + delta.inputTokens,
      cachedInputTokens: cachedInputTokens + delta.cachedInputTokens,
      outputTokens: outputTokens + delta.outputTokens,
      reasoningTokens: reasoningTokens + delta.reasoningTokens,
      estimatedCostUsd: estimatedCostUsd + delta.estimatedCostUsd,
      estimatedCostBrl: estimatedCostBrl + delta.estimatedCostBrl,
      byMember: updatedMembers,
      lastModelUsed: delta.model.isNotEmpty ? delta.model : lastModelUsed,
      createdBy: createdBy,
      createdAt: createdAt,
      updatedBy: actorUid,
      updatedAt: ts,
    );
  }

  String encodeByMemberJson() {
    final map = <String, dynamic>{};
    for (final entry in byMember.entries) {
      map[entry.key] = entry.value.toJson();
    }
    return jsonEncode(map);
  }

  static Map<String, OurAiMemberUsage> decodeByMemberJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const {};
      final result = <String, OurAiMemberUsage>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map<String, dynamic>) {
          result[entry.key] =
              OurAiMemberUsage.fromJson(entry.value as Map<String, dynamic>);
        }
      }
      return result;
    } catch (_) {
      return const {};
    }
  }

  Map<String, dynamic> toFirestoreMap({bool useTimestamp = true}) {
    return {
      'id': monthKey,
      'coupleId': coupleId,
      'ownerUid': ownerUid,
      'visibility': VisibilityScope.shared.firestoreValue,
      'monthKey': monthKey,
      'requestCount': requestCount < 0 ? 0 : requestCount,
      'inputTokens': inputTokens < 0 ? 0 : inputTokens,
      'cachedInputTokens': cachedInputTokens < 0 ? 0 : cachedInputTokens,
      'outputTokens': outputTokens < 0 ? 0 : outputTokens,
      'reasoningTokens': reasoningTokens < 0 ? 0 : reasoningTokens,
      'estimatedCostUsd': estimatedCostUsd < 0 ? 0.0 : estimatedCostUsd,
      'estimatedCostBrl': estimatedCostBrl < 0 ? 0.0 : estimatedCostBrl,
      'byMemberJson': encodeByMemberJson(),
      'lastModelUsed': lastModelUsed,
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

  factory OurAiUsageModel.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    final monthKey =
        (map['monthKey'] as String?) ?? (map['id'] as String?) ?? documentId ?? '';
    return OurAiUsageModel(
      id: (map['id'] as String?) ?? monthKey,
      coupleId: (map['coupleId'] as String?) ?? '',
      ownerUid: (map['ownerUid'] as String?) ?? '',
      monthKey: monthKey,
      requestCount: (map['requestCount'] as num?)?.toInt() ?? 0,
      inputTokens: (map['inputTokens'] as num?)?.toInt() ?? 0,
      cachedInputTokens: (map['cachedInputTokens'] as num?)?.toInt() ?? 0,
      outputTokens: (map['outputTokens'] as num?)?.toInt() ?? 0,
      reasoningTokens: (map['reasoningTokens'] as num?)?.toInt() ?? 0,
      estimatedCostUsd: (map['estimatedCostUsd'] as num?)?.toDouble() ?? 0,
      estimatedCostBrl: (map['estimatedCostBrl'] as num?)?.toDouble() ?? 0,
      byMember: decodeByMemberJson(map['byMemberJson'] as String?),
      lastModelUsed: (map['lastModelUsed'] as String?) ?? 'gpt-6-luna',
      createdBy:
          (map['createdBy'] as String?) ?? (map['ownerUid'] as String?) ?? '',
      createdAt: parseOurAiDateTime(map['createdAt']),
      updatedBy:
          (map['updatedBy'] as String?) ?? (map['ownerUid'] as String?) ?? '',
      updatedAt: parseOurAiDateTime(map['updatedAt']),
    );
  }
}
