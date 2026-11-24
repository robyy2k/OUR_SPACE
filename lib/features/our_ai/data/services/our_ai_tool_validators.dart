import '../../../../core/models/visibility_scope.dart';
import '../../../finance/data/models/finance_transaction_model.dart';
import '../../../goals/data/models/detailed_goal_model.dart';
import '../../../goals/data/models/goal_contribution_model.dart';
import '../../../goals/data/services/goals_calculator_service.dart';
import '../../../planning/data/models/planning_event_model.dart';
import '../../../planning/data/models/trip_plan_model.dart';
import '../models/our_ai_memory_model.dart';
import '../models/our_ai_message_model.dart';
import 'our_ai_workspace_bridge.dart';

/// Erro controlado de validação ou ambiguidade em ferramentas da OUR AI.
class OurAiToolValidationException implements Exception {
  const OurAiToolValidationException(
    this.message, {
    this.isClarification = false,
  });

  final String message;

  /// Quando `true`, indica que a OUR AI precisa perguntar algo ao usuário
  /// (ex.: data ambígua, registro ambíguo, valor não informado).
  final bool isClarification;

  @override
  String toString() => message;
}

/// Guarda central de autorização e isolamento de privacidade da OUR AI (Fase 4).
///
/// NUNCA confia em `coupleId`, `ownerUid`, `actorUid` ou `memberUid` livres
/// enviados por argumentos externos ou pelo modelo. Toda validação cruza com a
/// sessão autenticada (`bridge.viewerUid`, `bridge.coupleId`) e `threadKind`.
class OurAiAuthorizationGuard {
  const OurAiAuthorizationGuard._();

  static void assertCoupleAccess({
    required OurAiWorkspaceBridge bridge,
    String? requestedCoupleId,
    String? requestedActorUid,
  }) {
    if (bridge.coupleId.isEmpty || bridge.viewerUid.isEmpty) {
      throw const OurAiToolValidationException(
        'Você precisa estar autenticado em um Espaço do Casal ativo para usar esta ferramenta.',
      );
    }
    if (requestedCoupleId != null &&
        requestedCoupleId.isNotEmpty &&
        requestedCoupleId != bridge.coupleId) {
      throw const OurAiToolValidationException(
        'Acesso bloqueado: esta ação não pertence ao seu Espaço do Casal atual.',
      );
    }
    if (requestedActorUid != null &&
        requestedActorUid.isNotEmpty &&
        requestedActorUid != bridge.viewerUid) {
      throw const OurAiToolValidationException(
        'Acesso bloqueado: identidade solicitante incompatível com o integrante autenticado.',
      );
    }
  }

  /// Verifica se um registro com [visibility] e [ownerUid] pode ser lido
  /// dentro do [threadKind] ativo sem vazar dados privados.
  static bool canReadRecordInThread({
    required VisibilityScope visibility,
    required String ownerUid,
    required String viewerUid,
    required OurAiThreadKind threadKind,
  }) {
    // Nunca expõe dado privado de outro integrante em nenhum chat.
    if (!visibility.canPartnerRead(isAuthor: ownerUid == viewerUid)) {
      return false;
    }
    // No Chat Compartilhado (visto pelo casal inteiro), registros privados de
    // qualquer um dos dois NÃO podem ser expostos.
    if (threadKind == OurAiThreadKind.shared &&
        visibility == VisibilityScope.privateScope) {
      return false;
    }
    return true;
  }

  /// Verifica permissão de edição/exclusão conforme as Firestore Rules:
  /// - `shared`: qualquer integrante do casal.
  /// - `individual_transparent` / `private`: somente o `ownerUid` criador.
  static void assertCanModifyRecord({
    required VisibilityScope visibility,
    required String ownerUid,
    required String viewerUid,
    required String recordLabel,
  }) {
    if (visibility == VisibilityScope.shared) return;
    if (ownerUid != viewerUid) {
      throw OurAiToolValidationException(
        'Sem permissão para alterar ou excluir "$recordLabel": este item é individual e pertence ao outro integrante.',
      );
    }
  }

  /// Resolve a visibilidade efetiva respeitando o modo do chat:
  /// no Chat Compartilhado não cria registros estritamente `private`.
  static VisibilityScope resolveWriteVisibility({
    VisibilityScope? requested,
    required OurAiThreadKind threadKind,
  }) {
    if (threadKind == OurAiThreadKind.shared) {
      if (requested == VisibilityScope.privateScope) {
        throw const OurAiToolValidationException(
          'Por privacidade, registros estritamente privados não podem ser criados pelo Chat Compartilhado. Use o Chat Individual.',
        );
      }
      return requested ?? VisibilityScope.shared;
    }
    return requested ?? VisibilityScope.privateScope;
  }
}

/// Validador específico do módulo de Finanças.
class OurAiFinanceValidator {
  const OurAiFinanceValidator._();

  static void validateNewTransaction({
    required String title,
    required double amount,
    required String categoryName,
    required VisibilityScope visibility,
    required OurAiThreadKind threadKind,
    required OurAiWorkspaceBridge bridge,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    if (title.trim().length < 2 || title.trim().length > 100) {
      throw const OurAiToolValidationException(
        'Informe uma descrição clara (entre 2 e 100 caracteres) para o lançamento.',
        isClarification: true,
      );
    }
    if (!amount.isFinite || amount <= 0 || amount > 10000000) {
      throw const OurAiToolValidationException(
        'Informe um valor financeiro válido e maior que R\$ 0,00.',
        isClarification: true,
      );
    }
    if (categoryName.trim().isEmpty) {
      throw const OurAiToolValidationException(
        'Informe a categoria do lançamento.',
        isClarification: true,
      );
    }
    if (threadKind == OurAiThreadKind.shared &&
        visibility == VisibilityScope.privateScope) {
      throw const OurAiToolValidationException(
        'Lançamentos privados devem ser feitos no Chat Individual.',
      );
    }
  }

  static FinanceTransactionModel resolveEditableTransaction({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? transactionId,
    String? query,
  }) {
    final authorized = bridge.visibleTransactions
        .where(
          (tx) => OurAiAuthorizationGuard.canReadRecordInThread(
            visibility: tx.audit.visibility,
            ownerUid: tx.audit.ownerUid,
            viewerUid: bridge.viewerUid,
            threadKind: threadKind,
          ),
        )
        .toList();

    FinanceTransactionModel? match;
    if (transactionId != null && transactionId.trim().isNotEmpty) {
      for (final tx in authorized) {
        if (tx.id == transactionId.trim()) {
          match = tx;
          break;
        }
      }
      if (match == null) {
        throw const OurAiToolValidationException(
          'Não encontrei esta transação nos registros autorizados para esta conversa.',
        );
      }
    } else if (query != null && query.trim().isNotEmpty) {
      final q = query.trim().toLowerCase();
      final matches = authorized
          .where((tx) => tx.title.toLowerCase().contains(q))
          .toList();
      if (matches.isEmpty) {
        throw OurAiToolValidationException(
          'Não encontrei nenhuma receita ou despesa parecida com "$query". Informe o nome exato do lançamento.',
          isClarification: true,
        );
      }
      if (matches.length > 1) {
        final previewNames = matches
            .take(3)
            .map((e) => '"${e.title}" (R\$ ${e.amount.toStringAsFixed(2)})')
            .join(', ');
        throw OurAiToolValidationException(
          'Encontrei mais de um lançamento parecido ($previewNames). Qual deles você deseja alterar ou excluir?',
          isClarification: true,
        );
      }
      match = matches.first;
    } else {
      throw const OurAiToolValidationException(
        'Informe qual lançamento financeiro deseja editar ou excluir.',
        isClarification: true,
      );
    }

    OurAiAuthorizationGuard.assertCanModifyRecord(
      visibility: match.audit.visibility,
      ownerUid: match.audit.ownerUid,
      viewerUid: bridge.viewerUid,
      recordLabel: match.title,
    );
    return match;
  }
}

/// Validador específico do módulo de Metas.
class OurAiGoalsValidator {
  const OurAiGoalsValidator._();

  static void validateNewGoal({
    required String title,
    required double targetAmount,
    required double initialSavedAmount,
    required DateTime startDate,
    required DateTime endDate,
    required VisibilityScope visibility,
    required OurAiThreadKind threadKind,
    required OurAiWorkspaceBridge bridge,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    if (title.trim().length < 2 || title.trim().length > 100) {
      throw const OurAiToolValidationException(
        'Informe um título claro para a meta (entre 2 e 100 caracteres).',
        isClarification: true,
      );
    }
    if (!targetAmount.isFinite || targetAmount <= 0 || targetAmount > 50000000) {
      throw const OurAiToolValidationException(
        'Informe um valor-alvo válido e maior que R\$ 0,00 para a meta.',
        isClarification: true,
      );
    }
    if (!initialSavedAmount.isFinite || initialSavedAmount < 0) {
      throw const OurAiToolValidationException(
        'O valor inicial guardado da meta não pode ser negativo.',
      );
    }
    if (endDate.isBefore(startDate)) {
      throw const OurAiToolValidationException(
        'O prazo final da meta não pode ser anterior à data de início.',
      );
    }
    if (threadKind == OurAiThreadKind.shared &&
        visibility == VisibilityScope.privateScope) {
      throw const OurAiToolValidationException(
        'Metas privadas não podem ser criadas pelo Chat Compartilhado.',
      );
    }
  }

  static DetailedGoalModel resolveGoal({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? goalId,
    String? query,
    bool requireModifyPermission = false,
  }) {
    final authorized = bridge.visibleGoals
        .where(
          (g) => OurAiAuthorizationGuard.canReadRecordInThread(
            visibility: g.audit.visibility,
            ownerUid: g.audit.ownerUid,
            viewerUid: bridge.viewerUid,
            threadKind: threadKind,
          ),
        )
        .toList();

    DetailedGoalModel? match;
    if (goalId != null && goalId.trim().isNotEmpty) {
      for (final g in authorized) {
        if (g.id == goalId.trim()) {
          match = g;
          break;
        }
      }
      if (match == null) {
        throw const OurAiToolValidationException(
          'Não encontrei esta meta entre os registros autorizados nesta conversa.',
        );
      }
    } else if (query != null && query.trim().isNotEmpty) {
      final q = query.trim().toLowerCase();
      final matches = authorized
          .where(
            (g) =>
                !g.isArchived &&
                (g.title.toLowerCase().contains(q) ||
                    g.categoryName.toLowerCase().contains(q)),
          )
          .toList();
      if (matches.isEmpty) {
        throw OurAiToolValidationException(
          'Não encontrei nenhuma meta com "$query". Diga o nome da meta desejada.',
          isClarification: true,
        );
      }
      if (matches.length > 1) {
        final names = matches.take(3).map((g) => '"${g.title}"').join(', ');
        throw OurAiToolValidationException(
          'Encontrei mais de uma meta parecida ($names). Qual delas você quer atualizar?',
          isClarification: true,
        );
      }
      match = matches.first;
    } else if (authorized.where((g) => !g.isArchived).length == 1) {
      match = authorized.where((g) => !g.isArchived).first;
    } else {
      throw const OurAiToolValidationException(
        'Qual meta você deseja consultar ou movimentar?',
        isClarification: true,
      );
    }

    if (requireModifyPermission) {
      OurAiAuthorizationGuard.assertCanModifyRecord(
        visibility: match.audit.visibility,
        ownerUid: match.audit.ownerUid,
        viewerUid: bridge.viewerUid,
        recordLabel: match.title,
      );
    }
    return match;
  }

  static void validateContribution({
    required DetailedGoalModel goal,
    required double amount,
    required bool isWithdrawal,
    required OurAiWorkspaceBridge bridge,
  }) {
    if (!amount.isFinite || amount <= 0) {
      throw const OurAiToolValidationException(
        'Informe um valor válido maior que R\$ 0,00 para a movimentação na meta.',
        isClarification: true,
      );
    }

    final simulated = GoalContributionModel(
      id: 'preview_check',
      goalId: goal.id,
      coupleId: bridge.coupleId,
      authorUid: bridge.viewerUid,
      authorName: bridge.viewerName,
      amount: amount,
      isWithdrawal: isWithdrawal,
      description: 'Validação de prévia',
      operationDate: bridge.now,
      createdAt: bridge.now,
      updatedAt: bridge.now,
    );

    try {
      GoalsCalculatorService.computeValidatedBalance(
        initialSavedAmount: goal.initialSavedAmount,
        contributions: [...goal.contributions, simulated],
      );
    } catch (e) {
      throw OurAiToolValidationException(e.toString());
    }
  }
}

/// Validador específico do módulo de Planejamento.
class OurAiPlanningValidator {
  const OurAiPlanningValidator._();

  static void validateEvent({
    required String title,
    required int startTimeMinutes,
    required int endTimeMinutes,
    required VisibilityScope visibility,
    required OurAiThreadKind threadKind,
    required OurAiWorkspaceBridge bridge,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    if (title.trim().length < 2 || title.trim().length > 100) {
      throw const OurAiToolValidationException(
        'Informe um título claro para o evento (entre 2 e 100 caracteres).',
        isClarification: true,
      );
    }
    if (startTimeMinutes < 0 ||
        startTimeMinutes >= 1440 ||
        endTimeMinutes <= startTimeMinutes ||
        endTimeMinutes > 1440) {
      throw const OurAiToolValidationException(
        'Horário inválido: o término deve ser posterior ao início dentro do dia (00:00 às 23:59).',
        isClarification: true,
      );
    }
    if (threadKind == OurAiThreadKind.shared &&
        visibility == VisibilityScope.privateScope) {
      throw const OurAiToolValidationException(
        'Eventos estritamente privados não podem ser criados pelo Chat Compartilhado.',
      );
    }
  }

  static DetailedPlanningEventModel resolveEditableEvent({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? eventId,
    String? query,
  }) {
    final authorized = bridge.visibleEvents
        .where(
          (e) =>
              !e.isCancelled &&
              OurAiAuthorizationGuard.canReadRecordInThread(
                visibility: e.scope,
                ownerUid: e.ownerUid,
                viewerUid: bridge.viewerUid,
                threadKind: threadKind,
              ),
        )
        .toList();

    DetailedPlanningEventModel? match;
    if (eventId != null && eventId.trim().isNotEmpty) {
      for (final e in authorized) {
        if (e.id == eventId.trim()) {
          match = e;
          break;
        }
      }
      if (match == null) {
        throw const OurAiToolValidationException(
          'Não encontrei este evento nos compromissos autorizados desta conversa.',
        );
      }
    } else if (query != null && query.trim().isNotEmpty) {
      final q = query.trim().toLowerCase();
      final matches = authorized
          .where((e) => e.title.toLowerCase().contains(q))
          .toList();
      if (matches.isEmpty) {
        throw OurAiToolValidationException(
          'Não encontrei nenhum evento parecido com "$query". Qual compromisso deseja editar?',
          isClarification: true,
        );
      }
      if (matches.length > 1) {
        final names = matches
            .take(3)
            .map((e) => '"${e.title}" (${e.dateKey})')
            .join(', ');
        throw OurAiToolValidationException(
          'Encontrei mais de um evento parecido ($names). Qual deles você deseja editar?',
          isClarification: true,
        );
      }
      match = matches.first;
    } else {
      throw const OurAiToolValidationException(
        'Informe qual compromisso ou encontro deseja editar.',
        isClarification: true,
      );
    }

    OurAiAuthorizationGuard.assertCanModifyRecord(
      visibility: match.scope,
      ownerUid: match.ownerUid,
      viewerUid: bridge.viewerUid,
      recordLabel: match.title,
    );
    return match;
  }

  static void validateTaskOrList({
    required String title,
    required VisibilityScope visibility,
    required OurAiThreadKind threadKind,
    required OurAiWorkspaceBridge bridge,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    if (title.trim().length < 2 || title.trim().length > 100) {
      throw const OurAiToolValidationException(
        'Informe um nome claro (entre 2 e 100 caracteres).',
        isClarification: true,
      );
    }
    if (threadKind == OurAiThreadKind.shared &&
        visibility == VisibilityScope.privateScope) {
      throw const OurAiToolValidationException(
        'Tarefas ou listas privadas não podem ser criadas no Chat Compartilhado.',
      );
    }
  }

  static void validateDayOffBatch({
    required String targetMemberUid,
    required String monthKey,
    required List<String> dateKeys,
    required OurAiWorkspaceBridge bridge,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    if (!bridge.isMemberUid(targetMemberUid) ||
        targetMemberUid.startsWith('pending_')) {
      throw const OurAiToolValidationException(
        'O integrante informado ainda não está vinculado ao Espaço do Casal.',
      );
    }
    if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(monthKey)) {
      throw const OurAiToolValidationException(
        'Mês/ano inválido para registrar folgas (use AAAA-MM).',
        isClarification: true,
      );
    }
    if (dateKeys.isEmpty) {
      throw const OurAiToolValidationException(
        'Não encontrei datas de folga válidas para cadastrar.',
        isClarification: true,
      );
    }
    for (final key in dateKeys) {
      if (!key.startsWith('$monthKey-') || DateTime.tryParse(key) == null) {
        throw OurAiToolValidationException(
          'Data inválida para o mês selecionado: $key.',
        );
      }
    }
  }

  static void validateTrip({
    required String name,
    required String destination,
    required DateTime departureDate,
    required DateTime returnDate,
    required double plannedBudget,
    TripPlanModel? existingTrip,
    required OurAiWorkspaceBridge bridge,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    if (name.trim().length < 2) {
      throw const OurAiToolValidationException(
        'Informe o nome da viagem ou passeio.',
        isClarification: true,
      );
    }
    if (destination.trim().length < 2) {
      throw const OurAiToolValidationException(
        'Informe o destino da viagem.',
        isClarification: true,
      );
    }
    final dep =
        DateTime(departureDate.year, departureDate.month, departureDate.day);
    final ret = DateTime(returnDate.year, returnDate.month, returnDate.day);
    if (ret.isBefore(dep)) {
      throw const OurAiToolValidationException(
        'A data de volta da viagem não pode ser anterior à data de ida.',
      );
    }
    if (!plannedBudget.isFinite || plannedBudget < 0) {
      throw const OurAiToolValidationException(
        'O orçamento previsto da viagem não pode ser negativo.',
      );
    }
    if (existingTrip != null) {
      OurAiAuthorizationGuard.assertCanModifyRecord(
        visibility: existingTrip.scope,
        ownerUid: existingTrip.ownerUid,
        viewerUid: bridge.viewerUid,
        recordLabel: existingTrip.name,
      );
    }
  }
}

/// Validador específico do módulo de Memórias da OUR AI.
class OurAiMemoryValidator {
  const OurAiMemoryValidator._();

  static OurAiMemoryCategory parseCategory(String? raw) {
    for (final cat in OurAiMemoryCategory.values) {
      if (cat.firestoreValue == raw || cat.name == raw) return cat;
    }
    return OurAiMemoryCategory.preference;
  }

  static void validate({
    required String content,
    required bool isPrivate,
    required OurAiThreadKind threadKind,
    required OurAiWorkspaceBridge bridge,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    if (isPrivate && threadKind == OurAiThreadKind.shared) {
      throw const OurAiToolValidationException(
        'Memórias privadas só podem ser salvas a partir do Chat Individual para preservar seu sigilo.',
      );
    }
    final clean = content.trim();
    if (clean.isEmpty || clean.length > 280) {
      throw const OurAiToolValidationException(
        'A memória deve ter entre 1 e 280 caracteres.',
        isClarification: true,
      );
    }
  }
}
