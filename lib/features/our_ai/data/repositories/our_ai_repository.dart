import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';
import '../models/our_ai_memory_model.dart';
import '../models/our_ai_message_model.dart';
import '../models/our_ai_thread_summary_model.dart';
import '../models/our_ai_usage_model.dart';

/// Contrato de persistência e sincronização em tempo real do módulo OUR AI.
abstract class OurAiRepository {
  Stream<List<OurAiMessageModel>> watchPrivateMessages({
    required String coupleId,
    required String viewerUid,
  });

  Stream<List<OurAiMessageModel>> watchSharedMessages({
    required String coupleId,
  });

  Stream<List<OurAiMemoryModel>> watchPrivateMemories({
    required String coupleId,
    required String viewerUid,
  });

  Stream<List<OurAiMemoryModel>> watchSharedMemories({
    required String coupleId,
  });

  Stream<OurAiThreadSummaryModel?> watchThreadSummary({
    required String coupleId,
    required OurAiThreadKind threadKind,
    required String viewerUid,
  });

  Stream<OurAiUsageModel?> watchMonthlyUsage({
    required String coupleId,
    required String monthKey,
  });

  Future<OurAiMessageModel> saveMessage({
    required OurAiMessageModel message,
  });

  Future<void> updateMessageActionStatus({
    required String coupleId,
    required OurAiThreadKind threadKind,
    required String messageId,
    required OurAiActionStatus actionStatus,
    required String actorUid,
    String? pendingActionJson,
  });

  Future<void> deleteMessage({
    required String coupleId,
    required OurAiThreadKind threadKind,
    required String messageId,
  });

  Future<OurAiMemoryModel> upsertMemory({
    required OurAiMemoryModel memory,
  });

  Future<void> deleteMemory({
    required String coupleId,
    required String memoryId,
    required VisibilityScope visibility,
  });

  Future<OurAiThreadSummaryModel> upsertThreadSummary({
    required OurAiThreadSummaryModel summary,
  });

  Future<OurAiUsageModel> recordUsageDelta({
    required String coupleId,
    required String actorUid,
    required String monthKey,
    required OurAiTokenUsage tokenUsage,
  });
}

/// Implementação oficial em Cloud Firestore para as subcoleções da Fase 2:
/// - `/couples/{coupleId}/ai_private_messages`
/// - `/couples/{coupleId}/ai_shared_messages`
/// - `/couples/{coupleId}/ai_memories_private`
/// - `/couples/{coupleId}/ai_memories_shared`
/// - `/couples/{coupleId}/ai_thread_summaries`
/// - `/couples/{coupleId}/ai_usage_monthly`
class FirebaseOurAiRepository implements OurAiRepository {
  FirebaseOurAiRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _coupleDoc(String coupleId) =>
      _firestore.collection('couples').doc(coupleId);

  CollectionReference<Map<String, dynamic>> _privateMessagesCol(
    String coupleId,
  ) =>
      _coupleDoc(coupleId).collection('ai_private_messages');

  CollectionReference<Map<String, dynamic>> _sharedMessagesCol(
    String coupleId,
  ) =>
      _coupleDoc(coupleId).collection('ai_shared_messages');

  CollectionReference<Map<String, dynamic>> _privateMemoriesCol(
    String coupleId,
  ) =>
      _coupleDoc(coupleId).collection('ai_memories_private');

  CollectionReference<Map<String, dynamic>> _sharedMemoriesCol(
    String coupleId,
  ) =>
      _coupleDoc(coupleId).collection('ai_memories_shared');

  CollectionReference<Map<String, dynamic>> _summariesCol(String coupleId) =>
      _coupleDoc(coupleId).collection('ai_thread_summaries');

  CollectionReference<Map<String, dynamic>> _usageMonthlyCol(String coupleId) =>
      _coupleDoc(coupleId).collection('ai_usage_monthly');

  @override
  Stream<List<OurAiMessageModel>> watchPrivateMessages({
    required String coupleId,
    required String viewerUid,
  }) {
    return _privateMessagesCol(coupleId)
        .where('ownerUid', isEqualTo: viewerUid)
        .where('visibility', isEqualTo: VisibilityScope.privateScope.firestoreValue)
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(
                (doc) => OurAiMessageModel.fromFirestoreMap(
                  doc.data(),
                  documentId: doc.id,
                ),
              )
              .toList(),
        );
  }

  @override
  Stream<List<OurAiMessageModel>> watchSharedMessages({
    required String coupleId,
  }) {
    return _sharedMessagesCol(coupleId)
        .where('visibility', isEqualTo: VisibilityScope.shared.firestoreValue)
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(
                (doc) => OurAiMessageModel.fromFirestoreMap(
                  doc.data(),
                  documentId: doc.id,
                ),
              )
              .toList(),
        );
  }

  @override
  Stream<List<OurAiMemoryModel>> watchPrivateMemories({
    required String coupleId,
    required String viewerUid,
  }) {
    return _privateMemoriesCol(coupleId)
        .where('ownerUid', isEqualTo: viewerUid)
        .where('visibility', isEqualTo: VisibilityScope.privateScope.firestoreValue)
        .orderBy('isPinned', descending: true)
        .orderBy('lastUsedAt', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(
                (doc) => OurAiMemoryModel.fromFirestoreMap(
                  doc.data(),
                  documentId: doc.id,
                ),
              )
              .toList(),
        );
  }

  @override
  Stream<List<OurAiMemoryModel>> watchSharedMemories({
    required String coupleId,
  }) {
    return _sharedMemoriesCol(coupleId)
        .where('visibility', isEqualTo: VisibilityScope.shared.firestoreValue)
        .orderBy('isPinned', descending: true)
        .orderBy('lastUsedAt', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(
                (doc) => OurAiMemoryModel.fromFirestoreMap(
                  doc.data(),
                  documentId: doc.id,
                ),
              )
              .toList(),
        );
  }

  @override
  Stream<OurAiThreadSummaryModel?> watchThreadSummary({
    required String coupleId,
    required OurAiThreadKind threadKind,
    required String viewerUid,
  }) {
    final docId = OurAiThreadSummaryModel.resolveDocumentId(
      threadKind: threadKind,
      ownerUid: viewerUid,
    );
    return _summariesCol(coupleId).doc(docId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return OurAiThreadSummaryModel.fromFirestoreMap(
        doc.data()!,
        documentId: doc.id,
      );
    });
  }

  @override
  Stream<OurAiUsageModel?> watchMonthlyUsage({
    required String coupleId,
    required String monthKey,
  }) {
    return _usageMonthlyCol(coupleId).doc(monthKey).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return OurAiUsageModel.fromFirestoreMap(
        doc.data()!,
        documentId: doc.id,
      );
    });
  }

  @override
  Future<OurAiMessageModel> saveMessage({
    required OurAiMessageModel message,
  }) async {
    if (message.threadKind == OurAiThreadKind.shared) {
      final docRef = _sharedMessagesCol(message.coupleId).doc(message.id);
      await docRef.set(message.toSharedFirestoreMap());
    } else {
      final docRef = _privateMessagesCol(message.coupleId).doc(message.id);
      await docRef.set(message.toPrivateFirestoreMap());
    }
    return message;
  }

  @override
  Future<void> updateMessageActionStatus({
    required String coupleId,
    required OurAiThreadKind threadKind,
    required String messageId,
    required OurAiActionStatus actionStatus,
    required String actorUid,
    String? pendingActionJson,
  }) async {
    final col = threadKind == OurAiThreadKind.shared
        ? _sharedMessagesCol(coupleId)
        : _privateMessagesCol(coupleId);
    final payload = <String, dynamic>{
      'actionStatus': actionStatus.firestoreValue,
      'updatedBy': actorUid,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    };
    if (pendingActionJson != null) {
      payload['pendingActionJson'] = pendingActionJson;
    }
    await col.doc(messageId).update(payload);
  }

  @override
  Future<void> deleteMessage({
    required String coupleId,
    required OurAiThreadKind threadKind,
    required String messageId,
  }) async {
    final col = threadKind == OurAiThreadKind.shared
        ? _sharedMessagesCol(coupleId)
        : _privateMessagesCol(coupleId);
    await col.doc(messageId).delete();
  }

  @override
  Future<OurAiMemoryModel> upsertMemory({
    required OurAiMemoryModel memory,
  }) async {
    final col = memory.isPrivate
        ? _privateMemoriesCol(memory.coupleId)
        : _sharedMemoriesCol(memory.coupleId);
    final docRef = col.doc(memory.id);
    final existing = await docRef.get();

    if (!existing.exists || existing.data() == null) {
      await docRef.set(memory.toFirestoreMap());
      return memory;
    }

    // Respeita strict diff keys da regra de update sem alterar createdBy/createdAt.
    await docRef.update({
      'category': memory.category.firestoreValue,
      'content': memory.content.trim().length > 280
          ? memory.content.trim().substring(0, 280)
          : memory.content.trim(),
      'isPinned': memory.isPinned,
      'confidence': memory.confidence.clamp(0.0, 1.0),
      'lastUsedAt': Timestamp.fromDate(memory.lastUsedAt),
      'updatedBy': memory.updatedBy,
      'updatedAt': Timestamp.fromDate(memory.updatedAt),
    });
    return memory;
  }

  @override
  Future<void> deleteMemory({
    required String coupleId,
    required String memoryId,
    required VisibilityScope visibility,
  }) async {
    final col = visibility == VisibilityScope.privateScope
        ? _privateMemoriesCol(coupleId)
        : _sharedMemoriesCol(coupleId);
    await col.doc(memoryId).delete();
  }

  @override
  Future<OurAiThreadSummaryModel> upsertThreadSummary({
    required OurAiThreadSummaryModel summary,
  }) async {
    final docRef = _summariesCol(summary.coupleId).doc(summary.id);
    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists || snap.data() == null) {
        tx.set(docRef, summary.toFirestoreMap());
        return summary;
      }

      final currentCount =
          (snap.data()!['coveredMessageCount'] as num?)?.toInt() ?? 0;
      final monotonicCount = summary.coveredMessageCount >= currentCount
          ? summary.coveredMessageCount
          : currentCount;
      final trimmed = summary.summaryText.trim();
      final safeText =
          trimmed.length > 3000 ? trimmed.substring(0, 3000) : trimmed;

      tx.update(docRef, {
        'summaryText': safeText,
        'coveredMessageCount': monotonicCount,
        'lastMessageCreatedAt':
            Timestamp.fromDate(summary.lastMessageCreatedAt),
        'updatedBy': summary.updatedBy,
        'updatedAt': Timestamp.fromDate(summary.updatedAt),
      });

      return summary.copyWith(coveredMessageCount: monotonicCount);
    });
  }

  @override
  Future<OurAiUsageModel> recordUsageDelta({
    required String coupleId,
    required String actorUid,
    required String monthKey,
    required OurAiTokenUsage tokenUsage,
  }) async {
    final docRef = _usageMonthlyCol(coupleId).doc(monthKey);
    final now = DateTime.now();

    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists || snap.data() == null) {
        final created = OurAiUsageModel.empty(
          coupleId: coupleId,
          ownerUid: actorUid,
          monthKey: monthKey,
          now: now,
        ).accumulate(
          actorUid: actorUid,
          delta: tokenUsage,
          now: now,
        );
        tx.set(docRef, created.toFirestoreMap());
        return created;
      }

      final current = OurAiUsageModel.fromFirestoreMap(
        snap.data()!,
        documentId: snap.id,
      );
      final updated = current.accumulate(
        actorUid: actorUid,
        delta: tokenUsage,
        now: now,
      );

      tx.update(docRef, {
        'requestCount': updated.requestCount,
        'inputTokens': updated.inputTokens,
        'cachedInputTokens': updated.cachedInputTokens,
        'outputTokens': updated.outputTokens,
        'reasoningTokens': updated.reasoningTokens,
        'estimatedCostUsd': updated.estimatedCostUsd,
        'estimatedCostBrl': updated.estimatedCostBrl,
        'byMemberJson': updated.encodeByMemberJson(),
        'lastModelUsed': updated.lastModelUsed,
        'updatedBy': actorUid,
        'updatedAt': Timestamp.fromDate(updated.updatedAt),
      });
      return updated;
    });
  }
}

/// Implementação em memória compatível com testes de sincronização entre 2 usuários,
/// isolamento estrito de privacidade e persistência em tempo de execução.
class InMemoryOurAiRepository implements OurAiRepository {
  final List<OurAiMessageModel> _privateMessages = [];
  final List<OurAiMessageModel> _sharedMessages = [];
  final List<OurAiMemoryModel> _privateMemories = [];
  final List<OurAiMemoryModel> _sharedMemories = [];
  final Map<String, OurAiThreadSummaryModel> _summaries = {};
  final Map<String, OurAiUsageModel> _usageMonthly = {};

  final StreamController<void> _changeController =
      StreamController<void>.broadcast();

  void _notify() {
    if (!_changeController.isClosed) {
      _changeController.add(null);
    }
  }

  List<OurAiMessageModel> privateMessagesSync({
    required String coupleId,
    required String viewerUid,
  }) {
    return _privateMessages
        .where(
          (m) =>
              m.coupleId == coupleId &&
              m.visibility == VisibilityScope.privateScope &&
              m.ownerUid == viewerUid,
        )
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  List<OurAiMessageModel> sharedMessagesSync({required String coupleId}) {
    return _sharedMessages
        .where(
          (m) =>
              m.coupleId == coupleId && m.visibility == VisibilityScope.shared,
        )
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  List<OurAiMemoryModel> privateMemoriesSync({
    required String coupleId,
    required String viewerUid,
  }) {
    final list = _privateMemories
        .where(
          (m) =>
              m.coupleId == coupleId &&
              m.isPrivate &&
              m.ownerUid == viewerUid,
        )
        .toList();
    list.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.lastUsedAt.compareTo(a.lastUsedAt);
    });
    return list;
  }

  List<OurAiMemoryModel> sharedMemoriesSync({required String coupleId}) {
    final list = _sharedMemories
        .where((m) => m.coupleId == coupleId && m.isShared)
        .toList();
    list.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.lastUsedAt.compareTo(a.lastUsedAt);
    });
    return list;
  }

  @override
  Stream<List<OurAiMessageModel>> watchPrivateMessages({
    required String coupleId,
    required String viewerUid,
  }) async* {
    yield privateMessagesSync(coupleId: coupleId, viewerUid: viewerUid);
    await for (final _ in _changeController.stream) {
      yield privateMessagesSync(coupleId: coupleId, viewerUid: viewerUid);
    }
  }

  @override
  Stream<List<OurAiMessageModel>> watchSharedMessages({
    required String coupleId,
  }) async* {
    yield sharedMessagesSync(coupleId: coupleId);
    await for (final _ in _changeController.stream) {
      yield sharedMessagesSync(coupleId: coupleId);
    }
  }

  @override
  Stream<List<OurAiMemoryModel>> watchPrivateMemories({
    required String coupleId,
    required String viewerUid,
  }) async* {
    yield privateMemoriesSync(coupleId: coupleId, viewerUid: viewerUid);
    await for (final _ in _changeController.stream) {
      yield privateMemoriesSync(coupleId: coupleId, viewerUid: viewerUid);
    }
  }

  @override
  Stream<List<OurAiMemoryModel>> watchSharedMemories({
    required String coupleId,
  }) async* {
    yield sharedMemoriesSync(coupleId: coupleId);
    await for (final _ in _changeController.stream) {
      yield sharedMemoriesSync(coupleId: coupleId);
    }
  }

  @override
  Stream<OurAiThreadSummaryModel?> watchThreadSummary({
    required String coupleId,
    required OurAiThreadKind threadKind,
    required String viewerUid,
  }) async* {
    final docId = OurAiThreadSummaryModel.resolveDocumentId(
      threadKind: threadKind,
      ownerUid: viewerUid,
    );
    final key = '${coupleId}_$docId';
    yield _summaries[key];
    await for (final _ in _changeController.stream) {
      yield _summaries[key];
    }
  }

  @override
  Stream<OurAiUsageModel?> watchMonthlyUsage({
    required String coupleId,
    required String monthKey,
  }) async* {
    final key = '${coupleId}_$monthKey';
    yield _usageMonthly[key];
    await for (final _ in _changeController.stream) {
      yield _usageMonthly[key];
    }
  }

  @override
  Future<OurAiMessageModel> saveMessage({
    required OurAiMessageModel message,
  }) async {
    if (message.threadKind == OurAiThreadKind.shared) {
      _sharedMessages.removeWhere((m) => m.id == message.id);
      _sharedMessages.add(message);
    } else {
      _privateMessages.removeWhere((m) => m.id == message.id);
      _privateMessages.add(message);
    }
    _notify();
    return message;
  }

  @override
  Future<void> updateMessageActionStatus({
    required String coupleId,
    required OurAiThreadKind threadKind,
    required String messageId,
    required OurAiActionStatus actionStatus,
    required String actorUid,
    String? pendingActionJson,
  }) async {
    final list = threadKind == OurAiThreadKind.shared
        ? _sharedMessages
        : _privateMessages;
    final idx = list.indexWhere((m) => m.id == messageId && m.coupleId == coupleId);
    if (idx >= 0) {
      list[idx] = list[idx].copyWith(
        actionStatus: actionStatus,
        pendingActionJson: pendingActionJson ?? list[idx].pendingActionJson,
        updatedBy: actorUid,
        updatedAt: DateTime.now(),
      );
      _notify();
    }
  }

  @override
  Future<void> deleteMessage({
    required String coupleId,
    required OurAiThreadKind threadKind,
    required String messageId,
  }) async {
    final list = threadKind == OurAiThreadKind.shared
        ? _sharedMessages
        : _privateMessages;
    list.removeWhere((m) => m.id == messageId && m.coupleId == coupleId);
    _notify();
  }

  @override
  Future<OurAiMemoryModel> upsertMemory({
    required OurAiMemoryModel memory,
  }) async {
    if (memory.isPrivate) {
      _privateMemories.removeWhere((m) => m.id == memory.id);
      _privateMemories.add(memory);
    } else {
      _sharedMemories.removeWhere((m) => m.id == memory.id);
      _sharedMemories.add(memory);
    }
    _notify();
    return memory;
  }

  @override
  Future<void> deleteMemory({
    required String coupleId,
    required String memoryId,
    required VisibilityScope visibility,
  }) async {
    if (visibility == VisibilityScope.privateScope) {
      _privateMemories.removeWhere(
        (m) => m.id == memoryId && m.coupleId == coupleId,
      );
    } else {
      _sharedMemories.removeWhere(
        (m) => m.id == memoryId && m.coupleId == coupleId,
      );
    }
    _notify();
  }

  @override
  Future<OurAiThreadSummaryModel> upsertThreadSummary({
    required OurAiThreadSummaryModel summary,
  }) async {
    final key = '${summary.coupleId}_${summary.id}';
    final prev = _summaries[key];
    final monotonicCount = prev != null &&
            prev.coveredMessageCount > summary.coveredMessageCount
        ? prev.coveredMessageCount
        : summary.coveredMessageCount;
    final saved = summary.copyWith(coveredMessageCount: monotonicCount);
    _summaries[key] = saved;
    _notify();
    return saved;
  }

  @override
  Future<OurAiUsageModel> recordUsageDelta({
    required String coupleId,
    required String actorUid,
    required String monthKey,
    required OurAiTokenUsage tokenUsage,
  }) async {
    final key = '${coupleId}_$monthKey';
    final now = DateTime.now();
    final base = _usageMonthly[key] ??
        OurAiUsageModel.empty(
          coupleId: coupleId,
          ownerUid: actorUid,
          monthKey: monthKey,
          now: now,
        );
    final updated = base.accumulate(
      actorUid: actorUid,
      delta: tokenUsage,
      now: now,
    );
    _usageMonthly[key] = updated;
    _notify();
    return updated;
  }

  void dispose() {
    _changeController.close();
  }
}
