import 'dart:convert';

import '../../../../core/models/visibility_scope.dart';
import '../../../finance/data/services/finance_calculator_service.dart';
import '../../../planning/data/models/planning_task_model.dart';
import '../../../planning/data/models/work_shift_model.dart';
import '../models/our_ai_attachment_model.dart';
import '../models/our_ai_message_model.dart';
import '../models/our_ai_pending_action_model.dart';
import '../models/our_ai_tool_definition.dart';
import 'our_ai_attachment_analyzer_service.dart';
import 'our_ai_read_tools.dart';
import 'our_ai_tool_registry.dart';
import 'our_ai_tool_validators.dart';
import 'our_ai_workspace_bridge.dart';
import 'our_ai_write_tools.dart';

/// Resultado do processamento inteligente de uma solicitação do usuário pela OUR AI.
class OurAiDispatchResult {
  const OurAiDispatchResult({
    required this.handled,
    required this.replyText,
    this.pendingAction,
    this.usedToolName,
    this.needsClarification = false,
  });

  final bool handled;
  final String replyText;
  final OurAiPendingActionModel? pendingAction;
  final String? usedToolName;
  final bool needsClarification;

  String? get pendingActionJson => pendingAction?.toJsonString();
}

/// Serviço orquestrador da Fase 4 que interpreta linguagem natural em
/// português brasileiro ou chamadas estruturadas (`toolCalls`) do Gateway,
/// consulta dados reais via [OurAiReadTools] e prepara prévias assinadas via
/// [OurAiWriteTools] aguardando confirmação explícita.
class OurAiToolDispatcherService {
  OurAiToolDispatcherService({
    OurAiReadTools? readTools,
    OurAiWriteTools? writeTools,
  })  : _readTools = readTools ?? const OurAiReadTools(),
        _writeTools = writeTools ?? const OurAiWriteTools();

  final OurAiReadTools _readTools;
  final OurAiWriteTools _writeTools;

  /// Interpreta uma mensagem do usuário usando ferramentas integradas reais.
  Future<OurAiDispatchResult> processUserRequest({
    required String rawMessage,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    OurAiAttachmentModel? activeAttachment,
    List<OurAiAttachmentModel> recentAttachments = const [],
    bool isSimulatedMode = true,
  }) async {
    try {
      OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
      final clean = _stripAiPrefix(rawMessage);
      final lower = _normalizePt(clean);
      final authorizedAttachments =
          OurAiAttachmentAnalyzerService.collectAuthorizedAttachments(
        activeAttachment: activeAttachment,
        recentThreadAttachments: recentAttachments,
      );

      if (clean.isEmpty && activeAttachment == null) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText:
              'Como posso ajudar você no OUR SPACE agora? Você pode consultar finanças, metas, compromissos, folgas ou pedir para eu preparar um novo registro.',
        );
      }

      // 0. Verifica se o texto menciona data explicitamente inválida (ex.: 31/02 ou dia 35)
      if (lower.isNotEmpty) {
        _assertNoInvalidExplicitDates(lower);
      }

      // 0.5. Análise local de anexos (imagens, PDFs, planilhas, documentos e comprovantes)
      final attachmentResult = OurAiAttachmentAnalyzerService(
        writeTools: _writeTools,
      ).tryAnalyze(
        rawUserMessage: clean,
        normUserMessage: lower,
        bridge: bridge,
        threadKind: threadKind,
        authorizedAttachments: authorizedAttachments,
        hasActiveAttachment: activeAttachment != null,
        isSimulatedMode: isSimulatedMode,
        requestedVisibility: _extractRequestedVisibility(lower, threadKind),
      );
      if (attachmentResult != null && attachmentResult.handled) {
        return OurAiDispatchResult(
          handled: true,
          usedToolName: attachmentResult.usedToolName,
          pendingAction: attachmentResult.pendingAction,
          needsClarification: attachmentResult.needsClarification,
          replyText: attachmentResult.replyText,
        );
      }

      // 1. Memórias (salvar memória privada ou compartilhada -> sempre prévia)
      final memoryResult = _tryHandleMemoryIntent(
        rawText: clean,
        normText: lower,
        bridge: bridge,
        threadKind: threadKind,
      );
      if (memoryResult != null) return memoryResult;

      // 2. Disponibilidade / folgas / rotina do Início / encontros
      final planningOrHomeResult = _tryHandleHomeAndPlanningIntents(
        rawText: clean,
        normText: lower,
        bridge: bridge,
        threadKind: threadKind,
      );
      if (planningOrHomeResult != null) return planningOrHomeResult;

      // 3. Metas (consultas, criação, edição, aporte, retirada)
      final goalsResult = _tryHandleGoalsIntents(
        rawText: clean,
        normText: lower,
        bridge: bridge,
        threadKind: threadKind,
      );
      if (goalsResult != null) return goalsResult;

      // 4. Finanças (saldos, gastos por categoria, relatório, orçamentos, histórico, criar/editar/excluir)
      final financeResult = _tryHandleFinanceIntents(
        rawText: clean,
        normText: lower,
        bridge: bridge,
        threadKind: threadKind,
      );
      if (financeResult != null) return financeResult;

      // 5. Saudações e ajuda inicial no chat (resposta natural sem expor identificadores internos)
      final greetingResult = _tryHandleGreetingOrHelp(
        normText: lower,
        bridge: bridge,
        threadKind: threadKind,
      );
      if (greetingResult != null) return greetingResult;

      // 6. Fallback conversacional nativo com consciência de privacidade e contexto real
      return OurAiDispatchResult(
        handled: false,
        replyText: _buildContextualFallbackReply(
          bridge: bridge,
          threadKind: threadKind,
        ),
      );
    } on OurAiToolValidationException catch (e) {
      return OurAiDispatchResult(
        handled: true,
        needsClarification: e.isClarification,
        replyText: e.message,
      );
    }
  }

  /// Executa ou prepara uma chamada de ferramenta estruturada retornada pelo
  /// Gateway (Function Calling), ignorando qualquer `coupleId`/`actorUid`
  /// não confiável enviado no JSON de argumentos.
  Future<OurAiDispatchResult> dispatchStructuredToolCall({
    required String toolName,
    required Map<String, dynamic> rawArguments,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) async {
    final def = OurAiToolRegistry.findByName(toolName);
    if (def == null) {
      return OurAiDispatchResult(
        handled: true,
        needsClarification: true,
        replyText: 'A ferramenta "$toolName" não faz parte do catálogo autorizado.',
      );
    }
    if (!def.isAllowedInThread(threadKind == OurAiThreadKind.shared)) {
      return const OurAiDispatchResult(
        handled: true,
        replyText:
            'Por privacidade, esta ferramenta não pode ser usada dentro do Chat Compartilhado.',
      );
    }

    // Remove propositalmente campos sensíveis de identidade/tenant vindos do modelo
    final args = Map<String, dynamic>.from(rawArguments)
      ..remove('coupleId')
      ..remove('ownerUid')
      ..remove('actorUid')
      ..remove('createdBy')
      ..remove('updatedBy');

    try {
      OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);

      if (def.kind == OurAiToolKind.read) {
        final output = _executeReadToolByName(
          toolName: toolName,
          args: args,
          bridge: bridge,
          threadKind: threadKind,
        );
        return OurAiDispatchResult(
          handled: true,
          usedToolName: output.toolName,
          replyText: output.replyText,
        );
      }

      final preview = _prepareWritePreviewByName(
        toolName: toolName,
        args: args,
        bridge: bridge,
        threadKind: threadKind,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia para "${preview.title}". Confira os detalhes abaixo e toque em Confirmar para gravar ou em Cancelar.',
      );
    } on OurAiToolValidationException catch (e) {
      return OurAiDispatchResult(
        handled: true,
        usedToolName: toolName,
        needsClarification: e.isClarification,
        replyText: e.message,
      );
    }
  }

  /// Analisa `pendingActionJson` vindo do Gateway (`toolCalls.first`), caso
  /// venha no formato `{callId, name, argumentsJson}`, convertendo em prévia ou leitura.
  Future<OurAiDispatchResult?> tryDispatchRawGatewayToolPayload({
    required String? rawToolCallJson,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) async {
    if (rawToolCallJson == null || rawToolCallJson.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(rawToolCallJson);
      if (decoded is! Map<String, dynamic>) return null;
      final name = decoded['name'] as String?;
      if (name == null || OurAiToolRegistry.findByName(name) == null) {
        return null;
      }
      final argsRaw = decoded['argumentsJson'] is String
          ? jsonDecode(decoded['argumentsJson'] as String)
          : decoded['arguments'];
      final args = argsRaw is Map
          ? Map<String, dynamic>.from(argsRaw)
          : const <String, dynamic>{};
      return await dispatchStructuredToolCall(
        toolName: name,
        rawArguments: args,
        bridge: bridge,
        threadKind: threadKind,
      );
    } catch (_) {
      return null;
    }
  }

  OurAiReadToolOutput _executeReadToolByName({
    required String toolName,
    required Map<String, dynamic> args,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    switch (toolName) {
      case 'read_home_routine_summary':
        return _readTools.readHomeRoutineSummary(
          bridge: bridge,
          threadKind: threadKind,
        );
      case 'read_finance_balances':
        return _readTools.readFinanceBalances(
          bridge: bridge,
          threadKind: threadKind,
        );
      case 'read_finance_monthly_report':
        return _readTools.readFinanceMonthlyReport(
          bridge: bridge,
          threadKind: threadKind,
          monthKey: args['monthKey'] as String?,
        );
      case 'read_finance_transactions':
        final type = args['type'] as String?;
        return _readTools.readFinanceTransactions(
          bridge: bridge,
          threadKind: threadKind,
          onlyIncome: type == 'income',
          onlyExpense: type == 'expense',
          category: args['category'] as String?,
          monthKey: args['monthKey'] as String?,
          limit: (args['limit'] as num?)?.toInt() ?? 8,
        );
      case 'read_finance_expenses_by_category':
        return _readTools.readFinanceExpensesByCategory(
          bridge: bridge,
          threadKind: threadKind,
          monthKey: args['monthKey'] as String?,
          category: args['category'] as String?,
        );
      case 'read_finance_budgets':
        return _readTools.readFinanceBudgets(
          bridge: bridge,
          threadKind: threadKind,
          monthKey: args['monthKey'] as String?,
        );
      case 'read_goals_list':
        return _readTools.readGoalsList(
          bridge: bridge,
          threadKind: threadKind,
          scopeFilter: args['scopeFilter'] as String?,
          includeArchived: args['includeArchived'] == true,
        );
      case 'read_goal_progress':
        return _readTools.readGoalProgress(
          bridge: bridge,
          threadKind: threadKind,
          goalId: args['goalId'] as String?,
          goalQuery: args['goalQuery'] as String?,
        );
      case 'read_planning_calendar':
        final start = DateTime.tryParse((args['startDateIso'] as String?) ?? '') ??
            bridge.now;
        final end = DateTime.tryParse((args['endDateIso'] as String?) ?? '') ??
            start.add(const Duration(days: 7));
        return _readTools.readPlanningCalendar(
          bridge: bridge,
          threadKind: threadKind,
          startDate: start,
          endDate: end,
        );
      case 'read_planning_tasks':
        return _readTools.readPlanningTasks(
          bridge: bridge,
          threadKind: threadKind,
          includeCompleted: args['includeCompleted'] == true,
        );
      case 'read_couple_availability':
        final start = DateTime.tryParse((args['startDateIso'] as String?) ?? '') ??
            bridge.now;
        final end = DateTime.tryParse((args['endDateIso'] as String?) ?? '') ??
            start.add(const Duration(days: 7));
        return _readTools.readCoupleAvailability(
          bridge: bridge,
          threadKind: threadKind,
          startDate: start,
          endDate: end,
        );
      case 'read_day_offs_and_shifts':
        final mk = args['monthKey'] as String?;
        DateTime month = DateTime(bridge.now.year, bridge.now.month, 1);
        if (mk != null && RegExp(r'^\d{4}-\d{2}$').hasMatch(mk)) {
          final p = mk.split('-');
          month = DateTime(int.parse(p[0]), int.parse(p[1]), 1);
        }
        return _readTools.readDayOffsAndShifts(
          bridge: bridge,
          threadKind: threadKind,
          month: month,
        );
      case 'read_encounter_history_and_evaluations':
        return _readTools.readEncounterHistoryAndEvaluations(
          bridge: bridge,
          threadKind: threadKind,
        );
      case 'read_couple_lists':
        return _readTools.readCoupleLists(
          bridge: bridge,
          threadKind: threadKind,
          listTitle: args['listTitle'] as String?,
          onlyPending: args['onlyPending'] == true,
        );
      case 'read_wishlist':
        return _readTools.readWishlist(
          bridge: bridge,
          threadKind: threadKind,
          ownerFilter: (args['ownerFilter'] as String?) ?? 'all',
          category: args['category'] as String?,
        );
      case 'read_couple_memories':
        return _readTools.readCoupleMemories(
          bridge: bridge,
          threadKind: threadKind,
          query: (args['query'] as String?) ?? '',
          category: args['category'] as String?,
          yearMonthKey: args['yearMonthKey'] as String?,
          onlyFavorites: args['onlyFavorites'] == true,
        );
      case 'read_relationship_timeline':
        return _readTools.readRelationshipTimeline(
          bridge: bridge,
          threadKind: threadKind,
          newestFirst: args['newestFirst'] != false,
          limit: (args['limit'] as num?)?.toInt() ?? 12,
        );
      case 'read_couple_activities':
        return _readTools.readCoupleActivities(
          bridge: bridge,
          threadKind: threadKind,
          category: args['category'] as String?,
          status: args['status'] as String?,
          query: (args['query'] as String?) ?? '',
          onlyCompleted: args['onlyCompleted'] == true,
        );
      case 'read_date_suggestions':
        return _readTools.readDateSuggestions(
          bridge: bridge,
          threadKind: threadKind,
          category: args['category'] as String?,
          environment: args['environment'] as String?,
          costTier: args['costTier'] as String?,
          onlyFavorites: args['onlyFavorites'] == true,
        );
      case 'read_daily_question_status':
        return _readTools.readDailyQuestionStatus(
          bridge: bridge,
          threadKind: threadKind,
          dateKey: args['dateKey'] as String?,
        );
      default:
        throw OurAiToolValidationException('Ferramenta de leitura inválida: $toolName.');
    }
  }

  OurAiPendingActionModel _prepareWritePreviewByName({
    required String toolName,
    required Map<String, dynamic> args,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    switch (toolName) {
      case 'create_finance_income':
      case 'create_finance_expense':
        return _writeTools.prepareCreateTransactionPreview(
          bridge: bridge,
          threadKind: threadKind,
          isIncome: toolName == 'create_finance_income',
          title: (args['title'] as String?) ?? '',
          amount: (args['amount'] as num?)?.toDouble() ?? 0.0,
          categoryName: (args['categoryName'] as String?) ?? 'Outros',
          transactionDate:
              DateTime.tryParse((args['transactionDateIso'] as String?) ?? '') ??
                  bridge.now,
          requestedVisibility: args['visibility'] != null
              ? VisibilityScope.fromFirestore(args['visibility'] as String?)
              : null,
          splitMode: (args['splitMode'] as String?) ?? 'equal_50_50',
          paymentMethod: (args['paymentMethod'] as String?) ?? 'PIX',
          incomeSource: (args['incomeSource'] as String?) ?? 'Salário / Renda',
          notes: (args['notes'] as String?) ?? '',
        );
      case 'update_finance_transaction':
        return _writeTools.prepareUpdateTransactionPreview(
          bridge: bridge,
          threadKind: threadKind,
          transactionId: args['transactionId'] as String?,
          newTitle: args['newTitle'] as String?,
          newAmount: (args['newAmount'] as num?)?.toDouble(),
          newCategoryName: args['newCategoryName'] as String?,
          newTransactionDate:
              DateTime.tryParse((args['newTransactionDateIso'] as String?) ?? ''),
          newNotes: args['newNotes'] as String?,
        );
      case 'delete_finance_transaction':
        return _writeTools.prepareDeleteTransactionPreview(
          bridge: bridge,
          threadKind: threadKind,
          transactionId: args['transactionId'] as String?,
        );
      case 'create_goal':
        return _writeTools.prepareCreateGoalPreview(
          bridge: bridge,
          threadKind: threadKind,
          title: (args['title'] as String?) ?? '',
          targetAmount: (args['targetAmount'] as num?)?.toDouble() ?? 0.0,
          initialSavedAmount:
              (args['initialSavedAmount'] as num?)?.toDouble() ?? 0.0,
          categoryName: (args['categoryName'] as String?) ?? 'Viagens',
          endDate: DateTime.tryParse((args['endDateIso'] as String?) ?? ''),
          isSharedType: args['isSharedType'] as bool?,
          requestedVisibility: args['visibility'] != null
              ? VisibilityScope.fromFirestore(args['visibility'] as String?)
              : null,
          description: (args['description'] as String?) ?? '',
        );
      case 'update_goal':
        return _writeTools.prepareUpdateGoalPreview(
          bridge: bridge,
          threadKind: threadKind,
          goalId: args['goalId'] as String?,
          newTitle: args['newTitle'] as String?,
          newTargetAmount: (args['newTargetAmount'] as num?)?.toDouble(),
          newCategoryName: args['newCategoryName'] as String?,
          newEndDate: DateTime.tryParse((args['newEndDateIso'] as String?) ?? ''),
          isArchived: args['isArchived'] as bool?,
        );
      case 'add_goal_contribution':
      case 'add_goal_withdrawal':
        return _writeTools.prepareGoalMovementPreview(
          bridge: bridge,
          threadKind: threadKind,
          goalId: args['goalId'] as String?,
          amount: (args['amount'] as num?)?.toDouble() ?? 0.0,
          isWithdrawal: toolName == 'add_goal_withdrawal',
          description: (args['description'] as String?) ?? '',
          operationDate:
              DateTime.tryParse((args['operationDateIso'] as String?) ?? ''),
        );
      case 'create_planning_event':
        final date =
            DateTime.tryParse((args['eventDateIso'] as String?) ?? '');
        if (date == null) {
          throw const OurAiToolValidationException(
            'Informe a data do evento.',
            isClarification: true,
          );
        }
        return _writeTools.prepareCreateEventPreview(
          bridge: bridge,
          threadKind: threadKind,
          title: (args['title'] as String?) ?? '',
          eventDate: date,
          startTimeMinutes: (args['startTimeMinutes'] as num?)?.toInt() ?? -1,
          endTimeMinutes: (args['endTimeMinutes'] as num?)?.toInt() ?? -1,
          category: (args['category'] as String?) ?? 'Encontro',
          location: (args['location'] as String?) ?? '',
          description: (args['description'] as String?) ?? '',
          requestedVisibility: args['visibility'] != null
              ? VisibilityScope.fromFirestore(args['visibility'] as String?)
              : null,
        );
      case 'update_planning_event':
        return _writeTools.prepareUpdateEventPreview(
          bridge: bridge,
          threadKind: threadKind,
          eventId: args['eventId'] as String?,
          newTitle: args['newTitle'] as String?,
          newEventDate:
              DateTime.tryParse((args['newEventDateIso'] as String?) ?? ''),
          newStartTimeMinutes: (args['newStartTimeMinutes'] as num?)?.toInt(),
          newEndTimeMinutes: (args['newEndTimeMinutes'] as num?)?.toInt(),
          newLocation: args['newLocation'] as String?,
          newCategory: args['newCategory'] as String?,
        );
      case 'create_planning_task':
        return _writeTools.prepareCreateTaskPreview(
          bridge: bridge,
          threadKind: threadKind,
          title: (args['title'] as String?) ?? '',
          dueDate: DateTime.tryParse((args['dueDateIso'] as String?) ?? ''),
          priority: TaskPriority.fromCode(args['priority'] as String?),
          category: (args['category'] as String?) ?? 'Casa & Rotina',
          assignedToUid: _resolveSafeAssigneeUid(
            rawUid: args['assignedToUid'] as String?,
            bridge: bridge,
          ),
          listId: args['listId'] as String?,
          listName: args['listName'] as String?,
          requestedVisibility: args['visibility'] != null
              ? VisibilityScope.fromFirestore(args['visibility'] as String?)
              : null,
        );
      case 'create_planning_list':
        return _writeTools.prepareCreateListPreview(
          bridge: bridge,
          threadKind: threadKind,
          name: (args['name'] as String?) ?? '',
          description: (args['description'] as String?) ?? '',
          requestedVisibility: args['visibility'] != null
              ? VisibilityScope.fromFirestore(args['visibility'] as String?)
              : null,
        );
      case 'register_day_offs_batch':
        final requestedUid = args['targetMemberUid'] as String?;
        final safeMemberUid =
            (requestedUid != null && bridge.isMemberUid(requestedUid))
                ? requestedUid
                : bridge.viewerUid;
        final rawKeys = (args['dateKeys'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();
        return _writeTools.prepareDayOffsBatchPreview(
          bridge: bridge,
          threadKind: threadKind,
          targetMemberUid: safeMemberUid,
          monthKey: (args['monthKey'] as String?) ?? '',
          addedDateKeys: rawKeys,
          mergeWithExisting: args['mergeWithExisting'] != false,
        );
      case 'upsert_trip_plan':
        final dep = DateTime.tryParse((args['departureDateIso'] as String?) ?? '');
        final ret = DateTime.tryParse((args['returnDateIso'] as String?) ?? '');
        if (dep == null || ret == null) {
          throw const OurAiToolValidationException(
            'Informe as datas de ida e volta da viagem.',
            isClarification: true,
          );
        }
        return _writeTools.prepareUpsertTripPreview(
          bridge: bridge,
          threadKind: threadKind,
          tripId: args['tripId'] as String?,
          name: (args['name'] as String?) ?? '',
          destination: (args['destination'] as String?) ?? '',
          departureDate: dep,
          returnDate: ret,
          plannedBudget: (args['plannedBudget'] as num?)?.toDouble() ?? 0.0,
          notes: (args['notes'] as String?) ?? '',
        );
      case 'save_private_memory':
      case 'save_shared_memory':
        return _writeTools.prepareSaveMemoryPreview(
          bridge: bridge,
          threadKind: threadKind,
          isPrivate: toolName == 'save_private_memory',
          content: (args['content'] as String?) ?? '',
          category: OurAiMemoryValidator.parseCategory(args['category'] as String?),
          isPinned: args['isPinned'] == true,
        );
      case 'create_couple_list':
        return _writeTools.prepareCreateCoupleListPreview(
          bridge: bridge,
          threadKind: threadKind,
          title: (args['title'] as String?) ?? '',
          description: (args['description'] as String?) ?? '',
          category: (args['category'] as String?) ?? 'compras',
        );
      case 'add_couple_list_item':
        return _writeTools.prepareAddCoupleListItemPreview(
          bridge: bridge,
          threadKind: threadKind,
          listId: args['listId'] as String?,
          listTitle: args['listTitle'] as String?,
          title: (args['title'] as String?) ?? '',
          quantity: (args['quantity'] as String?) ?? '',
          notes: (args['notes'] as String?) ?? '',
        );
      case 'toggle_couple_list_item':
        return _writeTools.prepareToggleCoupleListItemPreview(
          bridge: bridge,
          threadKind: threadKind,
          listId: (args['listId'] as String?) ?? '',
          itemId: args['itemId'] as String?,
          itemTitle: args['itemTitle'] as String?,
        );
      case 'create_wishlist_item':
        return _writeTools.prepareCreateWishlistItemPreview(
          bridge: bridge,
          threadKind: threadKind,
          title: (args['title'] as String?) ?? '',
          description: (args['description'] as String?) ?? '',
          category: (args['category'] as String?) ?? 'outros',
          priority: (args['priority'] as String?) ?? 'medium',
          estimatedPrice: (args['estimatedPrice'] as num?)?.toDouble(),
          externalLink: (args['externalLink'] as String?) ?? '',
          isSharedWish: args['isSharedWish'] == true,
        );
      case 'create_couple_memory':
        return _writeTools.prepareCreateCoupleMemoryPreview(
          bridge: bridge,
          threadKind: threadKind,
          title: (args['title'] as String?) ?? '',
          description: (args['description'] as String?) ?? '',
          eventDateIso: args['eventDateIso'] as String?,
          category: (args['category'] as String?) ?? 'dia_a_dia',
          location: (args['location'] as String?) ?? '',
          isFavorite: args['isFavorite'] == true,
          linkedSpecialDateId: args['linkedSpecialDateId'] as String?,
        );
      case 'delete_couple_memory':
        return _writeTools.prepareDeleteCoupleMemoryPreview(
          bridge: bridge,
          threadKind: threadKind,
          memoryId: (args['memoryId'] as String?) ?? '',
        );
      case 'create_couple_activity':
        return _writeTools.prepareCreateCoupleActivityPreview(
          bridge: bridge,
          threadKind: threadKind,
          title: (args['title'] as String?) ?? '',
          description: (args['description'] as String?) ?? '',
          category: (args['category'] as String?) ?? 'encontros_romanticos',
          estimatedDurationMinutes:
              (args['estimatedDurationMinutes'] as num?)?.toInt() ?? 120,
          estimatedCost: (args['estimatedCost'] as num?)?.toDouble(),
          location: (args['location'] as String?) ?? '',
          priority: (args['priority'] as String?) ?? 'medium',
          status: (args['status'] as String?) ?? 'ideia',
        );
      case 'update_couple_activity_status':
        return _writeTools.prepareUpdateCoupleActivityStatusPreview(
          bridge: bridge,
          threadKind: threadKind,
          activityId: (args['activityId'] as String?) ?? '',
          status: (args['status'] as String?) ?? 'planejada',
        );
      case 'toggle_favorite_date_suggestion':
        return _writeTools.prepareToggleFavoriteDateSuggestionPreview(
          bridge: bridge,
          threadKind: threadKind,
          suggestionId: (args['suggestionId'] as String?) ?? '',
        );
      case 'plan_couple_activity_on_date':
        return _writeTools.preparePlanCoupleActivityOnDatePreview(
          bridge: bridge,
          threadKind: threadKind,
          activityId: (args['activityId'] as String?) ?? '',
          dateIso: (args['dateIso'] as String?) ?? '',
          startHour: (args['startHour'] as num?)?.toInt() ?? 19,
        );
      default:
        throw OurAiToolValidationException(
          'Ferramenta de escrita inválida: $toolName.',
        );
    }
  }

  String _resolveSafeAssigneeUid({
    required String? rawUid,
    required OurAiWorkspaceBridge bridge,
  }) {
    if (rawUid == null || rawUid.trim().isEmpty) return bridge.viewerUid;
    if (bridge.isMemberUid(rawUid)) return rawUid;
    return bridge.viewerUid;
  }

  // ===========================================================================
  // INTENTS DE MEMÓRIAS
  // ===========================================================================

  OurAiDispatchResult? _tryHandleMemoryIntent({
    required String rawText,
    required String normText,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    final asksMemory = normText.contains('memoria') ||
        normText.startsWith('lembra que ') ||
        normText.startsWith('lembre que ') ||
        normText.startsWith('guarda que ') ||
        normText.startsWith('guarde que ') ||
        normText.startsWith('anota que ') ||
        normText.startsWith('anote que ');
    if (!asksMemory) return null;

    final wantsPrivate = normText.contains('privad') ||
        normText.contains('so pra mim') ||
        normText.contains('so para mim') ||
        normText.contains('pessoal');
    final wantsShared = normText.contains('compartilhad') ||
        normText.contains('do casal') ||
        normText.contains('para nos');

    final isPrivate = wantsPrivate ||
        (!wantsShared && threadKind == OurAiThreadKind.individual);

    var content = rawText
        .replaceFirst(
          RegExp(
            r'^(salva(?:r)?|salve|guarda(?:r)?|guarde|anota(?:r)?|anote|cria(?:r)?|crie|registra(?:r)?|registre|lembra(?:r)?|lembre)\s+',
            caseSensitive: false,
          ),
          '',
        )
        .replaceFirst(
          RegExp(
            r'^(uma\s+)?mem[óo]ria\s+(privada|compartilhada|do\s+casal)?\s*(que|:|de\s+que)?\s*',
            caseSensitive: false,
          ),
          '',
        )
        .replaceFirst(RegExp(r'^que\s+', caseSensitive: false), '')
        .trim();

    if (content.isEmpty) {
      return const OurAiDispatchResult(
        handled: true,
        needsClarification: true,
        replyText: 'O que você gostaria que eu guardasse na memória da OUR AI?',
      );
    }

    final preview = _writeTools.prepareSaveMemoryPreview(
      bridge: bridge,
      threadKind: threadKind,
      isPrivate: isPrivate,
      content: content,
    );
    return OurAiDispatchResult(
      handled: true,
      usedToolName: preview.toolName,
      pendingAction: preview,
      replyText:
          'Preparei uma prévia para salvar esta memória ${isPrivate ? 'privada' : 'compartilhada'}. Confirme abaixo para gravar:',
    );
  }

  // ===========================================================================
  // INTENTS DE INÍCIO E PLANEJAMENTO
  // ===========================================================================

  OurAiDispatchResult? _tryHandleHomeAndPlanningIntents({
    required String rawText,
    required String normText,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    // 0. Consulta: Pergunta Diária do Casal (Daily Question)
    if (_matchesAny(normText, [
      'pergunta diaria',
      'pergunta do dia',
      'pergunta do casal',
      'daily question',
    ])) {
      final out = _readTools.readDailyQuestionStatus(
        bridge: bridge,
        threadKind: threadKind,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 1. Consulta: resumo da rotina do casal / Início / status ao vivo
    if (_matchesAny(normText, [
      'resumo da rotina',
      'como esta nossa rotina',
      'como estamos agora',
      'status do casal',
      'situacao geral',
      'proximo encontro',
      'contagem regressiva',
      'quando e nosso encontro',
      'quando vai ser nosso encontro',
    ])) {
      final out = _readTools.readHomeRoutineSummary(
        bridge: bridge,
        threadKind: threadKind,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 2. Consulta: avaliações e histórico de encontros
    if (_matchesAny(normText, [
      'avaliacao do encontro',
      'avaliacoes de encontros',
      'como foi nosso encontro',
      'historico de encontros',
      'encontros passados',
    ])) {
      final out = _readTools.readEncounterHistoryAndEvaluations(
        bridge: bridge,
        threadKind: threadKind,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 3. Consulta: dias livres / disponibilidade em comum
    final isAvailabilityQuery = _matchesAny(normText, [
      'quais dias estamos livres',
      'dias livres',
      'folga em comum',
      'folgas em comum',
      'disponibilidade',
      'quando estamos livres',
      'horario livre',
      'horarios livres',
    ]);
    if (isAvailabilityQuery) {
      final range = _extractDateRange(normText, bridge.now);
      final out = _readTools.readCoupleAvailability(
        bridge: bridge,
        threadKind: threadKind,
        startDate: range.start,
        endDate: range.end,
        rangeLabel: range.label,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 4. Escrita: registrar folgas em lote (reutiliza ScheduleInterpretationService!)
    final isRegisterDayOff = normText.contains('folga') &&
        (_matchesAnyWord(normText, [
              'cadastra',
              'cadastre',
              'cadastrar',
              'registra',
              'registre',
              'registrar',
              'adiciona',
              'adicione',
              'adicionar',
              'salva',
              'salve',
              'salvar',
              'marca',
              'marque',
              'marcar',
              'coloca',
              'coloque',
              'colocar',
              'lanca',
              'lance',
              'lancar',
              'minhas folgas',
              'folgas sao',
              'folgas em',
              'dias de folga',
            ])) &&
        !_matchesAnyWord(normText, ['quais', 'ver', 'veja', 'consulta', 'consulte', 'quantas']);

    if (isRegisterDayOff) {
      final targetUid = _resolveMemberTargetFromText(normText, bridge);
      final monthRef = _extractMonthYearHint(normText);
      final interp = bridge.interpretDayOffTextFn(
        text: rawText,
        memberUid: targetUid,
        referenceMonth: monthRef?.month,
        referenceYear: monthRef?.year,
        explicitlyConfirmedMonthYear: monthRef != null,
      );

      if (interp.needsClarification) {
        return OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText: interp.clarificationPrompt ??
              'Para qual mês e ano devo registrar essas folgas? (Ex.: "folgas em dezembro de 2026: dias 5 e 12").',
        );
      }

      final dates = interp.extractedDayOffDates;
      if (dates.isEmpty) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText:
              'Não identifiquei os dias de folga no texto. Informe as datas e o mês (ex.: "registrar folgas em dezembro: dias 6 e 13").',
        );
      }

      final first = dates.first;
      final monthKey =
          '${first.year.toString().padLeft(4, '0')}-${first.month.toString().padLeft(2, '0')}';
      final dateKeys = dates.map(WorkShiftModel.formatDateKey).toList();

      final preview = _writeTools.prepareDayOffsBatchPreview(
        bridge: bridge,
        threadKind: threadKind,
        targetMemberUid: targetUid,
        monthKey: monthKey,
        addedDateKeys: dateKeys,
      );

      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Interpretei suas folgas pelo módulo de Planejamento e gerei a prévia abaixo. Nenhuma folga foi salva ainda — confirme para registrar no calendário:',
      );
    }

    // 5. Consulta: folgas e escalas cadastradas
    if (_matchesAny(normText, ['folga', 'folgas', 'escala', 'escalas']) &&
        _matchesAny(normText, [
          'quais',
          'ver ',
          'consulta',
          'mostra',
          'tenho',
          'temos',
          'quantas',
          'lista',
        ])) {
      final monthRef = _extractMonthYearHint(normText) ??
          DateTime(bridge.now.year, bridge.now.month, 1);
      final out = _readTools.readDayOffsAndShifts(
        bridge: bridge,
        threadKind: threadKind,
        month: monthRef,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 6. Escrita: criar ou atualizar plano de viagem
    if (normText.contains('viagem') &&
        _matchesAnyWord(normText, [
          'cria',
          'crie',
          'criar',
          'planeja',
          'planeje',
          'planejar',
          'plano de viagem',
          'atualiza',
          'atualize',
          'atualizar',
          'nova viagem',
          'viagem para',
        ]) &&
        !normText.contains('juntar') &&
        !normText.contains('meta')) {
      final range = _extractExplicitOrDefaultTripDates(normText, bridge.now);
      if (range == null) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText:
              'Para preparar o plano de viagem, informe o destino e as datas de ida e volta (ex.: "criar plano de viagem para Gramado de 10/12 a 14/12 com orçamento R\$ 2.500").',
        );
      }
      final destination = _extractDestinationFromText(rawText) ?? 'Destino a definir';
      final budget = _extractAmount(rawText) ?? 0.0;
      final matchingExisting = bridge.visibleTrips
          .where(
            (t) =>
                _normalizePt(t.destination).contains(_normalizePt(destination)) ||
                _normalizePt(t.name).contains(_normalizePt(destination)),
          )
          .firstOrNull;
      final preview = _writeTools.prepareUpsertTripPreview(
        bridge: bridge,
        threadKind: threadKind,
        tripId: matchingExisting?.id,
        name: matchingExisting?.name ?? 'Viagem para $destination',
        destination: destination,
        departureDate: range.start,
        returnDate: range.end,
        plannedBudget: budget,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia do plano de viagem abaixo. Confira as datas e confirme para gravar:',
      );
    }

    // 7. Escrita: criar lista de tarefas
    if (_matchesAnyWord(normText, [
      'cria uma lista',
      'crie uma lista',
      'criar lista',
      'cria lista',
      'crie lista',
      'nova lista',
      'adiciona uma lista',
      'adicione uma lista',
      'adicionar lista',
    ])) {
      final listTitle = _extractQuotedOrTailTitle(
        rawText,
        patterns: [
          r'lista(?:\s+de\s+tarefas|\s+compartilhada)?\s+(?:chamada\s+|de\s+)?(.+)$',
        ],
      );
      if (listTitle == null || listTitle.isEmpty) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText: 'Qual deve ser o nome da nova lista de tarefas?',
        );
      }
      final preview = _writeTools.prepareCreateListPreview(
        bridge: bridge,
        threadKind: threadKind,
        name: listTitle,
        requestedVisibility: _extractRequestedVisibility(normText, threadKind),
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia para criar a lista "$listTitle". Confirme abaixo para salvar:',
      );
    }

    // 8. Escrita: criar tarefa
    if (normText.contains('tarefa') &&
        _matchesAnyWord(normText, [
          'cria',
          'crie',
          'criar',
          'adiciona',
          'adicione',
          'adicionar',
          'registra',
          'registre',
          'registrar',
          'salva',
          'salve',
          'salvar',
          'nova tarefa',
          'bota',
          'bote',
          'coloca',
          'coloque',
          'lembrar de',
        ])) {
      final dueDate = _extractSingleDate(normText, bridge.now);
      final priority = normText.contains('urgente')
          ? TaskPriority.urgent
          : (normText.contains('alta')
              ? TaskPriority.high
              : (normText.contains('baixa')
                  ? TaskPriority.low
                  : TaskPriority.medium));
      final taskTitle = _extractTaskTitle(rawText);
      if (taskTitle == null || taskTitle.isEmpty) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText: 'Qual tarefa você gostaria que eu preparasse?',
        );
      }
      final preview = _writeTools.prepareCreateTaskPreview(
        bridge: bridge,
        threadKind: threadKind,
        title: taskTitle,
        dueDate: dueDate,
        priority: priority,
        assignedToUid: _resolveMemberTargetFromText(normText, bridge),
        requestedVisibility: _extractRequestedVisibility(normText, threadKind),
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia da nova tarefa. Confira os detalhes e confirme para criar:',
      );
    }

    // 9. Consulta: tarefas
    if (_matchesAny(normText, ['tarefa', 'tarefas']) &&
        _matchesAnyWord(normText, [
          'quais',
          'temos',
          'pendente',
          'atrasada',
          'lista',
          'ver',
          'veja',
          'mostra',
          'mostre',
          'liste',
        ])) {
      final out = _readTools.readPlanningTasks(
        bridge: bridge,
        threadKind: threadKind,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 10. Escrita: editar evento
    if (_matchesAny(normText, ['evento', 'encontro', 'compromisso']) &&
        _matchesAnyWord(normText, [
          'edita',
          'edite',
          'editar',
          'altera',
          'altere',
          'alterar',
          'muda',
          'mude',
          'mudar',
          'remarca',
          'remarque',
          'remarcar',
          'atualiza',
          'atualize',
          'atualizar',
        ])) {
      final query = _extractRecordQueryHint(rawText, [
        'evento',
        'encontro',
        'compromisso',
      ]);
      final newDate = _extractSingleDate(normText, bridge.now);
      final newTimeRange = _extractTimeRangeMinutes(normText);
      if (newDate == null && newTimeRange == null) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText:
              'Qual alteração você quer fazer no evento (nova data, horário ou local)?',
        );
      }
      final preview = _writeTools.prepareUpdateEventPreview(
        bridge: bridge,
        threadKind: threadKind,
        query: query ?? (normText.contains('encontro') ? 'Encontro' : null),
        newEventDate: newDate,
        newStartTimeMinutes: newTimeRange?.startMinute,
        newEndTimeMinutes: newTimeRange?.endMinute,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia de edição do compromisso. Confirme abaixo para atualizar no calendário:',
      );
    }

    // 11. Escrita: criar evento / encontro
    if (_matchesAny(normText, ['evento', 'encontro', 'compromisso', 'agenda']) &&
        _matchesAnyWord(normText, [
          'cria',
          'crie',
          'criar',
          'marca',
          'marque',
          'marcar',
          'agende',
          'agendar',
          'adiciona',
          'adicione',
          'adicionar',
          'registra',
          'registre',
          'registrar',
          'novo',
          'nova',
        ])) {
      final eventDate = _extractSingleDate(normText, bridge.now);
      final timeRange = _extractTimeRangeMinutes(normText);
      if (eventDate == null || timeRange == null) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText:
              'Para agendar o evento sem erros, me diga a data e o horário (ex.: "marca um encontro amanhã às 20h no Bistrô").',
        );
      }
      final category = normText.contains('encontro')
          ? 'Encontro'
          : (normText.contains('consulta')
              ? 'Consulta'
              : (normText.contains('passeio') ? 'Passeio' : 'Outros'));
      final title = _extractEventTitle(rawText, category);
      final location = _extractLocation(rawText) ?? '';

      final preview = _writeTools.prepareCreateEventPreview(
        bridge: bridge,
        threadKind: threadKind,
        title: title,
        eventDate: eventDate,
        startTimeMinutes: timeRange.startMinute,
        endTimeMinutes: timeRange.endMinute,
        category: category,
        location: location,
        requestedVisibility: _extractRequestedVisibility(normText, threadKind),
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia do compromisso no calendário. Nada foi salvo ainda — confirme abaixo para agendar:',
      );
    }

    // 12. Consulta: calendário / eventos / compromissos
    if (_matchesAny(normText, [
      'calendario',
      'compromissos',
      'eventos',
      'o que temos marcado',
      'agenda de',
      'agenda para',
      'minha agenda',
      'nossa agenda',
    ])) {
      final range = _extractDateRange(normText, bridge.now);
      final out = _readTools.readPlanningCalendar(
        bridge: bridge,
        threadKind: threadKind,
        startDate: range.start,
        endDate: range.end,
        rangeLabel: range.label,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    return null;
  }

  // ===========================================================================
  // INTENTS DE METAS
  // ===========================================================================

  OurAiDispatchResult? _tryHandleGoalsIntents({
    required String rawText,
    required String normText,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    final mentionsGoalWords = _matchesAny(normText, [
      'meta',
      'metas',
      'juntar',
      'aporte',
      'aportar',
      'retirada',
      'retirar da meta',
      'sacar da meta',
    ]);
    if (!mentionsGoalWords) return null;

    // 1. Retirada em meta
    if (_matchesAnyWord(normText, [
          'retirada',
          'retira',
          'retire',
          'retirar',
          'sacar',
          'saque',
          'tira',
          'tire',
          'tirar',
        ]) &&
        normText.contains('meta')) {
      final amount = _extractSignedOrPositiveAmount(rawText);
      if (amount == null || amount <= 0) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText: 'Qual valor válido (maior que R\$ 0,00) deseja retirar da meta?',
        );
      }
      final query = _extractTargetGoalQuery(rawText);
      final preview = _writeTools.prepareGoalMovementPreview(
        bridge: bridge,
        threadKind: threadKind,
        query: query,
        amount: amount,
        isWithdrawal: true,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia de retirada na meta. Confirme abaixo para atualizar o saldo:',
      );
    }

    // 2. Aporte / contribuição em meta
    if (_matchesAnyWord(normText, [
          'aporte',
          'aporta',
          'aportar',
          'contribua',
          'contribuir',
          'contribuicao',
          'deposita',
          'deposite',
          'depositar',
        ]) ||
        _matchesAny(normText, ['contribu']) ||
        (normText.contains('guardei') && normText.contains('meta'))) {
      final amount = _extractSignedOrPositiveAmount(rawText);
      if (amount == null || amount <= 0) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText: 'Qual valor válido (maior que R\$ 0,00) deseja aportar na meta?',
        );
      }
      final query = _extractTargetGoalQuery(rawText);
      final preview = _writeTools.prepareGoalMovementPreview(
        bridge: bridge,
        threadKind: threadKind,
        query: query,
        amount: amount,
        isWithdrawal: false,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia de aporte na meta. Confirme abaixo para registrar a contribuição:',
      );
    }

    // 3. Editar meta
    if (normText.contains('meta') &&
        _matchesAnyWord(normText, [
          'edita',
          'edite',
          'editar',
          'altera',
          'altere',
          'alterar',
          'atualiza',
          'atualize',
          'atualizar',
          'muda',
          'mude',
          'mudar',
        ])) {
      final newAmount = _extractAmount(rawText);
      final newDate = _extractSingleDate(normText, bridge.now);
      final query = _extractTargetGoalQuery(rawText);
      final preview = _writeTools.prepareUpdateGoalPreview(
        bridge: bridge,
        threadKind: threadKind,
        query: query,
        newTargetAmount: newAmount,
        newEndDate: newDate,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia de atualização da meta. Confirme abaixo para salvar:',
      );
    }

    // 4. Criar nova meta (ex.: "Quero juntar R$ 3.000 para uma viagem.")
    if (_matchesAnyWord(normText, [
      'juntar',
      'criar meta',
      'cria meta',
      'crie meta',
      'crie uma meta',
      'nova meta',
      'cria uma meta',
      'registre uma meta',
      'registre meta',
      'registrar meta',
      'adicione uma meta',
      'adiciona uma meta',
      'adicionar meta',
    ])) {
      final targetAmount = _extractSignedOrPositiveAmount(rawText);
      if (targetAmount == null || targetAmount <= 0) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText:
              'Qual valor-alvo positivo você deseja definir para essa nova meta?',
        );
      }
      final title = _extractGoalTitle(rawText);
      final category = _inferGoalCategory(normText);
      final endDate = _extractSingleDate(normText, bridge.now);
      final requestedVis = normText.contains('minha meta') ||
              normText.contains('meta pessoal') ||
              normText.contains('privada')
          ? (normText.contains('privada')
              ? VisibilityScope.privateScope
              : VisibilityScope.individualTransparent)
          : VisibilityScope.shared;

      final preview = _writeTools.prepareCreateGoalPreview(
        bridge: bridge,
        threadKind: threadKind,
        title: title,
        targetAmount: targetAmount,
        categoryName: category,
        endDate: endDate,
        isSharedType: requestedVis == VisibilityScope.shared,
        requestedVisibility: requestedVis,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia da nova meta "$title". Nenhuma meta foi criada ainda — confirme abaixo para gravar:',
      );
    }

    // 5. Consulta detalhada de uma meta (progresso, estimativa, contribuições)
    if (_matchesAny(normText, [
      'progresso',
      'quanto falta',
      'estimativa',
      'contribuicoes',
      'aportes da meta',
      'previsao',
    ])) {
      final query = _extractTargetGoalQuery(rawText);
      final out = _readTools.readGoalProgress(
        bridge: bridge,
        threadKind: threadKind,
        goalQuery: query,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 6. Listar metas (individuais, compartilhadas ou todas autorizadas)
    final scopeFilter = normText.contains('compartilhad') || normText.contains('do casal')
        ? 'shared'
        : (normText.contains('minhas') || normText.contains('individuais')
            ? 'individual'
            : 'all');
    final out = _readTools.readGoalsList(
      bridge: bridge,
      threadKind: threadKind,
      scopeFilter: scopeFilter,
    );
    return OurAiDispatchResult(
      handled: true,
      usedToolName: out.toolName,
      replyText: out.replyText,
    );
  }

  // ===========================================================================
  // INTENTS DE FINANÇAS
  // ===========================================================================

  OurAiDispatchResult? _tryHandleFinanceIntents({
    required String rawText,
    required String normText,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    final isFinanceDomain = _matchesAny(normText, [
      'gast',
      'despesa',
      'receita',
      'renda',
      'salario',
      'saldo',
      'orcamento',
      'limite',
      'transacao',
      'transacoes',
      'extrato',
      'relatorio financeiro',
      'financeir',
      'financas',
      'lancamento',
      'paguei',
      'comprei',
      'recebi',
      'alimentacao',
      'alimento',
      'mercado',
      'supermercado',
      'restaurante',
      'padaria',
      'transporte',
      'uber',
      'moradia',
      'aluguel',
      'lazer',
      'compras',
      'saude',
      'farmacia',
      'assinaturas',
      'presentes',
      'bonus',
      'freelance',
    ]);
    if (!isFinanceDomain) return null;

    final isReadQuery = _matchesAnyWord(normText, [
      'quanto',
      'qual',
      'quais',
      'relatorio',
      'historico',
      'consulta',
      'consulte',
      'consultar',
      'ver',
      'veja',
      'mostra',
      'mostre',
      'mostrar',
      'lista',
      'liste',
      'listar',
      'resumo',
      'total',
      'quantas',
      'quantos',
      'extrato',
    ]);

    // 1. Excluir transação -> sempre destaque + identificação exata
    if (!isReadQuery &&
        _matchesAnyWord(normText, [
          'exclui',
          'exclua',
          'excluir',
          'apaga',
          'apague',
          'apagar',
          'deleta',
          'delete',
          'deletar',
          'remove',
          'remova',
          'remover',
          'tira',
          'tire',
          'tirar',
        ]) &&
        _matchesAnyWord(normText, [
          'despesa',
          'receita',
          'transacao',
          'lancamento',
          'gasto',
        ])) {
      final query = _extractRecordQueryHint(
        rawText,
        ['despesa', 'receita', 'transacao', 'lancamento', 'gasto'],
      );
      final preview = _writeTools.prepareDeleteTransactionPreview(
        bridge: bridge,
        threadKind: threadKind,
        query: query,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Atenção: preparei a prévia de exclusão do registro abaixo. Confira com cuidado antes de confirmar:',
      );
    }

    // 2. Editar transação
    if (!isReadQuery &&
        _matchesAnyWord(normText, [
          'edita',
          'edite',
          'editar',
          'altera',
          'altere',
          'alterar',
          'atualiza',
          'atualize',
          'atualizar',
          'corrige',
          'corrija',
          'corrigir',
          'muda',
          'mude',
          'mudar',
          'troca',
          'troque',
          'trocar',
        ]) &&
        _matchesAnyWord(normText, [
          'despesa',
          'receita',
          'transacao',
          'lancamento',
          'gasto',
        ])) {
      final query = _extractRecordQueryHint(
        rawText,
        ['despesa', 'receita', 'transacao', 'lancamento', 'gasto'],
      );
      final newAmount = _extractAmount(rawText);
      final newDate = _extractSingleDate(
        normText,
        bridge.now,
        preferFuture: false,
      );
      final preview = _writeTools.prepareUpdateTransactionPreview(
        bridge: bridge,
        threadKind: threadKind,
        query: query,
        newAmount: newAmount,
        newTransactionDate: newDate,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia de edição desta transação. Confirme abaixo para salvar a alteração:',
      );
    }

    // 3. Criar despesa ou receita
    final isCreateWrite = !isReadQuery &&
        _matchesAnyWord(normText, [
          'adiciona',
          'adicione',
          'adicionar',
          'lanca',
          'lance',
          'lancar',
          'registra',
          'registre',
          'registrar',
          'registro',
          'cria',
          'crie',
          'criar',
          'salva',
          'salve',
          'salvar',
          'cadastra',
          'cadastre',
          'cadastrar',
          'anota',
          'anote',
          'anotar',
          'bota',
          'bote',
          'botar',
          'coloca',
          'coloque',
          'colocar',
          'inclui',
          'inclua',
          'incluir',
          'insere',
          'insira',
          'inserir',
          'gastei',
          'paguei',
          'comprei',
          'recebi',
          'ganhei',
          'nova despesa',
          'novo gasto',
          'nova receita',
          'novo lancamento',
        ]);

    if (isCreateWrite) {
      final parsedVal = _extractSignedOrPositiveAmount(rawText);
      if (parsedVal == null || parsedVal <= 0) {
        return const OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText:
              'Qual valor válido (maior que R\$ 0,00) devo colocar nessa movimentação?',
        );
      }

      final isIncome = _matchesAnyWord(normText, [
        'receita',
        'receitas',
        'recebi',
        'ganhei',
        'salario',
        'entrada',
        'bonus',
        'freelance',
      ]);

      final explicitCat = _findMentionedFinanceCategory(normText, bridge);
      final category = explicitCat ??
          _inferFinanceCategory(normText, bridge, isIncome: isIncome);
      final extractedTitle = _extractTransactionTitleOrNull(
        rawText,
        isIncome: isIncome,
        normText: normText,
      );

      if (explicitCat == null &&
          category == 'Outros' &&
          extractedTitle == null &&
          !normText.contains('outros')) {
        return OurAiDispatchResult(
          handled: true,
          needsClarification: true,
          replyText:
              'Com o que foi essa ${isIncome ? 'receita' : 'despesa'} de ${OurAiReadTools.formatBrl(parsedVal)}? Informe uma descrição ou categoria para eu montar a prévia.',
        );
      }

      final title = extractedTitle ?? category;
      final txDate = _extractSingleDate(
            normText,
            bridge.now,
            preferFuture: false,
          ) ??
          bridge.now;
      final splitMode = normText.contains('so meu') ||
              normText.contains('so minha') ||
              normText.contains('individual') ||
              normText.contains('privad')
          ? 'single_responsible'
          : 'equal_50_50';

      final preview = _writeTools.prepareCreateTransactionPreview(
        bridge: bridge,
        threadKind: threadKind,
        isIncome: isIncome,
        title: title,
        amount: parsedVal,
        categoryName: category,
        transactionDate: txDate,
        requestedVisibility: _extractRequestedVisibility(normText, threadKind),
        splitMode: splitMode,
      );

      return OurAiDispatchResult(
        handled: true,
        usedToolName: preview.toolName,
        pendingAction: preview,
        replyText:
            'Preparei a prévia para registrar ${isIncome ? 'a receita' : 'a despesa'} abaixo. Nada foi salvo ainda — confirme para efetivar:',
      );
    }

    // 4. Consulta: orçamentos e limites
    if (_matchesAny(normText, ['orcamento', 'limite'])) {
      final monthKey = _extractMonthKeyForQuery(normText, bridge.now);
      final out = _readTools.readFinanceBudgets(
        bridge: bridge,
        threadKind: threadKind,
        monthKey: monthKey,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 5. Consulta: saldos
    if (normText.contains('saldo') && !normText.contains('relatorio')) {
      final out = _readTools.readFinanceBalances(
        bridge: bridge,
        threadKind: threadKind,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 6. Consulta: gastos por categoria ou categoria específica
    final matchedCat = _findMentionedFinanceCategory(normText, bridge);
    if (matchedCat != null ||
        normText.contains('por categoria') ||
        normText.contains('quanto gast')) {
      final monthKey = _extractMonthKeyForQuery(normText, bridge.now);
      final out = _readTools.readFinanceExpensesByCategory(
        bridge: bridge,
        threadKind: threadKind,
        monthKey: monthKey,
        category: matchedCat,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 7. Consulta: histórico / receitas / despesas
    if (_matchesAny(normText, [
      'historico',
      'extrato',
      'transacoes',
      'ultimos gastos',
      'ultimas despesas',
      'quais receitas',
      'quais despesas',
      'receitas',
      'despesas',
    ]) &&
        !normText.contains('relatorio')) {
      final monthKey = _extractMonthKeyForQuery(normText, bridge.now);
      final out = _readTools.readFinanceTransactions(
        bridge: bridge,
        threadKind: threadKind,
        onlyIncome: normText.contains('receita') && !normText.contains('despesa'),
        onlyExpense: normText.contains('despesa') && !normText.contains('receita'),
        monthKey: monthKey,
      );
      return OurAiDispatchResult(
        handled: true,
        usedToolName: out.toolName,
        replyText: out.replyText,
      );
    }

    // 8. Consulta: relatório mensal geral
    final monthKey = _extractMonthKeyForQuery(normText, bridge.now);
    final out = _readTools.readFinanceMonthlyReport(
      bridge: bridge,
      threadKind: threadKind,
      monthKey: monthKey,
    );
    return OurAiDispatchResult(
      handled: true,
      usedToolName: out.toolName,
      replyText: out.replyText,
    );
  }

  // ===========================================================================
  // HELPERS DE INTERPRETAÇÃO EM PORTUGUÊS BRASILEIRO
  // ===========================================================================

  OurAiDispatchResult? _tryHandleGreetingOrHelp({
    required String normText,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    final isGreetingOrHelp = _matchesAnyWord(normText, [
      'oi',
      'oie',
      'ola',
      'bom dia',
      'boa tarde',
      'boa noite',
      'e ai',
      'tudo bem',
      'tudo bom',
      'ajuda',
      'comandos',
      'como funciona',
      'o que voce faz',
      'o que voce consegue fazer',
      'quem e voce',
      'se apresente',
    ]);
    if (!isGreetingOrHelp) return null;

    final viewerName = bridge.viewerName.trim().isEmpty
        ? 'Integrante'
        : bridge.viewerName.trim();
    final coupleName = bridge.coupleName.trim().isEmpty
        ? 'Nosso Espaço'
        : bridge.coupleName.trim();

    if (threadKind == OurAiThreadKind.shared) {
      return OurAiDispatchResult(
        handled: true,
        replyText:
            'Olá, $viewerName! Estou no chat compartilhado de $coupleName no OUR SPACE, utilizando apenas dados e memórias autorizadas para o casal.\n'
            'Posso consultar ou preparar ações em Início, Finanças, Metas e Planejamento — e sempre peço confirmação antes de salvar.',
      );
    }

    return OurAiDispatchResult(
      handled: true,
      replyText:
          'Olá, $viewerName! Estou no seu espaço privado no OUR SPACE, respeitando seus dados autorizados e sem expor nada ao parceiro.\n'
          'Posso consultar ou preparar registros de Finanças, Metas, Planejamento e Memórias — e sempre mostro uma prévia para você confirmar ou cancelar antes de gravar.',
    );
  }

  String _buildContextualFallbackReply({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    final modeHint = threadKind == OurAiThreadKind.shared
        ? 'Chat Compartilhado de ${bridge.coupleName} (apenas dados compartilhados/transparentes visíveis ao casal)'
        : 'Chat Individual de ${bridge.viewerName} (com acesso exclusivo aos seus dados privados + dados do casal)';
    return 'Olá, ${bridge.viewerName}! Estou ativa no $modeHint.\n'
        'Posso consultar ou preparar ações em:\n'
        '• Início: resumo da rotina, próximo encontro e avaliações\n'
        '• Finanças: saldos, gastos por categoria, orçamentos e receitas/despesas\n'
        '• Metas: progresso, aportes, retiradas e novas metas\n'
        '• Planejamento: eventos, tarefas, listas, viagens e dias livres em comum\n'
        'Sempre que pedir para criar, editar ou excluir algo, vou mostrar uma prévia para sua confirmação antes de salvar.';
  }

  String _stripAiPrefix(String raw) {
    return raw
        .replaceFirst(
          RegExp(r'^(/ai|/ourai|@our\s*ai|our\s*ai[:,]?)\s*',
              caseSensitive: false),
          '',
        )
        .trim();
  }

  static String _normalizePt(String input) {
    var s = input.toLowerCase();
    const map = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'é': 'e',
      'ê': 'e',
      'è': 'e',
      'í': 'i',
      'î': 'i',
      'ó': 'o',
      'ô': 'o',
      'õ': 'o',
      'ú': 'u',
      'ü': 'u',
      'ç': 'c',
    };
    map.forEach((k, v) => s = s.replaceAll(k, v));
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  bool _matchesAny(String text, List<String> needles) {
    for (final n in needles) {
      if (text.contains(n)) return true;
    }
    return false;
  }

  bool _matchesAnyWord(String normText, List<String> needles) {
    for (final raw in needles) {
      final needle = raw.trim();
      if (needle.isEmpty) continue;
      final escaped = RegExp.escape(needle).replaceAll(RegExp(r'\s+'), r'\s+');
      if (RegExp('\\b$escaped\\b').hasMatch(normText)) return true;
    }
    return false;
  }

  void _assertNoInvalidExplicitDates(String normText) {
    for (final m in RegExp(r'\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b')
        .allMatches(normText)) {
      final day = int.tryParse(m.group(1)!) ?? 0;
      final month = int.tryParse(m.group(2)!) ?? 0;
      final rawYear = m.group(3);
      final year = rawYear == null
          ? DateTime.now().year
          : (rawYear.length == 2 ? 2000 + int.parse(rawYear) : int.parse(rawYear));
      if (month < 1 || month > 12 || day < 1 || day > 31) {
        throw OurAiToolValidationException(
          'A data "${m.group(0)}" não existe no calendário. Informe uma data válida (dd/mm).',
          isClarification: true,
        );
      }
      final dt = DateTime(year, month, day);
      if (dt.month != month || dt.day != day) {
        throw OurAiToolValidationException(
          'A data "${m.group(0)}" é inválida neste mês. Verifique o dia informado.',
          isClarification: true,
        );
      }
    }
    final diaMatch = RegExp(r'\bdia\s+(\d{1,3})\b').firstMatch(normText);
    if (diaMatch != null) {
      final d = int.tryParse(diaMatch.group(1)!) ?? 0;
      if (d < 1 || d > 31) {
        throw OurAiToolValidationException(
          'O dia "$d" não é válido no calendário (use um dia entre 1 e 31).',
          isClarification: true,
        );
      }
    }
  }

  double? _extractSignedOrPositiveAmount(String text) {
    final negMatch = RegExp(
      r'-\s*(?:r\$\s*)?(\d{1,3}(?:\.\d{3})*|\d+)(?:,(\d{1,2}))?',
      caseSensitive: false,
    ).firstMatch(text);
    if (negMatch != null) {
      throw const OurAiToolValidationException(
        'Não é possível registrar valores negativos ou zerados. Informe um valor positivo maior que R\$ 0,00.',
        isClarification: true,
      );
    }
    final zeroMatch = RegExp(
      r'(?:r\$\s*0(?:[.,]0+)?\b|\b0(?:[.,]0+)?\s*reais\b)',
      caseSensitive: false,
    ).firstMatch(text);
    if (zeroMatch != null) {
      throw const OurAiToolValidationException(
        'O valor não pode ser R\$ 0,00. Informe um valor maior que zero.',
        isClarification: true,
      );
    }
    return _extractAmount(text);
  }

  double? _extractAmount(String text) {
    // Ex.: R$ 3.000,50 | R$ 80 | 3.000 reais | 80,50
    final rMatch = RegExp(
      r'r\$\s*(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{1,2}))?(?:\s*mil\b)?',
      caseSensitive: false,
    ).firstMatch(text);
    if (rMatch != null) {
      final intRaw = rMatch.group(1)!.replaceAll('.', '');
      final decRaw = rMatch.group(2) ?? '0';
      var value = double.tryParse('$intRaw.$decRaw');
      if (value != null) {
        if (rMatch.group(0)!.toLowerCase().contains('mil')) {
          value *= 1000.0;
        }
        return value;
      }
    }

    final milMatch = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(?:mil\b|k\b)',
      caseSensitive: false,
    ).firstMatch(text);
    if (milMatch != null) {
      final parsed = double.tryParse(milMatch.group(1)!.replaceAll(',', '.'));
      if (parsed != null) return parsed * 1000.0;
    }

    final plainMoney = RegExp(
      r'(\d{1,3}(?:\.\d{3})+|\d+(?:,\d{1,2}))(?:\s*reais)?',
      caseSensitive: false,
    ).firstMatch(text);
    if (plainMoney != null) {
      final raw = plainMoney.group(1)!;
      if (raw.contains('.')) {
        return double.tryParse(raw.replaceAll('.', '').replaceAll(',', '.'));
      }
      return double.tryParse(raw.replaceAll(',', '.'));
    }

    final reaisInt =
        RegExp(r'\b(\d+)\s+reais\b', caseSensitive: false).firstMatch(text);
    if (reaisInt != null) {
      return double.tryParse(reaisInt.group(1)!);
    }

    return null;
  }

  DateTime? _extractSingleDate(
    String normText,
    DateTime now, {
    bool preferFuture = true,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    if (normText.contains('depois de amanha')) {
      return today.add(const Duration(days: 2));
    }
    if (normText.contains('amanha')) {
      return today.add(const Duration(days: 1));
    }
    if (normText.contains('ontem')) {
      return today.subtract(const Duration(days: 1));
    }
    if (normText.contains('hoje')) {
      return today;
    }
    if (normText.contains('fim do mes') || normText.contains('final do mes')) {
      return DateTime(now.year, now.month + 1, 0);
    }

    // Data explícita dd/mm ou dd/mm/yyyy
    final explicit = RegExp(r'\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b')
        .firstMatch(normText);
    if (explicit != null) {
      final d = int.parse(explicit.group(1)!);
      final m = int.parse(explicit.group(2)!);
      final rawY = explicit.group(3);
      var y = rawY == null
          ? now.year
          : (rawY.length == 2 ? 2000 + int.parse(rawY) : int.parse(rawY));
      var candidate = DateTime(y, m, d);
      if (preferFuture && rawY == null && candidate.isBefore(today)) {
        candidate = DateTime(y + 1, m, d);
      }
      return candidate;
    }

    // Dia da semana (ex.: sexta, proximo sabado)
    const weekdays = {
      'segunda': DateTime.monday,
      'terca': DateTime.tuesday,
      'quarta': DateTime.wednesday,
      'quinta': DateTime.thursday,
      'sexta': DateTime.friday,
      'sabado': DateTime.saturday,
      'domingo': DateTime.sunday,
    };
    for (final entry in weekdays.entries) {
      if (RegExp('\\b${entry.key}\\b').hasMatch(normText)) {
        var delta = (entry.value - today.weekday) % 7;
        if (delta == 0) delta = 7;
        return today.add(Duration(days: delta));
      }
    }

    return null;
  }

  ({DateTime start, DateTime end, String label}) _extractDateRange(
    String normText,
    DateTime now,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    if (normText.contains('proxima semana') || normText.contains('semana que vem')) {
      final daysUntilNextMon = ((DateTime.monday - today.weekday) % 7);
      final offset = daysUntilNextMon == 0 ? 7 : daysUntilNextMon;
      final nextMon = today.add(Duration(days: offset));
      final nextSun = nextMon.add(const Duration(days: 6));
      return (
        start: nextMon,
        end: nextSun,
        label: 'a próxima semana (${OurAiReadTools.formatDateBr(nextMon)} a ${OurAiReadTools.formatDateBr(nextSun)})',
      );
    }
    if (normText.contains('esta semana') || normText.contains('nessa semana')) {
      final sun = today.add(Duration(days: 7 - today.weekday));
      return (start: today, end: sun, label: 'esta semana');
    }
    if (normText.contains('amanha')) {
      final t = today.add(const Duration(days: 1));
      return (start: t, end: t, label: 'amanhã (${OurAiReadTools.formatDateBr(t)})');
    }
    if (normText.contains('hoje')) {
      return (start: today, end: today, label: 'hoje (${OurAiReadTools.formatDateBr(today)})');
    }
    if (normText.contains('este mes') || normText.contains('neste mes')) {
      final first = DateTime(now.year, now.month, 1);
      final last = DateTime(now.year, now.month + 1, 0);
      return (start: first, end: last, label: 'este mês');
    }
    final single = _extractSingleDate(normText, now);
    if (single != null) {
      return (
        start: single,
        end: single,
        label: OurAiReadTools.formatDateBr(single),
      );
    }
    final endDefault = today.add(const Duration(days: 7));
    return (
      start: today,
      end: endDefault,
      label: 'os próximos 7 dias',
    );
  }

  ({DateTime start, DateTime end})? _extractExplicitOrDefaultTripDates(
    String normText,
    DateTime now,
  ) {
    final matches = RegExp(r'\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b')
        .allMatches(normText)
        .toList();
    if (matches.length >= 2) {
      final d1 = _parseDateFromMatch(matches[0], now);
      final d2 = _parseDateFromMatch(matches[1], now);
      return (start: d1, end: d2);
    }
    return null;
  }

  DateTime _parseDateFromMatch(RegExpMatch m, DateTime now) {
    final d = int.parse(m.group(1)!);
    final month = int.parse(m.group(2)!);
    final rawY = m.group(3);
    final y = rawY == null
        ? now.year
        : (rawY.length == 2 ? 2000 + int.parse(rawY) : int.parse(rawY));
    return DateTime(y, month, d);
  }

  ({int startMinute, int endMinute})? _extractTimeRangeMinutes(String normText) {
    final rangeMatch = RegExp(
      r'\b(\d{1,2})(?:[:h](\d{2}))?\s*(?:h|hs)?\s*(?:as|ate|-)\s*(\d{1,2})(?:[:h](\d{2}))?\b',
    ).firstMatch(normText);
    if (rangeMatch != null) {
      final h1 = int.parse(rangeMatch.group(1)!);
      final m1 = int.tryParse(rangeMatch.group(2) ?? '0') ?? 0;
      final h2 = int.parse(rangeMatch.group(3)!);
      final m2 = int.tryParse(rangeMatch.group(4) ?? '0') ?? 0;
      return (
        startMinute: (h1 * 60 + m1).clamp(0, 1438),
        endMinute: (h2 * 60 + m2).clamp(1, 1440),
      );
    }

    final singleTime = RegExp(
      r'\b(?:as\s+)?(\d{1,2})(?::(\d{2})|h(\d{2})?)\b',
    ).firstMatch(normText);
    if (singleTime != null) {
      final h = int.parse(singleTime.group(1)!);
      final m = int.tryParse(singleTime.group(2) ?? singleTime.group(3) ?? '0') ?? 0;
      if (h >= 0 && h <= 23 && m >= 0 && m <= 59) {
        final start = h * 60 + m;
        final end = (start + 120).clamp(1, 1439);
        return (startMinute: start, endMinute: end);
      }
    }
    if (normText.contains('de manha')) return (startMinute: 9 * 60, endMinute: 11 * 60);
    if (normText.contains('a tarde')) return (startMinute: 14 * 60, endMinute: 16 * 60);
    if (normText.contains('a noite')) return (startMinute: 19 * 60 + 30, endMinute: 21 * 60 + 30);
    return null;
  }

  DateTime? _extractMonthYearHint(String normText) {
    const monthNames = {
      'janeiro': 1,
      'jan': 1,
      'fevereiro': 2,
      'fev': 2,
      'marco': 3,
      'mar': 3,
      'abril': 4,
      'abr': 4,
      'maio': 5,
      'mai': 5,
      'junho': 6,
      'jun': 6,
      'julho': 7,
      'jul': 7,
      'agosto': 8,
      'ago': 8,
      'setembro': 9,
      'set': 9,
      'outubro': 10,
      'out': 10,
      'novembro': 11,
      'nov': 11,
      'dezembro': 12,
      'dez': 12,
    };
    final now = DateTime.now();
    if (normText.contains('este mes') || normText.contains('neste mes')) {
      return DateTime(now.year, now.month, 1);
    }
    if (normText.contains('mes que vem') || normText.contains('proximo mes')) {
      return DateTime(now.year, now.month + 1, 1);
    }
    for (final entry in monthNames.entries) {
      if (RegExp('\\b${entry.key}\\b').hasMatch(normText)) {
        final yearMatch = RegExp(r'\b(20\d{2})\b').firstMatch(normText);
        final year = yearMatch != null ? int.parse(yearMatch.group(1)!) : now.year;
        return DateTime(year, entry.value, 1);
      }
    }
    return null;
  }

  String _extractMonthKeyForQuery(String normText, DateTime now) {
    if (normText.contains('mes passado')) {
      return FinanceCalculatorService.formatMonthKey(
        DateTime(now.year, now.month - 1, 1),
      );
    }
    final hinted = _extractMonthYearHint(normText);
    if (hinted != null) {
      return FinanceCalculatorService.formatMonthKey(hinted);
    }
    return FinanceCalculatorService.formatMonthKey(now);
  }

  String _resolveMemberTargetFromText(
    String normText,
    OurAiWorkspaceBridge bridge,
  ) {
    final partnerFirst =
        _normalizePt(bridge.partnerName.split(' ').first);
    final viewerFirst = _normalizePt(bridge.viewerName.split(' ').first);

    if (partnerFirst.isNotEmpty &&
        (normText.contains(partnerFirst) || normText.contains('parceir'))) {
      return bridge.partnerUid;
    }
    if (viewerFirst.isNotEmpty && normText.contains(viewerFirst)) {
      return bridge.viewerUid;
    }
    return bridge.viewerUid;
  }

  VisibilityScope? _extractRequestedVisibility(
    String normText,
    OurAiThreadKind threadKind,
  ) {
    if (normText.contains('privad')) {
      return VisibilityScope.privateScope;
    }
    if (normText.contains('individual') ||
        normText.contains('so meu') ||
        normText.contains('so minha')) {
      return threadKind == OurAiThreadKind.shared
          ? VisibilityScope.individualTransparent
          : VisibilityScope.privateScope;
    }
    if (normText.contains('compartilhad') ||
        normText.contains('do casal') ||
        normText.contains('para nos') ||
        normText.contains('casal')) {
      return VisibilityScope.shared;
    }
    return null;
  }

  String? _findMentionedFinanceCategory(
    String normText,
    OurAiWorkspaceBridge bridge,
  ) {
    for (final cat in bridge.financeCategories) {
      if (normText.contains(_normalizePt(cat.name))) {
        return cat.name;
      }
    }
    const keywords = {
      'alimentacao': 'Alimentação',
      'alimento': 'Alimentação',
      'mercado': 'Alimentação',
      'supermercado': 'Alimentação',
      'restaurante': 'Alimentação',
      'transporte': 'Transporte',
      'moradia': 'Moradia',
      'lazer': 'Lazer',
      'compras': 'Compras',
      'saude': 'Saúde',
      'assinaturas': 'Assinaturas',
      'presentes': 'Presentes',
      'viagens': 'Viagens',
    };
    for (final entry in keywords.entries) {
      if (normText.contains(entry.key)) return entry.value;
    }
    return null;
  }

  String _inferFinanceCategory(
    String normText,
    OurAiWorkspaceBridge bridge, {
    required bool isIncome,
  }) {
    if (isIncome && normText.contains('salario')) return 'Outros';
    final existing = _findMentionedFinanceCategory(normText, bridge);
    if (existing != null) return existing;

    const rules = <List<String>>[
      ['Alimentação', 'mercado', 'supermercado', 'padaria', 'lanche', 'almoco', 'jantar', 'cafe', 'ifood', 'comida', 'restaurante', 'alimento'],
      ['Transporte', 'uber', '99', 'gasolina', 'combustivel', 'onibus', 'metro', 'estacionamento', 'pedagio'],
      ['Moradia', 'aluguel', 'condominio', 'luz', 'energia', 'agua', 'internet', 'iptu', 'casa'],
      ['Lazer', 'cinema', 'show', 'parque', 'bar', 'teatro', 'ingresso', 'passeio'],
      ['Saúde', 'farmacia', 'remedio', 'medico', 'consulta', 'dentista', 'exame'],
      ['Assinaturas', 'netflix', 'spotify', 'amazon', 'prime', 'streaming', 'icloud'],
      ['Presentes', 'presente', 'mimo', 'surpresa', 'flor'],
      ['Viagens', 'viagem', 'hotel', 'pousada', 'passagem', 'voo'],
      ['Compras', 'roupa', 'tenis', 'loja', 'shopping'],
    ];

    for (final group in rules) {
      final cat = group.first;
      for (final kw in group.skip(1)) {
        if (normText.contains(kw)) return cat;
      }
    }
    return 'Outros';
  }

  String? _extractTransactionTitleOrNull(
    String rawText, {
    required bool isIncome,
    required String normText,
  }) {
    if (isIncome && normText.contains('salario')) {
      return 'Salário';
    }

    final afterDe = RegExp(
      r'(?:de|com|em|no|na|para)\s+([A-Za-zÀ-ÿ0-9\s-]{2,45}?)(?:\s+(?:nas?\s+despesas|nas?\s+receitas|compartilhad[oa]|privad[oa]|individual|do\s+casal|hoje|ontem|amanh[ãa]|no\s+valor|em\s+\d|dia\s+\d)|[.,!?]*$)',
      caseSensitive: false,
    );

    for (final m in afterDe.allMatches(rawText)) {
      var candidate = m.group(1)!.trim();
      candidate = candidate
          .replaceAll(RegExp(r'^r\$\s*[\d.,]+\s*', caseSensitive: false), '')
          .replaceAll(
            RegExp(r'\b(reais|real|uma?|dois|duas)\b', caseSensitive: false),
            '',
          )
          .trim();
      if (candidate.length >= 2 &&
          !RegExp(r'^[\d.,\s/-]+$').hasMatch(candidate) &&
          !_isJustNoiseWord(candidate)) {
        return _capitalizeFirst(candidate);
      }
    }
    return null;
  }

  bool _isJustNoiseWord(String s) {
    final n = _normalizePt(s);
    return const {
      'despesa',
      'despesas',
      'gasto',
      'gastos',
      'receita',
      'receitas',
      'lancamento',
      'lancamentos',
      'transacao',
      'transacoes',
      'valor',
      'reais',
      'real',
      'hoje',
      'amanha',
      'ontem',
      'minha',
      'meu',
      'nosso',
      'nossa',
      'casal',
      'compartilhada',
      'compartilhado',
      'privada',
      'privado',
      'individual',
    }.contains(n);
  }

  String _extractGoalTitle(String rawText) {
    final forMatch = RegExp(
      r'(?:para(?:\s+um[a]?)?|meta(?:\s+de)?)\s+([A-Za-zÀ-ÿ0-9\s-]{2,60}?)(?:\s+(?:at[ée]|no\s+valor|de\s+r\$|\d{1,2}/\d{1,2})|[.,!?]*$)',
      caseSensitive: false,
    ).firstMatch(rawText);
    if (forMatch != null) {
      var title = forMatch.group(1)!.trim();
      title = title.replaceAll(RegExp(r'[.!?]+$'), '').trim();
      if (title.length >= 2) return _capitalizeFirst(title);
    }
    return 'Nova Meta do Casal';
  }

  String _inferGoalCategory(String normText) {
    if (_matchesAny(normText, ['viagem', 'passeio', 'ferias', 'hotel'])) return 'Viagens';
    if (_matchesAny(normText, ['casa', 'apartamento', 'lar', 'moveis'])) return 'Moradia';
    if (_matchesAny(normText, ['reserva', 'emergencia', 'poupanca'])) return 'Reserva';
    if (_matchesAny(normText, ['casamento', 'alianca', 'festa'])) return 'Celebração';
    return 'Viagens';
  }

  String? _extractTargetGoalQuery(String rawText) {
    final quoted = RegExp(r'"([^"]+)"').firstMatch(rawText);
    if (quoted != null) return quoted.group(1)!.trim();
    final afterMeta = RegExp(
      r'meta\s+(?:de\s+|da\s+|do\s+|para\s+|chamada\s+)?([A-Za-zÀ-ÿ0-9\s-]{2,50}?)(?:\s+(?:para\b|de\s+r\$|r\$|\d)|[.,!?]*$)',
      caseSensitive: false,
    ).firstMatch(rawText);
    if (afterMeta != null) {
      final candidate = afterMeta.group(1)!.trim();
      if (candidate.isNotEmpty) return candidate;
    }
    return null;
  }

  String? _extractRecordQueryHint(String rawText, List<String> keywords) {
    final quoted = RegExp(r'"([^"]+)"').firstMatch(rawText);
    if (quoted != null) return quoted.group(1)!.trim();
    final joined = keywords.join('|');
    final m = RegExp(
      '(?:$joined)\\s+(?:de\\s+|do\\s+|da\\s+|chamada\\s+|chamado\\s+)?([A-Za-zÀ-ÿ0-9\\s-]{2,45}?)(?:\\s+(?:para\\b|por\\b|de\\s+r\\\$|hoje|amanh[ãa]|\\d{1,2}/|\\d)|[.,!?]*\$)',
      caseSensitive: false,
    ).firstMatch(rawText);
    if (m != null) {
      final candidate = m.group(1)!.trim();
      if (candidate.isNotEmpty) return candidate;
    }
    return null;
  }

  String? _extractQuotedOrTailTitle(
    String rawText, {
    required List<String> patterns,
  }) {
    final quoted = RegExp(r'"([^"]+)"').firstMatch(rawText);
    if (quoted != null) return quoted.group(1)!.trim();
    for (final p in patterns) {
      final m = RegExp(p, caseSensitive: false).firstMatch(rawText);
      if (m != null && m.group(1) != null) {
        final clean = m.group(1)!.replaceAll(RegExp(r'[.!?]+$'), '').trim();
        if (clean.isNotEmpty) return _capitalizeFirst(clean);
      }
    }
    return null;
  }

  String? _extractTaskTitle(String rawText) {
    final quoted = RegExp(r'"([^"]+)"').firstMatch(rawText);
    if (quoted != null) return quoted.group(1)!.trim();
    final m = RegExp(
      r'tarefa(?:\s+de|\s+para)?\s+([A-Za-zÀ-ÿ0-9\s-]{2,70}?)(?:\s+(?:para\s+amanh[ãa]|para\s+hoje|at[ée]\s+|com\s+prioridade)|[.,!?]*$)',
      caseSensitive: false,
    ).firstMatch(rawText);
    if (m != null && m.group(1) != null) {
      return _capitalizeFirst(m.group(1)!.trim());
    }
    return null;
  }

  String _extractEventTitle(String rawText, String category) {
    final quoted = RegExp(r'"([^"]+)"').firstMatch(rawText);
    if (quoted != null) return quoted.group(1)!.trim();
    final m = RegExp(
      r'(?:evento|encontro|compromisso)\s+(?:de\s+|para\s+)?([A-Za-zÀ-ÿ0-9\s-]{2,55}?)(?:\s+(?:hoje|amanh[ãa]|(?:[àa]s\s+)?\d{1,2}[h:]|\d{1,2}/|\bem\b|\bno\b|\bna\b)|[.,!?]*$)',
      caseSensitive: false,
    ).firstMatch(rawText);
    if (m != null && m.group(1) != null) {
      final t = m.group(1)!.trim();
      if (t.isNotEmpty && !_isJustNoiseWord(t)) return _capitalizeFirst(t);
    }
    return category == 'Encontro' ? 'Encontro do Casal' : 'Novo Compromisso';
  }

  String? _extractLocation(String rawText) {
    final m = RegExp(
      r'\b(?:em|no|na)\s+([A-ZÀ-Ÿ][A-Za-zÀ-ÿ0-9\s-]{2,40}?)(?:\s+(?:hoje|amanh[ãa]|(?:[àa]s\s+)?\d)|[.,!?]*$)',
    ).firstMatch(rawText);
    return m?.group(1)?.trim();
  }

  String? _extractDestinationFromText(String rawText) {
    final m = RegExp(
      r'(?:viagem\s+(?:para|a|em)|destino)\s+([A-Za-zÀ-ÿ0-9\s-]{2,45}?)(?:\s+(?:de\s+\d|entre\s+\d|com\s+or[çc]amento)|[.,!?]*$)',
      caseSensitive: false,
    ).firstMatch(rawText);
    if (m != null && m.group(1) != null) {
      return _capitalizeFirst(m.group(1)!.trim());
    }
    return null;
  }

  String _capitalizeFirst(String input) {
    final s = input.trim();
    if (s.isEmpty) return s;
    return '${s[0].toUpperCase()}${s.substring(1)}';
  }
}
