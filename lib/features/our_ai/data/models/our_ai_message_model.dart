import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';

/// Tipo da conversa da OUR AI:
/// - [individual]: privado ao integrante autenticado.
/// - [shared]: compartilhado e sincronizado entre os dois integrantes + OUR AI.
enum OurAiThreadKind {
  individual(
    firestoreValue: 'individual',
    label: 'Individual',
  ),
  shared(
    firestoreValue: 'shared',
    label: 'Casal',
  );

  const OurAiThreadKind({
    required this.firestoreValue,
    required this.label,
  });

  final String firestoreValue;
  final String label;

  static OurAiThreadKind fromFirestore(String? value) {
    for (final kind in OurAiThreadKind.values) {
      if (kind.firestoreValue == value) return kind;
    }
    return OurAiThreadKind.individual;
  }
}

/// Papel de quem enviou a mensagem no histórico da OUR AI.
enum OurAiSenderRole {
  partnerBlue(
    firestoreValue: 'partner_blue',
    gatewayTheme: 'blue',
  ),
  partnerPink(
    firestoreValue: 'partner_pink',
    gatewayTheme: 'pink',
  ),
  assistant(
    firestoreValue: 'assistant',
    gatewayTheme: 'assistant',
  );

  const OurAiSenderRole({
    required this.firestoreValue,
    required this.gatewayTheme,
  });

  final String firestoreValue;
  final String gatewayTheme;

  static OurAiSenderRole fromFirestore(String? value) {
    for (final role in OurAiSenderRole.values) {
      if (role.firestoreValue == value) return role;
    }
    return OurAiSenderRole.assistant;
  }

  static OurAiSenderRole fromPartnerTheme(bool isBlueTheme) =>
      isBlueTheme ? OurAiSenderRole.partnerBlue : OurAiSenderRole.partnerPink;
}

/// Estado opcional de uma prévia de ação estruturada associada à mensagem.
enum OurAiActionStatus {
  pending('pending'),
  confirmed('confirmed'),
  cancelled('cancelled'),
  failed('failed');

  const OurAiActionStatus(this.firestoreValue);
  final String firestoreValue;

  static OurAiActionStatus? fromFirestore(String? value) {
    if (value == null || value.isEmpty) return null;
    for (final s in OurAiActionStatus.values) {
      if (s.firestoreValue == value) return s;
    }
    return null;
  }
}

/// Contabilização de tokens e custo associado a uma resposta da OUR AI.
class OurAiTokenUsage {
  const OurAiTokenUsage({
    required this.provider,
    required this.model,
    required this.inputTokens,
    required this.cachedInputTokens,
    required this.outputTokens,
    required this.reasoningTokens,
    required this.estimatedCostUsd,
    required this.estimatedCostBrl,
    this.idempotentReplay = false,
  });

  final String provider;
  final String model;
  final int inputTokens;
  final int cachedInputTokens;
  final int outputTokens;
  final int reasoningTokens;
  final double estimatedCostUsd;
  final double estimatedCostBrl;
  final bool idempotentReplay;

  bool get isSimulated => provider == 'simulated';

  Map<String, dynamic> toJson() => {
        'provider': provider,
        'model': model,
        'inputTokens': inputTokens,
        'cachedInputTokens': cachedInputTokens,
        'outputTokens': outputTokens,
        'reasoningTokens': reasoningTokens,
        'estimatedCostUsd': estimatedCostUsd,
        'estimatedCostBrl': estimatedCostBrl,
        'idempotentReplay': idempotentReplay,
      };

  String toJsonString() => jsonEncode(toJson());

  static OurAiTokenUsage? tryFromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return OurAiTokenUsage(
        provider: (decoded['provider'] as String?) ?? 'simulated',
        model: (decoded['model'] as String?) ?? 'gpt-6-luna',
        inputTokens: (decoded['inputTokens'] as num?)?.toInt() ?? 0,
        cachedInputTokens: (decoded['cachedInputTokens'] as num?)?.toInt() ?? 0,
        outputTokens: (decoded['outputTokens'] as num?)?.toInt() ?? 0,
        reasoningTokens: (decoded['reasoningTokens'] as num?)?.toInt() ?? 0,
        estimatedCostUsd: (decoded['estimatedCostUsd'] as num?)?.toDouble() ?? 0,
        estimatedCostBrl: (decoded['estimatedCostBrl'] as num?)?.toDouble() ?? 0,
        idempotentReplay: (decoded['idempotentReplay'] as bool?) ?? false,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Utilitário compartilhado de conversão segura de datas do Firestore.
DateTime parseOurAiDateTime(dynamic raw, {DateTime? fallback}) {
  if (raw is Timestamp) return raw.toDate().toLocal();
  if (raw is DateTime) return raw.toLocal();
  if (raw is String && raw.trim().isNotEmpty) {
    return DateTime.tryParse(raw.trim())?.toLocal() ??
        (fallback ?? DateTime.now());
  }
  if (raw is int) {
    return DateTime.fromMillisecondsSinceEpoch(raw).toLocal();
  }
  return fallback ?? DateTime.now();
}

/// Modelo oficial de mensagem da OUR AI para Chat Individual e Chat Compartilhado.
///
/// Respeita estritamente os campos e limites definidos em `firebase/firestore.rules`:
/// - `ai_private_messages` (`visibility = 'private'`, `threadKind = 'individual'`)
/// - `ai_shared_messages` (`visibility = 'shared'`, `threadKind = 'shared'`, `aiRequested`)
class OurAiMessageModel {
  const OurAiMessageModel({
    required this.id,
    required this.coupleId,
    required this.ownerUid,
    required this.visibility,
    required this.threadKind,
    required this.senderUid,
    required this.senderRole,
    required this.senderName,
    required this.text,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
    this.aiRequested = true,
    this.replyToMessageId,
    this.attachmentJson,
    this.pendingActionJson,
    this.actionStatus,
    this.tokenUsage,
  });

  /// Também usado como `clientMessageId` de idempotência para chamadas ao gateway.
  final String id;
  final String coupleId;

  /// UID do autor/solicitante humano (obrigatório nas Firestore Rules como `ownerUid == auth.uid`).
  final String ownerUid;
  final VisibilityScope visibility;
  final OurAiThreadKind threadKind;

  /// UID real do usuário ou `'our_ai'` quando enviada pela assistente.
  final String senderUid;
  final OurAiSenderRole senderRole;
  final String senderName;

  /// No Chat Compartilhado, indica se a mensagem solicitou explicitamente resposta da IA.
  final bool aiRequested;

  final String text;
  final String? replyToMessageId;
  final String? attachmentJson;
  final String? pendingActionJson;
  final OurAiActionStatus? actionStatus;
  final OurAiTokenUsage? tokenUsage;

  final String createdBy;
  final DateTime createdAt;
  final String updatedBy;
  final DateTime updatedAt;

  bool get isFromAi =>
      senderRole == OurAiSenderRole.assistant || senderUid == 'our_ai';

  bool get isBluePartner => senderRole == OurAiSenderRole.partnerBlue;

  bool get isSimulatedResponse =>
      isFromAi && (tokenUsage?.isSimulated ?? true);

  String get normalizedText =>
      text.trim().length > 4000 ? text.trim().substring(0, 4000) : text.trim();

  OurAiMessageModel copyWith({
    String? id,
    String? coupleId,
    String? ownerUid,
    VisibilityScope? visibility,
    OurAiThreadKind? threadKind,
    String? senderUid,
    OurAiSenderRole? senderRole,
    String? senderName,
    bool? aiRequested,
    String? text,
    String? replyToMessageId,
    String? attachmentJson,
    String? pendingActionJson,
    OurAiActionStatus? actionStatus,
    OurAiTokenUsage? tokenUsage,
    String? createdBy,
    DateTime? createdAt,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return OurAiMessageModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      ownerUid: ownerUid ?? this.ownerUid,
      visibility: visibility ?? this.visibility,
      threadKind: threadKind ?? this.threadKind,
      senderUid: senderUid ?? this.senderUid,
      senderRole: senderRole ?? this.senderRole,
      senderName: senderName ?? this.senderName,
      aiRequested: aiRequested ?? this.aiRequested,
      text: text ?? this.text,
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
      attachmentJson: attachmentJson ?? this.attachmentJson,
      pendingActionJson: pendingActionJson ?? this.pendingActionJson,
      actionStatus: actionStatus ?? this.actionStatus,
      tokenUsage: tokenUsage ?? this.tokenUsage,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Mapa exato (18 chaves) aceito por `ai_private_messages` nas Firestore Rules.
  Map<String, dynamic> toPrivateFirestoreMap({bool useTimestamp = true}) {
    final safeSenderName = senderName.trim().isEmpty
        ? 'Integrante'
        : (senderName.trim().length > 80
            ? senderName.trim().substring(0, 80)
            : senderName.trim());

    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': ownerUid,
      'visibility': VisibilityScope.privateScope.firestoreValue,
      'threadKind': OurAiThreadKind.individual.firestoreValue,
      'senderUid': senderUid,
      'senderRole': senderRole.firestoreValue,
      'senderName': safeSenderName,
      'text': normalizedText,
      'replyToMessageId': replyToMessageId,
      'attachmentJson': attachmentJson,
      'pendingActionJson': pendingActionJson,
      'actionStatus': actionStatus?.firestoreValue,
      'tokenUsageJson': tokenUsage?.toJsonString(),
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

  /// Mapa exato (19 chaves, incluindo `aiRequested`) aceito por `ai_shared_messages`.
  Map<String, dynamic> toSharedFirestoreMap({bool useTimestamp = true}) {
    final safeSenderName = senderName.trim().isEmpty
        ? 'Integrante'
        : (senderName.trim().length > 80
            ? senderName.trim().substring(0, 80)
            : senderName.trim());

    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': ownerUid,
      'visibility': VisibilityScope.shared.firestoreValue,
      'threadKind': OurAiThreadKind.shared.firestoreValue,
      'senderUid': senderUid,
      'senderRole': senderRole.firestoreValue,
      'senderName': safeSenderName,
      'aiRequested': aiRequested,
      'text': normalizedText,
      'replyToMessageId': replyToMessageId,
      'attachmentJson': attachmentJson,
      'pendingActionJson': pendingActionJson,
      'actionStatus': actionStatus?.firestoreValue,
      'tokenUsageJson': tokenUsage?.toJsonString(),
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

  factory OurAiMessageModel.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    final rawThread = map['threadKind'] as String?;
    final threadKind = OurAiThreadKind.fromFirestore(rawThread);
    final rawVis = map['visibility'] as String?;
    final visibility = rawVis != null
        ? VisibilityScope.fromFirestore(rawVis)
        : (threadKind == OurAiThreadKind.shared
            ? VisibilityScope.shared
            : VisibilityScope.privateScope);

    return OurAiMessageModel(
      id: (map['id'] as String?) ?? documentId ?? '',
      coupleId: (map['coupleId'] as String?) ?? '',
      ownerUid: (map['ownerUid'] as String?) ?? '',
      visibility: visibility,
      threadKind: threadKind,
      senderUid: (map['senderUid'] as String?) ?? '',
      senderRole: OurAiSenderRole.fromFirestore(map['senderRole'] as String?),
      senderName: (map['senderName'] as String?) ?? 'OUR AI',
      aiRequested: (map['aiRequested'] as bool?) ??
          (threadKind == OurAiThreadKind.individual),
      text: (map['text'] as String?) ?? '',
      replyToMessageId: map['replyToMessageId'] as String?,
      attachmentJson: map['attachmentJson'] as String?,
      pendingActionJson: map['pendingActionJson'] as String?,
      actionStatus: OurAiActionStatus.fromFirestore(map['actionStatus'] as String?),
      tokenUsage:
          OurAiTokenUsage.tryFromJsonString(map['tokenUsageJson'] as String?),
      createdBy: (map['createdBy'] as String?) ?? (map['ownerUid'] as String?) ?? '',
      createdAt: parseOurAiDateTime(map['createdAt']),
      updatedBy: (map['updatedBy'] as String?) ?? (map['ownerUid'] as String?) ?? '',
      updatedAt: parseOurAiDateTime(map['updatedAt']),
    );
  }
}
