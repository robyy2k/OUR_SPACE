import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';
import 'our_ai_message_model.dart';

/// Categorias oficiais de memória suportadas pelas Firestore Rules da OUR AI.
enum OurAiMemoryCategory {
  preference(
    firestoreValue: 'preference',
    label: 'Preferência',
  ),
  routine(
    firestoreValue: 'routine',
    label: 'Rotina',
  ),
  financeRule(
    firestoreValue: 'finance_rule',
    label: 'Regra financeira',
  ),
  relationship(
    firestoreValue: 'relationship',
    label: 'Relacionamento',
  ),
  goalContext(
    firestoreValue: 'goal_context',
    label: 'Contexto de meta',
  ),
  constraint(
    firestoreValue: 'constraint',
    label: 'Restrição',
  );

  const OurAiMemoryCategory({
    required this.firestoreValue,
    required this.label,
  });

  final String firestoreValue;
  final String label;

  static OurAiMemoryCategory fromFirestore(String? value) {
    for (final c in OurAiMemoryCategory.values) {
      if (c.firestoreValue == value) return c;
    }
    return OurAiMemoryCategory.preference;
  }
}

/// Modelo oficial de memória da OUR AI (`ai_memories_private` e `ai_memories_shared`).
///
/// Isolamento estrito:
/// - Memória privada (`visibility == VisibilityScope.privateScope`) pertence
///   exclusivamente ao `ownerUid` e tem `sourceThreadKind == individual`.
/// - Memória compartilhada (`visibility == VisibilityScope.shared`) é visível e
///   gerenciável pelos dois integrantes do casal.
class OurAiMemoryModel {
  const OurAiMemoryModel({
    required this.id,
    required this.coupleId,
    required this.ownerUid,
    required this.visibility,
    required this.category,
    required this.content,
    required this.sourceThreadKind,
    required this.isPinned,
    required this.confidence,
    required this.lastUsedAt,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
  });

  final String id;
  final String coupleId;
  final String ownerUid;
  final VisibilityScope visibility;
  final OurAiMemoryCategory category;
  final String content;
  final OurAiThreadKind sourceThreadKind;
  final bool isPinned;
  final double confidence;
  final DateTime lastUsedAt;
  final String createdBy;
  final DateTime createdAt;
  final String updatedBy;
  final DateTime updatedAt;

  bool get isPrivate => visibility == VisibilityScope.privateScope;
  bool get isShared => visibility == VisibilityScope.shared;

  OurAiMemoryModel copyWith({
    String? id,
    String? coupleId,
    String? ownerUid,
    VisibilityScope? visibility,
    OurAiMemoryCategory? category,
    String? content,
    OurAiThreadKind? sourceThreadKind,
    bool? isPinned,
    double? confidence,
    DateTime? lastUsedAt,
    String? createdBy,
    DateTime? createdAt,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return OurAiMemoryModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      ownerUid: ownerUid ?? this.ownerUid,
      visibility: visibility ?? this.visibility,
      category: category ?? this.category,
      content: content ?? this.content,
      sourceThreadKind: sourceThreadKind ?? this.sourceThreadKind,
      isPinned: isPinned ?? this.isPinned,
      confidence: confidence ?? this.confidence,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Mapa exato aceito por `ai_memories_private` e `ai_memories_shared`.
  Map<String, dynamic> toFirestoreMap({bool useTimestamp = true}) {
    final trimmedContent = content.trim();
    final safeContent = trimmedContent.length > 280
        ? trimmedContent.substring(0, 280)
        : trimmedContent;

    final effectiveVisibility = isPrivate
        ? VisibilityScope.privateScope.firestoreValue
        : VisibilityScope.shared.firestoreValue;

    // Firestore Rules exigem sourceThreadKind == 'individual' em ai_memories_private.
    final effectiveSourceThread = isPrivate
        ? OurAiThreadKind.individual.firestoreValue
        : sourceThreadKind.firestoreValue;

    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': ownerUid,
      'visibility': effectiveVisibility,
      'category': category.firestoreValue,
      'content': safeContent,
      'sourceThreadKind': effectiveSourceThread,
      'isPinned': isPinned,
      'confidence': confidence.clamp(0.0, 1.0),
      'lastUsedAt': useTimestamp
          ? Timestamp.fromDate(lastUsedAt)
          : lastUsedAt.toIso8601String(),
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

  factory OurAiMemoryModel.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    final visRaw = map['visibility'] as String?;
    final visibility = visRaw == VisibilityScope.privateScope.firestoreValue
        ? VisibilityScope.privateScope
        : VisibilityScope.shared;

    return OurAiMemoryModel(
      id: (map['id'] as String?) ?? documentId ?? '',
      coupleId: (map['coupleId'] as String?) ?? '',
      ownerUid: (map['ownerUid'] as String?) ?? '',
      visibility: visibility,
      category: OurAiMemoryCategory.fromFirestore(map['category'] as String?),
      content: (map['content'] as String?) ?? '',
      sourceThreadKind:
          OurAiThreadKind.fromFirestore(map['sourceThreadKind'] as String?),
      isPinned: (map['isPinned'] as bool?) ?? false,
      confidence: (map['confidence'] as num?)?.toDouble() ?? 1.0,
      lastUsedAt: parseOurAiDateTime(map['lastUsedAt']),
      createdBy:
          (map['createdBy'] as String?) ?? (map['ownerUid'] as String?) ?? '',
      createdAt: parseOurAiDateTime(map['createdAt']),
      updatedBy:
          (map['updatedBy'] as String?) ?? (map['ownerUid'] as String?) ?? '',
      updatedAt: parseOurAiDateTime(map['updatedAt']),
    );
  }
}
