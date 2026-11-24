import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/app.dart';
import 'package:our_space/core/models/audited_record.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/features/auth_and_profile/data/repositories/couple_auth_repository.dart';
import 'package:our_space/features/finance/data/models/finance_budget_model.dart';
import 'package:our_space/features/finance/data/models/finance_category_model.dart';
import 'package:our_space/features/finance/data/models/finance_transaction_model.dart';
import 'package:our_space/features/finance/data/repositories/finance_repository.dart';
import 'package:our_space/features/goals/data/models/detailed_goal_model.dart';
import 'package:our_space/features/goals/data/models/goal_category_model.dart';
import 'package:our_space/features/goals/data/repositories/goals_repository.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_pending_action_model.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_gateway_repository.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_repository.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_action_confirmation_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_memory_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_dispatcher_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_registry.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_workspace_bridge.dart';
import 'package:our_space/features/our_ai/presentation/controllers/our_ai_chat_controller.dart';
import 'package:our_space/features/planning/data/models/encounter_evaluation_model.dart';
import 'package:our_space/features/planning/data/models/planning_event_model.dart';
import 'package:our_space/features/planning/data/models/planning_task_model.dart';
import 'package:our_space/features/planning/data/models/trip_plan_model.dart';
import 'package:our_space/features/planning/data/models/work_shift_model.dart';
import 'package:our_space/features/planning/data/repositories/planning_repository.dart';
import 'package:our_space/features/planning/data/services/couple_routine_status_service.dart';
import 'package:our_space/features/planning/data/services/schedule_comparison_service.dart';
import 'package:our_space/features/planning/data/services/schedule_interpretation_service.dart';
import 'package:our_space/features/planning/data/services/schedule_ocr_service.dart';

class _Phase4Harness {
  _Phase4Harness() : now = DateTime(2026, 11, 11, 14, 0) {
    _seedInitialData();
  }

  static const coupleId = 'couple_phase4';
  static const blueUid = 'uid_azul';
  static const blueName = 'Bruno';
  static const pinkUid = 'uid_rosa';
  static const pinkName = 'Ana';

  final String _viewerUid = blueUid;
  final String _viewerName = blueName;
  final bool _viewerIsBlueTheme = true;
  final DateTime now;
  bool failFinanceWrite = false;

  final InMemoryOurAiRepository aiRepo = InMemoryOurAiRepository();
  final OurAiMemoryService memoryService = const OurAiMemoryService();
  final OurAiToolDispatcherService dispatcher = OurAiToolDispatcherService();
  final OurAiActionConfirmationService confirmationService =
      OurAiActionConfirmationService();
  final ScheduleComparisonService comparisonService =
      const ScheduleComparisonService();
  final CoupleRoutineStatusService routineService =
      const CoupleRoutineStatusService();
  final ScheduleInterpretationService interpretationService =
      ScheduleInterpretationService(ocrService: ScheduleOcrService());

  final List<FinanceTransactionModel> transactions = [];
  final Map<String, FinanceBudgetModel> budgets = {};
  final List<DetailedGoalModel> goals = [];
  final List<DetailedPlanningEventModel> events = [];
  final List<DetailedTaskModel> tasks = [];
  final List<SharedTaskListModel> taskLists = [];
  final List<WorkShiftModel> shifts = [];
  final List<TripPlanModel> trips = [];
  final List<EncounterEvaluationSummary> encounterEvaluations = [];

  int _seq = 0;

  void _seedInitialData() {
    budgets['2026-11'] = FinanceBudgetModel(
      id: 'budget_2026_11',
      coupleId: coupleId,
      monthKey: '2026-11',
      overallMonthlyLimit: 4000,
      categoryLimits: const {
        'Alimentação': 1000,
        'Moradia': 1800,
      },
      audit: AuditMetadata(
        ownerUid: blueUid,
        createdBy: blueUid,
        updatedBy: blueUid,
        createdAt: now,
        updatedAt: now,
        visibility: VisibilityScope.shared,
      ),
    );

    // Gasto compartilhado em Alimentação (R$ 420)
    transactions.add(
      FinanceTransactionModel(
        id: 'tx_food_shared',
        coupleId: coupleId,
        title: 'Supermercado Semanal',
        amount: 420,
        isIncome: false,
        categoryName: 'Alimentação',
        transactionDate: DateTime(2026, 11, 5, 18, 0),
        responsibleUid: blueUid,
        notes: '',
        split: ExpenseSplitBreakdown.equal5050(
          totalAmount: 420,
          partnerAUid: blueUid,
          partnerBUid: pinkUid,
        ),
        audit: AuditMetadata(
          ownerUid: blueUid,
          createdBy: blueUid,
          updatedBy: blueUid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.shared,
        ),
      ),
    );

    // Receita compartilhada (R$ 6000)
    transactions.add(
      FinanceTransactionModel(
        id: 'tx_inc_shared',
        coupleId: coupleId,
        title: 'Salário Casal',
        amount: 6000,
        isIncome: true,
        categoryName: 'Salário / Renda',
        transactionDate: DateTime(2026, 11, 2, 9, 0),
        responsibleUid: blueUid,
        notes: '',
        audit: AuditMetadata(
          ownerUid: blueUid,
          createdBy: blueUid,
          updatedBy: blueUid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.shared,
        ),
      ),
    );

    // Gasto individual transparente do Bruno (Alimentação: R$ 80)
    transactions.add(
      FinanceTransactionModel(
        id: 'tx_food_blue_ind',
        coupleId: coupleId,
        title: 'Almoço Executivo',
        amount: 80,
        isIncome: false,
        categoryName: 'Alimentação',
        transactionDate: DateTime(2026, 11, 8, 13, 0),
        responsibleUid: blueUid,
        notes: '',
        split: ExpenseSplitBreakdown.singleResponsible(
          totalAmount: 80,
          responsibleUid: blueUid,
          partnerAUid: blueUid,
          partnerBUid: pinkUid,
        ),
        audit: AuditMetadata(
          ownerUid: blueUid,
          createdBy: blueUid,
          updatedBy: blueUid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.individualTransparent,
        ),
      ),
    );

    // Gasto ESTRITAMENTE PRIVADO da Ana (NUNCA pode aparecer para Bruno!)
    transactions.add(
      FinanceTransactionModel(
        id: 'tx_pink_private_secret',
        coupleId: coupleId,
        title: 'Presente Surpresa do Bruno',
        amount: 950,
        isIncome: false,
        categoryName: 'Alimentação',
        transactionDate: DateTime(2026, 11, 7, 15, 0),
        responsibleUid: pinkUid,
        notes: '',
        audit: AuditMetadata(
          ownerUid: pinkUid,
          createdBy: pinkUid,
          updatedBy: pinkUid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.privateScope,
        ),
      ),
    );

    // Gasto ESTRITAMENTE PRIVADO do Bruno (só no Chat Individual do Bruno!)
    transactions.add(
      FinanceTransactionModel(
        id: 'tx_blue_private_secret',
        coupleId: coupleId,
        title: 'Aliança Secreta Privada',
        amount: 1200,
        isIncome: false,
        categoryName: 'Presentes',
        transactionDate: DateTime(2026, 11, 6, 11, 0),
        responsibleUid: blueUid,
        notes: '',
        audit: AuditMetadata(
          ownerUid: blueUid,
          createdBy: blueUid,
          updatedBy: blueUid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.privateScope,
        ),
      ),
    );

    // Meta compartilhada
    goals.add(
      DetailedGoalModel(
        id: 'goal_shared_reserva',
        coupleId: coupleId,
        title: 'Reserva do Casal',
        description: 'Fundo de emergência conjunto',
        coverImageKey: 'cover_reserve',
        categoryName: 'Reserva financeira',
        targetAmount: 10000,
        initialSavedAmount: 2500,
        currentAmount: 2500,
        isSharedType: true,
        responsibleUid: blueUid,
        startDate: DateTime(2026, 9, 1),
        endDate: DateTime(2027, 4, 1),
        colorHex: '#4DB6AC',
        isArchived: false,
        contributions: const [],
        audit: AuditMetadata(
          ownerUid: blueUid,
          createdBy: blueUid,
          updatedBy: blueUid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.shared,
        ),
      ),
    );

    // Meta estritamente privada da Ana
    goals.add(
      DetailedGoalModel(
        id: 'goal_pink_private',
        coupleId: coupleId,
        title: 'Festa Surpresa Segredo',
        description: 'Privada da Ana',
        coverImageKey: 'cover_gift',
        categoryName: 'Presentes',
        targetAmount: 2000,
        initialSavedAmount: 600,
        currentAmount: 600,
        isSharedType: false,
        responsibleUid: pinkUid,
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2027, 2, 1),
        colorHex: '#F078B5',
        isArchived: false,
        contributions: const [],
        audit: AuditMetadata(
          ownerUid: pinkUid,
          createdBy: pinkUid,
          updatedBy: pinkUid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.privateScope,
        ),
      ),
    );

    // Escalas para as próximas duas semanas (12/11 a 25/11):
    // Finais de semana (14/11, 15/11, 21/11, 22/11) ambos de folga.
    for (int i = 1; i <= 14; i++) {
      final d = DateTime(2026, 11, 11 + i);
      final isWeekend =
          d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
      shifts.add(
        WorkShiftModel(
          id: 'shift_a_$i',
          coupleId: coupleId,
          memberUid: blueUid,
          memberName: blueName,
          date: d,
          shiftType: isWeekend ? WorkShiftType.dayOff : WorkShiftType.work,
          startTimeMinutes: isWeekend ? 0 : 480,
          endTimeMinutes: isWeekend ? 1440 : 1020,
          breakDurationMinutes: 60,
          notes: '',
          scope: VisibilityScope.shared,
          createdAt: now,
          updatedAt: now,
          updatedByUid: blueUid,
        ),
      );
      shifts.add(
        WorkShiftModel(
          id: 'shift_b_$i',
          coupleId: coupleId,
          memberUid: pinkUid,
          memberName: pinkName,
          date: d,
          shiftType: isWeekend ? WorkShiftType.dayOff : WorkShiftType.work,
          startTimeMinutes: isWeekend ? 0 : 540,
          endTimeMinutes: isWeekend ? 1440 : 1080,
          breakDurationMinutes: 60,
          notes: '',
          scope: VisibilityScope.shared,
          createdAt: now,
          updatedAt: now,
          updatedByUid: pinkUid,
        ),
      );
    }

    // Próximo encontro do casal no sábado 14/11 às 20:00
    events.add(
      DetailedPlanningEventModel(
        id: 'ev_encontro_sabado',
        coupleId: coupleId,
        title: 'Jantar Romântico',
        description: 'Noite italiana',
        eventDate: DateTime(2026, 11, 14),
        startTimeMinutes: 20 * 60,
        endTimeMinutes: 22 * 60,
        location: 'Cantina Bella',
        category: 'Encontro',
        ownerUid: blueUid,
        responsibleUid: blueUid,
        responsibleName: blueName,
        participantUids: const [blueUid, pinkUid],
        scope: VisibilityScope.shared,
        createdAt: now,
        updatedAt: now,
        updatedByUid: blueUid,
      ),
    );

    // Evento privado da Ana
    events.add(
      DetailedPlanningEventModel(
        id: 'ev_pink_private',
        coupleId: coupleId,
        title: 'Consulta Secreta Ana',
        description: 'Privado',
        eventDate: DateTime(2026, 11, 13),
        startTimeMinutes: 15 * 60,
        endTimeMinutes: 16 * 60,
        location: 'Clínica',
        category: 'Consulta',
        ownerUid: pinkUid,
        responsibleUid: pinkUid,
        responsibleName: pinkName,
        participantUids: const [pinkUid],
        scope: VisibilityScope.privateScope,
        createdAt: now,
        updatedAt: now,
        updatedByUid: pinkUid,
      ),
    );

    tasks.add(
      DetailedTaskModel(
        id: 'task_1',
        coupleId: coupleId,
        title: 'Reservar mesa na Cantina',
        description: '',
        ownerUid: blueUid,
        ownerName: blueName,
        assignedToUid: blueUid,
        assignedToName: blueName,
        dueDate: DateTime(2026, 11, 13),
        priority: TaskPriority.high,
        category: 'Encontro',
        status: TaskWorkflowStatus.pending,
        scope: VisibilityScope.shared,
        changeLog: const [],
        createdAt: now,
        updatedAt: now,
        updatedByUid: blueUid,
      ),
    );

    taskLists.add(
      SharedTaskListModel(
        id: 'list_1',
        coupleId: coupleId,
        name: 'Mercado',
        description: 'Itens da semana',
        colorHex: '#F078B5',
        ownerUid: blueUid,
        scope: VisibilityScope.shared,
        createdAt: now,
        updatedAt: now,
        updatedByUid: blueUid,
      ),
    );

    trips.add(
      TripPlanModel(
        id: 'trip_1',
        coupleId: coupleId,
        name: 'Fim de Semana na Serra',
        destination: 'Campos do Jordão',
        departureDate: DateTime(2026, 12, 18),
        returnDate: DateTime(2026, 12, 20),
        plannedBudget: 2400,
        notes: 'Pousada confirmada',
        checklist: const [],
        linkedTaskIds: const [],
        linkedEventIds: const [],
        ownerUid: blueUid,
        scope: VisibilityScope.shared,
        createdAt: now,
        updatedAt: now,
        updatedByUid: blueUid,
      ),
    );

    encounterEvaluations.add(
      EncounterEvaluationSummary(
        request: EncounterEvaluationRequestModel(
          id: 'req_past',
          coupleId: coupleId,
          eventId: 'ev_past',
          occurrenceDateKey: '2026-11-07',
          eventTitle: 'Cinema e Café',
          eventStartAt: DateTime(2026, 11, 7, 18, 0),
          eventEndAt: DateTime(2026, 11, 7, 20, 0),
          participantUids: const [blueUid, pinkUid],
          ownerUid: blueUid,
          createdAt: now,
          updatedAt: now,
          updatedByUid: blueUid,
        ),
        myEvaluation: null,
        partnerEvaluation: null,
      ),
    );
  }

  List<FinanceTransactionModel> visibleTxFor(String viewerUid) => transactions
      .where(
        (t) => t.audit.visibility.canPartnerRead(
          isAuthor: t.audit.ownerUid == viewerUid,
        ),
      )
      .toList();

  List<DetailedGoalModel> visibleGoalsFor(String viewerUid) => goals
      .where(
        (g) => g.audit.visibility.canPartnerRead(
          isAuthor: g.audit.ownerUid == viewerUid,
        ),
      )
      .toList();

  List<DetailedPlanningEventModel> visibleEventsFor(String viewerUid) => events
      .where((e) => e.scope.canPartnerRead(isAuthor: e.ownerUid == viewerUid))
      .toList();

  OurAiWorkspaceBridge buildBridge({
    String? viewerUidOverride,
    String? viewerNameOverride,
    bool? viewerIsBlueOverride,
  }) {
    final vUid = viewerUidOverride ?? _viewerUid;
    final vName = viewerNameOverride ?? _viewerName;
    final vBlue = viewerIsBlueOverride ?? _viewerIsBlueTheme;
    final pUid = vUid == blueUid ? pinkUid : blueUid;
    final pName = vUid == blueUid ? pinkName : blueName;

    final visEvents = visibleEventsFor(vUid);
    final routine = routineService.buildSnapshot(
      referenceNow: now,
      partnerAUid: blueUid,
      partnerAName: blueName,
      partnerBUid: pinkUid,
      partnerBName: pinkName,
      allShifts: shifts,
      visibleEvents: visEvents,
    );

    return OurAiWorkspaceBridge(
      coupleId: coupleId,
      coupleName: 'Nosso Espaço Teste',
      viewerUid: vUid,
      viewerName: vName,
      viewerIsBlueTheme: vBlue,
      partnerUid: pUid,
      partnerName: pName,
      bluePartnerUid: blueUid,
      bluePartnerName: blueName,
      pinkPartnerUid: pinkUid,
      pinkPartnerName: pinkName,
      now: now,
      selectedFinanceMonthKey: '2026-11',
      visibleTransactions: visibleTxFor(vUid),
      budgetForMonth: (m) => budgets[m],
      financeCategories: FinanceCategoryModel.defaultCategories(
        coupleId: coupleId,
        ownerUid: blueUid,
      ),
      visibleGoals: visibleGoalsFor(vUid),
      goalCategories: GoalCategoryModel.defaultCategories(
        coupleId: coupleId,
        ownerUid: blueUid,
      ),
      visibleEvents: visEvents,
      visibleTasks: tasks
          .where((t) => t.scope.canPartnerRead(isAuthor: t.ownerUid == vUid))
          .toList(),
      visibleTaskLists: taskLists,
      visibleWorkShifts: shifts,
      visibleTrips: trips,
      encounterEvaluations: encounterEvaluations,
      routineStatusSnapshot: routine,
      availabilityForMonth: (month) => comparisonService.generateReport(
        referenceNow: now,
        selectedMonth: month,
        partnerAUid: blueUid,
        partnerAName: blueName,
        partnerBUid: pinkUid,
        partnerBName: pinkName,
        allShifts: shifts,
        allEvents: visEvents,
      ),
      compareAvailabilityDay: (day) {
        final d = DateTime(day.year, day.month, day.day);
        return comparisonService.compareDay(
          targetDate: d,
          partnerAUid: blueUid,
          partnerBUid: pinkUid,
          allShifts: shifts,
          expandedEvents: [
            for (final ev in visEvents) ...ev.expandOccurrencesInRange(d, d),
          ],
        );
      },
      interpretDayOffTextFn: ({
        required String text,
        required String memberUid,
        int? referenceMonth,
        int? referenceYear,
        bool explicitlyConfirmedMonthYear = false,
      }) =>
          interpretationService.interpretFromText(
        ScheduleInterpretationRequest(
          rawText: text,
          memberUid: memberUid,
          memberName: memberUid == blueUid ? blueName : pinkName,
          referenceMonth: referenceMonth,
          referenceYear: referenceYear,
          explicitlyConfirmedMonthYear: explicitlyConfirmedMonthYear,
          now: now,
        ),
      ),
      createTransactionFn: ({
        required String title,
        required double amount,
        required bool isIncome,
        required String categoryName,
        required VisibilityScope visibility,
        DateTime? transactionDate,
        String? responsibleUid,
        String notes = '',
        String incomeSource = 'Salário / Renda',
        String paymentMethod = 'PIX',
        DateTime? dueDate,
        ExpenseSplitBreakdown? split,
      }) async {
        if (failFinanceWrite) {
          throw Exception('Falha simulada de rede ao gravar transação.');
        }
        _seq++;
        final model = FinanceTransactionModel(
          id: 'tx_created_$_seq',
          coupleId: coupleId,
          title: title,
          amount: amount,
          isIncome: isIncome,
          categoryName: categoryName,
          transactionDate: transactionDate ?? now,
          responsibleUid: responsibleUid ?? vUid,
          notes: notes,
          incomeSource: incomeSource,
          paymentMethod: paymentMethod,
          dueDate: dueDate,
          split: split,
          audit: AuditMetadata(
            ownerUid: vUid,
            createdBy: vUid,
            updatedBy: vUid,
            createdAt: now,
            updatedAt: now,
            visibility: visibility,
          ),
        );
        transactions.add(model);
        return model;
      },
      updateTransactionFn: (updated) async {
        if (failFinanceWrite) {
          throw Exception('Falha de rede ao atualizar.');
        }
        final idx = transactions.indexWhere((t) => t.id == updated.id);
        transactions[idx] = updated;
        return updated;
      },
      deleteTransactionFn: (tx) async {
        if (failFinanceWrite) {
          throw Exception('Falha de rede ao excluir.');
        }
        transactions.removeWhere((t) => t.id == tx.id);
      },
      createGoalFn: ({
        required String title,
        required String description,
        required String coverImageKey,
        required String categoryName,
        required double targetAmount,
        double initialSavedAmount = 0,
        DateTime? startDate,
        DateTime? endDate,
        String? responsibleUid,
        required bool isSharedType,
        required VisibilityScope visibility,
        String? colorHex,
      }) async {
        _seq++;
        final goal = DetailedGoalModel(
          id: 'goal_created_$_seq',
          coupleId: coupleId,
          title: title,
          description: description,
          coverImageKey: coverImageKey,
          categoryName: categoryName,
          targetAmount: targetAmount,
          initialSavedAmount: initialSavedAmount,
          currentAmount: initialSavedAmount,
          isSharedType: isSharedType,
          responsibleUid: responsibleUid ?? vUid,
          startDate: startDate ?? now,
          endDate: endDate ?? now.add(const Duration(days: 180)),
          colorHex: colorHex ?? '#F078B5',
          isArchived: false,
          contributions: const [],
          audit: AuditMetadata(
            ownerUid: vUid,
            createdBy: vUid,
            updatedBy: vUid,
            createdAt: now,
            updatedAt: now,
            visibility: visibility,
          ),
        );
        goals.add(goal);
        return goal;
      },
      updateGoalFn: (updated) async {
        final idx = goals.indexWhere((g) => g.id == updated.id);
        goals[idx] = updated;
        return updated;
      },
      addGoalContributionFn: ({
        required String goalId,
        required double amount,
        required bool isWithdrawal,
        String description = '',
        DateTime? operationDate,
        String? authorUid,
      }) async {
        final idx = goals.indexWhere((g) => g.id == goalId);
        final g = goals[idx];
        final nextSaved =
            isWithdrawal ? g.currentAmount - amount : g.currentAmount + amount;
        final updated = g.copyWith(currentAmount: nextSaved);
        goals[idx] = updated;
        return updated;
      },
      createEventFn: ({
        required String title,
        String description = '',
        required DateTime eventDate,
        required int startTimeMinutes,
        required int endTimeMinutes,
        String location = '',
        required String category,
        String? responsibleUid,
        List<String>? participantUids,
        int? reminderMinutesBefore,
        EventRecurrenceType recurrence = EventRecurrenceType.none,
        int customIntervalDays = 7,
        required VisibilityScope visibility,
      }) async {
        _seq++;
        final ev = DetailedPlanningEventModel(
          id: 'ev_created_$_seq',
          coupleId: coupleId,
          title: title,
          description: description,
          eventDate: eventDate,
          startTimeMinutes: startTimeMinutes,
          endTimeMinutes: endTimeMinutes,
          location: location,
          category: category,
          ownerUid: vUid,
          responsibleUid: responsibleUid ?? vUid,
          responsibleName: vName,
          participantUids: participantUids ?? const [blueUid, pinkUid],
          reminderMinutesBefore: reminderMinutesBefore ?? 60,
          recurrence: recurrence,
          customIntervalDays: customIntervalDays,
          scope: visibility,
          createdAt: now,
          updatedAt: now,
          updatedByUid: vUid,
        );
        events.add(ev);
        return ev;
      },
      updateEventFn: ({
        required DetailedPlanningEventModel updatedEvent,
        RecurringEditScope editScope = RecurringEditScope.entireSeries,
        String? occurrenceDateKey,
      }) async {
        final idx = events.indexWhere((e) => e.id == updatedEvent.id);
        events[idx] = updatedEvent;
      },
      createTaskFn: ({
        required String title,
        String description = '',
        String? assignedToUid,
        DateTime? dueDate,
        TaskPriority priority = TaskPriority.medium,
        String category = 'Casal',
        String? listId,
        String? listName,
        VisibilityScope visibility = VisibilityScope.shared,
      }) async {
        _seq++;
        final assignee = assignedToUid ?? vUid;
        final t = DetailedTaskModel(
          id: 'task_created_$_seq',
          coupleId: coupleId,
          title: title,
          description: description,
          ownerUid: vUid,
          ownerName: vName,
          assignedToUid: assignee,
          assignedToName: assignee == blueUid ? blueName : pinkName,
          dueDate: dueDate,
          priority: priority,
          category: category,
          listId: listId,
          listName: listName,
          status: TaskWorkflowStatus.pending,
          scope: visibility,
          changeLog: const [],
          createdAt: now,
          updatedAt: now,
          updatedByUid: vUid,
        );
        tasks.add(t);
        return t;
      },
      upsertTaskListFn: ({
        String? id,
        required String name,
        String description = '',
        String colorHex = '#F078B5',
        VisibilityScope visibility = VisibilityScope.shared,
      }) async {
        _seq++;
        final list = SharedTaskListModel(
          id: id ?? 'list_created_$_seq',
          coupleId: coupleId,
          name: name,
          description: description,
          colorHex: colorHex,
          ownerUid: vUid,
          scope: visibility,
          createdAt: now,
          updatedAt: now,
          updatedByUid: vUid,
        );
        taskLists.add(list);
        return list;
      },
      saveMemberDayOffsForMonthFn: ({
        required String memberUid,
        required DateTime month,
        required Set<String> selectedDateKeys,
        String sourceType = 'manual_ai',
        VisibilityScope visibility = VisibilityScope.shared,
        bool notifyPartner = true,
      }) async {
        final created = <WorkShiftModel>[];
        for (final key in selectedDateKeys) {
          final parts = key.split('-').map(int.parse).toList();
          final d = DateTime(parts[0], parts[1], parts[2]);
          shifts.removeWhere((s) => s.memberUid == memberUid && s.dateKey == key);
          final model = WorkShiftModel(
            id: 'shift_ai_${memberUid}_$key',
            coupleId: coupleId,
            memberUid: memberUid,
            memberName: memberUid == blueUid ? blueName : pinkName,
            date: d,
            startTimeMinutes: 0,
            endTimeMinutes: 1440,
            breakDurationMinutes: 0,
            shiftType: WorkShiftType.dayOff,
            notes: '',
            scope: visibility,
            sourceType: sourceType,
            createdAt: now,
            updatedAt: now,
            updatedByUid: vUid,
          );
          shifts.add(model);
          created.add(model);
        }
        return created;
      },
      upsertTripPlanFn: ({
        String? id,
        required String name,
        required String destination,
        required DateTime departureDate,
        required DateTime returnDate,
        required double plannedBudget,
        String notes = '',
        List<TripChecklistItem> checklist = const [],
        List<String> linkedTaskIds = const [],
        List<String> linkedEventIds = const [],
        VisibilityScope visibility = VisibilityScope.shared,
      }) async {
        _seq++;
        final trip = TripPlanModel(
          id: id ?? 'trip_created_$_seq',
          coupleId: coupleId,
          name: name,
          destination: destination,
          departureDate: departureDate,
          returnDate: returnDate,
          plannedBudget: plannedBudget,
          notes: notes,
          checklist: checklist,
          linkedTaskIds: linkedTaskIds,
          linkedEventIds: linkedEventIds,
          ownerUid: vUid,
          scope: visibility,
          createdAt: now,
          updatedAt: now,
          updatedByUid: vUid,
        );
        trips.add(trip);
        return trip;
      },
    );
  }

  Future<OurAiMessageModel> savePreviewAsMessage({
    required OurAiPendingActionModel action,
    required String replyText,
    String id = 'ai_msg_preview',
  }) async {
    final msg = OurAiMessageModel(
      id: id,
      coupleId: coupleId,
      ownerUid: action.requestedByUid,
      visibility: action.threadKind == OurAiThreadKind.shared
          ? VisibilityScope.shared
          : VisibilityScope.privateScope,
      threadKind: action.threadKind,
      senderUid: 'our_ai',
      senderRole: OurAiSenderRole.assistant,
      senderName: 'OUR AI',
      aiRequested: true,
      text: replyText,
      pendingActionJson: action.toJsonString(),
      actionStatus: OurAiActionStatus.pending,
      createdBy: action.requestedByUid,
      createdAt: now,
      updatedBy: action.requestedByUid,
      updatedAt: now,
    );
    await aiRepo.saveMessage(message: msg);
    return msg;
  }
}

void main() {
  test(
    '1. Consultas reais PT-BR e isolamento estrito de privacidade (Individual vs Compartilhado)',
    () async {
      final harness = _Phase4Harness();
      final bridge = harness.buildBridge();

      // a) Exemplo da Seção 8: "Quanto gastamos com alimentação este mês?"
      // No Compartilhado: soma compartilhado (R$ 420) + transparente do Bruno (R$ 80) = R$ 500,00.
      // NÃO pode incluir os R$ 950 privados da Ana!
      final foodShared = await harness.dispatcher.processUserRequest(
        rawMessage: 'Quanto gastamos com alimentação este mês?',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(foodShared.handled, isTrue);
      expect(foodShared.usedToolName, 'read_finance_expenses_by_category');
      expect(foodShared.replyText, contains('500,00'));
      expect(foodShared.replyText, isNot(contains('950')));
      expect(foodShared.replyText, isNot(contains('Presente Surpresa')));

      // b) Relatório financeiro geral no Chat Compartilhado NÃO vaza gasto privado do Bruno nem da Ana
      final reportShared = await harness.dispatcher.processUserRequest(
        rawMessage: 'Como está o resumo financeiro do casal neste mês?',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(reportShared.handled, isTrue);
      expect(reportShared.usedToolName, 'read_finance_monthly_report');
      expect(reportShared.replyText, isNot(contains('Aliança Secreta')));
      expect(reportShared.replyText, isNot(contains('Presente Surpresa')));

      // c) No Chat Individual do Bruno, os gastos privados DO BRUNO aparecem normalmente, mas os da Ana NUNCA!
      final reportPrivate = await harness.dispatcher.processUserRequest(
        rawMessage: 'Qual o gasto na categoria Presentes este mês?',
        bridge: bridge,
        threadKind: OurAiThreadKind.individual,
      );
      expect(reportPrivate.handled, isTrue);
      expect(reportPrivate.replyText, contains('1.200,00'));
      expect(reportPrivate.replyText, isNot(contains('950')));

      // d) Se tentar rodar ferramenta privada explicitamente no Chat Compartilhado -> bloqueado!
      final privateToolInShared =
          await harness.dispatcher.dispatchStructuredToolCall(
        toolName: 'save_private_memory',
        rawArguments: {
          'content': 'Segredo proibido no chat do casal',
          'coupleId': 'couple_hack',
          'actorUid': 'uid_rosa',
        },
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(privateToolInShared.pendingAction, isNull);
      expect(
        privateToolInShared.replyText.toLowerCase(),
        contains('chat compartilhado'),
      );

      // e) Exemplo da Seção 8: "Quais dias estamos livres na próxima semana?"
      // Como `now` é quarta 11/11/2026, "próxima semana" refere-se a 16/11..22/11 (sáb 21/11 e dom 22/11 livres).
      final freeDays = await harness.dispatcher.processUserRequest(
        rawMessage: 'Quais dias estamos livres na próxima semana?',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(freeDays.handled, isTrue);
      expect(freeDays.usedToolName, 'read_couple_availability');
      expect(freeDays.replyText, contains('21/11/2026'));
      expect(freeDays.replyText, contains('22/11/2026'));
    },
  );

  test(
    '2. Fluxo de Prévia + Confirmação + Cancelamento em Finanças, Metas e Memórias (exemplos Seção 8)',
    () async {
      final harness = _Phase4Harness();
      final bridge = harness.buildBridge();
      final initialTxCount = harness.transactions.length;
      final initialGoalsCount = harness.goals.length;

      // a) "Adiciona R$ 80 de mercado nas despesas." -> gera prévia SEM gravar
      final expenseDispatch = await harness.dispatcher.processUserRequest(
        rawMessage: 'Adiciona R\$ 80 de mercado nas despesas.',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(expenseDispatch.handled, isTrue);
      expect(expenseDispatch.pendingAction, isNotNull);
      expect(expenseDispatch.pendingAction!.toolName, 'create_finance_expense');
      expect(expenseDispatch.pendingAction!.verifyDigest(), isTrue);
      expect(harness.transactions.length, initialTxCount);

      final expenseMsg = await harness.savePreviewAsMessage(
        action: expenseDispatch.pendingAction!,
        replyText: expenseDispatch.replyText,
        id: 'ai_tx_80',
      );

      // Confirmação explícita grava de verdade no módulo Financeiro
      final confirmTx = await harness.confirmationService.confirmPendingAction(
        message: expenseMsg,
        bridge: bridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(confirmTx.accepted, isTrue);
      expect(confirmTx.status, OurAiActionStatus.confirmed);
      expect(harness.transactions.length, initialTxCount + 1);
      final createdTx = harness.transactions.last;
      expect(createdTx.amount, 80.0);
      expect(createdTx.isIncome, isFalse);
      expect(createdTx.categoryName, 'Alimentação');
      expect(createdTx.audit.visibility, VisibilityScope.shared);
      expect(createdTx.split?.mode, ExpenseSplitMode.equal5050);

      // b) "Quero juntar R$ 3.000 para uma viagem." -> Cancela primeiro -> NADA salvo!
      final goalDispatch = await harness.dispatcher.processUserRequest(
        rawMessage: 'Quero juntar R\$ 3.000 para uma viagem.',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(goalDispatch.handled, isTrue);
      expect(goalDispatch.pendingAction, isNotNull);
      expect(goalDispatch.pendingAction!.toolName, 'create_goal');
      expect(harness.goals.length, initialGoalsCount);

      final goalMsgToCancel = await harness.savePreviewAsMessage(
        action: goalDispatch.pendingAction!,
        replyText: goalDispatch.replyText,
        id: 'ai_goal_cancel',
      );
      final cancelOutcome =
          await harness.confirmationService.cancelPendingAction(
        message: goalMsgToCancel,
        bridge: bridge,
        aiRepository: harness.aiRepo,
      );
      expect(cancelOutcome.accepted, isTrue);
      expect(cancelOutcome.status, OurAiActionStatus.cancelled);
      expect(harness.goals.length, initialGoalsCount);

      // Nova prévia -> Confirma -> Meta criada!
      final goalDispatch2 = await harness.dispatcher.processUserRequest(
        rawMessage: 'Quero juntar R\$ 3.000 para uma viagem.',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      final goalMsgToConfirm = await harness.savePreviewAsMessage(
        action: goalDispatch2.pendingAction!,
        replyText: goalDispatch2.replyText,
        id: 'ai_goal_confirm',
      );
      final confirmGoal =
          await harness.confirmationService.confirmPendingAction(
        message: goalMsgToConfirm,
        bridge: bridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(confirmGoal.accepted, isTrue);
      expect(harness.goals.length, initialGoalsCount + 1);
      expect(harness.goals.last.targetAmount, 3000.0);

      // c) Salvar memória privada no Chat Individual só persiste após confirmação
      final memDispatch = await harness.dispatcher.processUserRequest(
        rawMessage: 'Guarda na sua memória privada que odeio filmes de terror',
        bridge: bridge,
        threadKind: OurAiThreadKind.individual,
      );
      expect(memDispatch.pendingAction?.toolName, 'save_private_memory');
      expect(
        harness.aiRepo.privateMemoriesSync(
          coupleId: _Phase4Harness.coupleId,
          viewerUid: _Phase4Harness.blueUid,
        ),
        isEmpty,
      );
      final memMsg = await harness.savePreviewAsMessage(
        action: memDispatch.pendingAction!,
        replyText: memDispatch.replyText,
        id: 'ai_mem_priv',
      );
      final confirmMem = await harness.confirmationService.confirmPendingAction(
        message: memMsg,
        bridge: bridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.individual,
      );
      expect(confirmMem.accepted, isTrue);
      final savedMems = harness.aiRepo.privateMemoriesSync(
        coupleId: _Phase4Harness.coupleId,
        viewerUid: _Phase4Harness.blueUid,
      );
      expect(savedMems, hasLength(1));
      expect(savedMems.first.content, contains('terror'));
    },
  );

  test(
    '3. Validações rigorosas: valores inválidos, saque acima do saldo, datas inválidas e permissões cruzadas',
    () async {
      final harness = _Phase4Harness();
      final brunoBridge = harness.buildBridge();
      final anaBridge = harness.buildBridge(
        viewerUidOverride: _Phase4Harness.pinkUid,
        viewerNameOverride: _Phase4Harness.pinkName,
        viewerIsBlueOverride: false,
      );

      // Valor negativo -> rejeitado sem gerar prévia
      final negTx = await harness.dispatcher.processUserRequest(
        rawMessage: 'Adiciona R\$ -50 de lanche nas despesas.',
        bridge: brunoBridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(negTx.pendingAction, isNull);
      expect(negTx.replyText, contains('maior que'));

      // Data inexistente 31/02 -> rejeitada
      final invalidDate = await harness.dispatcher.processUserRequest(
        rawMessage: 'Cria evento Jantar dia 31/02 às 20h.',
        bridge: brunoBridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(invalidDate.pendingAction, isNull);
      expect(invalidDate.replyText.toLowerCase(), contains('inválida'));

      // Saque acima do saldo da meta "Reserva do Casal" (saldo = R$ 2.500) -> bloqueado!
      final highWithdrawal =
          await harness.dispatcher.dispatchStructuredToolCall(
        toolName: 'add_goal_withdrawal',
        rawArguments: {
          'goalId': 'goal_shared_reserva',
          'amount': 9000,
          'description': 'Retirada excessiva',
        },
        bridge: brunoBridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(highWithdrawal.pendingAction, isNull);
      expect(highWithdrawal.replyText.toLowerCase(), contains('saldo'));

      // Parceiro B (Ana) NÃO pode editar ou excluir lançamento individual transparente do Bruno!
      final anaEditBruno = await harness.dispatcher.dispatchStructuredToolCall(
        toolName: 'update_finance_transaction',
        rawArguments: {
          'transactionId': 'tx_food_blue_ind',
          'newAmount': 10,
        },
        bridge: anaBridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(anaEditBruno.pendingAction, isNull);
      expect(anaEditBruno.replyText.toLowerCase(), contains('sem permissão'));

      // Gateway tentando injetar `coupleId` e `actorUid` diferentes no JSON:
      // Dispatcher descarta os campos e usa a sessão autenticada real.
      final gatewayPayload = jsonEncode({
        'callId': 'call_123',
        'name': 'read_goals_list',
        'argumentsJson': jsonEncode({
          'coupleId': 'outro_casal_malicioso',
          'actorUid': _Phase4Harness.pinkUid,
        }),
      });
      final gatewayRes =
          await harness.dispatcher.tryDispatchRawGatewayToolPayload(
        rawToolCallJson: gatewayPayload,
        bridge: brunoBridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(gatewayRes, isNotNull);
      expect(gatewayRes!.replyText, contains('Reserva do Casal'));
      expect(gatewayRes.replyText, isNot(contains('Festa Surpresa Segredo')));
    },
  );

  test(
    '4. Segurança da confirmação: anti-duplicidade, adulteração, expiração, exclusão explícita e erro de rede',
    () async {
      final harness = _Phase4Harness();
      final brunoBridge = harness.buildBridge();
      final anaBridge = harness.buildBridge(
        viewerUidOverride: _Phase4Harness.pinkUid,
        viewerNameOverride: _Phase4Harness.pinkName,
        viewerIsBlueOverride: false,
      );

      // a) Tentativa de alterar prévia (tampering) é bloqueada via payloadDigest
      final dispatch = await harness.dispatcher.processUserRequest(
        rawMessage: 'Adiciona R\$ 80 de mercado nas despesas.',
        bridge: brunoBridge,
        threadKind: OurAiThreadKind.shared,
      );
      final originalAction = dispatch.pendingAction!;
      final tamperedJson = Map<String, dynamic>.from(originalAction.toJson());
      final tamperedParams =
          Map<String, dynamic>.from(tamperedJson['parameters'] as Map);
      tamperedParams['amount'] = 9999.0;
      tamperedJson['parameters'] = tamperedParams;
      final tamperedAction =
          OurAiPendingActionModel.tryFromJsonMap(tamperedJson)!;
      expect(tamperedAction.verifyDigest(), isFalse);
      final tamperedMsg = await harness.savePreviewAsMessage(
        action: tamperedAction,
        replyText: dispatch.replyText,
        id: 'ai_tampered',
      );
      final tamperedOutcome =
          await harness.confirmationService.confirmPendingAction(
        message: tamperedMsg,
        bridge: brunoBridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(tamperedOutcome.accepted, isFalse);
      expect(harness.transactions.where((t) => t.amount == 9999), isEmpty);

      // b) Prévia expirada (> 15 minutos) -> rejeitada
      final expMsg = await harness.savePreviewAsMessage(
        action: originalAction,
        replyText: dispatch.replyText,
        id: 'ai_expired',
      );
      final expiredOutcome =
          await harness.confirmationService.confirmPendingAction(
        message: expMsg,
        bridge: brunoBridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
        nowOverride: originalAction.expiresAt.add(const Duration(minutes: 1)),
      );
      expect(expiredOutcome.accepted, isFalse);
      expect(expiredOutcome.message.toLowerCase(), contains('expirou'));

      // c) Outro integrante (Ana) NÃO pode confirmar prévia solicitada por Bruno
      final wrongUserMsg = await harness.savePreviewAsMessage(
        action: originalAction,
        replyText: dispatch.replyText,
        id: 'ai_wrong_actor',
      );
      final wrongActorOutcome =
          await harness.confirmationService.confirmPendingAction(
        message: wrongUserMsg,
        bridge: anaBridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(wrongActorOutcome.accepted, isFalse);
      expect(wrongActorOutcome.message.toLowerCase(), contains('solicitou'));

      // d) Falha de rede ao gravar NÃO marca sucesso e informa o erro real
      harness.failFinanceWrite = true;
      final networkDispatch = await harness.dispatcher.processUserRequest(
        rawMessage: 'Adiciona R\$ 65 de farmácia nas despesas.',
        bridge: brunoBridge,
        threadKind: OurAiThreadKind.shared,
      );
      final networkMsg = await harness.savePreviewAsMessage(
        action: networkDispatch.pendingAction!,
        replyText: networkDispatch.replyText,
        id: 'ai_net_fail',
      );
      final failOutcome =
          await harness.confirmationService.confirmPendingAction(
        message: networkMsg,
        bridge: brunoBridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(failOutcome.accepted, isFalse);
      expect(failOutcome.status, OurAiActionStatus.failed);
      expect(harness.transactions.where((t) => t.amount == 65), isEmpty);

      // Restaura rede -> permite confirmar prévia válida + bloqueia segunda confirmação (anti-duplicidade)
      harness.failFinanceWrite = false;
      final dupDispatch = await harness.dispatcher.processUserRequest(
        rawMessage: 'Adiciona R\$ 45 de padaria nas despesas.',
        bridge: brunoBridge,
        threadKind: OurAiThreadKind.shared,
      );
      final dupMsg = await harness.savePreviewAsMessage(
        action: dupDispatch.pendingAction!,
        replyText: dupDispatch.replyText,
        id: 'ai_dup',
      );
      final firstOk = await harness.confirmationService.confirmPendingAction(
        message: dupMsg,
        bridge: brunoBridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(firstOk.accepted, isTrue);
      final secondBlocked =
          await harness.confirmationService.confirmPendingAction(
        message: dupMsg,
        bridge: brunoBridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(secondBlocked.accepted, isFalse);
      expect(harness.transactions.where((t) => t.amount == 45).length, 1);

      // e) Exclusão destrutiva gera `isDestructive = true` e só remove após confirmar
      final deleteDispatch =
          await harness.dispatcher.dispatchStructuredToolCall(
        toolName: 'delete_finance_transaction',
        rawArguments: {
          'transactionId': 'tx_food_shared',
        },
        bridge: brunoBridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(deleteDispatch.pendingAction, isNotNull);
      expect(deleteDispatch.pendingAction!.isDestructive, isTrue);
      expect(
        deleteDispatch.pendingAction!.targetRecordLabel,
        contains('Supermercado Semanal'),
      );
      expect(
        harness.transactions.any((t) => t.id == 'tx_food_shared'),
        isTrue,
      );

      final delMsg = await harness.savePreviewAsMessage(
        action: deleteDispatch.pendingAction!,
        replyText: deleteDispatch.replyText,
        id: 'ai_delete',
      );
      final delConfirmed =
          await harness.confirmationService.confirmPendingAction(
        message: delMsg,
        bridge: brunoBridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(delConfirmed.accepted, isTrue);
      expect(
        harness.transactions.any((t) => t.id == 'tx_food_shared'),
        isFalse,
      );
    },
  );

  test(
    '5. Demais ferramentas de leitura e escrita: Início, Orçamentos, Eventos, Tarefas, Folgas e Viagens',
    () async {
      final harness = _Phase4Harness();
      final bridge = harness.buildBridge();

      // Leituras de Início, Orçamentos e Planejamento
      final homeRoutine = await harness.dispatcher.dispatchStructuredToolCall(
        toolName: 'read_home_routine_summary',
        rawArguments: const {},
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(homeRoutine.replyText, contains('Bruno'));
      expect(homeRoutine.replyText, contains('Ana'));

      final nextEnc = await harness.dispatcher.processUserRequest(
        rawMessage: 'Quando é o nosso próximo encontro?',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(nextEnc.replyText, contains('Jantar Romântico'));

      final encEval = await harness.dispatcher.dispatchStructuredToolCall(
        toolName: 'read_encounter_history_and_evaluations',
        rawArguments: const {},
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(encEval.replyText, contains('Cinema e Café'));

      final budgetRead = await harness.dispatcher.processUserRequest(
        rawMessage: 'Como está o orçamento deste mês?',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(budgetRead.usedToolName, 'read_finance_budgets');
      expect(budgetRead.replyText, contains('4.000,00'));

      // Escrita em Lote de Folgas (confirmada)
      final dayOffDispatch = await harness.dispatcher.processUserRequest(
        rawMessage: 'Minhas folgas em dezembro de 2026 são dias 5, 6 e 12',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(dayOffDispatch.pendingAction, isNotNull);
      expect(dayOffDispatch.pendingAction!.toolName, 'register_day_offs_batch');
      final dayOffMsg = await harness.savePreviewAsMessage(
        action: dayOffDispatch.pendingAction!,
        replyText: dayOffDispatch.replyText,
        id: 'ai_dayoff',
      );
      final dayOffConfirm =
          await harness.confirmationService.confirmPendingAction(
        message: dayOffMsg,
        bridge: bridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(dayOffConfirm.accepted, isTrue);
      expect(
        harness.shifts.where(
          (s) =>
              s.memberUid == _Phase4Harness.blueUid &&
              s.dateKey == '2026-12-05' &&
              s.isDayOffOrVacation,
        ),
        hasLength(1),
      );

      // Criar Tarefa + Viagem via prévia confirmada
      final taskDispatch = await harness.dispatcher.processUserRequest(
        rawMessage: 'Adiciona a tarefa Comprar flores para amanhã',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(taskDispatch.pendingAction?.toolName, 'create_planning_task');
      final taskMsg = await harness.savePreviewAsMessage(
        action: taskDispatch.pendingAction!,
        replyText: taskDispatch.replyText,
        id: 'ai_task',
      );
      final taskOk = await harness.confirmationService.confirmPendingAction(
        message: taskMsg,
        bridge: bridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(taskOk.accepted, isTrue);
      expect(
        harness.tasks.any((t) => t.title.toLowerCase().contains('flores')),
        isTrue,
      );

      final tripDispatch = await harness.dispatcher.dispatchStructuredToolCall(
        toolName: 'upsert_trip_plan',
        rawArguments: {
          'name': 'Férias em Gramado',
          'destination': 'Gramado',
          'departureDateIso': '2027-01-10',
          'returnDateIso': '2027-01-15',
          'plannedBudget': 4500,
        },
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(tripDispatch.pendingAction?.toolName, 'upsert_trip_plan');
      final tripMsg = await harness.savePreviewAsMessage(
        action: tripDispatch.pendingAction!,
        replyText: tripDispatch.replyText,
        id: 'ai_trip',
      );
      final tripOk = await harness.confirmationService.confirmPendingAction(
        message: tripMsg,
        bridge: bridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.shared,
      );
      expect(tripOk.accepted, isTrue);
      expect(harness.trips.any((t) => t.destination == 'Gramado'), isTrue);
    },
  );

  testWidgets(
    '6. Widget E2E autenticado: OUR AI exibe prévia visual, cancela ou confirma na UI e reflete na aba Finanças',
    (WidgetTester tester) async {
      final authRepo = InMemoryCoupleAuthRepository();
      final finRepo = InMemoryFinanceRepository();
      final goalsRepo = InMemoryGoalsRepository();
      final planRepo = InMemoryPlanningRepository();
      final ourAiRepo = InMemoryOurAiRepository();

      final controller = CoupleWorkspaceController(
        repository: authRepo,
        financeRepository: finRepo,
        goalsRepository: goalsRepo,
        planningRepository: planRepo,
        ourAiRepository: ourAiRepo,
        ourAiGatewayRepository: SimulatedOurAiGatewayRepository(),
        initialShowDemoData: false,
      );

      await controller.signUp(
        displayName: 'Bruno',
        email: 'bruno.ai4@ourspace.app',
        password: 'Password#123',
        partnerTheme: 'blue',
      );
      await controller.createCoupleSpace(spaceName: 'Nosso Espaço Fase 4');
      final invite = await controller.generateInviteCode();
      await controller.signOut();

      await controller.signUp(
        displayName: 'Ana',
        email: 'ana.ai4@ourspace.app',
        password: 'Password#456',
        partnerTheme: 'pink',
      );
      await controller.joinCoupleWithInvite(invite.code);
      await controller.signOut();

      await controller.signIn(
        email: 'bruno.ai4@ourspace.app',
        password: 'Password#123',
      );
      controller.setClockOverrideForTesting(DateTime(2026, 11, 11, 14, 0));

      await tester.pumpWidget(OurSpaceApp(controller: controller));
      await tester.pumpAndSettle();

      // Vai para aba OUR AI
      await tester.tap(find.text('OUR AI'));
      await tester.pumpAndSettle();

      // Abre Chat Compartilhado e habilita envio à OUR AI
      await tester.tap(find.byKey(const ValueKey('our_ai_mode_shared')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('our_ai_shared_ask_ai_toggle')),
      );
      await tester.pumpAndSettle();

      // Envia comando de despesa -> deve gerar cartão de prévia SEM gravar
      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        'Adiciona R\$ 80 de mercado nas despesas.',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      expect(controller.visibleDetailedTransactions, isEmpty);
      expect(find.text('Aguardando confirmação'), findsOneWidget);
      expect(find.text('Confirmar'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);

      // Rola até o botão Confirmar caso esteja perto da borda inferior e toca nele
      await tester.ensureVisible(find.text('Confirmar'));
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();

      // Verifica persistência real no controller e card marcado como Confirmada
      expect(controller.visibleDetailedTransactions, hasLength(1));
      expect(controller.visibleDetailedTransactions.first.amount, 80.0);
      expect(find.text('Confirmada e salva'), findsOneWidget);

      // Muda para aba Finanças e confirma que o lançamento aparece em tempo real
      await tester.tap(find.text('Finanças').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('80,00'), findsWidgets);

      controller.dispose();
    },
  );

  test(
    '7. Auditoria 29 ferramentas + frase física exata no Chat Individual/Compartilhado + cancelamento e confirmação + campo ausente',
    () async {
      // Confere catálogo completo de ferramentas (29 originais + 6 Etapa 3 + 4 Etapa 4 + 6 Etapa 5 + 1 Daily Question = 46)
      expect(OurAiToolRegistry.allTools, hasLength(46));
      final indTools =
          OurAiToolRegistry.toolsForThread(OurAiThreadKind.individual);
      final sharedTools =
          OurAiToolRegistry.toolsForThread(OurAiThreadKind.shared);
      expect(indTools, hasLength(46));
      expect(sharedTools, hasLength(45));
      expect(
        indTools.any((t) => t.name == 'create_finance_expense'),
        isTrue,
      );
      expect(
        sharedTools.any((t) => t.name == 'create_finance_expense'),
        isTrue,
      );

      final harness = _Phase4Harness();
      final bridge = harness.buildBridge();
      final initialTxCount = harness.transactions.length;

      // Frase exata do teste físico no Chat Individual:
      // "Registre uma despesa de R$ 50 com alimentação"
      final exactDispatch = await harness.dispatcher.processUserRequest(
        rawMessage: 'Registre uma despesa de R\$ 50 com alimentação',
        bridge: bridge,
        threadKind: OurAiThreadKind.individual,
      );
      expect(exactDispatch.handled, isTrue);
      expect(exactDispatch.needsClarification, isFalse);
      expect(exactDispatch.usedToolName, 'create_finance_expense');
      expect(exactDispatch.pendingAction, isNotNull);
      expect(exactDispatch.pendingAction!.toolName, 'create_finance_expense');
      expect(exactDispatch.pendingAction!.verifyDigest(), isTrue);
      expect(exactDispatch.pendingAction!.parameters['amount'], 50.0);
      expect(
        exactDispatch.pendingAction!.parameters['categoryName'],
        'Alimentação',
      );
      expect(exactDispatch.pendingAction!.parameters['isIncome'], isFalse);
      expect(exactDispatch.pendingAction!.parameters['visibility'], 'private');
      expect(
        exactDispatch.pendingAction!.parameters['splitMode'],
        'single_responsible',
      );
      expect(
        exactDispatch.pendingAction!.details.any(
          (d) => d.label == 'Valor' && d.value.contains('50,00'),
        ),
        isTrue,
      );
      expect(
        exactDispatch.pendingAction!.details.any(
          (d) => d.label == 'Categoria' && d.value == 'Alimentação',
        ),
        isTrue,
      );
      expect(
        exactDispatch.pendingAction!.details.any(
          (d) => d.label == 'Data' && d.value == '11/11/2026',
        ),
        isTrue,
      );
      // Não pode ter gravado antes da confirmação explícita
      expect(harness.transactions.length, initialTxCount);

      // Cancelamento não grava nada
      final previewCancelMsg = await harness.savePreviewAsMessage(
        action: exactDispatch.pendingAction!,
        replyText: exactDispatch.replyText,
        id: 'ai_tx_50_cancel',
      );
      final cancelRes = await harness.confirmationService.cancelPendingAction(
        message: previewCancelMsg,
        bridge: bridge,
        aiRepository: harness.aiRepo,
      );
      expect(cancelRes.accepted, isTrue);
      expect(cancelRes.status, OurAiActionStatus.cancelled);
      expect(harness.transactions.length, initialTxCount);

      // Nova prévia -> confirmação explícita grava a despesa
      final exactDispatch2 = await harness.dispatcher.processUserRequest(
        rawMessage: 'Registre uma despesa de R\$ 50 com alimentação',
        bridge: bridge,
        threadKind: OurAiThreadKind.individual,
      );
      final previewConfirmMsg = await harness.savePreviewAsMessage(
        action: exactDispatch2.pendingAction!,
        replyText: exactDispatch2.replyText,
        id: 'ai_tx_50_confirm',
      );
      final confirmRes = await harness.confirmationService.confirmPendingAction(
        message: previewConfirmMsg,
        bridge: bridge,
        aiRepository: harness.aiRepo,
        memoryService: harness.memoryService,
        activeThreadKind: OurAiThreadKind.individual,
      );
      expect(confirmRes.accepted, isTrue);
      expect(confirmRes.status, OurAiActionStatus.confirmed);
      expect(harness.transactions.length, initialTxCount + 1);
      final created = harness.transactions.last;
      expect(created.amount, 50.0);
      expect(created.categoryName, 'Alimentação');
      expect(created.isIncome, isFalse);
      expect(created.audit.visibility, VisibilityScope.privateScope);

      // Mesma frase também funciona no Chat Compartilhado (divisão 50/50 compartilhada)
      final sharedDispatch = await harness.dispatcher.processUserRequest(
        rawMessage: 'Registre uma despesa de R\$ 50 com alimentação',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(sharedDispatch.usedToolName, 'create_finance_expense');
      expect(sharedDispatch.pendingAction?.parameters['visibility'], 'shared');
      expect(
        sharedDispatch.pendingAction?.parameters['splitMode'],
        'equal_50_50',
      );

      // Campos obrigatórios ausentes solicitam apenas a informação faltante sem gravar
      final missingAmount = await harness.dispatcher.processUserRequest(
        rawMessage: 'Registre uma despesa com alimentação',
        bridge: bridge,
        threadKind: OurAiThreadKind.individual,
      );
      expect(missingAmount.handled, isTrue);
      expect(missingAmount.needsClarification, isTrue);
      expect(missingAmount.pendingAction, isNull);
      expect(missingAmount.replyText.toLowerCase(), contains('valor'));

      final missingDesc = await harness.dispatcher.processUserRequest(
        rawMessage: 'Registre uma despesa de R\$ 50',
        bridge: bridge,
        threadKind: OurAiThreadKind.individual,
      );
      expect(missingDesc.handled, isTrue);
      expect(missingDesc.needsClarification, isTrue);
      expect(missingDesc.pendingAction, isNull);
      expect(missingDesc.replyText.toLowerCase(), contains('categoria'));
    },
  );

  test(
    '8. SimulatedOurAiGatewayRepository encaminha para dispatcher local e respostas nunca expõem UID/IDs internos',
    () async {
      final harness = _Phase4Harness();
      final bridge = harness.buildBridge();
      final simGateway = SimulatedOurAiGatewayRepository(
        toolDispatcherService: harness.dispatcher,
        workspaceBridgeProvider: () => bridge,
      );

      final ctrl = OurAiChatController(
        repository: harness.aiRepo,
        simulatedGatewayRepository: simGateway,
        toolDispatcherService: harness.dispatcher,
        actionConfirmationService: harness.confirmationService,
        workspaceBridgeProvider: () => bridge,
      );

      ctrl.syncSession(
        coupleId: _Phase4Harness.coupleId,
        viewerUid: _Phase4Harness.blueUid,
        viewerName: _Phase4Harness.blueName,
        viewerIsBlueTheme: true,
        isAuthenticated: false,
        hasCoupleSpace: true,
      );
      await Future<void>.delayed(Duration.zero);

      // Saudação inicial no chat individual NÃO deve conter UID, coupleId, ownerUid ou actorUid
      await ctrl.sendMessage('Oi');
      final greetingReply = ctrl.privateMessages.last.text;
      expect(greetingReply, contains('Bruno'));
      expect(greetingReply, isNot(contains(_Phase4Harness.blueUid)));
      expect(greetingReply, isNot(contains(_Phase4Harness.coupleId)));
      expect(greetingReply.toLowerCase(), isNot(contains('uid')));
      expect(greetingReply, isNot(contains('coupleId')));
      expect(greetingReply, isNot(contains('ownerUid')));
      expect(greetingReply, isNot(contains('actorUid')));

      // Frase de despesa no modo simulado encaminha via SimulatedOurAiGatewayRepository + gera prévia
      await ctrl.sendMessage('Registre uma despesa de R\$ 50 com alimentação');
      final previewMsg = ctrl.privateMessages.last;
      expect(previewMsg.pendingActionJson, isNotNull);
      final parsedAction =
          OurAiPendingActionModel.tryFromJsonString(previewMsg.pendingActionJson);
      expect(parsedAction, isNotNull);
      expect(parsedAction!.toolName, 'create_finance_expense');
      expect(parsedAction.parameters['amount'], 50.0);
      expect(parsedAction.parameters['categoryName'], 'Alimentação');

      // Sanitizador defensivo remove eventual (UID ...) sem corromper palavras como "cuidado" ou "contribuição"
      final sanitized = OurAiChatController.sanitizeVisibleReplyText(
        '[Simulado • Chat Individual] Olá! Estou no seu espaço privado no OUR SPACE (UID firebase_uid_12345), com cuidado na sua contribuição.',
        sensitiveIds: ['firebase_uid_12345', 'couple_secret_99'],
      );
      expect(sanitized, isNot(contains('firebase_uid_12345')));
      expect(sanitized, isNot(contains('(UID')));
      expect(sanitized, contains('cuidado'));
      expect(sanitized, contains('contribuição'));

      ctrl.dispose();
    },
  );

  testWidgets(
    '9. Widget E2E Individual: saudação sem UID + "Registre uma despesa de R\$ 50 com alimentação" exibe prévia, cancela e confirma',
    (WidgetTester tester) async {
      final controller = CoupleWorkspaceController(
        repository: InMemoryCoupleAuthRepository(),
        financeRepository: InMemoryFinanceRepository(),
        goalsRepository: InMemoryGoalsRepository(),
        planningRepository: InMemoryPlanningRepository(),
        ourAiRepository: InMemoryOurAiRepository(),
        ourAiGatewayRepository: SimulatedOurAiGatewayRepository(),
        initialShowDemoData: false,
      );

      await controller.signUp(
        displayName: 'Bruno',
        email: 'bruno.phys@ourspace.app',
        password: 'Password#123',
        partnerTheme: 'blue',
      );
      await controller.createCoupleSpace(spaceName: 'Nosso Espaço Físico');
      controller.setClockOverrideForTesting(DateTime(2026, 11, 11, 14, 0));

      await tester.pumpWidget(OurSpaceApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OUR AI'));
      await tester.pumpAndSettle();

      // 1) Saudação inicial no Chat Individual sem expor UID
      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        'Oi',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      final initialAiReply = controller.ourAiController.privateMessages.last.text;
      expect(initialAiReply, contains('Olá, Bruno'));
      expect(initialAiReply, isNot(contains(controller.activeViewer.uid)));
      expect(initialAiReply.toLowerCase(), isNot(contains('uid')));

      // 2) Envia frase exata do teste físico no Chat Individual
      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        'Registre uma despesa de R\$ 50 com alimentação',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      // Nenhuma gravação antes da confirmação
      expect(controller.visibleDetailedTransactions, isEmpty);
      expect(find.text('Prévia: Nova Despesa'), findsOneWidget);
      expect(find.text('Aguardando confirmação'), findsOneWidget);
      expect(find.text('R\$ 50,00'), findsWidgets);
      expect(find.text('Alimentação'), findsWidgets);
      expect(find.text('Confirmar'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);

      // 3) Testa cancelamento sem gravar
      await tester.ensureVisible(find.text('Cancelar'));
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Cancelada'), findsOneWidget);
      expect(controller.visibleDetailedTransactions, isEmpty);

      // Aguarda o SnackBar flutuante fechar antes da próxima interação na barra inferior
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 4) Envia novamente e confirma a despesa
      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        'Registre uma despesa de R\$ 50 com alimentação',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Confirmar').last);
      await tester.tap(find.text('Confirmar').last);
      await tester.pumpAndSettle();

      expect(find.text('Confirmada e salva'), findsOneWidget);
      expect(controller.visibleDetailedTransactions, hasLength(1));
      final savedTx = controller.visibleDetailedTransactions.first;
      expect(savedTx.amount, 50.0);
      expect(savedTx.categoryName, 'Alimentação');
      expect(savedTx.isIncome, isFalse);

      // Verifica reflexo imediato na aba Finanças
      await tester.tap(find.text('Finanças').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('50,00'), findsWidgets);

      controller.dispose();
    },
  );
}
