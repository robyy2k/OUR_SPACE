import '../../../../core/models/visibility_scope.dart';
import '../../../couple_experience/data/models/couple_activity_model.dart';
import '../../../couple_experience/data/models/couple_memory_model.dart';
import '../../../couple_experience/data/models/daily_question_model.dart';
import '../../../couple_experience/data/models/partner_guide_model.dart';
import '../../../couple_experience/data/models/shared_list_model.dart';
import '../../../couple_experience/data/models/special_date_model.dart';
import '../../../couple_experience/data/models/wishlist_model.dart';
import '../../../finance/data/models/finance_budget_model.dart';
import '../../../finance/data/models/finance_category_model.dart';
import '../../../finance/data/models/finance_transaction_model.dart';
import '../../../goals/data/models/detailed_goal_model.dart';
import '../../../goals/data/models/goal_category_model.dart';
import '../../../planning/data/models/encounter_evaluation_model.dart';
import '../../../planning/data/models/planning_event_model.dart';
import '../../../planning/data/models/planning_task_model.dart';
import '../../../planning/data/models/trip_plan_model.dart';
import '../../../planning/data/models/work_shift_model.dart';
import '../../../planning/data/services/couple_routine_status_service.dart';
import '../../../planning/data/services/schedule_comparison_service.dart';
import '../../../planning/data/services/schedule_interpretation_service.dart';

/// Ponte desacoplada entre a OUR AI (Fase 4) e os repositórios/serviços
/// reais do OUR SPACE (Início, Finanças, Metas e Planejamento).
///
/// Reutiliza os fluxos e validações existentes sem duplicar regras de negócio.
class OurAiWorkspaceBridge {
  const OurAiWorkspaceBridge({
    required this.coupleId,
    required this.coupleName,
    required this.viewerUid,
    required this.viewerName,
    required this.viewerIsBlueTheme,
    required this.partnerUid,
    required this.partnerName,
    required this.bluePartnerUid,
    required this.bluePartnerName,
    required this.pinkPartnerUid,
    required this.pinkPartnerName,
    required this.now,
    required this.selectedFinanceMonthKey,
    required this.visibleTransactions,
    required this.budgetForMonth,
    required this.financeCategories,
    required this.visibleGoals,
    required this.goalCategories,
    required this.visibleEvents,
    required this.visibleTasks,
    required this.visibleTaskLists,
    required this.visibleWorkShifts,
    required this.visibleTrips,
    required this.encounterEvaluations,
    required this.routineStatusSnapshot,
    required this.availabilityForMonth,
    required this.compareAvailabilityDay,
    required this.interpretDayOffTextFn,
    required this.createTransactionFn,
    required this.updateTransactionFn,
    required this.deleteTransactionFn,
    required this.createGoalFn,
    required this.updateGoalFn,
    required this.addGoalContributionFn,
    required this.createEventFn,
    required this.updateEventFn,
    required this.createTaskFn,
    required this.upsertTaskListFn,
    required this.saveMemberDayOffsForMonthFn,
    required this.upsertTripPlanFn,
    this.coupleSharedLists = const [],
    this.coupleWishlistItems = const [],
    this.wishlistReservationStateFn,
    this.createSharedListFn,
    this.addSharedListItemFn,
    this.toggleSharedListItemFn,
    this.createWishlistItemFn,
    this.coupleMemoriesFn,
    this.relationshipTimelineFn,
    this.createCoupleMemoryFn,
    this.deleteCoupleMemoryFn,
    this.coupleActivitiesFn,
    this.favoriteSuggestionIdsFn,
    this.createCoupleActivityFn,
    this.updateCoupleActivityStatusFn,
    this.toggleFavoriteDateSuggestionFn,
    this.planCoupleActivityOnDateFn,
    this.specialDatesFn,
    this.daysTogetherSummaryFn,
    this.partnerSharedGuideFn,
    this.recentCoupleChatSnippetsFn,
    this.dailyQuestionStatusFn,
  });

  final String coupleId;
  final String coupleName;
  final String viewerUid;
  final String viewerName;
  final bool viewerIsBlueTheme;
  final String partnerUid;
  final String partnerName;
  final String bluePartnerUid;
  final String bluePartnerName;
  final String pinkPartnerUid;
  final String pinkPartnerName;
  final DateTime now;
  final String selectedFinanceMonthKey;

  final List<FinanceTransactionModel> visibleTransactions;
  final FinanceBudgetModel? Function(String monthKey) budgetForMonth;
  final List<FinanceCategoryModel> financeCategories;

  final List<DetailedGoalModel> visibleGoals;
  final List<GoalCategoryModel> goalCategories;

  final List<DetailedPlanningEventModel> visibleEvents;
  final List<DetailedTaskModel> visibleTasks;
  final List<SharedTaskListModel> visibleTaskLists;
  final List<WorkShiftModel> visibleWorkShifts;
  final List<TripPlanModel> visibleTrips;
  final List<EncounterEvaluationSummary> encounterEvaluations;
  final CoupleRoutineStatusSnapshot routineStatusSnapshot;

  final CoupleAvailabilityReport Function(DateTime month) availabilityForMonth;
  final DayComparisonSlot Function(DateTime day) compareAvailabilityDay;
  final ScheduleInterpretationResult Function({
    required String text,
    required String memberUid,
    int? referenceMonth,
    int? referenceYear,
    bool explicitlyConfirmedMonthYear,
  }) interpretDayOffTextFn;

  final Future<FinanceTransactionModel> Function({
    required String title,
    required double amount,
    required bool isIncome,
    required String categoryName,
    required VisibilityScope visibility,
    DateTime? transactionDate,
    String? responsibleUid,
    String notes,
    String incomeSource,
    String paymentMethod,
    DateTime? dueDate,
    ExpenseSplitBreakdown? split,
  }) createTransactionFn;

  final Future<FinanceTransactionModel> Function(
    FinanceTransactionModel updated,
  ) updateTransactionFn;

  final Future<void> Function(
    FinanceTransactionModel transaction,
  ) deleteTransactionFn;

  final Future<DetailedGoalModel> Function({
    required String title,
    required String description,
    required String coverImageKey,
    required String categoryName,
    required double targetAmount,
    double initialSavedAmount,
    DateTime? startDate,
    DateTime? endDate,
    String? responsibleUid,
    required bool isSharedType,
    required VisibilityScope visibility,
    String? colorHex,
  }) createGoalFn;

  final Future<DetailedGoalModel> Function(
    DetailedGoalModel updated,
  ) updateGoalFn;

  final Future<DetailedGoalModel> Function({
    required String goalId,
    required double amount,
    required bool isWithdrawal,
    String description,
    DateTime? operationDate,
    String? authorUid,
  }) addGoalContributionFn;

  final Future<DetailedPlanningEventModel> Function({
    required String title,
    String description,
    required DateTime eventDate,
    required int startTimeMinutes,
    required int endTimeMinutes,
    String location,
    required String category,
    String? responsibleUid,
    List<String>? participantUids,
    int? reminderMinutesBefore,
    EventRecurrenceType recurrence,
    int customIntervalDays,
    required VisibilityScope visibility,
  }) createEventFn;

  final Future<void> Function({
    required DetailedPlanningEventModel updatedEvent,
    RecurringEditScope editScope,
    String? occurrenceDateKey,
  }) updateEventFn;

  final Future<DetailedTaskModel> Function({
    required String title,
    String description,
    String? assignedToUid,
    DateTime? dueDate,
    TaskPriority priority,
    String category,
    String? listId,
    String? listName,
    VisibilityScope visibility,
  }) createTaskFn;

  final Future<SharedTaskListModel> Function({
    String? id,
    required String name,
    String description,
    String colorHex,
    VisibilityScope visibility,
  }) upsertTaskListFn;

  final Future<List<WorkShiftModel>> Function({
    required String memberUid,
    required DateTime month,
    required Set<String> selectedDateKeys,
    String sourceType,
    VisibilityScope visibility,
    bool notifyPartner,
  }) saveMemberDayOffsForMonthFn;

  final Future<TripPlanModel> Function({
    String? id,
    required String name,
    required String destination,
    required DateTime departureDate,
    required DateTime returnDate,
    required double plannedBudget,
    String notes,
    List<TripChecklistItem> checklist,
    List<String> linkedTaskIds,
    List<String> linkedEventIds,
    VisibilityScope visibility,
  }) upsertTripPlanFn;

  // Etapa 3 — Listas Compartilhadas & Wishlist com Reserva Secreta
  final List<SharedListModel> coupleSharedLists;
  final List<WishlistItemModel> coupleWishlistItems;
  final WishlistReservationDisplayState Function({
    required WishlistItemModel wish,
    required bool forSharedContext,
  })? wishlistReservationStateFn;
  final Future<SharedListModel> Function({
    required String title,
    String description,
    SharedListCategory category,
  })? createSharedListFn;
  final Future<SharedListItemModel> Function({
    required String listId,
    required String title,
    String quantity,
    String notes,
  })? addSharedListItemFn;
  final Future<SharedListItemModel> Function({
    required String listId,
    required String itemId,
  })? toggleSharedListItemFn;
  final Future<WishlistItemModel> Function({
    required String title,
    String description,
    WishlistCategory category,
    WishlistPriority priority,
    double? estimatedPrice,
    String externalLink,
    bool isSharedWish,
  })? createWishlistItemFn;

  // Etapa 4 — Memórias do Casal & Linha do Tempo
  final List<CoupleMemoryModel> Function({
    CoupleMemoryCategory? category,
    bool onlyFavorites,
    String query,
    String? yearMonthKey,
    required bool forSharedContext,
  })? coupleMemoriesFn;
  final List<RelationshipTimelineEntry> Function({
    bool newestFirst,
    required bool forSharedContext,
  })? relationshipTimelineFn;
  final Future<CoupleMemoryModel> Function({
    required String title,
    String description,
    required DateTime eventDate,
    CoupleMemoryCategory category,
    String location,
    bool isFavorite,
    String? linkedSpecialDateId,
    required VisibilityScope visibility,
  })? createCoupleMemoryFn;
  final Future<void> Function(String memoryId)? deleteCoupleMemoryFn;

  // Etapa 5 — Experiências, Atividades & Sugestões de Encontros
  final List<CoupleActivityModel> Function({
    CoupleActivityCategory? category,
    CoupleActivityStatus? status,
    String query,
    required bool forSharedContext,
  })? coupleActivitiesFn;
  final Set<String> Function()? favoriteSuggestionIdsFn;
  final Future<CoupleActivityModel> Function({
    required String title,
    String description,
    CoupleActivityCategory category,
    int estimatedDurationMinutes,
    double? estimatedCost,
    String location,
    CoupleActivityPriority priority,
    CoupleActivityStatus status,
    required VisibilityScope visibility,
  })? createCoupleActivityFn;
  final Future<CoupleActivityModel> Function({
    required String activityId,
    required CoupleActivityStatus status,
  })? updateCoupleActivityStatusFn;
  final Future<bool> Function(String suggestionId)?
      toggleFavoriteDateSuggestionFn;
  final Future<CoupleActivityModel> Function({
    required String activityId,
    required DateTime date,
    int startHour,
  })? planCoupleActivityOnDateFn;

  // Etapa 7 — Contexto Unificado sob demanda (com permissões estritas)
  final List<SpecialDateModel> Function({required bool forSharedContext})?
      specialDatesFn;
  final RelationshipMilestoneSummary? Function()? daysTogetherSummaryFn;
  final PartnerSharedGuideModel? Function()? partnerSharedGuideFn;
  final List<String> Function()? recentCoupleChatSnippetsFn;
  final DailyQuestionViewSnapshot Function({String? dateKey})?
      dailyQuestionStatusFn;

  bool get hasLinkedPartner =>
      partnerUid.isNotEmpty && !partnerUid.startsWith('pending_');

  bool isMemberUid(String uid) =>
      uid == bluePartnerUid || uid == pinkPartnerUid || uid == viewerUid;

  String resolveMemberName(String uid) {
    if (uid == viewerUid) return viewerName;
    if (uid == bluePartnerUid) return bluePartnerName;
    if (uid == pinkPartnerUid) return pinkPartnerName;
    if (uid == partnerUid) return partnerName;
    return 'Integrante';
  }
}
