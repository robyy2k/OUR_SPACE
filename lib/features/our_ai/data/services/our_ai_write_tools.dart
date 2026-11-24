import '../../../../core/models/visibility_scope.dart';
import '../../../couple_experience/data/models/couple_activity_model.dart';
import '../../../couple_experience/data/models/couple_memory_model.dart';
import '../../../couple_experience/data/models/shared_list_model.dart';
import '../../../couple_experience/data/models/special_date_model.dart';
import '../../../couple_experience/data/models/wishlist_model.dart';
import '../../../finance/data/models/finance_transaction_model.dart';
import '../../../planning/data/models/planning_event_model.dart';
import '../../../planning/data/models/planning_task_model.dart';
import '../../../planning/data/models/trip_plan_model.dart';
import '../../../planning/data/models/work_shift_model.dart';
import '../models/our_ai_memory_model.dart';
import '../models/our_ai_message_model.dart';
import '../models/our_ai_pending_action_model.dart';
import '../models/our_ai_tool_definition.dart';
import '../repositories/our_ai_repository.dart';
import 'our_ai_memory_service.dart';
import 'our_ai_read_tools.dart';
import 'our_ai_tool_validators.dart';
import 'our_ai_workspace_bridge.dart';

/// Resultado real da execução confirmada de uma ferramenta de escrita.
class OurAiWriteExecutionResult {
  const OurAiWriteExecutionResult({
    required this.successMessage,
    this.createdRecordId,
  });

  final String successMessage;
  final String? createdRecordId;
}

/// Ferramentas de escrita da OUR AI com duas fases estritas:
/// 1. `prepare*Preview(...)`: valida e constrói prévia assinada sem gravar nada.
/// 2. `executeConfirmedAction(...)`: executa somente após confirmação explícita,
///    revalidando digest, expiração e autorização no módulo real.
class OurAiWriteTools {
  const OurAiWriteTools();

  static int _seq = 0;

  static String nextActionId(DateTime now) {
    _seq++;
    return 'act_${now.microsecondsSinceEpoch}_$_seq';
  }

  // ===========================================================================
  // 1. FINANÇAS — PRÉVIAS
  // ===========================================================================

  OurAiPendingActionModel prepareCreateTransactionPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required bool isIncome,
    required String title,
    required double amount,
    required String categoryName,
    required DateTime transactionDate,
    VisibilityScope? requestedVisibility,
    String splitMode = 'equal_50_50',
    String paymentMethod = 'PIX',
    String incomeSource = 'Salário / Renda',
    String notes = '',
  }) {
    final visibility = OurAiAuthorizationGuard.resolveWriteVisibility(
      requested: requestedVisibility,
      threadKind: threadKind,
    );
    OurAiFinanceValidator.validateNewTransaction(
      title: title,
      amount: amount,
      categoryName: categoryName,
      visibility: visibility,
      threadKind: threadKind,
      bridge: bridge,
    );

    final effectiveSplitMode =
        visibility == VisibilityScope.shared && !isIncome && splitMode == 'equal_50_50'
            ? 'equal_50_50'
            : 'single_responsible';
    final divisionLabel = isIncome
        ? 'Entrada para ${visibility.label}'
        : (effectiveSplitMode == 'equal_50_50'
            ? 'Divisão 50/50 entre o casal'
            : 'Responsável único (${bridge.viewerName})');

    final toolName =
        isIncome ? 'create_finance_income' : 'create_finance_expense';

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: toolName,
      module: OurAiToolModule.finance,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: isIncome ? 'Prévia: Nova Receita' : 'Prévia: Nova Despesa',
      summary:
          '${title.trim()} • ${OurAiReadTools.formatBrl(amount)} ($categoryName)',
      details: [
        OurAiActionDetailItem(label: 'Descrição', value: title.trim()),
        OurAiActionDetailItem(
          label: 'Valor',
          value: OurAiReadTools.formatBrl(amount),
        ),
        OurAiActionDetailItem(label: 'Categoria', value: categoryName.trim()),
        OurAiActionDetailItem(
          label: 'Data',
          value: OurAiReadTools.formatDateBr(transactionDate),
        ),
        OurAiActionDetailItem(label: 'Responsável', value: bridge.viewerName),
        OurAiActionDetailItem(label: 'Visibilidade', value: visibility.label),
        OurAiActionDetailItem(label: 'Divisão', value: divisionLabel),
      ],
      parameters: {
        'title': title.trim(),
        'amount': double.parse(amount.toStringAsFixed(2)),
        'isIncome': isIncome,
        'categoryName': categoryName.trim(),
        'transactionDateIso': transactionDate.toIso8601String(),
        'visibility': visibility.firestoreValue,
        'splitMode': effectiveSplitMode,
        'paymentMethod': paymentMethod.trim(),
        'incomeSource': incomeSource.trim(),
        'notes': notes.trim(),
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareUpdateTransactionPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? transactionId,
    String? query,
    String? newTitle,
    double? newAmount,
    String? newCategoryName,
    DateTime? newTransactionDate,
    String? newNotes,
  }) {
    final target = OurAiFinanceValidator.resolveEditableTransaction(
      bridge: bridge,
      threadKind: threadKind,
      transactionId: transactionId,
      query: query,
    );

    final effTitle = (newTitle ?? target.title).trim();
    final effAmount = newAmount ?? target.amount;
    final effCat = (newCategoryName ?? target.categoryName).trim();
    final effDate = newTransactionDate ?? target.transactionDate;

    if (newTitle == null &&
        newAmount == null &&
        newCategoryName == null &&
        newTransactionDate == null &&
        newNotes == null) {
      throw const OurAiToolValidationException(
        'O que você deseja alterar nesta transação (valor, título, categoria ou data)?',
        isClarification: true,
      );
    }

    OurAiFinanceValidator.validateNewTransaction(
      title: effTitle,
      amount: effAmount,
      categoryName: effCat,
      visibility: target.audit.visibility,
      threadKind: threadKind,
      bridge: bridge,
    );

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'update_finance_transaction',
      module: OurAiToolModule.finance,
      operationType: 'update',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Editar Transação',
      summary:
          '${target.title} (${OurAiReadTools.formatBrl(target.amount)}) → $effTitle (${OurAiReadTools.formatBrl(effAmount)})',
      targetRecordId: target.id,
      targetRecordLabel: target.title,
      details: [
        OurAiActionDetailItem(label: 'Registro', value: target.title),
        OurAiActionDetailItem(label: 'Novo título', value: effTitle),
        OurAiActionDetailItem(
          label: 'Novo valor',
          value: OurAiReadTools.formatBrl(effAmount),
        ),
        OurAiActionDetailItem(label: 'Categoria', value: effCat),
        OurAiActionDetailItem(
          label: 'Data',
          value: OurAiReadTools.formatDateBr(effDate),
        ),
      ],
      parameters: {
        'transactionId': target.id,
        'newTitle': effTitle,
        'newAmount': double.parse(effAmount.toStringAsFixed(2)),
        'newCategoryName': effCat,
        'newTransactionDateIso': effDate.toIso8601String(),
        'newNotes': (newNotes ?? target.notes).trim(),
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareDeleteTransactionPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? transactionId,
    String? query,
  }) {
    final target = OurAiFinanceValidator.resolveEditableTransaction(
      bridge: bridge,
      threadKind: threadKind,
      transactionId: transactionId,
      query: query,
    );

    final recordLabel =
        '${target.title} (${OurAiReadTools.formatBrl(target.amount)} • ${OurAiReadTools.formatDateBr(target.transactionDate)})';

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'delete_finance_transaction',
      module: OurAiToolModule.finance,
      operationType: 'delete',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Atenção: Excluir Transação',
      summary: 'Exclusão definitiva do lançamento "$recordLabel".',
      isDestructive: true,
      destructiveWarning:
          'Esta ação removerá definitivamente o lançamento selecionado do histórico e recalculará os saldos.',
      targetRecordId: target.id,
      targetRecordLabel: recordLabel,
      details: [
        OurAiActionDetailItem(label: 'ID do registro', value: target.id),
        OurAiActionDetailItem(label: 'Título', value: target.title),
        OurAiActionDetailItem(
          label: 'Valor',
          value: OurAiReadTools.formatBrl(target.amount),
        ),
        OurAiActionDetailItem(
          label: 'Tipo',
          value: target.isIncome ? 'Receita' : 'Despesa',
        ),
        OurAiActionDetailItem(label: 'Categoria', value: target.categoryName),
        OurAiActionDetailItem(
          label: 'Data',
          value: OurAiReadTools.formatDateBr(target.transactionDate),
        ),
      ],
      parameters: {
        'transactionId': target.id,
      },
      createdAt: bridge.now,
    );
  }

  // ===========================================================================
  // 2. METAS — PRÉVIAS
  // ===========================================================================

  OurAiPendingActionModel prepareCreateGoalPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String title,
    required double targetAmount,
    double initialSavedAmount = 0.0,
    String categoryName = 'Viagens',
    DateTime? endDate,
    bool? isSharedType,
    VisibilityScope? requestedVisibility,
    String description = '',
  }) {
    final visibility = OurAiAuthorizationGuard.resolveWriteVisibility(
      requested: requestedVisibility ??
          (threadKind == OurAiThreadKind.shared
              ? VisibilityScope.shared
              : VisibilityScope.shared),
      threadKind: threadKind,
    );
    final effIsShared = isSharedType ?? (visibility == VisibilityScope.shared);
    final start = bridge.now;
    final deadline = endDate ?? start.add(const Duration(days: 180));

    OurAiGoalsValidator.validateNewGoal(
      title: title,
      targetAmount: targetAmount,
      initialSavedAmount: initialSavedAmount,
      startDate: start,
      endDate: deadline,
      visibility: visibility,
      threadKind: threadKind,
      bridge: bridge,
    );

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'create_goal',
      module: OurAiToolModule.goals,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Nova Meta',
      summary:
          '${title.trim()} • Objetivo ${OurAiReadTools.formatBrl(targetAmount)}',
      details: [
        OurAiActionDetailItem(label: 'Meta', value: title.trim()),
        OurAiActionDetailItem(
          label: 'Valor-alvo',
          value: OurAiReadTools.formatBrl(targetAmount),
        ),
        if (initialSavedAmount > 0)
          OurAiActionDetailItem(
            label: 'Já guardado',
            value: OurAiReadTools.formatBrl(initialSavedAmount),
          ),
        OurAiActionDetailItem(label: 'Categoria', value: categoryName.trim()),
        OurAiActionDetailItem(
          label: 'Prazo',
          value: OurAiReadTools.formatDateBr(deadline),
        ),
        OurAiActionDetailItem(label: 'Visibilidade', value: visibility.label),
      ],
      parameters: {
        'title': title.trim(),
        'description': description.trim(),
        'categoryName': categoryName.trim(),
        'targetAmount': double.parse(targetAmount.toStringAsFixed(2)),
        'initialSavedAmount':
            double.parse(initialSavedAmount.toStringAsFixed(2)),
        'startDateIso': start.toIso8601String(),
        'endDateIso': deadline.toIso8601String(),
        'isSharedType': effIsShared,
        'visibility': visibility.firestoreValue,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareUpdateGoalPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? goalId,
    String? query,
    String? newTitle,
    double? newTargetAmount,
    String? newCategoryName,
    DateTime? newEndDate,
    bool? isArchived,
  }) {
    final target = OurAiGoalsValidator.resolveGoal(
      bridge: bridge,
      threadKind: threadKind,
      goalId: goalId,
      query: query,
      requireModifyPermission: true,
    );

    final effTitle = (newTitle ?? target.title).trim();
    final effTargetAmount = newTargetAmount ?? target.targetAmount;
    final effCategory = (newCategoryName ?? target.categoryName).trim();
    final effEndDate = newEndDate ?? target.endDate;
    final effArchived = isArchived ?? target.isArchived;

    if (newTitle == null &&
        newTargetAmount == null &&
        newCategoryName == null &&
        newEndDate == null &&
        isArchived == null) {
      throw const OurAiToolValidationException(
        'O que você deseja editar nesta meta (título, valor-alvo, categoria ou prazo)?',
        isClarification: true,
      );
    }

    OurAiGoalsValidator.validateNewGoal(
      title: effTitle,
      targetAmount: effTargetAmount,
      initialSavedAmount: target.initialSavedAmount,
      startDate: target.startDate,
      endDate: effEndDate,
      visibility: target.audit.visibility,
      threadKind: threadKind,
      bridge: bridge,
    );

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'update_goal',
      module: OurAiToolModule.goals,
      operationType: 'update',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Editar Meta',
      summary:
          '${target.title} → $effTitle (${OurAiReadTools.formatBrl(effTargetAmount)})',
      targetRecordId: target.id,
      targetRecordLabel: target.title,
      details: [
        OurAiActionDetailItem(label: 'Meta atual', value: target.title),
        OurAiActionDetailItem(label: 'Novo título', value: effTitle),
        OurAiActionDetailItem(
          label: 'Novo alvo',
          value: OurAiReadTools.formatBrl(effTargetAmount),
        ),
        OurAiActionDetailItem(label: 'Categoria', value: effCategory),
        OurAiActionDetailItem(
          label: 'Prazo',
          value: OurAiReadTools.formatDateBr(effEndDate),
        ),
      ],
      parameters: {
        'goalId': target.id,
        'newTitle': effTitle,
        'newTargetAmount': double.parse(effTargetAmount.toStringAsFixed(2)),
        'newCategoryName': effCategory,
        'newEndDateIso': effEndDate.toIso8601String(),
        'isArchived': effArchived,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareGoalMovementPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? goalId,
    String? query,
    required double amount,
    required bool isWithdrawal,
    String description = '',
    DateTime? operationDate,
  }) {
    final target = OurAiGoalsValidator.resolveGoal(
      bridge: bridge,
      threadKind: threadKind,
      goalId: goalId,
      query: query,
      // Metas compartilhadas ou do próprio integrante aceitam aporte/retirada
      requireModifyPermission: false,
    );
    if (target.audit.visibility != VisibilityScope.shared &&
        target.audit.ownerUid != bridge.viewerUid) {
      throw OurAiToolValidationException(
        'Sem permissão para movimentar "${target.title}": esta meta é individual do outro integrante.',
      );
    }

    OurAiGoalsValidator.validateContribution(
      goal: target,
      amount: amount,
      isWithdrawal: isWithdrawal,
      bridge: bridge,
    );

    final opDate = operationDate ?? bridge.now;
    final projectedBalance =
        target.currentAmount + (isWithdrawal ? -amount : amount);
    final toolName =
        isWithdrawal ? 'add_goal_withdrawal' : 'add_goal_contribution';

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: toolName,
      module: OurAiToolModule.goals,
      operationType: 'update',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: isWithdrawal
          ? 'Prévia: Retirada de Meta'
          : 'Prévia: Contribuição na Meta',
      summary:
          '${target.title} • ${isWithdrawal ? '-' : '+'}${OurAiReadTools.formatBrl(amount)}',
      targetRecordId: target.id,
      targetRecordLabel: target.title,
      details: [
        OurAiActionDetailItem(label: 'Meta', value: target.title),
        OurAiActionDetailItem(
          label: isWithdrawal ? 'Retirada' : 'Aporte',
          value: OurAiReadTools.formatBrl(amount),
        ),
        OurAiActionDetailItem(
          label: 'Saldo atual',
          value: OurAiReadTools.formatBrl(target.currentAmount),
        ),
        OurAiActionDetailItem(
          label: 'Saldo após confirmar',
          value: OurAiReadTools.formatBrl(projectedBalance),
        ),
        OurAiActionDetailItem(
          label: 'Data',
          value: OurAiReadTools.formatDateBr(opDate),
        ),
      ],
      parameters: {
        'goalId': target.id,
        'amount': double.parse(amount.toStringAsFixed(2)),
        'isWithdrawal': isWithdrawal,
        'description': description.trim().isEmpty
            ? (isWithdrawal
                ? 'Retirada via OUR AI'
                : 'Aporte via OUR AI')
            : description.trim(),
        'operationDateIso': opDate.toIso8601String(),
      },
      createdAt: bridge.now,
    );
  }

  // ===========================================================================
  // 3. PLANEJAMENTO — PRÉVIAS
  // ===========================================================================

  OurAiPendingActionModel prepareCreateEventPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String title,
    required DateTime eventDate,
    required int startTimeMinutes,
    required int endTimeMinutes,
    String category = 'Encontro',
    String location = '',
    String description = '',
    VisibilityScope? requestedVisibility,
  }) {
    final visibility = OurAiAuthorizationGuard.resolveWriteVisibility(
      requested: requestedVisibility ?? VisibilityScope.shared,
      threadKind: threadKind,
    );

    OurAiPlanningValidator.validateEvent(
      title: title,
      startTimeMinutes: startTimeMinutes,
      endTimeMinutes: endTimeMinutes,
      visibility: visibility,
      threadKind: threadKind,
      bridge: bridge,
    );

    final rangeLabel =
        '${WorkShiftModel.formatMinutes(startTimeMinutes)} às ${WorkShiftModel.formatMinutes(endTimeMinutes)}';

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'create_planning_event',
      module: OurAiToolModule.planning,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Novo Evento',
      summary:
          '${title.trim()} • ${OurAiReadTools.formatDateBr(eventDate)} ($rangeLabel)',
      details: [
        OurAiActionDetailItem(label: 'Evento', value: title.trim()),
        OurAiActionDetailItem(
          label: 'Data',
          value:
              '${OurAiReadTools.formatDateBr(eventDate)} (${OurAiReadTools.formatWeekdayPt(eventDate)})',
        ),
        OurAiActionDetailItem(label: 'Horário', value: rangeLabel),
        OurAiActionDetailItem(label: 'Categoria', value: category),
        if (location.trim().isNotEmpty)
          OurAiActionDetailItem(label: 'Local', value: location.trim()),
        OurAiActionDetailItem(label: 'Visibilidade', value: visibility.label),
      ],
      parameters: {
        'title': title.trim(),
        'description': description.trim(),
        'eventDateIso': DateTime(
          eventDate.year,
          eventDate.month,
          eventDate.day,
        ).toIso8601String(),
        'startTimeMinutes': startTimeMinutes,
        'endTimeMinutes': endTimeMinutes,
        'category': category,
        'location': location.trim(),
        'visibility': visibility.firestoreValue,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareUpdateEventPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? eventId,
    String? query,
    String? newTitle,
    DateTime? newEventDate,
    int? newStartTimeMinutes,
    int? newEndTimeMinutes,
    String? newLocation,
    String? newCategory,
  }) {
    final target = OurAiPlanningValidator.resolveEditableEvent(
      bridge: bridge,
      threadKind: threadKind,
      eventId: eventId,
      query: query,
    );

    if (newTitle == null &&
        newEventDate == null &&
        newStartTimeMinutes == null &&
        newEndTimeMinutes == null &&
        newLocation == null &&
        newCategory == null) {
      throw const OurAiToolValidationException(
        'O que você gostaria de alterar neste evento (data, horário, título ou local)?',
        isClarification: true,
      );
    }

    final effTitle = (newTitle ?? target.title).trim();
    final effDate = newEventDate ?? target.eventDate;
    final effStart = newStartTimeMinutes ?? target.startTimeMinutes;
    final effEnd = newEndTimeMinutes ??
        (newStartTimeMinutes != null &&
                newStartTimeMinutes >= target.endTimeMinutes
            ? (newStartTimeMinutes +
                    (target.endTimeMinutes - target.startTimeMinutes).clamp(30, 240))
                .clamp(1, 1439)
            : target.endTimeMinutes);
    final effLoc = (newLocation ?? target.location).trim();
    final effCat = (newCategory ?? target.category).trim();

    OurAiPlanningValidator.validateEvent(
      title: effTitle,
      startTimeMinutes: effStart,
      endTimeMinutes: effEnd,
      visibility: target.scope,
      threadKind: threadKind,
      bridge: bridge,
    );

    final rangeLabel =
        '${WorkShiftModel.formatMinutes(effStart)} às ${WorkShiftModel.formatMinutes(effEnd)}';

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'update_planning_event',
      module: OurAiToolModule.planning,
      operationType: 'update',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Editar Evento',
      summary:
          '${target.title} → $effTitle (${OurAiReadTools.formatDateBr(effDate)} • $rangeLabel)',
      targetRecordId: target.id,
      targetRecordLabel: target.title,
      details: [
        OurAiActionDetailItem(label: 'Evento atual', value: target.title),
        OurAiActionDetailItem(label: 'Novo título', value: effTitle),
        OurAiActionDetailItem(
          label: 'Data',
          value: OurAiReadTools.formatDateBr(effDate),
        ),
        OurAiActionDetailItem(label: 'Horário', value: rangeLabel),
        if (effLoc.isNotEmpty)
          OurAiActionDetailItem(label: 'Local', value: effLoc),
      ],
      parameters: {
        'eventId': target.id,
        'newTitle': effTitle,
        'newEventDateIso': DateTime(
          effDate.year,
          effDate.month,
          effDate.day,
        ).toIso8601String(),
        'newStartTimeMinutes': effStart,
        'newEndTimeMinutes': effEnd,
        'newLocation': effLoc,
        'newCategory': effCat,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareCreateTaskPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String title,
    DateTime? dueDate,
    TaskPriority priority = TaskPriority.medium,
    String category = 'Casa & Rotina',
    String? assignedToUid,
    String? listId,
    String? listName,
    VisibilityScope? requestedVisibility,
  }) {
    final visibility = OurAiAuthorizationGuard.resolveWriteVisibility(
      requested: requestedVisibility ?? VisibilityScope.shared,
      threadKind: threadKind,
    );
    OurAiPlanningValidator.validateTaskOrList(
      title: title,
      visibility: visibility,
      threadKind: threadKind,
      bridge: bridge,
    );

    final assigneeUid = assignedToUid ?? bridge.viewerUid;
    if (!bridge.isMemberUid(assigneeUid)) {
      throw const OurAiToolValidationException(
        'Responsável inválido para a tarefa.',
      );
    }

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'create_planning_task',
      module: OurAiToolModule.planning,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Nova Tarefa',
      summary:
          '${title.trim()} • ${bridge.resolveMemberName(assigneeUid)} (${priority.label})',
      details: [
        OurAiActionDetailItem(label: 'Tarefa', value: title.trim()),
        OurAiActionDetailItem(
          label: 'Responsável',
          value: bridge.resolveMemberName(assigneeUid),
        ),
        OurAiActionDetailItem(label: 'Prioridade', value: priority.label),
        if (dueDate != null)
          OurAiActionDetailItem(
            label: 'Prazo',
            value: OurAiReadTools.formatDateBr(dueDate),
          ),
        if (listName != null && listName.trim().isNotEmpty)
          OurAiActionDetailItem(label: 'Lista', value: listName.trim()),
        OurAiActionDetailItem(label: 'Visibilidade', value: visibility.label),
      ],
      parameters: {
        'title': title.trim(),
        'dueDateIso': dueDate?.toIso8601String(),
        'priority': priority.code,
        'category': category,
        'assignedToUid': assigneeUid,
        'listId': listId,
        'listName': listName,
        'visibility': visibility.firestoreValue,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareCreateListPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String name,
    String description = '',
    VisibilityScope? requestedVisibility,
  }) {
    final visibility = OurAiAuthorizationGuard.resolveWriteVisibility(
      requested: requestedVisibility ?? VisibilityScope.shared,
      threadKind: threadKind,
    );
    OurAiPlanningValidator.validateTaskOrList(
      title: name,
      visibility: visibility,
      threadKind: threadKind,
      bridge: bridge,
    );

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'create_planning_list',
      module: OurAiToolModule.planning,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Nova Lista',
      summary: '${name.trim()} (${visibility.label})',
      details: [
        OurAiActionDetailItem(label: 'Lista', value: name.trim()),
        if (description.trim().isNotEmpty)
          OurAiActionDetailItem(label: 'Descrição', value: description.trim()),
        OurAiActionDetailItem(label: 'Visibilidade', value: visibility.label),
      ],
      parameters: {
        'name': name.trim(),
        'description': description.trim(),
        'visibility': visibility.firestoreValue,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareDayOffsBatchPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String targetMemberUid,
    required String monthKey,
    required List<String> addedDateKeys,
    bool mergeWithExisting = true,
  }) {
    OurAiPlanningValidator.validateDayOffBatch(
      targetMemberUid: targetMemberUid,
      monthKey: monthKey,
      dateKeys: addedDateKeys,
      bridge: bridge,
    );

    final prefix = '$monthKey-';
    final existingKeys = mergeWithExisting
        ? bridge.visibleWorkShifts
            .where(
              (s) =>
                  s.memberUid == targetMemberUid &&
                  s.isDayOffOrVacation &&
                  s.dateKey.startsWith(prefix),
            )
            .map((s) => s.dateKey)
            .toSet()
        : <String>{};

    final mergedKeys = (<String>{...existingKeys, ...addedDateKeys}).toList()
      ..sort();
    final formattedDates = addedDateKeys
        .map((k) {
          final dt = DateTime.tryParse(k);
          return dt == null ? k : OurAiReadTools.formatDateBr(dt);
        })
        .join(', ');

    final memberName = bridge.resolveMemberName(targetMemberUid);

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'register_day_offs_batch',
      module: OurAiToolModule.planning,
      operationType: 'batch',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Registrar Folgas em Lote',
      summary: '$memberName • ${addedDateKeys.length} folga(s) em $monthKey',
      details: [
        OurAiActionDetailItem(label: 'Integrante', value: memberName),
        OurAiActionDetailItem(
          label: 'Mês',
          value: OurAiReadTools.formatMonthLabelPt(monthKey),
        ),
        OurAiActionDetailItem(label: 'Folgas incluídas', value: formattedDates),
        OurAiActionDetailItem(
          label: 'Total no mês após confirmar',
          value: '${mergedKeys.length} dia(s) de folga',
        ),
      ],
      parameters: {
        'targetMemberUid': targetMemberUid,
        'monthKey': monthKey,
        'dateKeys': mergedKeys,
        'addedDateKeys': addedDateKeys,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareUpsertTripPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? tripId,
    required String name,
    required String destination,
    required DateTime departureDate,
    required DateTime returnDate,
    double plannedBudget = 0.0,
    String notes = '',
    VisibilityScope? requestedVisibility,
  }) {
    TripPlanModel? existing;
    if (tripId != null && tripId.trim().isNotEmpty) {
      existing = bridge.visibleTrips
          .where((t) => t.id == tripId.trim())
          .firstOrNull;
    }

    final visibility = existing?.scope ??
        OurAiAuthorizationGuard.resolveWriteVisibility(
          requested: requestedVisibility ?? VisibilityScope.shared,
          threadKind: threadKind,
        );

    OurAiPlanningValidator.validateTrip(
      name: name,
      destination: destination,
      departureDate: departureDate,
      returnDate: returnDate,
      plannedBudget: plannedBudget,
      existingTrip: existing,
      bridge: bridge,
    );

    final isUpdate = existing != null;

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'upsert_trip_plan',
      module: OurAiToolModule.planning,
      operationType: isUpdate ? 'update' : 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: isUpdate ? 'Prévia: Atualizar Viagem' : 'Prévia: Plano de Viagem',
      summary:
          '${name.trim()} (${destination.trim()}) • ${OurAiReadTools.formatDateBr(departureDate)} a ${OurAiReadTools.formatDateBr(returnDate)}',
      targetRecordId: existing?.id,
      targetRecordLabel: existing?.name,
      details: [
        OurAiActionDetailItem(label: 'Viagem', value: name.trim()),
        OurAiActionDetailItem(label: 'Destino', value: destination.trim()),
        OurAiActionDetailItem(
          label: 'Ida',
          value: OurAiReadTools.formatDateBr(departureDate),
        ),
        OurAiActionDetailItem(
          label: 'Volta',
          value: OurAiReadTools.formatDateBr(returnDate),
        ),
        OurAiActionDetailItem(
          label: 'Orçamento',
          value: OurAiReadTools.formatBrl(plannedBudget),
        ),
      ],
      parameters: {
        'tripId': existing?.id,
        'name': name.trim(),
        'destination': destination.trim(),
        'departureDateIso': DateTime(
          departureDate.year,
          departureDate.month,
          departureDate.day,
        ).toIso8601String(),
        'returnDateIso': DateTime(
          returnDate.year,
          returnDate.month,
          returnDate.day,
        ).toIso8601String(),
        'plannedBudget': double.parse(plannedBudget.toStringAsFixed(2)),
        'notes': notes.trim(),
        'visibility': visibility.firestoreValue,
      },
      createdAt: bridge.now,
    );
  }

  // ===========================================================================
  // 4. MEMÓRIAS — PRÉVIAS
  // ===========================================================================

  OurAiPendingActionModel prepareSaveMemoryPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required bool isPrivate,
    required String content,
    OurAiMemoryCategory category = OurAiMemoryCategory.preference,
    bool isPinned = false,
  }) {
    OurAiMemoryValidator.validate(
      content: content,
      isPrivate: isPrivate,
      threadKind: threadKind,
      bridge: bridge,
    );

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: isPrivate ? 'save_private_memory' : 'save_shared_memory',
      module: OurAiToolModule.memories,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: isPrivate
          ? 'Prévia: Salvar Memória Privada'
          : 'Prévia: Salvar Memória do Casal',
      summary: content.trim(),
      details: [
        OurAiActionDetailItem(
          label: 'Privacidade',
          value: isPrivate
              ? 'Privada (exclusiva de ${bridge.viewerName})'
              : 'Compartilhada com o casal',
        ),
        OurAiActionDetailItem(label: 'Categoria', value: category.label),
        OurAiActionDetailItem(label: 'Conteúdo', value: content.trim()),
      ],
      parameters: {
        'isPrivate': isPrivate,
        'content': content.trim(),
        'category': category.firestoreValue,
        'isPinned': isPinned,
      },
      createdAt: bridge.now,
    );
  }

  // ===========================================================================
  // EXECUÇÃO REAL APÓS CONFIRMAÇÃO EXPLÍCITA
  // ===========================================================================

  Future<OurAiWriteExecutionResult> executeConfirmedAction({
    required OurAiPendingActionModel action,
    required OurAiWorkspaceBridge bridge,
    required OurAiRepository aiRepository,
    required OurAiMemoryService memoryService,
    required OurAiThreadKind activeThreadKind,
  }) async {
    OurAiAuthorizationGuard.assertCoupleAccess(
      bridge: bridge,
      requestedCoupleId: action.coupleId,
    );

    final p = action.parameters;
    switch (action.toolName) {
      case 'create_finance_income':
      case 'create_finance_expense':
        final amount = (p['amount'] as num).toDouble();
        final isIncome = p['isIncome'] == true;
        final vis = VisibilityScope.fromFirestore(p['visibility'] as String?);
        final splitMode = (p['splitMode'] as String?) ?? 'single_responsible';
        final split = !isIncome &&
                vis == VisibilityScope.shared &&
                splitMode == 'equal_50_50'
            ? ExpenseSplitBreakdown.equal5050(
                totalAmount: amount,
                partnerAUid: bridge.bluePartnerUid,
                partnerBUid: bridge.pinkPartnerUid,
              )
            : (!isIncome
                ? ExpenseSplitBreakdown.singleResponsible(
                    totalAmount: amount,
                    responsibleUid: bridge.viewerUid,
                    partnerAUid: bridge.bluePartnerUid,
                    partnerBUid: bridge.pinkPartnerUid,
                  )
                : null);

        final saved = await bridge.createTransactionFn(
          title: p['title'] as String,
          amount: amount,
          isIncome: isIncome,
          categoryName: (p['categoryName'] as String?) ?? 'Outros',
          visibility: vis,
          transactionDate: DateTime.tryParse(
            (p['transactionDateIso'] as String?) ?? '',
          ),
          responsibleUid: bridge.viewerUid,
          notes: (p['notes'] as String?) ?? '',
          incomeSource: (p['incomeSource'] as String?) ?? 'Salário / Renda',
          paymentMethod: (p['paymentMethod'] as String?) ?? 'PIX',
          split: split,
        );
        return OurAiWriteExecutionResult(
          successMessage:
              '${saved.isIncome ? 'Receita' : 'Despesa'} "${saved.title}" (${OurAiReadTools.formatBrl(saved.amount)}) salva em Finanças.',
          createdRecordId: saved.id,
        );

      case 'update_finance_transaction':
        final existing = OurAiFinanceValidator.resolveEditableTransaction(
          bridge: bridge,
          threadKind: activeThreadKind,
          transactionId: p['transactionId'] as String?,
        );
        final newAmount = (p['newAmount'] as num).toDouble();
        final updatedSplit = existing.split != null &&
                existing.split!.mode == ExpenseSplitMode.equal5050
            ? ExpenseSplitBreakdown.equal5050(
                totalAmount: newAmount,
                partnerAUid: bridge.bluePartnerUid,
                partnerBUid: bridge.pinkPartnerUid,
              )
            : existing.split;
        final updated = existing.copyWith(
          title: p['newTitle'] as String?,
          amount: newAmount,
          categoryName: p['newCategoryName'] as String?,
          transactionDate: DateTime.tryParse(
            (p['newTransactionDateIso'] as String?) ?? '',
          ),
          notes: p['newNotes'] as String?,
          split: updatedSplit,
          audit: existing.audit.copyWithModification(
            modifiedByUid: bridge.viewerUid,
            modifiedAt: bridge.now,
          ),
        );
        final saved = await bridge.updateTransactionFn(updated);
        return OurAiWriteExecutionResult(
          successMessage:
              'Transação "${saved.title}" atualizada para ${OurAiReadTools.formatBrl(saved.amount)}.',
          createdRecordId: saved.id,
        );

      case 'delete_finance_transaction':
        final target = OurAiFinanceValidator.resolveEditableTransaction(
          bridge: bridge,
          threadKind: activeThreadKind,
          transactionId: p['transactionId'] as String?,
        );
        await bridge.deleteTransactionFn(target);
        return OurAiWriteExecutionResult(
          successMessage:
              'Lançamento "${target.title}" (${OurAiReadTools.formatBrl(target.amount)}) excluído definitivamente de Finanças.',
          createdRecordId: target.id,
        );

      case 'create_goal':
        final vis = VisibilityScope.fromFirestore(p['visibility'] as String?);
        final saved = await bridge.createGoalFn(
          title: p['title'] as String,
          description: (p['description'] as String?) ?? '',
          coverImageKey: 'cover_travel',
          categoryName: (p['categoryName'] as String?) ?? 'Viagens',
          targetAmount: (p['targetAmount'] as num).toDouble(),
          initialSavedAmount:
              (p['initialSavedAmount'] as num?)?.toDouble() ?? 0.0,
          startDate: DateTime.tryParse((p['startDateIso'] as String?) ?? ''),
          endDate: DateTime.tryParse((p['endDateIso'] as String?) ?? ''),
          responsibleUid: bridge.viewerUid,
          isSharedType: p['isSharedType'] == true,
          visibility: vis,
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Meta "${saved.title}" (${OurAiReadTools.formatBrl(saved.targetAmount)}) criada com sucesso.',
          createdRecordId: saved.id,
        );

      case 'update_goal':
        final existing = OurAiGoalsValidator.resolveGoal(
          bridge: bridge,
          threadKind: activeThreadKind,
          goalId: p['goalId'] as String?,
          requireModifyPermission: true,
        );
        final updated = existing.copyWith(
          title: p['newTitle'] as String?,
          targetAmount: (p['newTargetAmount'] as num?)?.toDouble(),
          categoryName: p['newCategoryName'] as String?,
          endDate: DateTime.tryParse((p['newEndDateIso'] as String?) ?? ''),
          isArchived: p['isArchived'] as bool?,
          audit: existing.audit.copyWithModification(
            modifiedByUid: bridge.viewerUid,
            modifiedAt: bridge.now,
          ),
        );
        final saved = await bridge.updateGoalFn(updated);
        return OurAiWriteExecutionResult(
          successMessage:
              'Meta "${saved.title}" atualizada (${OurAiReadTools.formatBrl(saved.targetAmount)}).',
          createdRecordId: saved.id,
        );

      case 'add_goal_contribution':
      case 'add_goal_withdrawal':
        final goalId = p['goalId'] as String;
        final amount = (p['amount'] as num).toDouble();
        final isWithdrawal = action.toolName == 'add_goal_withdrawal';
        final existing = OurAiGoalsValidator.resolveGoal(
          bridge: bridge,
          threadKind: activeThreadKind,
          goalId: goalId,
        );
        OurAiGoalsValidator.validateContribution(
          goal: existing,
          amount: amount,
          isWithdrawal: isWithdrawal,
          bridge: bridge,
        );
        final saved = await bridge.addGoalContributionFn(
          goalId: existing.id,
          amount: amount,
          isWithdrawal: isWithdrawal,
          description: (p['description'] as String?) ?? '',
          operationDate:
              DateTime.tryParse((p['operationDateIso'] as String?) ?? ''),
          authorUid: bridge.viewerUid,
        );
        return OurAiWriteExecutionResult(
          successMessage:
              '${isWithdrawal ? 'Retirada' : 'Aporte'} de ${OurAiReadTools.formatBrl(amount)} registrado na meta "${saved.title}". Novo saldo: ${OurAiReadTools.formatBrl(saved.currentAmount)} (${saved.displayPercentage}%).',
          createdRecordId: saved.id,
        );

      case 'create_planning_event':
        final vis = VisibilityScope.fromFirestore(p['visibility'] as String?);
        final saved = await bridge.createEventFn(
          title: p['title'] as String,
          description: (p['description'] as String?) ?? '',
          eventDate: DateTime.parse(p['eventDateIso'] as String),
          startTimeMinutes: (p['startTimeMinutes'] as num).toInt(),
          endTimeMinutes: (p['endTimeMinutes'] as num).toInt(),
          location: (p['location'] as String?) ?? '',
          category: (p['category'] as String?) ?? 'Encontro',
          responsibleUid: bridge.viewerUid,
          visibility: vis,
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Evento "${saved.title}" agendado para ${OurAiReadTools.formatDateBr(saved.eventDate)} (${saved.timeRangeLabel}).',
          createdRecordId: saved.id,
        );

      case 'update_planning_event':
        final existing = OurAiPlanningValidator.resolveEditableEvent(
          bridge: bridge,
          threadKind: activeThreadKind,
          eventId: p['eventId'] as String?,
        );
        final updated = existing.copyWith(
          title: p['newTitle'] as String?,
          eventDate: DateTime.tryParse((p['newEventDateIso'] as String?) ?? ''),
          startTimeMinutes: (p['newStartTimeMinutes'] as num?)?.toInt(),
          endTimeMinutes: (p['newEndTimeMinutes'] as num?)?.toInt(),
          location: p['newLocation'] as String?,
          category: p['newCategory'] as String?,
          updatedAt: bridge.now,
          updatedByUid: bridge.viewerUid,
        );
        await bridge.updateEventFn(
          updatedEvent: updated,
          editScope: RecurringEditScope.entireSeries,
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Evento "${updated.title}" atualizado para ${OurAiReadTools.formatDateBr(updated.eventDate)} (${updated.timeRangeLabel}).',
          createdRecordId: updated.id,
        );

      case 'create_planning_task':
        final vis = VisibilityScope.fromFirestore(p['visibility'] as String?);
        final saved = await bridge.createTaskFn(
          title: p['title'] as String,
          dueDate: DateTime.tryParse((p['dueDateIso'] as String?) ?? ''),
          priority: TaskPriority.fromCode(p['priority'] as String?),
          category: (p['category'] as String?) ?? 'Casa & Rotina',
          assignedToUid: p['assignedToUid'] as String?,
          listId: p['listId'] as String?,
          listName: p['listName'] as String?,
          visibility: vis,
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Tarefa "${saved.title}" criada para ${saved.assignedToName}.',
          createdRecordId: saved.id,
        );

      case 'create_planning_list':
        final vis = VisibilityScope.fromFirestore(p['visibility'] as String?);
        final saved = await bridge.upsertTaskListFn(
          name: p['name'] as String,
          description: (p['description'] as String?) ?? '',
          visibility: vis,
        );
        return OurAiWriteExecutionResult(
          successMessage: 'Lista "${saved.name}" criada em Planejamento.',
          createdRecordId: saved.id,
        );

      case 'register_day_offs_batch':
        final memberUid = p['targetMemberUid'] as String;
        final monthKey = p['monthKey'] as String;
        final dateKeys = (p['dateKeys'] as List<dynamic>)
            .map((e) => e.toString())
            .toSet();
        final parts = monthKey.split('-');
        final month = DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
        final saved = await bridge.saveMemberDayOffsForMonthFn(
          memberUid: memberUid,
          month: month,
          selectedDateKeys: dateKeys,
          sourceType: 'our_ai_confirmed',
          visibility: VisibilityScope.shared,
          notifyPartner: true,
        );
        return OurAiWriteExecutionResult(
          successMessage:
              '${saved.length} alteração(ões) de folga confirmada(s) no calendário de ${bridge.resolveMemberName(memberUid)} (${OurAiReadTools.formatMonthLabelPt(monthKey)}).',
        );

      case 'upsert_trip_plan':
        final vis = VisibilityScope.fromFirestore(p['visibility'] as String?);
        final existingId = p['tripId'] as String?;
        final existing = existingId == null
            ? null
            : bridge.visibleTrips.where((t) => t.id == existingId).firstOrNull;
        final saved = await bridge.upsertTripPlanFn(
          id: existing?.id,
          name: p['name'] as String,
          destination: p['destination'] as String,
          departureDate: DateTime.parse(p['departureDateIso'] as String),
          returnDate: DateTime.parse(p['returnDateIso'] as String),
          plannedBudget: (p['plannedBudget'] as num).toDouble(),
          notes: (p['notes'] as String?) ?? (existing?.notes ?? ''),
          checklist: existing?.checklist ?? const [],
          linkedTaskIds: existing?.linkedTaskIds ?? const [],
          linkedEventIds: existing?.linkedEventIds ?? const [],
          visibility: vis,
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Plano de viagem "${saved.name}" (${saved.destination}) salvo para ${OurAiReadTools.formatDateBr(saved.departureDate)} a ${OurAiReadTools.formatDateBr(saved.returnDate)}.',
          createdRecordId: saved.id,
        );

      case 'save_private_memory':
      case 'save_shared_memory':
        final isPrivate = action.toolName == 'save_private_memory';
        OurAiMemoryValidator.validate(
          content: (p['content'] as String?) ?? '',
          isPrivate: isPrivate,
          threadKind: activeThreadKind,
          bridge: bridge,
        );
        final created = await memoryService.createMemory(
          repository: aiRepository,
          coupleId: bridge.coupleId,
          actorUid: bridge.viewerUid,
          visibility: isPrivate
              ? VisibilityScope.privateScope
              : VisibilityScope.shared,
          category: OurAiMemoryValidator.parseCategory(p['category'] as String?),
          content: p['content'] as String,
          sourceThreadKind: activeThreadKind,
          isPinned: p['isPinned'] == true,
        );
        return OurAiWriteExecutionResult(
          successMessage: isPrivate
              ? 'Memória privada salva com sigilo: "${created.content}".'
              : 'Memória compartilhada do casal salva: "${created.content}".',
          createdRecordId: created.id,
        );

      case 'create_couple_list':
        if (bridge.createSharedListFn == null) {
          throw const OurAiToolValidationException(
            'Módulo de listas compartilhadas indisponível nesta sessão.',
          );
        }
        final createdList = await bridge.createSharedListFn!(
          title: (p['title'] as String?) ?? '',
          description: (p['description'] as String?) ?? '',
          category: SharedListCategory.fromString(p['category'] as String?),
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Lista compartilhada "${createdList.title}" criada com sucesso.',
          createdRecordId: createdList.id,
        );

      case 'add_couple_list_item':
        if (bridge.addSharedListItemFn == null) {
          throw const OurAiToolValidationException(
            'Módulo de listas compartilhadas indisponível nesta sessão.',
          );
        }
        final addedItem = await bridge.addSharedListItemFn!(
          listId: (p['listId'] as String?) ?? '',
          title: (p['title'] as String?) ?? '',
          quantity: (p['quantity'] as String?) ?? '',
          notes: (p['notes'] as String?) ?? '',
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Item "${addedItem.title}" adicionado à lista com sucesso.',
          createdRecordId: addedItem.id,
        );

      case 'toggle_couple_list_item':
        if (bridge.toggleSharedListItemFn == null) {
          throw const OurAiToolValidationException(
            'Módulo de listas compartilhadas indisponível nesta sessão.',
          );
        }
        final toggled = await bridge.toggleSharedListItemFn!(
          listId: (p['listId'] as String?) ?? '',
          itemId: (p['itemId'] as String?) ?? '',
        );
        return OurAiWriteExecutionResult(
          successMessage: toggled.isCompleted
              ? 'Item "${toggled.title}" marcado como concluído.'
              : 'Item "${toggled.title}" reaberto como pendente.',
          createdRecordId: toggled.id,
        );

      case 'create_wishlist_item':
        if (bridge.createWishlistItemFn == null) {
          throw const OurAiToolValidationException(
            'Módulo de wishlist indisponível nesta sessão.',
          );
        }
        final createdWish = await bridge.createWishlistItemFn!(
          title: (p['title'] as String?) ?? '',
          description: (p['description'] as String?) ?? '',
          category: WishlistCategory.fromString(p['category'] as String?),
          priority: WishlistPriority.fromString(p['priority'] as String?),
          estimatedPrice: (p['estimatedPrice'] as num?)?.toDouble(),
          externalLink: (p['externalLink'] as String?) ?? '',
          isSharedWish: p['isSharedWish'] == true,
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Desejo "${createdWish.title}" adicionado à wishlist com sucesso.',
          createdRecordId: createdWish.id,
        );

      case 'create_couple_memory':
        if (bridge.createCoupleMemoryFn == null) {
          throw const OurAiToolValidationException(
            'Módulo de memórias do casal indisponível nesta sessão.',
          );
        }
        final eventDate =
            CivilDateUtils.parseIso(p['eventDateIso'] as String?) ?? bridge.now;
        final createdMemory = await bridge.createCoupleMemoryFn!(
          title: (p['title'] as String?) ?? '',
          description: (p['description'] as String?) ?? '',
          eventDate: eventDate,
          category: CoupleMemoryCategory.fromString(p['category'] as String?),
          location: (p['location'] as String?) ?? '',
          isFavorite: p['isFavorite'] == true,
          linkedSpecialDateId: p['linkedSpecialDateId'] as String?,
          visibility: VisibilityScope.fromFirestore(
            p['visibility'] as String?,
          ),
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Memória "${createdMemory.title}" salva na linha do tempo do casal.',
          createdRecordId: createdMemory.id,
        );

      case 'delete_couple_memory':
        if (bridge.deleteCoupleMemoryFn == null) {
          throw const OurAiToolValidationException(
            'Módulo de memórias do casal indisponível nesta sessão.',
          );
        }
        final memId = (p['memoryId'] as String?) ?? '';
        await bridge.deleteCoupleMemoryFn!(memId);
        return OurAiWriteExecutionResult(
          successMessage: 'Memória removida com sucesso.',
          createdRecordId: memId,
        );

      case 'create_couple_activity':
        if (bridge.createCoupleActivityFn == null) {
          throw const OurAiToolValidationException(
            'Módulo de atividades do casal indisponível nesta sessão.',
          );
        }
        final createdActivity = await bridge.createCoupleActivityFn!(
          title: (p['title'] as String?) ?? '',
          description: (p['description'] as String?) ?? '',
          category: CoupleActivityCategory.fromString(p['category'] as String?),
          estimatedDurationMinutes:
              (p['estimatedDurationMinutes'] as num?)?.toInt() ?? 120,
          estimatedCost: (p['estimatedCost'] as num?)?.toDouble(),
          location: (p['location'] as String?) ?? '',
          priority: CoupleActivityPriority.fromString(p['priority'] as String?),
          status: CoupleActivityStatus.fromString(p['status'] as String?),
          visibility: VisibilityScope.fromFirestore(
            p['visibility'] as String?,
          ),
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Atividade "${createdActivity.title}" (${createdActivity.status.label}) adicionada em Experiências.',
          createdRecordId: createdActivity.id,
        );

      case 'update_couple_activity_status':
        if (bridge.updateCoupleActivityStatusFn == null) {
          throw const OurAiToolValidationException(
            'Módulo de atividades do casal indisponível nesta sessão.',
          );
        }
        final updatedActivity = await bridge.updateCoupleActivityStatusFn!(
          activityId: (p['activityId'] as String?) ?? '',
          status: CoupleActivityStatus.fromString(p['status'] as String?),
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Status de "${updatedActivity.title}" atualizado para ${updatedActivity.status.label}.',
          createdRecordId: updatedActivity.id,
        );

      case 'toggle_favorite_date_suggestion':
        if (bridge.toggleFavoriteDateSuggestionFn == null) {
          throw const OurAiToolValidationException(
            'Módulo de sugestões de encontros indisponível nesta sessão.',
          );
        }
        final suggestionId = (p['suggestionId'] as String?) ?? '';
        final isNowFav =
            await bridge.toggleFavoriteDateSuggestionFn!(suggestionId);
        return OurAiWriteExecutionResult(
          successMessage: isNowFav
              ? 'Sugestão favoritada com sucesso.'
              : 'Sugestão removida dos favoritos.',
          createdRecordId: suggestionId,
        );

      case 'plan_couple_activity_on_date':
        if (bridge.planCoupleActivityOnDateFn == null) {
          throw const OurAiToolValidationException(
            'Planejamento de atividades indisponível nesta sessão.',
          );
        }
        final parsedDate =
            CivilDateUtils.parseIso(p['dateIso'] as String?) ?? bridge.now;
        final plannedActivity = await bridge.planCoupleActivityOnDateFn!(
          activityId: (p['activityId'] as String?) ?? '',
          date: parsedDate,
          startHour: (p['startHour'] as num?)?.toInt() ?? 19,
        );
        return OurAiWriteExecutionResult(
          successMessage:
              'Atividade "${plannedActivity.title}" planejada para ${CivilDateUtils.formatBr(parsedDate)} e sincronizada com o Planejamento.',
          createdRecordId: plannedActivity.id,
        );

      default:
        throw OurAiToolValidationException(
          'Ferramenta desconhecida: ${action.toolName}.',
        );
    }
  }

  // ===========================================================================
  // ETAPA 3 — PRÉVIAS DE LISTAS COMPARTILHADAS E WISHLIST
  // ===========================================================================

  OurAiPendingActionModel prepareCreateCoupleListPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String title,
    String description = '',
    String category = 'compras',
  }) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const OurAiToolValidationException(
        'Informe o nome da lista compartilhada.',
      );
    }
    final cat = SharedListCategory.fromString(category);
    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'create_couple_list',
      module: OurAiToolModule.planning,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Nova Lista Compartilhada',
      summary: '$trimmed (${cat.label})',
      details: [
        OurAiActionDetailItem(label: 'Lista', value: trimmed),
        OurAiActionDetailItem(label: 'Categoria', value: cat.label),
        if (description.trim().isNotEmpty)
          OurAiActionDetailItem(label: 'Descrição', value: description.trim()),
      ],
      parameters: {
        'title': trimmed,
        'description': description.trim(),
        'category': cat.firestoreValue,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareAddCoupleListItemPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? listId,
    String? listTitle,
    required String title,
    String quantity = '',
    String notes = '',
  }) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const OurAiToolValidationException('Informe o nome do item.');
    }
    SharedListModel? target;
    if (listId != null && listId.trim().isNotEmpty) {
      for (final l in bridge.coupleSharedLists) {
        if (l.id == listId.trim()) {
          target = l;
          break;
        }
      }
    }
    if (target == null && listTitle != null && listTitle.trim().isNotEmpty) {
      final q = listTitle.trim().toLowerCase();
      for (final l in bridge.coupleSharedLists) {
        if (l.title.toLowerCase().contains(q)) {
          target = l;
          break;
        }
      }
    }
    target ??= bridge.coupleSharedLists.isNotEmpty
        ? bridge.coupleSharedLists.first
        : null;
    if (target == null) {
      throw const OurAiToolValidationException(
        'Nenhuma lista compartilhada encontrada. Crie uma lista primeiro.',
      );
    }

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'add_couple_list_item',
      module: OurAiToolModule.planning,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Adicionar Item à Lista',
      summary: '$trimmed → ${target.title}',
      details: [
        OurAiActionDetailItem(label: 'Lista', value: target.title),
        OurAiActionDetailItem(label: 'Item', value: trimmed),
        if (quantity.trim().isNotEmpty)
          OurAiActionDetailItem(label: 'Quantidade', value: quantity.trim()),
      ],
      parameters: {
        'listId': target.id,
        'title': trimmed,
        'quantity': quantity.trim(),
        'notes': notes.trim(),
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareToggleCoupleListItemPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String listId,
    String? itemId,
    String? itemTitle,
  }) {
    SharedListModel? targetList;
    for (final l in bridge.coupleSharedLists) {
      if (l.id == listId.trim()) {
        targetList = l;
        break;
      }
    }
    if (targetList == null) {
      throw const OurAiToolValidationException('Lista não encontrada.');
    }
    SharedListItemModel? targetItem;
    if (itemId != null && itemId.trim().isNotEmpty) {
      for (final i in targetList.items) {
        if (i.id == itemId.trim()) {
          targetItem = i;
          break;
        }
      }
    }
    if (targetItem == null && itemTitle != null && itemTitle.trim().isNotEmpty) {
      final q = itemTitle.trim().toLowerCase();
      for (final i in targetList.items) {
        if (i.title.toLowerCase().contains(q)) {
          targetItem = i;
          break;
        }
      }
    }
    if (targetItem == null) {
      throw const OurAiToolValidationException('Item não encontrado na lista.');
    }

    final nextStatus = targetItem.isCompleted ? 'Pendente' : 'Concluído';
    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'toggle_couple_list_item',
      module: OurAiToolModule.planning,
      operationType: 'update',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Atualizar Item da Lista',
      summary: '${targetItem.title} → $nextStatus',
      details: [
        OurAiActionDetailItem(label: 'Lista', value: targetList.title),
        OurAiActionDetailItem(label: 'Item', value: targetItem.title),
        OurAiActionDetailItem(label: 'Novo status', value: nextStatus),
      ],
      parameters: {
        'listId': targetList.id,
        'itemId': targetItem.id,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareCreateWishlistItemPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String title,
    String description = '',
    String category = 'outros',
    String priority = 'medium',
    double? estimatedPrice,
    String externalLink = '',
    bool isSharedWish = false,
  }) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const OurAiToolValidationException('Informe o título do desejo.');
    }
    final cat = WishlistCategory.fromString(category);
    final prio = WishlistPriority.fromString(priority);
    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'create_wishlist_item',
      module: OurAiToolModule.home,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Novo Desejo na Wishlist',
      summary: '$trimmed (${cat.label})',
      details: [
        OurAiActionDetailItem(label: 'Desejo', value: trimmed),
        OurAiActionDetailItem(label: 'Categoria', value: cat.label),
        OurAiActionDetailItem(label: 'Prioridade', value: prio.label),
        if (estimatedPrice != null)
          OurAiActionDetailItem(
            label: 'Preço estimado',
            value: OurAiReadTools.formatBrl(estimatedPrice),
          ),
      ],
      parameters: {
        'title': trimmed,
        'description': description.trim(),
        'category': cat.firestoreValue,
        'priority': prio.firestoreValue,
        'estimatedPrice': estimatedPrice,
        'externalLink': externalLink.trim(),
        'isSharedWish': isSharedWish,
      },
      createdAt: bridge.now,
    );
  }

  // ===========================================================================
  // ETAPA 4 — PRÉVIAS DE MEMÓRIAS DO CASAL (CONFIRMAÇÃO EM 2 ETAPAS)
  // ===========================================================================

  OurAiPendingActionModel prepareCreateCoupleMemoryPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String title,
    String description = '',
    String? eventDateIso,
    String category = 'dia_a_dia',
    String location = '',
    bool isFavorite = false,
    String? linkedSpecialDateId,
  }) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const OurAiToolValidationException(
        'Informe o título da memória do casal.',
      );
    }
    final cat = CoupleMemoryCategory.fromString(category);
    final parsedDate = CivilDateUtils.parseIso(eventDateIso) ?? bridge.now;
    final safeDateIso = CivilDateUtils.formatIso(parsedDate);
    final visibility = threadKind == OurAiThreadKind.shared
        ? VisibilityScope.shared
        : VisibilityScope.shared;

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'create_couple_memory',
      module: OurAiToolModule.memories,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Nova Memória do Casal',
      summary: '$trimmed (${CivilDateUtils.formatBr(parsedDate)} • ${cat.label})',
      details: [
        OurAiActionDetailItem(label: 'Título', value: trimmed),
        OurAiActionDetailItem(
          label: 'Data',
          value: CivilDateUtils.formatBr(parsedDate),
        ),
        OurAiActionDetailItem(label: 'Categoria', value: cat.label),
        if (location.trim().isNotEmpty)
          OurAiActionDetailItem(label: 'Local', value: location.trim()),
      ],
      parameters: {
        'title': trimmed,
        'description': description.trim(),
        'eventDateIso': safeDateIso,
        'category': cat.firestoreValue,
        'location': location.trim(),
        'isFavorite': isFavorite,
        'linkedSpecialDateId': linkedSpecialDateId,
        'visibility': visibility.firestoreValue,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareDeleteCoupleMemoryPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String memoryId,
  }) {
    final trimmedId = memoryId.trim();
    if (trimmedId.isEmpty) {
      throw const OurAiToolValidationException(
        'Informe o identificador da memória a excluir.',
      );
    }
    final isShared = threadKind == OurAiThreadKind.shared;
    final available = bridge.coupleMemoriesFn != null
        ? bridge.coupleMemoriesFn!(forSharedContext: isShared)
        : const <CoupleMemoryModel>[];
    CoupleMemoryModel? target;
    for (final m in available) {
      if (m.id == trimmedId) {
        target = m;
        break;
      }
    }
    if (target == null) {
      throw const OurAiToolValidationException(
        'Memória não encontrada ou sem permissão de acesso.',
      );
    }

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'delete_couple_memory',
      module: OurAiToolModule.memories,
      operationType: 'delete',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Excluir Memória',
      summary: 'Excluir "${target.title}" (${target.eventDateIso})',
      details: [
        OurAiActionDetailItem(label: 'Memória', value: target.title),
        OurAiActionDetailItem(label: 'Categoria', value: target.category.label),
      ],
      parameters: {'memoryId': target.id},
      createdAt: bridge.now,
    );
  }

  // ===========================================================================
  // ETAPA 5 — PRÉVIAS DE ATIVIDADES, SUGESTÕES E AGENDAMENTO (CONFIRMAÇÃO 2 ETAPAS)
  // ===========================================================================

  OurAiPendingActionModel prepareCreateCoupleActivityPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String title,
    String description = '',
    String category = 'encontros_romanticos',
    int estimatedDurationMinutes = 120,
    double? estimatedCost,
    String location = '',
    String priority = 'medium',
    String status = 'ideia',
  }) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const OurAiToolValidationException(
        'Informe o título da atividade do casal.',
      );
    }
    final cat = CoupleActivityCategory.fromString(category);
    final prio = CoupleActivityPriority.fromString(priority);
    final st = CoupleActivityStatus.fromString(status);
    final safeDuration = estimatedDurationMinutes.clamp(5, 10080);

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'create_couple_activity',
      module: OurAiToolModule.planning,
      operationType: 'create',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Nova Atividade do Casal',
      summary: '$trimmed (${cat.label} • ${st.label})',
      details: [
        OurAiActionDetailItem(label: 'Título', value: trimmed),
        OurAiActionDetailItem(label: 'Categoria', value: cat.label),
        OurAiActionDetailItem(label: 'Status', value: st.label),
        OurAiActionDetailItem(label: 'Prioridade', value: prio.label),
        OurAiActionDetailItem(label: 'Duração est.', value: '$safeDuration min'),
        if (estimatedCost != null && estimatedCost >= 0)
          OurAiActionDetailItem(
            label: 'Custo est.',
            value: OurAiReadTools.formatBrl(estimatedCost),
          ),
        if (location.trim().isNotEmpty)
          OurAiActionDetailItem(label: 'Local', value: location.trim()),
      ],
      parameters: {
        'title': trimmed,
        'description': description.trim(),
        'category': cat.firestoreValue,
        'estimatedDurationMinutes': safeDuration,
        'estimatedCost': estimatedCost,
        'location': location.trim(),
        'priority': prio.firestoreValue,
        'status': st.firestoreValue,
        'visibility': VisibilityScope.shared.firestoreValue,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareUpdateCoupleActivityStatusPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String activityId,
    required String status,
  }) {
    final trimmedId = activityId.trim();
    if (trimmedId.isEmpty) {
      throw const OurAiToolValidationException(
        'Informe o identificador da atividade.',
      );
    }
    final isShared = threadKind == OurAiThreadKind.shared;
    final available = bridge.coupleActivitiesFn != null
        ? bridge.coupleActivitiesFn!(forSharedContext: isShared)
        : const <CoupleActivityModel>[];
    CoupleActivityModel? target;
    for (final a in available) {
      if (a.id == trimmedId) {
        target = a;
        break;
      }
    }
    if (target == null) {
      throw const OurAiToolValidationException(
        'Atividade não encontrada ou sem permissão de acesso.',
      );
    }
    final nextStatus = CoupleActivityStatus.fromString(status);

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'update_couple_activity_status',
      module: OurAiToolModule.planning,
      operationType: 'update',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Atualizar Status da Atividade',
      summary: '"${target.title}": ${target.status.label} → ${nextStatus.label}',
      details: [
        OurAiActionDetailItem(label: 'Atividade', value: target.title),
        OurAiActionDetailItem(label: 'Status atual', value: target.status.label),
        OurAiActionDetailItem(label: 'Novo status', value: nextStatus.label),
      ],
      parameters: {
        'activityId': target.id,
        'status': nextStatus.firestoreValue,
      },
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel prepareToggleFavoriteDateSuggestionPreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String suggestionId,
  }) {
    final suggestion = DateSuggestionsCatalog.findById(suggestionId.trim());
    if (suggestion == null) {
      throw const OurAiToolValidationException(
        'Sugestão de encontro não encontrada no catálogo.',
      );
    }
    final favs = bridge.favoriteSuggestionIdsFn != null
        ? bridge.favoriteSuggestionIdsFn!()
        : const <String>{};
    final willFavorite = !favs.contains(suggestion.id);

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'toggle_favorite_date_suggestion',
      module: OurAiToolModule.planning,
      operationType: 'update',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: willFavorite
          ? 'Prévia: Favoritar Sugestão'
          : 'Prévia: Desfavoritar Sugestão',
      summary: suggestion.name,
      details: [
        OurAiActionDetailItem(label: 'Sugestão', value: suggestion.name),
        OurAiActionDetailItem(
          label: 'Categoria',
          value: suggestion.category.label,
        ),
      ],
      parameters: {'suggestionId': suggestion.id},
      createdAt: bridge.now,
    );
  }

  OurAiPendingActionModel preparePlanCoupleActivityOnDatePreview({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required String activityId,
    required String dateIso,
    int startHour = 19,
  }) {
    final trimmedId = activityId.trim();
    final parsedDate = CivilDateUtils.parseIso(dateIso.trim());
    if (trimmedId.isEmpty || parsedDate == null) {
      throw const OurAiToolValidationException(
        'Informe o identificador da atividade e uma data válida (AAAA-MM-DD).',
      );
    }
    final isShared = threadKind == OurAiThreadKind.shared;
    final available = bridge.coupleActivitiesFn != null
        ? bridge.coupleActivitiesFn!(forSharedContext: isShared)
        : const <CoupleActivityModel>[];
    CoupleActivityModel? target;
    for (final a in available) {
      if (a.id == trimmedId) {
        target = a;
        break;
      }
    }
    if (target == null) {
      throw const OurAiToolValidationException(
        'Atividade não encontrada ou sem permissão de acesso.',
      );
    }
    final safeHour = startHour.clamp(0, 23);

    return OurAiPendingActionModel.createSigned(
      actionId: nextActionId(bridge.now),
      toolName: 'plan_couple_activity_on_date',
      module: OurAiToolModule.planning,
      operationType: 'update',
      threadKind: threadKind,
      coupleId: bridge.coupleId,
      requestedByUid: bridge.viewerUid,
      requestedByName: bridge.viewerName,
      title: 'Prévia: Planejar Atividade no Calendário',
      summary:
          '"${target.title}" em ${CivilDateUtils.formatBr(parsedDate)} às ${safeHour.toString().padLeft(2, '0')}:00',
      details: [
        OurAiActionDetailItem(label: 'Atividade', value: target.title),
        OurAiActionDetailItem(
          label: 'Data',
          value: CivilDateUtils.formatBr(parsedDate),
        ),
        OurAiActionDetailItem(
          label: 'Horário',
          value: '${safeHour.toString().padLeft(2, '0')}:00',
        ),
        OurAiActionDetailItem(
          label: 'Calendário',
          value: target.linkedCalendarEventId != null
              ? 'Atualizará o evento existente (sem duplicar)'
              : 'Criará evento no Planejamento',
        ),
      ],
      parameters: {
        'activityId': target.id,
        'dateIso': CivilDateUtils.formatIso(parsedDate),
        'startHour': safeHour,
      },
      createdAt: bridge.now,
    );
  }
}
