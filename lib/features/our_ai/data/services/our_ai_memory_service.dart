import '../../../../core/models/visibility_scope.dart';
import '../models/our_ai_memory_model.dart';
import '../models/our_ai_message_model.dart';
import '../repositories/our_ai_repository.dart';
import 'our_ai_personality_service.dart';

/// Exceção de domínio para operações e validações de memória da OUR AI.
class OurAiMemoryException implements Exception {
  const OurAiMemoryException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Serviço responsável por criação, edição, exclusão e validação de isolamento
/// das 3 categorias de memória da OUR AI:
/// 1. Memória privada do integrante 1
/// 2. Memória privada do integrante 2
/// 3. Memória compartilhada do casal
///
/// Regra obrigatória: jamais transferir memórias privadas para compartilhadas
/// automaticamente.
class OurAiMemoryService {
  const OurAiMemoryService();

  static const int maxMemoryChars = 280;

  String validateContent(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const OurAiMemoryException(
        'O conteúdo da memória não pode ficar vazio.',
      );
    }
    if (trimmed.length > maxMemoryChars) {
      throw const OurAiMemoryException(
        'A memória deve ter no máximo 280 caracteres.',
      );
    }
    if (OurAiPersonalityService.containsSensitiveData(trimmed)) {
      throw const OurAiMemoryException(
        'Por segurança, senhas, CPF, tokens ou números de cartão não podem ser armazenados na memória da OUR AI.',
      );
    }
    return trimmed;
  }

  bool canViewerRead({
    required OurAiMemoryModel memory,
    required String viewerUid,
  }) {
    if (memory.isShared) return true;
    return memory.ownerUid == viewerUid;
  }

  bool canViewerModify({
    required OurAiMemoryModel memory,
    required String viewerUid,
  }) {
    if (memory.isShared) return true;
    return memory.ownerUid == viewerUid;
  }

  List<OurAiMemoryModel> filterVisibleMemories({
    required List<OurAiMemoryModel> privateMemories,
    required List<OurAiMemoryModel> sharedMemories,
    required String viewerUid,
    OurAiThreadKind? threadKindScope,
  }) {
    final allowedPrivate = threadKindScope == OurAiThreadKind.shared
        ? const <OurAiMemoryModel>[]
        : privateMemories
            .where((m) => m.isPrivate && m.ownerUid == viewerUid)
            .toList();

    final allowedShared =
        sharedMemories.where((m) => m.isShared).toList();

    final merged = <OurAiMemoryModel>[...allowedPrivate, ...allowedShared];
    merged.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.lastUsedAt.compareTo(a.lastUsedAt);
    });
    return merged;
  }

  Future<OurAiMemoryModel> createMemory({
    required OurAiRepository repository,
    required String coupleId,
    required String actorUid,
    required VisibilityScope visibility,
    required OurAiMemoryCategory category,
    required String content,
    required OurAiThreadKind sourceThreadKind,
    bool isPinned = false,
    String? customId,
  }) async {
    final cleanContent = validateContent(content);

    // Trava estrita: memória privada nunca nasce a partir do chat compartilhado
    // e nunca promove dados privados automaticamente.
    if (visibility == VisibilityScope.individualTransparent) {
      throw const OurAiMemoryException(
        'Memórias da OUR AI suportam apenas escopo Privado ou Compartilhado.',
      );
    }

    final effectiveVisibility = visibility == VisibilityScope.privateScope
        ? VisibilityScope.privateScope
        : VisibilityScope.shared;

    final effectiveSourceThread =
        effectiveVisibility == VisibilityScope.privateScope
            ? OurAiThreadKind.individual
            : sourceThreadKind;

    final now = DateTime.now();
    final id = (customId != null && customId.trim().isNotEmpty)
        ? customId.trim()
        : 'mem_${now.microsecondsSinceEpoch}';

    final memory = OurAiMemoryModel(
      id: id,
      coupleId: coupleId,
      ownerUid: actorUid,
      visibility: effectiveVisibility,
      category: category,
      content: cleanContent,
      sourceThreadKind: effectiveSourceThread,
      isPinned: isPinned,
      confidence: 1.0,
      lastUsedAt: now,
      createdBy: actorUid,
      createdAt: now,
      updatedBy: actorUid,
      updatedAt: now,
    );

    return repository.upsertMemory(memory: memory);
  }

  Future<OurAiMemoryModel> updateMemory({
    required OurAiRepository repository,
    required OurAiMemoryModel existing,
    required String actorUid,
    required String newContent,
    OurAiMemoryCategory? newCategory,
    bool? isPinned,
  }) async {
    if (!canViewerModify(memory: existing, viewerUid: actorUid)) {
      throw const OurAiMemoryException(
        'Você não tem permissão para editar a memória privada do seu par.',
      );
    }

    final cleanContent = validateContent(newContent);
    final now = DateTime.now();

    final updated = existing.copyWith(
      content: cleanContent,
      category: newCategory ?? existing.category,
      isPinned: isPinned ?? existing.isPinned,
      lastUsedAt: now,
      updatedBy: actorUid,
      updatedAt: now,
    );

    return repository.upsertMemory(memory: updated);
  }

  Future<void> deleteMemory({
    required OurAiRepository repository,
    required OurAiMemoryModel memory,
    required String actorUid,
  }) async {
    if (!canViewerModify(memory: memory, viewerUid: actorUid)) {
      throw const OurAiMemoryException(
        'Você não tem permissão para excluir a memória privada do seu par.',
      );
    }
    await repository.deleteMemory(
      coupleId: memory.coupleId,
      memoryId: memory.id,
      visibility: memory.visibility,
    );
  }
}
