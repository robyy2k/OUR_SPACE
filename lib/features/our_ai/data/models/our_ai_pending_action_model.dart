import 'dart:convert';

import 'our_ai_message_model.dart';
import 'our_ai_tool_definition.dart';

/// Par chave/valor exibido no cartão visual de prévia de ação da OUR AI.
class OurAiActionDetailItem {
  const OurAiActionDetailItem({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  Map<String, dynamic> toJson() => {
        'label': label,
        'value': value,
      };

  factory OurAiActionDetailItem.fromJson(Map<String, dynamic> json) {
    return OurAiActionDetailItem(
      label: (json['label'] as String?) ?? '',
      value: (json['value'] as String?) ?? '',
    );
  }
}

/// Prévia estruturada e auditável de uma ação de escrita proposta pela OUR AI.
///
/// Regras obrigatórias de segurança (Fase 4):
/// - Nenhuma ação de escrita executa sem confirmação explícita do usuário.
/// - Possui `actionId` único, `expiresAt` e `payloadDigest` para impedir
///   duplicidade, expiração silenciosa ou confirmação de prévia adulterada.
class OurAiPendingActionModel {
  const OurAiPendingActionModel({
    required this.actionId,
    required this.toolName,
    required this.module,
    required this.operationType,
    required this.threadKind,
    required this.coupleId,
    required this.requestedByUid,
    required this.requestedByName,
    required this.title,
    required this.summary,
    required this.details,
    required this.parameters,
    required this.createdAt,
    required this.expiresAt,
    required this.payloadDigest,
    this.isDestructive = false,
    this.destructiveWarning,
    this.targetRecordId,
    this.targetRecordLabel,
    this.status = OurAiActionStatus.pending,
    this.executedAt,
    this.executionResultMessage,
    this.errorMessage,
    this.createdRecordId,
  });

  static const Duration defaultTtl = Duration(minutes: 15);

  final String actionId;
  final String toolName;
  final OurAiToolModule module;

  /// `'create'` | `'update'` | `'delete'` | `'batch'`
  final String operationType;
  final OurAiThreadKind threadKind;
  final String coupleId;
  final String requestedByUid;
  final String requestedByName;
  final String title;
  final String summary;
  final List<OurAiActionDetailItem> details;
  final Map<String, dynamic> parameters;
  final bool isDestructive;
  final String? destructiveWarning;
  final String? targetRecordId;
  final String? targetRecordLabel;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String payloadDigest;
  final OurAiActionStatus status;
  final DateTime? executedAt;
  final String? executionResultMessage;
  final String? errorMessage;
  final String? createdRecordId;

  bool isExpired([DateTime? now]) => (now ?? DateTime.now()).isAfter(expiresAt);

  bool get isPending => status == OurAiActionStatus.pending;

  bool get isConfirmed => status == OurAiActionStatus.confirmed;

  bool get isCancelled => status == OurAiActionStatus.cancelled;

  bool get isFailed => status == OurAiActionStatus.failed;

  bool verifyDigest() {
    final expected = computeDigest(
      actionId: actionId,
      toolName: toolName,
      module: module,
      operationType: operationType,
      threadKind: threadKind,
      coupleId: coupleId,
      requestedByUid: requestedByUid,
      parameters: parameters,
      createdAt: createdAt,
      expiresAt: expiresAt,
      isDestructive: isDestructive,
      targetRecordId: targetRecordId,
    );
    return payloadDigest == expected;
  }

  /// Gera a prévia assinada com digest canônico e expiração explícita.
  factory OurAiPendingActionModel.createSigned({
    required String actionId,
    required String toolName,
    required OurAiToolModule module,
    required String operationType,
    required OurAiThreadKind threadKind,
    required String coupleId,
    required String requestedByUid,
    required String requestedByName,
    required String title,
    required String summary,
    required List<OurAiActionDetailItem> details,
    required Map<String, dynamic> parameters,
    bool isDestructive = false,
    String? destructiveWarning,
    String? targetRecordId,
    String? targetRecordLabel,
    DateTime? createdAt,
    Duration ttl = defaultTtl,
  }) {
    final created = createdAt ?? DateTime.now();
    final expires = created.add(ttl);
    final frozenParams = Map<String, dynamic>.unmodifiable(
      _canonicalizeNode(parameters) as Map<String, dynamic>,
    );
    final digest = computeDigest(
      actionId: actionId,
      toolName: toolName,
      module: module,
      operationType: operationType,
      threadKind: threadKind,
      coupleId: coupleId,
      requestedByUid: requestedByUid,
      parameters: frozenParams,
      createdAt: created,
      expiresAt: expires,
      isDestructive: isDestructive,
      targetRecordId: targetRecordId,
    );

    return OurAiPendingActionModel(
      actionId: actionId,
      toolName: toolName,
      module: module,
      operationType: operationType,
      threadKind: threadKind,
      coupleId: coupleId,
      requestedByUid: requestedByUid,
      requestedByName: requestedByName,
      title: title,
      summary: summary,
      details: details,
      parameters: frozenParams,
      isDestructive: isDestructive,
      destructiveWarning: destructiveWarning,
      targetRecordId: targetRecordId,
      targetRecordLabel: targetRecordLabel,
      createdAt: created,
      expiresAt: expires,
      payloadDigest: digest,
    );
  }

  static String computeDigest({
    required String actionId,
    required String toolName,
    required OurAiToolModule module,
    required String operationType,
    required OurAiThreadKind threadKind,
    required String coupleId,
    required String requestedByUid,
    required Map<String, dynamic> parameters,
    required DateTime createdAt,
    required DateTime expiresAt,
    required bool isDestructive,
    String? targetRecordId,
  }) {
    final canonical = jsonEncode({
      'actionId': actionId,
      'toolName': toolName,
      'module': module.code,
      'operationType': operationType,
      'threadKind': threadKind.firestoreValue,
      'coupleId': coupleId,
      'requestedByUid': requestedByUid,
      'parameters': _canonicalizeNode(parameters),
      'createdAtMs': createdAt.millisecondsSinceEpoch,
      'expiresAtMs': expiresAt.millisecondsSinceEpoch,
      'isDestructive': isDestructive,
      'targetRecordId': targetRecordId,
    });

    // Duplo FNV-1a 64-bit combinado para assinatura determinística portátil em Dart.
    final bytes = utf8.encode(canonical);
    final h1 = _fnv1a64(bytes, 0xcbf29ce484222325);
    final h2 = _fnv1a64(bytes.reversed.toList(), 0x84222325cbf29ce4);
    return '${h1.toRadixString(16).padLeft(16, '0')}'
        '${h2.toRadixString(16).padLeft(16, '0')}';
  }

  static int _fnv1a64(List<int> bytes, int seed) {
    const int prime = 0x100000001b3;
    int hash = seed;
    for (final b in bytes) {
      hash ^= b & 0xff;
      hash = (hash * prime) & 0x7fffffffffffffff;
    }
    return hash;
  }

  static dynamic _canonicalizeNode(dynamic node) {
    if (node is Map) {
      final sortedKeys = node.keys.map((k) => k.toString()).toList()..sort();
      return {
        for (final k in sortedKeys) k: _canonicalizeNode(node[k]),
      };
    }
    if (node is List) {
      return node.map(_canonicalizeNode).toList();
    }
    return node;
  }

  OurAiPendingActionModel copyWith({
    OurAiActionStatus? status,
    DateTime? executedAt,
    String? executionResultMessage,
    String? errorMessage,
    bool clearErrorMessage = false,
    String? createdRecordId,
  }) {
    return OurAiPendingActionModel(
      actionId: actionId,
      toolName: toolName,
      module: module,
      operationType: operationType,
      threadKind: threadKind,
      coupleId: coupleId,
      requestedByUid: requestedByUid,
      requestedByName: requestedByName,
      title: title,
      summary: summary,
      details: details,
      parameters: parameters,
      isDestructive: isDestructive,
      destructiveWarning: destructiveWarning,
      targetRecordId: targetRecordId,
      targetRecordLabel: targetRecordLabel,
      createdAt: createdAt,
      expiresAt: expiresAt,
      payloadDigest: payloadDigest,
      status: status ?? this.status,
      executedAt: executedAt ?? this.executedAt,
      executionResultMessage:
          executionResultMessage ?? this.executionResultMessage,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      createdRecordId: createdRecordId ?? this.createdRecordId,
    );
  }

  Map<String, dynamic> toJson() => {
        'actionId': actionId,
        'toolName': toolName,
        'module': module.code,
        'operationType': operationType,
        'threadKind': threadKind.firestoreValue,
        'coupleId': coupleId,
        'requestedByUid': requestedByUid,
        'requestedByName': requestedByName,
        'title': title,
        'summary': summary,
        'details': details.map((d) => d.toJson()).toList(),
        'parameters': parameters,
        'isDestructive': isDestructive,
        'destructiveWarning': destructiveWarning,
        'targetRecordId': targetRecordId,
        'targetRecordLabel': targetRecordLabel,
        'createdAtMs': createdAt.millisecondsSinceEpoch,
        'expiresAtMs': expiresAt.millisecondsSinceEpoch,
        'payloadDigest': payloadDigest,
        'status': status.firestoreValue,
        'executedAtMs': executedAt?.millisecondsSinceEpoch,
        'executionResultMessage': executionResultMessage,
        'errorMessage': errorMessage,
        'createdRecordId': createdRecordId,
      };

  String toJsonString() => jsonEncode(toJson());

  static OurAiPendingActionModel? tryFromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return tryFromJsonMap(decoded);
    } catch (_) {
      return null;
    }
  }

  static OurAiPendingActionModel? tryFromJsonMap(Map<String, dynamic> json) {
    final actionId = (json['actionId'] as String?)?.trim() ?? '';
    final toolName = (json['toolName'] as String?)?.trim() ?? '';
    if (actionId.isEmpty || toolName.isEmpty) return null;

    final rawDetails = json['details'] as List<dynamic>? ?? const [];
    final details = rawDetails
        .whereType<Map>()
        .map(
          (item) => OurAiActionDetailItem.fromJson(
            Map<String, dynamic>.from(item),
          ),
        )
        .toList();

    final createdAtMs = (json['createdAtMs'] as num?)?.toInt();
    final expiresAtMs = (json['expiresAtMs'] as num?)?.toInt();
    final executedAtMs = (json['executedAtMs'] as num?)?.toInt();

    return OurAiPendingActionModel(
      actionId: actionId,
      toolName: toolName,
      module: OurAiToolModule.fromCode(json['module'] as String?),
      operationType: (json['operationType'] as String?) ?? 'create',
      threadKind: OurAiThreadKind.fromFirestore(json['threadKind'] as String?),
      coupleId: (json['coupleId'] as String?) ?? '',
      requestedByUid: (json['requestedByUid'] as String?) ?? '',
      requestedByName: (json['requestedByName'] as String?) ?? 'Integrante',
      title: (json['title'] as String?) ?? 'Prévia de ação',
      summary: (json['summary'] as String?) ?? '',
      details: details,
      parameters: json['parameters'] is Map
          ? Map<String, dynamic>.from(json['parameters'] as Map)
          : const {},
      isDestructive: json['isDestructive'] == true,
      destructiveWarning: json['destructiveWarning'] as String?,
      targetRecordId: json['targetRecordId'] as String?,
      targetRecordLabel: json['targetRecordLabel'] as String?,
      createdAt: createdAtMs != null
          ? DateTime.fromMillisecondsSinceEpoch(createdAtMs)
          : DateTime.now(),
      expiresAt: expiresAtMs != null
          ? DateTime.fromMillisecondsSinceEpoch(expiresAtMs)
          : DateTime.now(),
      payloadDigest: (json['payloadDigest'] as String?) ?? '',
      status: OurAiActionStatus.fromFirestore(json['status'] as String?) ??
          OurAiActionStatus.pending,
      executedAt: executedAtMs != null
          ? DateTime.fromMillisecondsSinceEpoch(executedAtMs)
          : null,
      executionResultMessage: json['executionResultMessage'] as String?,
      errorMessage: json['errorMessage'] as String?,
      createdRecordId: json['createdRecordId'] as String?,
    );
  }
}
