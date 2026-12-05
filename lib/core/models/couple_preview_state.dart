import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../features/auth_and_profile/data/models/couple_invitation_model.dart';
import '../../features/auth_and_profile/data/models/couple_space_model.dart';
import '../../features/auth_and_profile/data/models/user_profile_model.dart';
import '../../features/auth_and_profile/data/repositories/couple_auth_repository.dart';
import '../../features/communication/data/models/in_app_notification_model.dart';
import '../../features/communication/presentation/controllers/communication_controller.dart';
import '../../features/couple_experience/data/models/couple_activity_model.dart';
import '../../features/couple_experience/data/models/couple_house_model.dart';
import '../../features/couple_experience/data/models/couple_memory_model.dart';
import '../../features/couple_experience/data/models/shared_list_model.dart';
import '../../features/couple_experience/data/models/wishlist_model.dart';
import '../../features/couple_experience/presentation/controllers/couple_experience_controller.dart';
import '../../features/finance/data/models/finance_budget_model.dart';
import '../../features/finance/data/models/finance_category_model.dart';
import '../../features/finance/data/models/finance_summary_model.dart';
import '../../features/finance/data/models/finance_transaction_model.dart';
import '../../features/finance/data/repositories/finance_repository.dart';
import '../../features/finance/data/services/finance_calculator_service.dart';
import '../../features/goals/data/models/detailed_goal_model.dart';
import '../../features/goals/data/models/goal_category_model.dart';
import '../../features/goals/data/models/goal_contribution_model.dart';
import '../../features/goals/data/repositories/goals_repository.dart';
import '../../features/goals/data/services/goals_calculator_service.dart';
import '../../features/our_ai/data/repositories/our_ai_gateway_repository.dart';
import '../../features/our_ai/data/repositories/our_ai_repository.dart';
import '../../features/our_ai/data/services/our_ai_attachment_processor_service.dart';
import '../../features/our_ai/data/services/our_ai_workspace_bridge.dart';
import '../../features/our_ai/presentation/controllers/our_ai_chat_controller.dart';
import '../../features/planning/data/models/day_off_history_model.dart';
import '../../features/planning/data/models/encounter_evaluation_model.dart';
import '../../features/planning/data/models/planning_event_model.dart';
import '../../features/planning/data/models/planning_task_model.dart';
import '../../features/planning/data/models/trip_plan_model.dart';
import '../../features/planning/data/models/work_shift_model.dart';
import '../../features/planning/data/repositories/planning_repository.dart';
import '../../features/planning/data/services/couple_routine_status_service.dart';
import '../../features/planning/data/services/encounter_theme_service.dart';
import '../../features/planning/data/services/planning_notification_service.dart';
import '../../features/planning/data/services/push_notification_coordinator.dart';
import '../../features/planning/data/services/schedule_comparison_service.dart';
import '../../features/planning/data/services/schedule_interpretation_service.dart';
import '../../features/planning/data/services/schedule_ocr_service.dart';
import '../services/firebase_bootstrap_service.dart';
import '../services/linux_rest_domain_repositories.dart';
import '../utils/platform_runtime.dart';
import '../../features/auth_and_profile/data/repositories/linux_rest_couple_auth_repository.dart';
import 'audited_record.dart';
import 'visibility_scope.dart';

/// Modos de visualização do calendário compartilhado (Seção 2).
enum CalendarViewMode {
  monthly,
  weekly,
  daily,
  upcomingList;

  String get label {
    switch (this) {
      case CalendarViewMode.monthly:
        return 'Mensal';
      case CalendarViewMode.weekly:
        return 'Semanal';
      case CalendarViewMode.daily:
        return 'Diária';
      case CalendarViewMode.upcomingList:
        return 'Lista';
    }
  }
}

/// Representa um dos dois membros do casal no OUR SPACE.
class PartnerProfile {
  const PartnerProfile({
    required this.uid,
    required this.displayName,
    required this.roleLabel,
    required this.initials,
    required this.isBlueTheme,
    this.avatarBase64,
    this.characterConfig,
  });

  final String uid;
  final String displayName;
  final String roleLabel;
  final String initials;
  final bool isBlueTheme;
  final String? avatarBase64;
  final CharacterConfig? characterConfig;
}

/// Item financeiro de resumo compatível com o Dashboard e módulos gerais.
class FinanceEntryItem {
  const FinanceEntryItem({
    required this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.isIncome,
    required this.dateLabel,
    required this.audit,
  });

  final String id;
  final String title;
  final String category;
  final double amount;
  final bool isIncome;
  final String dateLabel;
  final AuditMetadata audit;
}

/// Meta individual ou conjunta com auditoria obrigatória.
class GoalItem {
  const GoalItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.currentAmount,
    required this.targetAmount,
    required this.deadlineLabel,
    required this.audit,
  });

  final String id;
  final String title;
  final String subtitle;
  final double currentAmount;
  final double targetAmount;
  final String deadlineLabel;
  final AuditMetadata audit;

  double get progress =>
      targetAmount <= 0 ? 0 : (currentAmount / targetAmount).clamp(0.0, 1.0);
}

/// Compromisso ou evento do planejamento do casal.
class PlanningEventItem {
  const PlanningEventItem({
    required this.id,
    required this.title,
    required this.dateTimeLabel,
    required this.locationOrNote,
    required this.typeLabel,
    required this.audit,
  });

  final String id;
  final String title;
  final String dateTimeLabel;
  final String locationOrNote;
  final String typeLabel;
  final AuditMetadata audit;
}

/// Registro no histórico auditável de atividades recentes.
class ActivityLogItem {
  const ActivityLogItem({
    required this.id,
    required this.actionTitle,
    required this.moduleName,
    required this.timeAgoLabel,
    required this.audit,
  });

  final String id;
  final String actionTitle;
  final String moduleName;
  final String timeAgoLabel;
  final AuditMetadata audit;
}

/// Controlador central do OUR SPACE (Etapas 1, 2 e 3):
/// - Gerencia autenticação, espaço do casal, convites e sincronização em tempo real.
/// - Gerencia o Módulo Financeiro Completo (Etapa 2).
/// - Gerencia o Sistema Completo de Metas (Etapa 3: criação, aportes, retiradas,
///   histórico por integrante, categorias, estados visuais, arquivamento e filtros).
class CoupleWorkspaceController extends ChangeNotifier {
  CoupleWorkspaceController({
    CoupleAuthRepository? repository,
    FinanceRepository? financeRepository,
    GoalsRepository? goalsRepository,
    PlanningRepository? planningRepository,
    OurAiRepository? ourAiRepository,
    OurAiGatewayRepository? ourAiGatewayRepository,
    OurAiGatewayRepository? ourAiSimulatedGatewayRepository,
    this.ourAiAttachmentProcessorService,
    ScheduleOcrService? ocrService,
    bool initialShowDemoData = true,
  })  : _repository = repository ??
            (isLinuxDesktopRuntime
                ? LinuxRestCoupleAuthRepository()
                : (FirebaseBootstrapService.isInitialized
                    ? FirebaseCoupleAuthRepository()
                    : InMemoryCoupleAuthRepository())),
        _financeRepository = financeRepository ??
            (isLinuxDesktopRuntime && repository == null
                ? LinuxRestFinanceRepository()
                : (FirebaseBootstrapService.isInitialized && repository == null
                    ? FirebaseFinanceRepository()
                    : InMemoryFinanceRepository())),
        _goalsRepository = goalsRepository ??
            (isLinuxDesktopRuntime && repository == null
                ? LinuxRestGoalsRepository()
                : (FirebaseBootstrapService.isInitialized && repository == null
                    ? FirebaseGoalsRepository()
                    : InMemoryGoalsRepository())),
        _planningRepository = planningRepository ??
            (isLinuxDesktopRuntime && repository == null
                ? LinuxRestPlanningRepository()
                : (FirebaseBootstrapService.isInitialized && repository == null
                    ? FirebasePlanningRepository()
                    : InMemoryPlanningRepository())),
        _ourAiRepository = ourAiRepository ??
            (FirebaseBootstrapService.isInitialized && repository == null
                ? FirebaseOurAiRepository()
                : InMemoryOurAiRepository()),
        _ourAiAuthenticatedGateway = ourAiGatewayRepository,
        _ourAiSimulatedGateway = ourAiSimulatedGatewayRepository,
        _ocrService = ocrService ?? ScheduleOcrService(),
        _showDemoData = (FirebaseBootstrapService.isInitialized || isLinuxDesktopRuntime)
            ? false
            : initialShowDemoData,
        _selectedFinanceMonthKey =
            FinanceCalculatorService.formatMonthKey(DateTime.now()),
        _selectedPlanningMonth = DateTime(
          DateTime.now().year,
          DateTime.now().month,
          1,
        ),
        _selectedPlanningDate = DateTime(
          DateTime.now().year,
          DateTime.now().month,
          DateTime.now().day,
        ) {
    _initDemonstrativeData();
    _bindAuthStream();
    _syncOurAiSession();
    _startRoutineClockTimer();
  }

  final CoupleAuthRepository _repository;
  CoupleAuthRepository get repository => _repository;

  final FinanceRepository _financeRepository;
  FinanceRepository get financeRepository => _financeRepository;

  final GoalsRepository _goalsRepository;
  GoalsRepository get goalsRepository => _goalsRepository;

  final PlanningRepository _planningRepository;
  PlanningRepository get planningRepository => _planningRepository;

  final OurAiRepository _ourAiRepository;
  OurAiRepository get ourAiRepository => _ourAiRepository;

  late final CoupleExperienceController coupleExperienceController =
      CoupleExperienceController()
        ..onRelationshipStartDateChanged = _handleRelationshipStartDateChanged
        ..onDailyQuestionAnswered = _handleDailyQuestionAnswered
        ..onPulseTouchReceived = (touch) {
          unawaited(_notificationService.triggerPulseVibration(touch.type));
          final String title;
          final String body;
          switch (touch.type) {
            case 'sos':
              title = '🆘 SOS Saudade';
              body = '${touch.fromName} mandou um SOS Saudade!';
              break;
            case 'triple_kiss':
              title = '💋 Beijo Triplo';
              body = '${touch.fromName} enviou um Beijo Triplo!';
              break;
            default:
              title = '💓 Pensando em você';
              body =
                  '${touch.fromName} enviou um toque: Pensando em você agora';
              break;
          }
          unawaited(
            _notificationService.showLocalNotification(
              preferences: _notificationPreferences,
              uniqueKey: 'pulse_${touch.id}',
              title: title,
              body: body,
              channelId: PlanningNotificationService.chatChannelId,
            ),
          );
        };

  void _handleRelationshipStartDateChanged(String? startDateIso) {
    if (_coupleSpace != null &&
        _coupleSpace!.relationshipStartDate != startDateIso) {
      _coupleSpace = _coupleSpace!.copyWith(
        relationshipStartDate: startDateIso,
        clearRelationshipStartDate: startDateIso == null,
      );
    }
    notifyListeners();
  }

  void _handleDailyQuestionAnswered(
    dynamic session,
    String actorUid,
    String actorName,
  ) {
    final partnerUid = companionViewer.uid;
    if (partnerUid.isEmpty || partnerUid == actorUid) return;
    final dateKey = (session as dynamic).dateKey as String? ?? 'hoje';
    // SIGILO ESTRITO: nunca inclui o texto da resposta na notificação antes da revelação mútua.
    unawaited(
      communicationController.emitNotification(
        recipientUid: partnerUid,
        actorUid: actorUid,
        actorName: actorName,
        type: InAppNotificationType.dailyQuestionAnswered,
        title: 'Pergunta Diária do Casal',
        body:
            '$actorName respondeu à Pergunta Diária! Responda também para revelar.',
        dedupKey: 'daily_q_${dateKey}_$actorUid',
        targetRoute: NotificationTargetRoute.dailyQuestion,
        targetRecordId: dateKey,
      ),
    );
  }

  String? _pendingNotificationRoute;
  String? consumePendingNotificationRoute() {
    final route = _pendingNotificationRoute;
    _pendingNotificationRoute = null;
    return route;
  }

  void handleNotificationRoute(String rawRoute) {
    final route = NotificationTargetRoute.fromString(rawRoute);
    switch (route) {
      case NotificationTargetRoute.goals:
        setTabIndex(2);
        break;
      case NotificationTargetRoute.planning:
        setTabIndex(3);
        break;
      case NotificationTargetRoute.ourAi:
        setTabIndex(4);
        break;
      case NotificationTargetRoute.coupleChat:
      case NotificationTargetRoute.memories:
      case NotificationTargetRoute.experiences:
      case NotificationTargetRoute.specialDates:
      case NotificationTargetRoute.dailyQuestion:
        _pendingNotificationRoute = route.firestoreValue;
        setTabIndex(0);
        break;
    }
  }

  late final CommunicationController communicationController =
      CommunicationController(localNotificationService: _notificationService);

  /// Retorna o perfil do outro integrante do casal em relação ao `activeViewer`.
  PartnerProfile get companionViewer => otherPartnerProfile;

  final OurAiGatewayRepository? _ourAiAuthenticatedGateway;
  final OurAiGatewayRepository? _ourAiSimulatedGateway;
  final OurAiAttachmentProcessorService? ourAiAttachmentProcessorService;

  late final OurAiChatController ourAiController = OurAiChatController(
    repository: _ourAiRepository,
    authenticatedGatewayRepository: _ourAiAuthenticatedGateway,
    simulatedGatewayRepository: _ourAiSimulatedGateway,
    attachmentProcessorService: ourAiAttachmentProcessorService,
    workspaceContextProvider: _buildOurAiWorkspaceContextData,
    workspaceBridgeProvider: _buildOurAiWorkspaceBridge,
  );

  final ScheduleOcrService _ocrService;
  ScheduleOcrService get ocrService => _ocrService;

  late final ScheduleInterpretationService _scheduleInterpretationService =
      ScheduleInterpretationService(ocrService: _ocrService);
  ScheduleInterpretationService get scheduleInterpretationService =>
      _scheduleInterpretationService;

  final ScheduleComparisonService _scheduleComparisonService =
      const ScheduleComparisonService();
  ScheduleComparisonService get scheduleComparisonService =>
      _scheduleComparisonService;

  final CoupleRoutineStatusService _routineStatusService =
      const CoupleRoutineStatusService();
  CoupleRoutineStatusService get routineStatusService => _routineStatusService;

  final EncounterThemeService _encounterThemeService =
      const EncounterThemeService();
  EncounterThemeService get encounterThemeService => _encounterThemeService;

  final PlanningNotificationService _notificationService =
      PlanningNotificationService();
  PlanningNotificationService get notificationService => _notificationService;

  late final PushNotificationCoordinator _pushCoordinator =
      PushNotificationCoordinator(
    localNotificationService: _notificationService,
  );
  PushNotificationCoordinator get pushCoordinator => _pushCoordinator;
  PlanningNotificationService get planningNotificationService =>
      _notificationService;

  DateTime? _clockOverride;
  Timer? _routineClockTimer;

  DateTime get currentLocalTime => (_clockOverride ?? DateTime.now()).toLocal();

  void setClockOverrideForTesting(DateTime? fixedNow) {
    _clockOverride = fixedNow?.toLocal();
    _reconcileEndedEncountersIfNeeded();
    notifyListeners();
  }

  void _startRoutineClockTimer() {
    _routineClockTimer?.cancel();
    _routineClockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _reconcileEndedEncountersIfNeeded();
      notifyListeners();
    });
  }

  static const PartnerProfile partnerA = PartnerProfile(
    uid: 'uid_perfil_azul',
    displayName: 'Perfil Azul',
    roleLabel: 'Membro 01 • Identidade Azul',
    initials: 'PA',
    isBlueTheme: true,
  );

  static const PartnerProfile partnerB = PartnerProfile(
    uid: 'uid_perfil_rosa',
    displayName: 'Perfil Rosa',
    roleLabel: 'Membro 02 • Identidade Rosa',
    initials: 'PR',
    isBlueTheme: false,
  );

  int _currentTabIndex = 0;
  int get currentTabIndex => _currentTabIndex;

  bool _showDemoData;
  bool get showDemoData => !isAuthenticated && _showDemoData;

  PartnerProfile _activeViewer = partnerA;
  PartnerProfile get activeViewer {
    if (isAuthenticated && _currentUser != null) {
      return PartnerProfile(
        uid: _currentUser!.uid,
        displayName: _currentUser!.displayName,
        roleLabel: _currentUser!.isBlueTheme
            ? 'Conta Autenticada • Azul'
            : 'Conta Autenticada • Rosa',
        initials: _currentUser!.initials,
        isBlueTheme: _currentUser!.isBlueTheme,
        avatarBase64: _currentUser!.avatarBase64,
      );
    }
    return _activeViewer;
  }

  UserProfileModel? _currentUser;
  UserProfileModel? get currentUser => _currentUser;
  UserProfileModel? _partnerUserProfile;
  UserProfileModel? get partnerUserProfile => _partnerUserProfile;
  bool get isAuthenticated => _currentUser != null;

  CoupleSpaceModel? _coupleSpace;
  CoupleSpaceModel? get coupleSpace => _coupleSpace;
  bool get hasCoupleSpace => _coupleSpace != null;

  List<CoupleMemberModel> _coupleMembers = const [];
  List<CoupleMemberModel> get coupleMembers => _coupleMembers;

  CoupleInvitationModel? _activeInvitation;
  CoupleInvitationModel? get activeInvitation => _activeInvitation;

  bool _isBusy = false;
  bool get isBusy => _isBusy;

  bool _isOffline = false;
  bool get isOffline => _isOffline;

  String? _lastErrorMessage;
  String? get lastErrorMessage => _lastErrorMessage;

  String _selectedFinanceMonthKey;
  String get selectedFinanceMonthKey => _selectedFinanceMonthKey;

  // Estado e filtros da Etapa 4 (Planejamento Completo do Casal)
  int _planningSubTabIndex = 0;
  int get planningSubTabIndex => _planningSubTabIndex;

  CalendarViewMode _calendarViewMode = CalendarViewMode.monthly;
  CalendarViewMode get calendarViewMode => _calendarViewMode;

  DateTime _selectedPlanningMonth;
  DateTime get selectedPlanningMonth => _selectedPlanningMonth;

  DateTime _selectedPlanningDate;
  DateTime get selectedPlanningDate => _selectedPlanningDate;

  String? _eventPartnerFilterUid;
  String? get eventPartnerFilterUid => _eventPartnerFilterUid;

  String? _eventCategoryFilter;
  String? get eventCategoryFilter => _eventCategoryFilter;

  String _eventScopeFilter = 'all'; // 'all' | 'shared' | 'individual'
  String get eventScopeFilter => _eventScopeFilter;

  String? _taskResponsibleFilterUid;
  String? get taskResponsibleFilterUid => _taskResponsibleFilterUid;

  TaskWorkflowStatus? _taskStatusFilter;
  TaskWorkflowStatus? get taskStatusFilter => _taskStatusFilter;

  String _taskDeadlineFilter = 'all'; // 'all' | 'overdue' | 'dueSoon'
  String get taskDeadlineFilter => _taskDeadlineFilter;

  String? _selectedTaskListIdFilter;
  String? get selectedTaskListIdFilter => _selectedTaskListIdFilter;

  PlanningNotificationPreferences _notificationPreferences =
      const PlanningNotificationPreferences();
  PlanningNotificationPreferences get notificationPreferences =>
      _notificationPreferences;

  List<FinanceTransactionModel> _liveDetailedTransactions = const [];
  List<FinanceCategoryModel> _liveCategories = const [];
  Map<String, FinanceBudgetModel> _liveBudgets = const {};

  List<DetailedGoalModel> _liveDetailedGoals = const [];
  List<GoalCategoryModel> _liveGoalCategories = const [];
  List<GoalItem> _liveGoals = const [];
  List<PlanningEventItem> _liveEvents = const [];
  List<ActivityLogItem> _liveActivities = const [];

  List<DetailedPlanningEventModel> _liveDetailedPlanningEvents = const [];
  List<DetailedTaskModel> _liveDetailedTasks = const [];
  List<SharedTaskListModel> _liveTaskLists = const [];
  List<WorkShiftModel> _liveWorkShifts = const [];
  List<DayOffChangeHistoryEntry> _liveDayOffHistory = const [];
  List<EncounterEvaluationRequestModel> _liveEvaluationRequests = const [];
  List<EncounterPartnerEvaluationModel> _liveEvaluationResponses = const [];
  List<TripPlanModel> _liveTripPlans = const [];

  late final List<FinanceTransactionModel> _demoDetailedTransactions;
  late final List<FinanceCategoryModel> _demoCategories;
  late final Map<String, FinanceBudgetModel> _demoBudgets;
  late final List<DetailedGoalModel> _demoDetailedGoals;
  late final List<GoalCategoryModel> _demoGoalCategories;
  late final List<PlanningEventItem> _demoEvents;
  late final List<ActivityLogItem> _demoActivities;

  late final List<DetailedPlanningEventModel> _demoDetailedPlanningEvents;
  late final List<DetailedTaskModel> _demoDetailedTasks;
  late final List<SharedTaskListModel> _demoTaskLists;
  late final List<WorkShiftModel> _demoWorkShifts;
  final List<DayOffChangeHistoryEntry> _demoDayOffHistory = [];
  final List<EncounterEvaluationRequestModel> _demoEvaluationRequests = [];
  final List<EncounterPartnerEvaluationModel> _demoEvaluationResponses = [];
  late final List<TripPlanModel> _demoTripPlans;

  StreamSubscription<UserProfileModel?>? _authSub;
  StreamSubscription<CoupleSpaceModel?>? _coupleSub;
  StreamSubscription<List<CoupleMemberModel>>? _membersSub;
  StreamSubscription<UserProfileModel?>? _partnerUserSub;
  String? _boundPartnerUserUid;
  StreamSubscription<CoupleInvitationModel?>? _inviteSub;
  StreamSubscription<List<FinanceTransactionModel>>? _financeTxSub;
  StreamSubscription<List<FinanceCategoryModel>>? _financeCatSub;
  StreamSubscription<Map<String, FinanceBudgetModel>>? _financeBudgetSub;
  StreamSubscription<List<DetailedGoalModel>>? _detailedGoalsSub;
  StreamSubscription<List<GoalCategoryModel>>? _goalCatSub;
  StreamSubscription<List<GoalItem>>? _goalsSub;
  StreamSubscription<List<PlanningEventItem>>? _eventsSub;
  StreamSubscription<List<ActivityLogItem>>? _logsSub;

  StreamSubscription<List<DetailedPlanningEventModel>>? _planningEventsSub;
  StreamSubscription<List<DetailedTaskModel>>? _planningTasksSub;
  StreamSubscription<List<SharedTaskListModel>>? _planningTaskListsSub;
  StreamSubscription<List<WorkShiftModel>>? _planningShiftsSub;
  StreamSubscription<List<DayOffChangeHistoryEntry>>? _planningDayOffHistSub;
  StreamSubscription<List<EncounterEvaluationRequestModel>>? _planningEvalReqSub;
  StreamSubscription<List<EncounterPartnerEvaluationModel>>? _planningEvalRespSub;
  StreamSubscription<List<TripPlanModel>>? _planningTripsSub;
  final Set<String> _reconcilingEvalKeys = <String>{};
  final Set<String> _submittingEvaluationKeys = <String>{};
  final Set<String> _repairingEvalReqIds = <String>{};
  final Set<String> _unlockingEvalRespIds = <String>{};

  String? _boundCoupleId;
  String? _boundViewerUid;
  String? _boundInviteCode;
  int _txIdCounter = 1000;

  String _nextLocalId(String prefix) {
    _txIdCounter += 1;
    return '${prefix}_${DateTime.now().millisecondsSinceEpoch}_$_txIdCounter';
  }

  void _bindAuthStream() {
    _authSub = _repository.watchCurrentUserProfile().listen(
      (user) {
        _currentUser = user;
        if (user != null) {
          _showDemoData = false;
          _bindCoupleStreamsIfNeeded(user.coupleId, user.uid);
        } else {
          _cancelCoupleStreams();
        }
        _syncOurAiSession();
        notifyListeners();
      },
      onError: _handleStreamError,
    );
  }

  void _bindCoupleStreamsIfNeeded(String? coupleId, String currentUid) {
    if (coupleId == null || coupleId.isEmpty) {
      _cancelCoupleStreams();
      return;
    }
    if (_boundCoupleId == coupleId && _boundViewerUid == currentUid) return;
    _cancelCoupleStreams();
    _boundCoupleId = coupleId;
    _boundViewerUid = currentUid;

    _coupleSub = _repository.watchCoupleSpace(coupleId).listen(
      (space) {
        _coupleSpace = space;
        _bindInviteStreamIfNeeded(space?.activeInviteCode);
        _bindPartnerUserIfNeeded(_resolvePartnerUidForStreams(currentUid));
        if (space != null) {
          unawaited(
            coupleExperienceController.syncCouplePointsFromSpace(
              coupleId: space.coupleId,
              remoteSyncPoints: space.syncPoints,
              remoteAvailableSyncPoints: space.availableSyncPoints,
              pointsRebasedTo40: space.pointsRebasedTo40v132,
            ),
          );
        }
        _syncOurAiSession();
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _membersSub = _repository.watchCoupleMembers(coupleId).listen(
      (members) {
        _coupleMembers = members;
        _bindPartnerUserIfNeeded(_resolvePartnerUidForStreams(currentUid));
        _syncCoupleExperienceSession();
        _reconcileEndedEncountersIfNeeded();
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _financeTxSub = _financeRepository
        .watchTransactions(coupleId: coupleId, currentUid: currentUid)
        .listen(
      (items) {
        _liveDetailedTransactions = items;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _financeCatSub = _financeRepository
        .watchCategories(coupleId: coupleId, currentUid: currentUid)
        .listen(
      (cats) {
        _liveCategories = cats;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _financeBudgetSub = _financeRepository
        .watchBudgets(coupleId: coupleId, currentUid: currentUid)
        .listen(
      (budgets) {
        _liveBudgets = budgets;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _detailedGoalsSub = _goalsRepository
        .watchGoals(coupleId: coupleId, currentUid: currentUid)
        .listen(
      (items) {
        _liveDetailedGoals = items;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _goalCatSub = _goalsRepository
        .watchGoalCategories(coupleId: coupleId, currentUid: currentUid)
        .listen(
      (cats) {
        _liveGoalCategories = cats;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _goalsSub = _repository.watchGoals(coupleId, currentUid).listen(
      (items) {
        _liveGoals = items;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _eventsSub = _repository.watchCalendarEvents(coupleId, currentUid).listen(
      (items) {
        _liveEvents = items;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _planningEventsSub = _planningRepository
        .watchEvents(coupleId: coupleId, viewerUid: currentUid)
        .listen(
      (items) {
        _liveDetailedPlanningEvents = items;
        _reconcileEndedEncountersIfNeeded();
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _planningTasksSub = _planningRepository
        .watchTasks(coupleId: coupleId, viewerUid: currentUid)
        .listen(
      (items) {
        _liveDetailedTasks = items;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _planningTaskListsSub = _planningRepository
        .watchTaskLists(coupleId: coupleId, viewerUid: currentUid)
        .listen(
      (items) {
        _liveTaskLists = items;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _planningShiftsSub = _planningRepository
        .watchWorkShifts(coupleId: coupleId, viewerUid: currentUid)
        .listen(
      (items) {
        _liveWorkShifts = items;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _planningDayOffHistSub = _planningRepository
        .watchDayOffHistory(coupleId: coupleId, viewerUid: currentUid)
        .listen(
      (items) {
        _liveDayOffHistory = items;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _planningEvalReqSub = _planningRepository
        .watchEvaluationRequests(coupleId: coupleId, viewerUid: currentUid)
        .listen(
      (items) {
        _liveEvaluationRequests = items;
        _reconcileEndedEncountersIfNeeded();
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _planningEvalRespSub = _planningRepository
        .watchEvaluationResponses(coupleId: coupleId, viewerUid: currentUid)
        .listen(
      (items) {
        _liveEvaluationResponses = items;
        _reconcileEndedEncountersIfNeeded();
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _planningTripsSub = _planningRepository
        .watchTrips(coupleId: coupleId, viewerUid: currentUid)
        .listen(
      (items) {
        _liveTripPlans = items;
        notifyListeners();
      },
      onError: _handleStreamError,
    );

    _pushCoordinator.initializeForUser(
      uid: currentUid,
      preferencesReader: () => _notificationPreferences,
      onNotificationReceivedOrOpened: (_) {
        _reconcileEndedEncountersIfNeeded();
        notifyListeners();
      },
    );

    _logsSub = _repository.watchActivityLogs(coupleId, currentUid).listen(
      (items) {
        final previousFirstId =
            _liveActivities.isNotEmpty ? _liveActivities.first.id : null;
        _liveActivities = items;
        if (items.isNotEmpty &&
            previousFirstId != null &&
            items.first.id != previousFirstId &&
            items.first.audit.ownerUid != currentUid) {
          _notificationService.showLocalNotification(
            preferences: _notificationPreferences,
            uniqueKey: 'log_${items.first.id}',
            title: 'OUR SPACE • ${items.first.moduleName}',
            body: items.first.actionTitle,
          );
        }
        notifyListeners();
      },
      onError: _handleStreamError,
    );
  }

  void _bindInviteStreamIfNeeded(String? inviteCode) {
    if (inviteCode == _boundInviteCode) return;
    _inviteSub?.cancel();
    _boundInviteCode = inviteCode;
    if (inviteCode == null || inviteCode.isEmpty) {
      _activeInvitation = null;
      return;
    }
    _inviteSub = _repository.watchInvitation(inviteCode).listen(
      (inv) {
        _activeInvitation = inv;
        notifyListeners();
      },
      onError: _handleStreamError,
    );
  }

  String? _resolvePartnerUidForStreams(String currentUid) {
    final fromMember = _coupleMembers
        .where((m) => m.userId.trim().isNotEmpty && m.userId != currentUid)
        .map((m) => m.userId)
        .firstOrNull;
    if (fromMember != null && fromMember.isNotEmpty) return fromMember;
    return _coupleSpace?.memberUids
        .where((u) => u.trim().isNotEmpty && u != currentUid)
        .firstOrNull;
  }

  void _bindPartnerUserIfNeeded(String? partnerUid) {
    if (partnerUid == null || partnerUid.trim().isEmpty) {
      _partnerUserSub?.cancel();
      _partnerUserSub = null;
      _boundPartnerUserUid = null;
      _partnerUserProfile = null;
      return;
    }
    if (_boundPartnerUserUid == partnerUid) return;
    _partnerUserSub?.cancel();
    _boundPartnerUserUid = partnerUid;
    _partnerUserSub = _repository.watchUserProfileById(partnerUid).listen(
      (profile) {
        _partnerUserProfile = profile;
        notifyListeners();
      },
      onError: (_) {},
    );
  }

  void _cancelCoupleStreams() {
    _boundCoupleId = null;
    _boundViewerUid = null;
    _boundInviteCode = null;
    _boundPartnerUserUid = null;
    _partnerUserProfile = null;
    _coupleSub?.cancel();
    _membersSub?.cancel();
    _partnerUserSub?.cancel();
    _inviteSub?.cancel();
    _financeTxSub?.cancel();
    _financeCatSub?.cancel();
    _financeBudgetSub?.cancel();
    _detailedGoalsSub?.cancel();
    _goalCatSub?.cancel();
    _goalsSub?.cancel();
    _eventsSub?.cancel();
    _planningEventsSub?.cancel();
    _planningTasksSub?.cancel();
    _planningTaskListsSub?.cancel();
    _planningShiftsSub?.cancel();
    _planningDayOffHistSub?.cancel();
    _planningEvalReqSub?.cancel();
    _planningEvalRespSub?.cancel();
    _planningTripsSub?.cancel();
    _logsSub?.cancel();
    _coupleSpace = null;
    _coupleMembers = const [];
    _activeInvitation = null;
    _liveDetailedTransactions = const [];
    _liveCategories = const [];
    _liveBudgets = const {};
    _liveDetailedGoals = const [];
    _liveGoalCategories = const [];
    _liveGoals = const [];
    _liveEvents = const [];
    _liveDetailedPlanningEvents = const [];
    _liveDetailedTasks = const [];
    _liveTaskLists = const [];
    _liveWorkShifts = const [];
    _liveDayOffHistory = const [];
    _liveEvaluationRequests = const [];
    _liveEvaluationResponses = const [];
    _liveTripPlans = const [];
    _liveActivities = const [];
    _reconcilingEvalKeys.clear();
    _submittingEvaluationKeys.clear();
    _repairingEvalReqIds.clear();
    _unlockingEvalRespIds.clear();
  }

  void _handleStreamError(Object error) {
    final msg = error.toString();
    if (msg.contains('unavailable') || msg.contains('network')) {
      _isOffline = true;
    }
    _lastErrorMessage = msg;
    notifyListeners();
  }

  void clearError() {
    if (_lastErrorMessage == null) return;
    _lastErrorMessage = null;
    notifyListeners();
  }

  void setOfflineMode(bool offline) {
    if (_isOffline == offline) return;
    _isOffline = offline;
    notifyListeners();
  }

  void setTabIndex(int index) {
    if (_currentTabIndex == index) return;
    _currentTabIndex = index;
    notifyListeners();
  }

  void setSelectedFinanceMonthKey(String monthKey) {
    if (_selectedFinanceMonthKey == monthKey) return;
    _selectedFinanceMonthKey = monthKey;
    notifyListeners();
  }

  void toggleDemoData() {
    if (isAuthenticated) return;
    _showDemoData = !_showDemoData;
    notifyListeners();
  }

  void switchActiveViewer(PartnerProfile profile) {
    if (isAuthenticated) return;
    if (_activeViewer.uid == profile.uid) return;
    _activeViewer = profile;
    _syncOurAiSession();
    notifyListeners();
  }

  /// Atualiza ou remove a foto de perfil (`avatarBase64`) do usuário logado.
  Future<void> updateMyAvatarBase64(String? avatarBase64) async {
    if (!isAuthenticated) return;
    final updated = await _repository.updateAvatarBase64(avatarBase64);
    _currentUser = updated;
    notifyListeners();
  }

  /// Atualiza a configuração do bonequinho pixel art (`characterConfig`) do usuário logado.
  Future<void> updateMyCharacterConfig(CharacterConfig config) async {
    if (!isAuthenticated) return;
    final updated = await _repository.updateCharacterConfig(config.toMap());
    _currentUser = updated;
    notifyListeners();
  }

  void _syncOurAiSession() {
    final resolvedCoupleId = isAuthenticated
        ? (_coupleSpace?.coupleId ?? _currentUser?.coupleId)
        : 'demo_couple';
    final resolvedHasCoupleSpace =
        hasCoupleSpace || (resolvedCoupleId != null && resolvedCoupleId.isNotEmpty);
    ourAiController.syncSession(
      coupleId: resolvedCoupleId,
      viewerUid: activeViewer.uid,
      viewerName: activeViewer.displayName,
      viewerIsBlueTheme: activeViewer.isBlueTheme,
      isAuthenticated: isAuthenticated,
      hasCoupleSpace: resolvedHasCoupleSpace,
    );
    _syncCoupleExperienceSession();
  }

  void _syncCoupleExperienceSession() {
    if (FirebaseBootstrapService.isInitialized &&
        isAuthenticated &&
        _currentUser != null) {
      final fromSpace = _coupleSpace?.memberUids.firstWhere(
        (u) => u.trim().isNotEmpty && u != _currentUser!.uid,
        orElse: () => '',
      );
      final fromMembers = _coupleMembers
          .where(
            (m) => m.userId.trim().isNotEmpty && m.userId != _currentUser!.uid,
          )
          .map((m) => m.userId)
          .firstOrNull;
      final partnerUid =
          (fromSpace != null && fromSpace.isNotEmpty) ? fromSpace : fromMembers;
      coupleExperienceController.bindAuthenticatedSession(
        userUid: _currentUser!.uid,
        coupleId: _coupleSpace?.coupleId ?? _currentUser!.coupleId,
        partnerUid:
            (partnerUid == null || partnerUid.isEmpty) ? null : partnerUid,
        coupleRelationshipStartDate: _coupleSpace?.relationshipStartDate ??
            coupleExperienceController.relationshipStartDateIso,
      );
      communicationController.bindAuthenticatedSession(
        userUid: _currentUser!.uid,
        coupleId: _coupleSpace?.coupleId ?? _currentUser!.coupleId,
        partnerUid:
            (partnerUid == null || partnerUid.isEmpty) ? null : partnerUid,
      );
    } else {
      coupleExperienceController.bindAuthenticatedSession(
        userUid: null,
        coupleId: null,
        partnerUid: null,
        coupleRelationshipStartDate: _coupleSpace?.relationshipStartDate ??
            coupleExperienceController.relationshipStartDateIso,
      );
      communicationController.bindAuthenticatedSession(
        userUid: null,
        coupleId: null,
        partnerUid: null,
      );
    }
  }

  OurAiWorkspaceContextData _buildOurAiWorkspaceContextData() {
    return OurAiWorkspaceContextData(
      coupleName: _coupleSpace?.name ?? 'Nosso Espaço',
      visibleTransactions: visibleDetailedTransactions,
      visibleGoals: visibleDetailedGoals,
      visibleEvents: visibleDetailedPlanningEvents,
      visibleTasks: visibleDetailedTasks,
      visibleTrips: visibleTripPlans,
      sharedBalance: sharedBalance,
      viewerIndividualBalance:
          currentMonthlyFinanceReport.userIndividualBalance,
      nextSharedEncounter: nextSharedEncounter,
      availabilityReport: availabilityReport,
    );
  }

  @visibleForTesting
  OurAiWorkspaceBridge buildOurAiWorkspaceBridgeForTest() =>
      _buildOurAiWorkspaceBridge();

  OurAiWorkspaceBridge _buildOurAiWorkspaceBridge() {
    final resolvedCoupleId = isAuthenticated
        ? (_coupleSpace?.coupleId ?? _currentUser?.coupleId ?? '')
        : 'demo_couple';
    final blue = bluePartnerProfile;
    final pink = pinkPartnerProfile;
    final viewer = activeViewer;
    final partner = viewer.uid == blue.uid ? pink : blue;
    final currentEvents = visibleDetailedPlanningEvents;
    final currentShifts = visibleWorkShifts;

    return OurAiWorkspaceBridge(
      coupleId: resolvedCoupleId,
      coupleName: _coupleSpace?.name ?? 'Nosso Espaço',
      viewerUid: viewer.uid,
      viewerName: viewer.displayName,
      viewerIsBlueTheme: viewer.isBlueTheme,
      partnerUid: partner.uid,
      partnerName: partner.displayName,
      bluePartnerUid: blue.uid,
      bluePartnerName: blue.displayName,
      pinkPartnerUid: pink.uid,
      pinkPartnerName: pink.displayName,
      now: currentLocalTime,
      selectedFinanceMonthKey: _selectedFinanceMonthKey,
      visibleTransactions: visibleDetailedTransactions,
      budgetForMonth: (monthKey) => isAuthenticated
          ? _liveBudgets[monthKey]
          : (showDemoData ? _demoBudgets[monthKey] : null),
      financeCategories: financeCategories,
      visibleGoals: visibleDetailedGoals,
      goalCategories: goalCategories,
      visibleEvents: currentEvents,
      visibleTasks: visibleDetailedTasks,
      visibleTaskLists: visibleTaskLists,
      visibleWorkShifts: currentShifts,
      visibleTrips: visibleTripPlans,
      encounterEvaluations: encounterEvaluations,
      routineStatusSnapshot: routineStatusSnapshot,
      availabilityForMonth: (month) => _scheduleComparisonService.generateReport(
        referenceNow: currentLocalTime,
        selectedMonth: month,
        partnerAUid: blue.uid,
        partnerAName: blue.displayName,
        partnerBUid: pink.uid,
        partnerBName: pink.displayName,
        allShifts: currentShifts,
        allEvents: currentEvents,
      ),
      compareAvailabilityDay: (day) {
        final dayStart = DateTime(day.year, day.month, day.day);
        final expandedForDay = <DetailedPlanningEventModel>[
          for (final ev in currentEvents)
            ...ev.expandOccurrencesInRange(dayStart, dayStart),
        ];
        return _scheduleComparisonService.compareDay(
          targetDate: dayStart,
          partnerAUid: blue.uid,
          partnerBUid: pink.uid,
          allShifts: currentShifts,
          expandedEvents: expandedForDay,
        );
      },
      interpretDayOffTextFn: interpretDayOffText,
      createTransactionFn: createDetailedTransaction,
      updateTransactionFn: updateDetailedTransaction,
      deleteTransactionFn: deleteDetailedTransaction,
      createGoalFn: createDetailedGoal,
      updateGoalFn: updateDetailedGoal,
      addGoalContributionFn: addGoalContribution,
      createEventFn: createDetailedPlanningEvent,
      updateEventFn: updateDetailedPlanningEvent,
      createTaskFn: createDetailedTask,
      upsertTaskListFn: upsertSharedTaskList,
      saveMemberDayOffsForMonthFn: saveMemberDayOffsForMonth,
      upsertTripPlanFn: upsertTripPlan,
      coupleSharedLists: coupleExperienceController.sharedLists,
      coupleWishlistItems: coupleExperienceController.wishlistItems,
      wishlistReservationStateFn: ({
        required WishlistItemModel wish,
        required bool forSharedContext,
      }) =>
          coupleExperienceController.reservationStateFor(
        wish: wish,
        viewerUid: activeViewer.uid,
        forSharedContext: forSharedContext,
      ),
      createSharedListFn: ({
        required String title,
        String description = '',
        SharedListCategory category = SharedListCategory.compras,
      }) =>
          coupleExperienceController.saveSharedList(
        title: title,
        description: description,
        category: category,
        actorUid: activeViewer.uid,
      ),
      addSharedListItemFn: ({
        required String listId,
        required String title,
        String quantity = '',
        String notes = '',
      }) =>
          coupleExperienceController.saveSharedListItem(
        listId: listId,
        title: title,
        quantity: quantity,
        notes: notes,
        actorUid: activeViewer.uid,
        actorName: activeViewer.displayName,
      ),
      toggleSharedListItemFn: ({
        required String listId,
        required String itemId,
      }) =>
          coupleExperienceController.toggleSharedListItem(
        listId: listId,
        itemId: itemId,
        actorUid: activeViewer.uid,
      ),
      createWishlistItemFn: ({
        required String title,
        String description = '',
        WishlistCategory category = WishlistCategory.outros,
        WishlistPriority priority = WishlistPriority.medium,
        double? estimatedPrice,
        String externalLink = '',
        bool isSharedWish = false,
      }) =>
          coupleExperienceController.saveWishlistItem(
        title: title,
        description: description,
        category: category,
        priority: priority,
        estimatedPrice: estimatedPrice,
        externalLink: externalLink,
        isSharedWish: isSharedWish,
        actorUid: activeViewer.uid,
        actorName: activeViewer.displayName,
      ),
      coupleMemoriesFn: ({
        CoupleMemoryCategory? category,
        bool onlyFavorites = false,
        String query = '',
        String? yearMonthKey,
        required bool forSharedContext,
      }) =>
          coupleExperienceController.visibleMemoriesFor(
        activeViewer.uid,
        category: category,
        onlyFavorites: onlyFavorites,
        query: query,
        yearMonthKey: yearMonthKey,
        forSharedContext: forSharedContext,
      ),
      relationshipTimelineFn: ({
        bool newestFirst = true,
        required bool forSharedContext,
      }) =>
          coupleExperienceController.buildTimelineFor(
        activeViewer.uid,
        newestFirst: newestFirst,
        forSharedContext: forSharedContext,
      ),
      createCoupleMemoryFn: ({
        required String title,
        String description = '',
        required DateTime eventDate,
        CoupleMemoryCategory category = CoupleMemoryCategory.others,
        String location = '',
        bool isFavorite = false,
        String? linkedSpecialDateId,
        required VisibilityScope visibility,
      }) =>
          coupleExperienceController.saveMemory(
        title: title,
        description: description,
        eventDate: eventDate,
        category: category,
        location: location,
        isFavorite: isFavorite,
        linkedSpecialDateId: linkedSpecialDateId,
        visibility: visibility,
        actorUid: activeViewer.uid,
        actorName: activeViewer.displayName,
      ),
      deleteCoupleMemoryFn: (memoryId) => coupleExperienceController.deleteMemory(
        memoryId: memoryId,
        actorUid: activeViewer.uid,
      ),
      coupleActivitiesFn: ({
        CoupleActivityCategory? category,
        CoupleActivityStatus? status,
        String query = '',
        required bool forSharedContext,
      }) =>
          coupleExperienceController.visibleActivitiesFor(
        activeViewer.uid,
        category: category,
        status: status,
        query: query,
        forSharedContext: forSharedContext,
      ),
      favoriteSuggestionIdsFn: () =>
          coupleExperienceController.favoriteSuggestionIdsFor(activeViewer.uid),
      createCoupleActivityFn: ({
        required String title,
        String description = '',
        CoupleActivityCategory category = CoupleActivityCategory.romanticDates,
        int estimatedDurationMinutes = 120,
        double? estimatedCost,
        String location = '',
        CoupleActivityPriority priority = CoupleActivityPriority.medium,
        CoupleActivityStatus status = CoupleActivityStatus.idea,
        required VisibilityScope visibility,
      }) =>
          coupleExperienceController.saveActivity(
        title: title,
        description: description,
        category: category,
        estimatedDurationMinutes: estimatedDurationMinutes,
        estimatedCost: estimatedCost,
        location: location,
        priority: priority,
        status: status,
        visibility: visibility,
        actorUid: activeViewer.uid,
        actorName: activeViewer.displayName,
      ),
      updateCoupleActivityStatusFn: ({
        required String activityId,
        required CoupleActivityStatus status,
      }) =>
          coupleExperienceController.updateActivityStatus(
        activityId: activityId,
        status: status,
        actorUid: activeViewer.uid,
      ),
      toggleFavoriteDateSuggestionFn: (suggestionId) =>
          coupleExperienceController.toggleFavoriteSuggestion(
        userUid: activeViewer.uid,
        suggestionId: suggestionId,
      ),
      planCoupleActivityOnDateFn: ({
        required String activityId,
        required DateTime date,
        int startHour = 19,
      }) =>
          planCoupleActivityWithCalendar(
        activityId: activityId,
        date: date,
        startTimeMinutes: startHour.clamp(0, 23) * 60,
      ),
      specialDatesFn: ({required bool forSharedContext}) {
        final all = coupleExperienceController.visibleSpecialDatesFor(
          activeViewer.uid,
          now: currentLocalTime,
        );
        if (!forSharedContext) return all;
        return all
            .where((d) => d.audit.visibility == VisibilityScope.shared)
            .toList(growable: false);
      },
      daysTogetherSummaryFn: () =>
          coupleExperienceController.milestoneSummary(now: currentLocalTime),
      partnerSharedGuideFn: () => coupleExperienceController
          .visiblePartnerGuideFor(
        viewerUid: activeViewer.uid,
        partnerUid: companionViewer.uid,
      ),
      recentCoupleChatSnippetsFn: () => communicationController
          .visibleMessages()
          .where((m) => !m.isDeleted)
          .map((m) => '${m.senderName}: ${m.text}')
          .toList(growable: false),
      dailyQuestionStatusFn: ({String? dateKey}) =>
          coupleExperienceController.currentDailyQuestionView(
        viewerUid: activeViewer.uid,
        partnerUid: companionViewer.uid,
        viewerName: activeViewer.displayName,
        partnerName: companionViewer.displayName,
        now: currentLocalTime,
        dateKey: dateKey,
      ),
    );
  }

  /// Etapa 5 — Agenda ou reagenda uma atividade do casal no Calendário/Planejamento
  /// sem duplicar eventos (atualiza o evento vinculado se já existir).
  /// Nunca bloqueia agendamentos manuais mesmo se houver turnos ou compromissos.
  Future<CoupleActivityModel> planCoupleActivityWithCalendar({
    required String activityId,
    required DateTime date,
    int startTimeMinutes = 19 * 60,
  }) async {
    final normalizedDate = DateTime(date.year, date.month, date.day);
    final safeStart = startTimeMinutes.clamp(0, 23 * 60 + 30);

    return coupleExperienceController.planActivityOnDate(
      activityId: activityId,
      date: normalizedDate,
      actorUid: activeViewer.uid,
      syncCalendarEventFn: (activity, plannedDate) async {
        final safeEnd =
            (safeStart + activity.estimatedDurationMinutes).clamp(safeStart + 30, 23 * 60 + 59);
        final linkedId = activity.linkedCalendarEventId;
        if (linkedId != null && linkedId.isNotEmpty) {
          final existing = visibleDetailedPlanningEvents
              .where((e) => e.id == linkedId)
              .firstOrNull;
          if (existing != null) {
            await updateDetailedPlanningEvent(
              updatedEvent: existing.copyWith(
                title: activity.title,
                description: activity.description.isNotEmpty
                    ? activity.description
                    : 'Atividade planejada em Experiências (${activity.category.label}).',
                eventDate: plannedDate,
                startTimeMinutes: safeStart,
                endTimeMinutes: safeEnd,
                location: activity.location,
                updatedAt: DateTime.now(),
                updatedByUid: activeViewer.uid,
              ),
              editScope: RecurringEditScope.entireSeries,
            );
            return existing.id;
          }
        }

        final created = await createDetailedPlanningEvent(
          title: activity.title,
          description: activity.description.isNotEmpty
              ? activity.description
              : 'Atividade planejada em Experiências (${activity.category.label}).',
          eventDate: plannedDate,
          startTimeMinutes: safeStart,
          endTimeMinutes: safeEnd,
          location: activity.location,
          category: 'Encontro',
          visibility: activity.audit.visibility,
        );
        final reminderTime = DateTime(
          plannedDate.year,
          plannedDate.month,
          plannedDate.day,
          safeStart ~/ 60,
          safeStart % 60,
        );
        unawaited(
          communicationController.scheduleOrUpdateLocalReminder(
            userUid: activeViewer.uid,
            recordId: 'activity_${activity.id}',
            title: 'Lembrete: ${activity.title}',
            body: 'Atividade planejada (${activity.category.label}).',
            scheduledFor: reminderTime,
          ),
        );
        if (activity.audit.visibility == VisibilityScope.shared) {
          unawaited(
            communicationController.emitNotification(
              recipientUid: companionViewer.uid,
              actorUid: activeViewer.uid,
              actorName: activeViewer.displayName,
              type: InAppNotificationType.sharedActivity,
              title: '${activeViewer.displayName} planejou uma atividade',
              body: activity.title,
              dedupKey:
                  'act_plan_${activity.id}_${plannedDate.year}${plannedDate.month}${plannedDate.day}',
              targetRoute: NotificationTargetRoute.experiences,
              targetRecordId: activity.id,
            ),
          );
        }
        return created.id;
      },
    );
  }

  CoupleActivityModel? findCoupleActivityByCalendarEventId(String eventId) =>
      coupleExperienceController.findActivityByCalendarEventId(eventId);

  /// Consulta informativa de disponibilidade/folgas para uma data escolhida.
  /// Sempre informativa — nunca bloqueia o agendamento manual do casal.
  String availabilitySummaryForActivityDate(DateTime date) {
    final dayStart = DateTime(date.year, date.month, date.day);
    final currentEvents = visibleDetailedPlanningEvents;
    final expandedForDay = <DetailedPlanningEventModel>[
      for (final ev in currentEvents)
        ...ev.expandOccurrencesInRange(dayStart, dayStart),
    ];
    final slot = _scheduleComparisonService.compareDay(
      targetDate: dayStart,
      partnerAUid: bluePartnerProfile.uid,
      partnerBUid: pinkPartnerProfile.uid,
      allShifts: visibleWorkShifts,
      expandedEvents: expandedForDay,
    );
    switch (slot.comparisonType) {
      case DayWorkComparisonType.bothDayOff:
        return 'Ambos estão de folga nesta data — ótimo dia para o encontro!';
      case DayWorkComparisonType.onlyPartnerAWorking:
      case DayWorkComparisonType.onlyPartnerBWorking:
      case DayWorkComparisonType.bothWorking:
        if (slot.commonFreeWindows.isNotEmpty) {
          final windows =
              slot.commonFreeWindows.map((w) => w.formattedRange).join(', ');
          return 'Há janela livre em comum ($windows). Você pode agendar normalmente.';
        }
        return 'Atenção: há turnos ou compromissos neste dia, mas você pode agendar manualmente se desejar.';
      case DayWorkComparisonType.insufficientData:
        return 'Sem restrições de folga cadastradas para este dia. Você pode agendar normalmente.';
    }
  }

  PartnerProfile _profileFromCoupleMember(
    CoupleMemberModel member, {
    required bool isBlueTheme,
  }) {
    final trimmed = member.displayName.trim();
    final initials = trimmed.isNotEmpty
        ? trimmed.substring(0, trimmed.length.clamp(1, 2)).toUpperCase()
        : (isBlueTheme ? 'PA' : 'PR');
    final themeLabel = isBlueTheme ? 'Identidade Azul' : 'Identidade Rosa';
    final String? resolvedAvatar =
        (member.avatarBase64 != null && member.avatarBase64!.trim().isNotEmpty)
            ? member.avatarBase64
            : (member.userId == _currentUser?.uid
                ? _currentUser?.avatarBase64
                : (_partnerUserProfile?.uid == member.userId
                    ? _partnerUserProfile?.avatarBase64
                    : null));
    final Map<String, dynamic>? resolvedCharMap = member.characterConfig ??
        (member.userId == _currentUser?.uid
            ? _currentUser?.characterConfig
            : (_partnerUserProfile?.uid == member.userId
                ? _partnerUserProfile?.characterConfig
                : null));
    return PartnerProfile(
      uid: member.userId,
      displayName: member.displayName,
      roleLabel: member.role == 'creator'
          ? 'Criador • $themeLabel'
          : 'Parceiro(a) • $themeLabel',
      initials: initials,
      isBlueTheme: isBlueTheme,
      avatarBase64: resolvedAvatar,
      characterConfig: resolvedCharMap != null
          ? CharacterConfig.fromMap(resolvedCharMap)
          : null,
    );
  }

  PartnerProfile get bluePartnerProfile {
    if (isAuthenticated) {
      final explicitBlue = _coupleMembers
          .where((m) => m.partnerTheme == 'blue')
          .firstOrNull;
      if (explicitBlue != null) {
        return _profileFromCoupleMember(explicitBlue, isBlueTheme: true);
      }
      final explicitPink = _coupleMembers
          .where((m) => m.partnerTheme == 'pink')
          .firstOrNull;
      final collisionFallback = _coupleMembers
          .where((m) => m.userId != explicitPink?.userId)
          .firstOrNull;
      if (collisionFallback != null) {
        return _profileFromCoupleMember(collisionFallback, isBlueTheme: true);
      }
      if (_currentUser?.isBlueTheme == true) {
        return activeViewer;
      }
      return const PartnerProfile(
        uid: 'pending_blue_partner',
        displayName: 'Aguardando Parceiro(a)',
        roleLabel: 'Convite pendente',
        initials: '••',
        isBlueTheme: true,
      );
    }
    return partnerA;
  }

  PartnerProfile get pinkPartnerProfile {
    if (isAuthenticated) {
      final explicitPink = _coupleMembers
          .where((m) => m.partnerTheme == 'pink')
          .firstOrNull;
      if (explicitPink != null) {
        return _profileFromCoupleMember(explicitPink, isBlueTheme: false);
      }
      final explicitBlue = _coupleMembers
          .where((m) => m.partnerTheme == 'blue')
          .firstOrNull;
      final collisionFallback = _coupleMembers
          .where((m) => m.userId != explicitBlue?.userId)
          .firstOrNull;
      if (collisionFallback != null) {
        return _profileFromCoupleMember(collisionFallback, isBlueTheme: false);
      }
      if (_currentUser != null && !_currentUser!.isBlueTheme) {
        return activeViewer;
      }
      return const PartnerProfile(
        uid: 'pending_pink_partner',
        displayName: 'Aguardando Parceiro(a)',
        roleLabel: 'Convite pendente',
        initials: '••',
        isBlueTheme: false,
      );
    }
    return partnerB;
  }

  PartnerProfile get otherPartnerProfile {
    final active = activeViewer;
    if (isAuthenticated) {
      final otherMember = _coupleMembers
          .where((m) => m.userId.trim().isNotEmpty && m.userId != active.uid)
          .firstOrNull;
      if (otherMember != null) {
        return _profileFromCoupleMember(
          otherMember,
          isBlueTheme: otherMember.partnerTheme == 'blue'
              ? true
              : otherMember.partnerTheme == 'pink'
                  ? false
                  : !active.isBlueTheme,
        );
      }
      final fallbackPartnerUid = _coupleSpace?.memberUids
          .where((u) => u.trim().isNotEmpty && u != active.uid)
          .firstOrNull;
      if (fallbackPartnerUid != null && fallbackPartnerUid.isNotEmpty) {
        final fallbackUser = _partnerUserProfile?.uid == fallbackPartnerUid
            ? _partnerUserProfile
            : null;
        return PartnerProfile(
          uid: fallbackPartnerUid,
          displayName: fallbackUser?.displayName ?? 'Seu par',
          roleLabel: !active.isBlueTheme
              ? 'Parceiro(a) • Identidade Azul'
              : 'Parceiro(a) • Identidade Rosa',
          initials: fallbackUser?.initials ?? 'SP',
          isBlueTheme: !active.isBlueTheme,
          avatarBase64: fallbackUser?.avatarBase64,
        );
      }
    }
    if (active.uid == bluePartnerProfile.uid) {
      return pinkPartnerProfile;
    }
    return bluePartnerProfile;
  }

  /// Regra idêntica ao `canReadScopedDoc` do `firebase/firestore.rules`.
  bool canActiveViewerRead(AuditMetadata audit) {
    if (audit.visibility == VisibilityScope.shared ||
        audit.visibility == VisibilityScope.individualTransparent) {
      return true;
    }
    return audit.ownerUid == activeViewer.uid;
  }

  String resolveUserName(String uid) {
    for (final m in _coupleMembers) {
      if (m.userId == uid) return m.displayName;
    }
    if (_currentUser?.uid == uid) return _currentUser!.displayName;
    if (uid == partnerA.uid) return partnerA.displayName;
    if (uid == partnerB.uid) return partnerB.displayName;
    return uid;
  }

  /// Lista completa de movimentações financeiras visíveis ao usuário ativo.
  List<FinanceTransactionModel> get visibleDetailedTransactions {
    if (isAuthenticated) {
      return _liveDetailedTransactions
          .where((item) => canActiveViewerRead(item.audit))
          .toList();
    }
    if (!showDemoData) return const [];
    return _demoDetailedTransactions
        .where((item) => canActiveViewerRead(item.audit))
        .toList();
  }

  List<FinanceEntryItem> get visibleFinanceEntries {
    return visibleDetailedTransactions
        .map(
          (tx) => FinanceEntryItem(
            id: tx.id,
            title: tx.title,
            category: tx.categoryName,
            amount: tx.amount,
            isIncome: tx.isIncome,
            dateLabel: tx.formattedDate,
            audit: tx.audit,
          ),
        )
        .toList();
  }

  List<FinanceCategoryModel> get financeCategories {
    if (isAuthenticated) {
      if (_liveCategories.isNotEmpty) return _liveCategories;
      return FinanceCategoryModel.defaultCategories(
        coupleId: _coupleSpace?.coupleId ?? 'default',
        ownerUid: activeViewer.uid,
      );
    }
    return _demoCategories;
  }

  FinanceBudgetModel? get currentMonthlyBudget {
    if (isAuthenticated) {
      return _liveBudgets[_selectedFinanceMonthKey];
    }
    if (!showDemoData) return null;
    return _demoBudgets[_selectedFinanceMonthKey];
  }

  MonthlyFinanceReport get currentMonthlyFinanceReport {
    return FinanceCalculatorService.buildMonthlyReport(
      visibleTransactions: visibleDetailedTransactions,
      targetMonthKey: _selectedFinanceMonthKey,
      currentViewerUid: activeViewer.uid,
      partnerUid: otherPartnerProfile.uid,
      partnerAUid: bluePartnerProfile.uid,
      partnerBUid: pinkPartnerProfile.uid,
      monthlyBudget: currentMonthlyBudget,
    );
  }

  /// Lista completa de metas detalhadas (Etapa 3) visíveis ao usuário ativo.
  List<DetailedGoalModel> get visibleDetailedGoals {
    if (isAuthenticated) {
      final byId = <String, DetailedGoalModel>{};
      for (final g in _liveDetailedGoals) {
        if (canActiveViewerRead(g.audit)) {
          byId[g.id] = g;
        }
      }
      // Garante compatibilidade caso alguma meta tenha vindo via _liveGoals (Etapa 1)
      for (final legacy in _liveGoals) {
        if (!byId.containsKey(legacy.id) && canActiveViewerRead(legacy.audit)) {
          byId[legacy.id] = DetailedGoalModel(
            id: legacy.id,
            coupleId: _coupleSpace?.coupleId ?? 'default',
            title: legacy.title,
            description: legacy.subtitle,
            coverImageKey: 'cover_travel',
            categoryName: 'Viagens',
            targetAmount: legacy.targetAmount,
            initialSavedAmount: legacy.currentAmount,
            currentAmount: legacy.currentAmount,
            startDate: legacy.audit.createdAt,
            endDate: legacy.audit.createdAt.add(const Duration(days: 180)),
            responsibleUid: legacy.audit.ownerUid,
            isSharedType: legacy.audit.visibility == VisibilityScope.shared,
            colorHex: legacy.audit.visibility == VisibilityScope.shared
                ? '#F078B5'
                : '#397BFA',
            isArchived: false,
            contributions: const [],
            audit: legacy.audit,
          );
        }
      }
      return byId.values.toList()
        ..sort((a, b) => b.audit.updatedAt.compareTo(a.audit.updatedAt));
    }
    if (!showDemoData) return const [];
    return _demoDetailedGoals
        .where((item) => canActiveViewerRead(item.audit))
        .toList();
  }

  List<GoalCategoryModel> get goalCategories {
    if (isAuthenticated) {
      if (_liveGoalCategories.isNotEmpty) return _liveGoalCategories;
      return GoalCategoryModel.defaultCategories(
        coupleId: _coupleSpace?.coupleId ?? 'default',
        ownerUid: activeViewer.uid,
      );
    }
    return _demoGoalCategories;
  }

  GoalsDashboardSummary get goalsDashboardSummary {
    return GoalsCalculatorService.buildDashboardSummary(visibleDetailedGoals);
  }

  List<GoalItem> get visibleGoals {
    return visibleDetailedGoals
        .where((g) => !g.isArchived)
        .map(
          (g) => GoalItem(
            id: g.id,
            title: g.title,
            subtitle: g.description,
            currentAmount: g.currentAmount,
            targetAmount: g.targetAmount,
            deadlineLabel: g.deadlineLabel,
            audit: g.audit,
          ),
        )
        .toList();
  }

  List<PlanningEventItem> get visibleEvents {
    final detailed = visibleDetailedPlanningEvents;
    if (detailed.isNotEmpty) {
      return detailed
          .where((e) => !e.isCancelled)
          .map(
            (e) => PlanningEventItem(
              id: e.id,
              title: e.title,
              dateTimeLabel:
                  '${e.eventDate.day.toString().padLeft(2, '0')}/${e.eventDate.month.toString().padLeft(2, '0')} • ${e.timeRangeLabel}',
              locationOrNote:
                  e.location.isNotEmpty ? e.location : e.description,
              typeLabel: e.category,
              audit: AuditMetadata(
                ownerUid: e.ownerUid,
                createdBy: e.ownerUid,
                updatedBy: e.updatedByUid,
                createdAt: e.createdAt,
                updatedAt: e.updatedAt,
                visibility: e.scope,
              ),
            ),
          )
          .toList();
    }
    if (isAuthenticated) {
      return _liveEvents
          .where((item) => canActiveViewerRead(item.audit))
          .toList();
    }
    if (!showDemoData) return const [];
    return _demoEvents
        .where((item) => canActiveViewerRead(item.audit))
        .toList();
  }

  // ===========================================================================
  // GETTERS DE PLANEJAMENTO COMPLETO DO CASAL (ETAPA 4)
  // ===========================================================================

  List<DetailedPlanningEventModel> get visibleDetailedPlanningEvents {
    final source = isAuthenticated
        ? _liveDetailedPlanningEvents
        : (showDemoData
            ? _demoDetailedPlanningEvents
            : const <DetailedPlanningEventModel>[]);
    return source
        .where((e) => e.scope.canPartnerRead(
              isAuthor: e.ownerUid == activeViewer.uid,
            ))
        .toList()
      ..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));
  }

  /// Expande todas as ocorrências (incluindo recorrentes) para o mês selecionado,
  /// aplicando os filtros de integrante, categoria e tipo (compartilhado vs individual).
  List<DetailedPlanningEventModel> get expandedMonthPlanningEvents {
    final monthStart = DateTime(
      _selectedPlanningMonth.year,
      _selectedPlanningMonth.month,
      1,
    );
    final monthEnd = DateTime(
      _selectedPlanningMonth.year,
      _selectedPlanningMonth.month + 1,
      0,
    );

    final List<DetailedPlanningEventModel> occurrences = [];
    for (final ev in visibleDetailedPlanningEvents) {
      occurrences.addAll(ev.expandOccurrencesInRange(monthStart, monthEnd));
    }

    return _applyEventFilters(occurrences)
      ..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));
  }

  List<DetailedPlanningEventModel> _applyEventFilters(
    List<DetailedPlanningEventModel> items,
  ) {
    return items.where((ev) {
      if (_eventPartnerFilterUid != null &&
          _eventPartnerFilterUid!.isNotEmpty) {
        final matchesOwner = ev.ownerUid == _eventPartnerFilterUid ||
            ev.responsibleUid == _eventPartnerFilterUid ||
            ev.participantUids.contains(_eventPartnerFilterUid);
        if (!matchesOwner) return false;
      }
      if (_eventCategoryFilter != null &&
          _eventCategoryFilter!.isNotEmpty &&
          ev.category.toLowerCase() != _eventCategoryFilter!.toLowerCase()) {
        return false;
      }
      if (_eventScopeFilter == 'shared' &&
          ev.scope != VisibilityScope.shared) {
        return false;
      }
      if (_eventScopeFilter == 'individual' &&
          ev.scope == VisibilityScope.shared) {
        return false;
      }
      return true;
    }).toList();
  }

  List<DetailedPlanningEventModel> eventsForDate(DateTime date) {
    final dayStart = DateTime(date.year, date.month, date.day);
    final List<DetailedPlanningEventModel> occurrences = [];
    for (final ev in visibleDetailedPlanningEvents) {
      occurrences.addAll(ev.expandOccurrencesInRange(dayStart, dayStart));
    }
    return _applyEventFilters(occurrences)
      ..sort((a, b) => a.startTimeMinutes.compareTo(b.startTimeMinutes));
  }

  List<DetailedPlanningEventModel> eventsForWeekOf(DateTime anchorDate) {
    final day = DateTime(anchorDate.year, anchorDate.month, anchorDate.day);
    final weekdayOffset = day.weekday % 7; // Dom = 0, Seg = 1...
    final weekStart = day.subtract(Duration(days: weekdayOffset));
    final weekEnd = weekStart.add(const Duration(days: 6));

    final List<DetailedPlanningEventModel> occurrences = [];
    for (final ev in visibleDetailedPlanningEvents) {
      occurrences.addAll(ev.expandOccurrencesInRange(weekStart, weekEnd));
    }
    return _applyEventFilters(occurrences)
      ..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));
  }

  List<DetailedPlanningEventModel> get upcomingPlanningEvents {
    final now = currentLocalTime;
    final today = DateTime(now.year, now.month, now.day);
    final horizon = today.add(const Duration(days: 45));
    final List<DetailedPlanningEventModel> occurrences = [];
    for (final ev in visibleDetailedPlanningEvents) {
      if (ev.isCancelled) continue;
      occurrences.addAll(ev.expandOccurrencesInRange(today, horizon));
    }
    return _applyEventFilters(occurrences)
      ..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));
  }

  DetailedPlanningEventModel? get nextUpcomingCommitment {
    final now = currentLocalTime;
    final list = upcomingPlanningEvents
        .where((e) =>
            !e.isCancelled &&
            e.endDateTime.isAfter(now.subtract(const Duration(minutes: 30))))
        .toList();
    return list.isEmpty ? null : list.first;
  }

  List<DetailedPlanningEventModel> get upcomingBirthdaysAndSpecialDates {
    final now = currentLocalTime;
    final today = DateTime(now.year, now.month, now.day);
    final horizon = today.add(const Duration(days: 90));
    final List<DetailedPlanningEventModel> occurrences = [];
    for (final ev in visibleDetailedPlanningEvents) {
      if (ev.isCancelled) continue;
      final cat = ev.category.toLowerCase();
      if (cat == 'aniversário' || cat == 'encontro' || cat == 'viagem') {
        occurrences.addAll(ev.expandOccurrencesInRange(today, horizon));
      }
    }
    occurrences.sort((a, b) => a.startDateTime.compareTo(b.startDateTime));
    return occurrences;
  }

  List<DetailedTaskModel> get visibleDetailedTasks {
    final source = isAuthenticated
        ? _liveDetailedTasks
        : (showDemoData ? _demoDetailedTasks : const <DetailedTaskModel>[]);
    return source
        .where((t) => t.scope.canPartnerRead(
              isAuthor: t.ownerUid == activeViewer.uid,
            ))
        .toList();
  }

  List<DetailedTaskModel> get filteredPlanningTasks {
    final now = currentLocalTime;
    return visibleDetailedTasks.where((t) {
      if (_selectedTaskListIdFilter != null &&
          _selectedTaskListIdFilter!.isNotEmpty &&
          t.listId != _selectedTaskListIdFilter) {
        return false;
      }
      if (_taskResponsibleFilterUid != null &&
          _taskResponsibleFilterUid!.isNotEmpty &&
          t.assignedToUid != _taskResponsibleFilterUid &&
          t.ownerUid != _taskResponsibleFilterUid) {
        return false;
      }
      if (_taskStatusFilter != null && t.status != _taskStatusFilter) {
        return false;
      }
      if (_taskDeadlineFilter == 'overdue' && !t.isOverdue(now)) {
        return false;
      }
      if (_taskDeadlineFilter == 'dueSoon' && !t.isDueSoon(now, days: 3)) {
        return false;
      }
      return true;
    }).toList();
  }

  List<DetailedTaskModel> get overdueTasks {
    final now = currentLocalTime;
    return visibleDetailedTasks.where((t) => t.isOverdue(now)).toList();
  }

  DetailedTaskModel? get nextPendingTask {
    final pending = visibleDetailedTasks.where((t) => !t.isCompleted).toList();
    if (pending.isEmpty) return null;
    pending.sort((a, b) {
      final aDue = a.dueDate ?? DateTime(2099);
      final bDue = b.dueDate ?? DateTime(2099);
      return aDue.compareTo(bDue);
    });
    return pending.first;
  }

  List<SharedTaskListModel> get visibleTaskLists {
    final source = isAuthenticated
        ? _liveTaskLists
        : (showDemoData ? _demoTaskLists : const <SharedTaskListModel>[]);
    return source
        .where((l) => l.scope.canPartnerRead(
              isAuthor: l.ownerUid == activeViewer.uid,
            ))
        .toList();
  }

  double taskListProgress(String listId) {
    final tasksInList =
        visibleDetailedTasks.where((t) => t.listId == listId).toList();
    if (tasksInList.isEmpty) return 0;
    final done = tasksInList.where((t) => t.isCompleted).length;
    return (done / tasksInList.length).clamp(0.0, 1.0);
  }

  List<WorkShiftModel> get visibleWorkShifts {
    final source = isAuthenticated
        ? _liveWorkShifts
        : (showDemoData ? _demoWorkShifts : const <WorkShiftModel>[]);
    return source
        .where((s) => s.scope.canPartnerRead(
              isAuthor: s.memberUid == activeViewer.uid ||
                  s.updatedByUid == activeViewer.uid,
            ))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  List<DayOffChangeHistoryEntry> get visibleDayOffHistory {
    final source = isAuthenticated
        ? _liveDayOffHistory
        : (showDemoData
            ? _demoDayOffHistory
            : const <DayOffChangeHistoryEntry>[]);
    return source
        .where((h) => h.scope.canPartnerRead(
              isAuthor: h.actorUid == activeViewer.uid,
            ))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// Conjunto de `dateKey` (`YYYY-MM-DD`) marcados como folga ou férias para [memberUid] no mês [month].
  /// Compatível com tanto o novo Calendário de Folgas quanto registros antigos do tipo `dayOff`/`vacation`.
  Set<String> dayOffDateKeysForMemberInMonth(String memberUid, DateTime month) {
    final monthPrefix =
        '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}-';
    final result = <String>{};
    for (final s in visibleWorkShifts) {
      if (s.memberUid == memberUid &&
          s.isDayOffOrVacation &&
          s.dateKey.startsWith(monthPrefix)) {
        result.add(s.dateKey);
      }
    }
    return result;
  }

  int monthlyDayOffCountForMember(String memberUid, DateTime month) =>
      dayOffDateKeysForMemberInMonth(memberUid, month).length;

  CoupleRoutineStatusSnapshot get routineStatusSnapshot {
    final blue = bluePartnerProfile;
    final pink = pinkPartnerProfile;
    return _routineStatusService.buildSnapshot(
      referenceNow: currentLocalTime,
      partnerAUid: blue.uid,
      partnerAName: blue.displayName,
      partnerBUid: pink.uid,
      partnerBName: pink.displayName,
      allShifts: visibleWorkShifts,
      visibleEvents: visibleDetailedPlanningEvents,
    );
  }

  PartnerStatusSnapshot get bluePartnerStatus =>
      routineStatusSnapshot.blueStatus;

  PartnerStatusSnapshot get pinkPartnerStatus =>
      routineStatusSnapshot.pinkStatus;

  NextEncounterSummary? get nextSharedEncounter =>
      routineStatusSnapshot.nextEncounter;

  /// Tema visual dinâmico (PARTE 6) interpretado a partir do próximo evento da
  /// categoria "Encontro". Retorna o tema romântico padrão caso não haja encontro
  /// futuro/ativo ou caso o evento não pertença à categoria "Encontro".
  EncounterThemeSpec get nextEncounterTheme =>
      _encounterThemeService.resolveForNextEncounter(
        nextSharedEncounter,
        referenceNow: currentLocalTime,
      );

  List<EncounterEvaluationRequestModel> get _allEvaluationRequests {
    final list = isAuthenticated
        ? _liveEvaluationRequests
        : (showDemoData
            ? _demoEvaluationRequests
            : const <EncounterEvaluationRequestModel>[]);
    return List<EncounterEvaluationRequestModel>.from(list)
      ..sort((a, b) {
        final byEnd = b.eventEndAt.compareTo(a.eventEndAt);
        if (byEnd != 0) return byEnd;
        final byCreated = b.createdAt.compareTo(a.createdAt);
        if (byCreated != 0) return byCreated;
        return b.id.compareTo(a.id);
      });
  }

  List<EncounterPartnerEvaluationModel> get _allVisibleEvaluationResponses {
    final source = isAuthenticated
        ? _liveEvaluationResponses
        : (showDemoData
            ? _demoEvaluationResponses
            : const <EncounterPartnerEvaluationModel>[]);
    return source
        .where((r) => r.scope.canPartnerRead(
              isAuthor: r.authorUid == activeViewer.uid,
            ))
        .toList();
  }

  /// Avaliações pós-encontro ("Como foi nosso encontro?").
  /// Proteção estrita: nunca expõe `partnerEvaluation` enquanto ambos não enviarem.
  bool _isValidEvaluationUid(String uid) {
    final trimmed = uid.trim();
    return trimmed.isNotEmpty && !trimmed.startsWith('pending_');
  }

  List<EncounterEvaluationSummary> get encounterEvaluations {
    final myUid = activeViewer.uid;
    final responses = _allVisibleEvaluationResponses;

    return _allEvaluationRequests.map((req) {
      final key = req.encounterKey;
      final myEval = responses
          .where((r) => r.encounterKey == key && r.authorUid == myUid)
          .firstOrNull;
      final partnerEvalRaw = responses
          .where(
            (r) =>
                r.encounterKey == key &&
                _isValidEvaluationUid(r.authorUid) &&
                r.authorUid != myUid,
          )
          .firstOrNull;

      final mergedSubmitted = <String>{
        ...req.normalizedSubmittedUids,
        if (myEval != null && _isValidEvaluationUid(myEval.authorUid))
          myEval.authorUid,
        if (partnerEvalRaw != null &&
            _isValidEvaluationUid(partnerEvalRaw.authorUid))
          partnerEvalRaw.authorUid,
      }.toList();

      final effectiveReq = (mergedSubmitted.length != req.submittedUids.length ||
              !mergedSubmitted.every(req.submittedUids.contains))
          ? req.copyWith(submittedUids: mergedSubmitted)
          : req;

      final bool bothDone = effectiveReq.isCompletedByBoth && myEval != null;
      final bool partnerUnlocked = bothDone && partnerEvalRaw != null;

      return EncounterEvaluationSummary(
        request: effectiveReq,
        myEvaluation: myEval,
        partnerEvaluation: partnerUnlocked ? partnerEvalRaw : null,
      );
    }).toList();
  }

  List<EncounterEvaluationSummary> get pendingEncounterEvaluations =>
      encounterEvaluations
          .where((e) => !e.isCompletedByBoth)
          .toList();

  List<EncounterEvaluationSummary> get completedEncounterEvaluations =>
      encounterEvaluations
          .where((e) => e.isCompletedByBoth)
          .toList();

  /// Avaliação em destaque na Home: sempre aponta para o encontro concluído
  /// mais recente (aguardando respostas ou já concluído por ambos), sem ser
  /// substituída por meros encontros futuros cadastrados no calendário.
  EncounterEvaluationSummary? get latestEncounterEvaluation =>
      encounterEvaluations.firstOrNull;

  CoupleAvailabilityReport get availabilityReport {
    final blue = bluePartnerProfile;
    final pink = pinkPartnerProfile;
    return _scheduleComparisonService.generateReport(
      referenceNow: currentLocalTime,
      selectedMonth: _selectedPlanningMonth,
      partnerAUid: blue.uid,
      partnerAName: blue.displayName,
      partnerBUid: pink.uid,
      partnerBName: pink.displayName,
      allShifts: visibleWorkShifts,
      allEvents: visibleDetailedPlanningEvents,
    );
  }

  List<TripPlanModel> get visibleTripPlans {
    final source = isAuthenticated
        ? _liveTripPlans
        : (showDemoData ? _demoTripPlans : const <TripPlanModel>[]);
    return source
        .where((t) => t.scope.canPartnerRead(
              isAuthor: t.ownerUid == activeViewer.uid,
            ))
        .toList()
      ..sort((a, b) => a.departureDate.compareTo(b.departureDate));
  }

  List<PlanningReminderAlert> get activePlanningReminders {
    return _notificationService.buildActiveReminders(
      now: currentLocalTime,
      preferences: _notificationPreferences,
      events: visibleDetailedPlanningEvents,
      tasks: visibleDetailedTasks,
      availabilityReport: availabilityReport,
    );
  }

  List<ActivityLogItem> get visibleActivities {
    if (isAuthenticated) {
      return _liveActivities
          .where((item) => canActiveViewerRead(item.audit))
          .toList();
    }
    if (!showDemoData) return const [];
    return _demoActivities
        .where((item) => canActiveViewerRead(item.audit))
        .toList();
  }

  double get sharedBalance => currentMonthlyFinanceReport.sharedCoupleBalance;

  double get partnerABalance {
    final targetBlueUid = bluePartnerProfile.uid;
    return visibleDetailedTransactions
        .where(
          (e) =>
              e.audit.visibility != VisibilityScope.shared &&
              e.audit.ownerUid == targetBlueUid,
        )
        .fold(0.0, (sum, e) => sum + (e.isIncome ? e.amount : -e.amount));
  }

  double get partnerBBalance {
    final targetPinkUid = pinkPartnerProfile.uid;
    return visibleDetailedTransactions
        .where(
          (e) =>
              e.audit.visibility != VisibilityScope.shared &&
              e.audit.ownerUid == targetPinkUid,
        )
        .fold(0.0, (sum, e) => sum + (e.isIncome ? e.amount : -e.amount));
  }

  // ===========================================================================
  // AÇÕES DE AUTENTICAÇÃO, ESPAÇO DO CASAL E CONVITES (ETAPA 1)
  // ===========================================================================

  Future<T> _runGuarded<T>(Future<T> Function() action) async {
    _isBusy = true;
    _lastErrorMessage = null;
    notifyListeners();
    try {
      final result = await action();
      _isOffline = false;
      return result;
    } catch (e) {
      _lastErrorMessage = e.toString();
      rethrow;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<UserProfileModel> signUp({
    required String displayName,
    required String email,
    required String password,
    required String partnerTheme,
  }) {
    return _runGuarded(
      () => _repository.signUp(
        displayName: displayName,
        email: email,
        password: password,
        partnerTheme: partnerTheme,
      ),
    );
  }

  Future<UserProfileModel> signIn({
    required String email,
    required String password,
  }) {
    return _runGuarded(
      () => _repository.signIn(email: email, password: password),
    );
  }

  Future<void> sendPasswordReset(String email) {
    return _runGuarded(() => _repository.sendPasswordResetEmail(email));
  }

  Future<void> signOut() {
    return _runGuarded(() => _repository.signOut());
  }

  Future<CoupleSpaceModel> createCoupleSpace({
    required String spaceName,
    String? nextJointDayOff,
  }) {
    return _runGuarded(() async {
      final space = await _repository.createCoupleSpace(
        spaceName: spaceName,
        nextJointDayOff: nextJointDayOff,
      );
      _currentUser = _repository.currentUserProfile;
      _coupleSpace = space;
      if (_currentUser != null) {
        _bindCoupleStreamsIfNeeded(space.coupleId, _currentUser!.uid);
      }
      return space;
    });
  }

  Future<CoupleInvitationModel> generateInviteCode({
    String? targetEmail,
    Duration validity = const Duration(hours: 48),
  }) {
    return _runGuarded(() async {
      final invite = await _repository.generateInviteCode(
        targetEmail: targetEmail,
        validity: validity,
      );
      _activeInvitation = invite;
      _bindInviteStreamIfNeeded(invite.code);
      return invite;
    });
  }

  Future<void> revokeActiveInvite() {
    final code = _activeInvitation?.code ?? _coupleSpace?.activeInviteCode;
    if (code == null) return Future.value();
    return _runGuarded(() async {
      await _repository.revokeInviteCode(code);
      _activeInvitation = null;
    });
  }

  Future<CoupleSpaceModel> joinCoupleWithInvite(String inviteCode) {
    return _runGuarded(() async {
      final space = await _repository.joinCoupleWithInvite(
        inviteCode: inviteCode,
      );
      _currentUser = _repository.currentUserProfile;
      _coupleSpace = space;
      if (_currentUser != null) {
        _bindCoupleStreamsIfNeeded(space.coupleId, _currentUser!.uid);
      }
      return space;
    });
  }

  // ===========================================================================
  // AÇÕES DO MÓDULO FINANCEIRO COMPLETO (ETAPA 2)
  // ===========================================================================

  String _requireActiveCoupleId() {
    final coupleId = _coupleSpace?.coupleId ?? _currentUser?.coupleId;
    if (coupleId == null || coupleId.isEmpty) {
      throw const CoupleSpaceException(
        'Crie ou entre no espaço do casal antes de registrar movimentações.',
      );
    }
    return coupleId;
  }

  Future<FinanceTransactionModel> createDetailedTransaction({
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
  }) {
    final coupleId = _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    final now = DateTime.now();
    final txDate = transactionDate ?? now;
    final respUid = responsibleUid ?? actorUid;

    final effectiveSplit = isIncome
        ? null
        : (split ??
            (visibility == VisibilityScope.shared
                ? ExpenseSplitBreakdown.equal5050(
                    totalAmount: amount,
                    partnerAUid: bluePartnerProfile.uid,
                    partnerBUid: pinkPartnerProfile.uid,
                  )
                : ExpenseSplitBreakdown.singleResponsible(
                    totalAmount: amount,
                    responsibleUid: respUid,
                    partnerAUid: bluePartnerProfile.uid,
                    partnerBUid: pinkPartnerProfile.uid,
                  )));

    final model = FinanceTransactionModel(
      id: _nextLocalId('tx'),
      coupleId: coupleId,
      title: title.trim(),
      amount: amount,
      isIncome: isIncome,
      categoryName: categoryName.trim().isEmpty ? 'Outros' : categoryName.trim(),
      transactionDate: txDate,
      responsibleUid: respUid,
      notes: notes.trim(),
      incomeSource: incomeSource.trim(),
      paymentMethod: paymentMethod.trim(),
      dueDate: dueDate,
      split: effectiveSplit,
      audit: AuditMetadata(
        ownerUid: actorUid,
        createdBy: actorUid,
        updatedBy: actorUid,
        createdAt: now,
        updatedAt: now,
        visibility: visibility,
      ),
    );

    return _runGuarded(() => _financeRepository.createTransaction(model));
  }

  Future<FinanceTransactionModel> updateDetailedTransaction(
    FinanceTransactionModel updated,
  ) {
    _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    return _runGuarded(
      () => _financeRepository.updateTransaction(
        updated: updated,
        actorUid: actorUid,
      ),
    );
  }

  Future<void> deleteDetailedTransaction(FinanceTransactionModel transaction) {
    _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    return _runGuarded(
      () => _financeRepository.deleteTransaction(
        transaction: transaction,
        actorUid: actorUid,
      ),
    );
  }

  Future<FinanceCategoryModel> saveFinanceCategory({
    String? existingId,
    required String name,
    required String iconKey,
    required String colorHex,
  }) {
    final coupleId = _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    final now = DateTime.now();
    final category = FinanceCategoryModel(
      id: existingId ?? _nextLocalId('cat'),
      coupleId: coupleId,
      name: name.trim(),
      iconKey: iconKey,
      colorHex: colorHex,
      isDefault: false,
      audit: AuditMetadata(
        ownerUid: actorUid,
        createdBy: actorUid,
        updatedBy: actorUid,
        createdAt: now,
        updatedAt: now,
        visibility: VisibilityScope.shared,
      ),
    );
    return _runGuarded(
      () => _financeRepository.saveCategory(
        category: category,
        actorUid: actorUid,
      ),
    );
  }

  Future<void> deleteFinanceCategory(FinanceCategoryModel category) {
    final coupleId = _requireActiveCoupleId();
    final hasLinked = visibleDetailedTransactions.any(
      (tx) => tx.categoryName.toLowerCase() == category.name.toLowerCase(),
    );
    if (hasLinked) {
      throw const CoupleSpaceException(
        'Não é possível excluir uma categoria que possui movimentações vinculadas.',
      );
    }
    return _runGuarded(
      () => _financeRepository.deleteCategory(
        coupleId: coupleId,
        categoryId: category.id,
        categoryName: category.name,
        actorUid: activeViewer.uid,
      ),
    );
  }

  Future<FinanceBudgetModel> saveMonthlyBudget({
    required double overallMonthlyLimit,
    required Map<String, double> categoryLimits,
    String? monthKey,
  }) {
    final coupleId = _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    final targetMonth = monthKey ?? _selectedFinanceMonthKey;
    final now = DateTime.now();
    final budget = FinanceBudgetModel(
      id: targetMonth,
      coupleId: coupleId,
      monthKey: targetMonth,
      overallMonthlyLimit: overallMonthlyLimit,
      categoryLimits: categoryLimits,
      audit: AuditMetadata(
        ownerUid: actorUid,
        createdBy: actorUid,
        updatedBy: actorUid,
        createdAt: now,
        updatedAt: now,
        visibility: VisibilityScope.shared,
      ),
    );
    return _runGuarded(
      () => _financeRepository.saveBudget(
        budget: budget,
        actorUid: actorUid,
      ),
    );
  }

  /// Mantém compatibilidade direta com chamadas da Etapa 1.
  Future<void> addRealTransaction({
    required String title,
    required String category,
    required double amount,
    required bool isIncome,
    required VisibilityScope visibility,
  }) async {
    await createDetailedTransaction(
      title: title,
      categoryName: category,
      amount: amount,
      isIncome: isIncome,
      visibility: visibility,
    );
  }

  // ===========================================================================
  // AÇÕES DO SISTEMA COMPLETO DE METAS (ETAPA 3)
  // ===========================================================================

  Future<DetailedGoalModel> createDetailedGoal({
    required String title,
    required String description,
    required String coverImageKey,
    required String categoryName,
    required double targetAmount,
    double initialSavedAmount = 0.0,
    DateTime? startDate,
    DateTime? endDate,
    String? responsibleUid,
    required bool isSharedType,
    required VisibilityScope visibility,
    String? colorHex,
  }) {
    final coupleId = _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    final now = DateTime.now();
    final effectiveStart = startDate ?? now;
    final effectiveEnd =
        endDate ?? effectiveStart.add(const Duration(days: 180));
    final effectiveResp = responsibleUid ?? actorUid;
    final effectiveColor = colorHex ??
        (isSharedType
            ? '#F078B5'
            : (activeViewer.isBlueTheme ? '#397BFA' : '#F078B5'));

    final model = DetailedGoalModel(
      id: _nextLocalId('goal'),
      coupleId: coupleId,
      title: title.trim(),
      description: description.trim(),
      coverImageKey: coverImageKey,
      categoryName:
          categoryName.trim().isEmpty ? 'Viagens' : categoryName.trim(),
      targetAmount: targetAmount,
      initialSavedAmount: initialSavedAmount,
      currentAmount: initialSavedAmount,
      startDate: effectiveStart,
      endDate: effectiveEnd,
      responsibleUid: effectiveResp,
      isSharedType: isSharedType,
      colorHex: effectiveColor,
      isArchived: false,
      contributions: const [],
      audit: AuditMetadata(
        ownerUid: actorUid,
        createdBy: actorUid,
        updatedBy: actorUid,
        createdAt: now,
        updatedAt: now,
        visibility: visibility,
      ),
    );

    return _runGuarded(() async {
      final created = await _goalsRepository.createGoal(model);
      final partnerUid = companionViewer.uid;
      if (visibility != VisibilityScope.privateScope &&
          partnerUid.isNotEmpty &&
          partnerUid != actorUid) {
        unawaited(
          communicationController.emitNotification(
            recipientUid: partnerUid,
            actorUid: actorUid,
            actorName: activeViewer.displayName,
            type: InAppNotificationType.newGoal,
            title: 'Nova meta criada por ${activeViewer.displayName}',
            body: created.title,
            dedupKey: 'goal_created_${created.id}',
            targetRoute: NotificationTargetRoute.goals,
            targetRecordId: created.id,
          ),
        );
      }
      return created;
    });
  }

  Future<DetailedGoalModel> updateDetailedGoal(DetailedGoalModel updated) {
    _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    return _runGuarded(
      () => _goalsRepository.updateGoal(
        updated: updated,
        actorUid: actorUid,
      ),
    );
  }

  Future<DetailedGoalModel> toggleArchiveGoal(
    DetailedGoalModel goal, {
    required bool archived,
  }) {
    return updateDetailedGoal(goal.copyWith(isArchived: archived));
  }

  Future<void> deleteDetailedGoal(DetailedGoalModel goal) {
    _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    return _runGuarded(
      () => _goalsRepository.deleteGoal(
        goal: goal,
        actorUid: actorUid,
      ),
    );
  }

  Future<DetailedGoalModel> addGoalContribution({
    required String goalId,
    required double amount,
    required bool isWithdrawal,
    String description = '',
    DateTime? operationDate,
    String? authorUid,
  }) {
    final coupleId = _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    final contribAuthor = authorUid ?? actorUid;
    final contribAuthorName = resolveUserName(contribAuthor);
    final now = DateTime.now();

    final contribution = GoalContributionModel(
      id: _nextLocalId('gcontrib'),
      goalId: goalId,
      coupleId: coupleId,
      authorUid: contribAuthor,
      authorName: contribAuthorName,
      amount: amount,
      isWithdrawal: isWithdrawal,
      description: description.trim().isEmpty
          ? (isWithdrawal ? 'Retirada da meta' : 'Aporte para a meta')
          : description.trim(),
      operationDate: operationDate ?? now,
      createdAt: now,
      updatedAt: now,
    );

    return _runGuarded(
      () => _goalsRepository.addContribution(
        coupleId: coupleId,
        goalId: goalId,
        contribution: contribution,
        actorUid: actorUid,
      ),
    );
  }

  Future<DetailedGoalModel> updateGoalContribution({
    required String goalId,
    required GoalContributionModel updatedContribution,
  }) {
    final coupleId = _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    return _runGuarded(
      () => _goalsRepository.updateContribution(
        coupleId: coupleId,
        goalId: goalId,
        updatedContribution: updatedContribution.copyWith(
          updatedAt: DateTime.now(),
        ),
        actorUid: actorUid,
      ),
    );
  }

  Future<DetailedGoalModel> deleteGoalContribution({
    required String goalId,
    required String contributionId,
  }) {
    final coupleId = _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    return _runGuarded(
      () => _goalsRepository.deleteContribution(
        coupleId: coupleId,
        goalId: goalId,
        contributionId: contributionId,
        actorUid: actorUid,
      ),
    );
  }

  Future<GoalCategoryModel> saveGoalCategory({
    String? existingId,
    required String name,
    required String iconKey,
    required String colorHex,
  }) {
    final coupleId = _requireActiveCoupleId();
    final actorUid = activeViewer.uid;
    final now = DateTime.now();
    final category = GoalCategoryModel(
      id: existingId ?? _nextLocalId('gcat'),
      coupleId: coupleId,
      name: name.trim(),
      iconKey: iconKey,
      colorHex: colorHex,
      isDefault: false,
      audit: AuditMetadata(
        ownerUid: actorUid,
        createdBy: actorUid,
        updatedBy: actorUid,
        createdAt: now,
        updatedAt: now,
        visibility: VisibilityScope.shared,
      ),
    );
    return _runGuarded(
      () => _goalsRepository.saveGoalCategory(
        category: category,
        actorUid: actorUid,
      ),
    );
  }

  Future<void> addRealGoal({
    required String title,
    required String subtitle,
    required double currentAmount,
    required double targetAmount,
    required String deadlineLabel,
    required VisibilityScope visibility,
  }) async {
    await createDetailedGoal(
      title: title,
      description: subtitle,
      coverImageKey: 'cover_travel',
      categoryName: 'Viagens',
      targetAmount: targetAmount,
      initialSavedAmount: currentAmount,
      isSharedType: visibility == VisibilityScope.shared,
      visibility: visibility,
    );
  }

  Future<void> addRealCalendarEvent({
    required String title,
    required String notes,
    required String eventType,
    required DateTime eventDate,
    required VisibilityScope visibility,
  }) async {
    await createDetailedPlanningEvent(
      title: title,
      description: notes,
      eventDate: eventDate,
      startTimeMinutes: eventDate.hour * 60 + eventDate.minute,
      endTimeMinutes:
          ((eventDate.hour * 60 + eventDate.minute) + 60).clamp(0, 1439),
      category: eventType.isNotEmpty ? eventType : 'Encontro',
      visibility: visibility,
    );
  }

  // ===========================================================================
  // AÇÕES E FILTROS DO MÓDULO DE PLANEJAMENTO (ETAPA 4)
  // ===========================================================================

  void setPlanningSubTabIndex(int index) {
    if (_planningSubTabIndex == index) return;
    _planningSubTabIndex = index;
    notifyListeners();
  }

  void setCalendarViewMode(CalendarViewMode mode) {
    if (_calendarViewMode == mode) return;
    _calendarViewMode = mode;
    notifyListeners();
  }

  void setSelectedPlanningMonth(DateTime month) {
    final normalized = DateTime(month.year, month.month, 1);
    if (_selectedPlanningMonth == normalized) return;
    _selectedPlanningMonth = normalized;
    final maxDays = DateTime(normalized.year, normalized.month + 1, 0).day;
    final clampedDay = _selectedPlanningDate.day.clamp(1, maxDays);
    _selectedPlanningDate =
        DateTime(normalized.year, normalized.month, clampedDay);
    notifyListeners();
  }

  void navigatePlanningMonth(int deltaMonths) {
    setSelectedPlanningMonth(
      DateTime(
        _selectedPlanningMonth.year,
        _selectedPlanningMonth.month + deltaMonths,
        1,
      ),
    );
  }

  void setSelectedPlanningDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    _selectedPlanningDate = normalized;
    _selectedPlanningMonth = DateTime(normalized.year, normalized.month, 1);
    notifyListeners();
  }

  void setEventPartnerFilter(String? partnerUid) {
    _eventPartnerFilterUid = partnerUid;
    notifyListeners();
  }

  void setEventCategoryFilter(String? category) {
    _eventCategoryFilter = category;
    notifyListeners();
  }

  void setEventScopeFilter(String filter) {
    _eventScopeFilter = filter;
    notifyListeners();
  }

  void setTaskResponsibleFilter(String? partnerUid) {
    _taskResponsibleFilterUid = partnerUid;
    notifyListeners();
  }

  void setTaskStatusFilter(TaskWorkflowStatus? status) {
    _taskStatusFilter = status;
    notifyListeners();
  }

  void setTaskDeadlineFilter(String filter) {
    _taskDeadlineFilter = filter;
    notifyListeners();
  }

  void setSelectedTaskListIdFilter(String? listId) {
    _selectedTaskListIdFilter = listId;
    notifyListeners();
  }

  void updateNotificationPreferences(PlanningNotificationPreferences prefs) {
    _notificationPreferences = prefs;
    notifyListeners();
  }

  String resolvePartnerDisplayName(String uid) => resolveUserName(uid);

  Future<DetailedPlanningEventModel> createDetailedPlanningEvent({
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
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw ArgumentError('Informe um título para o compromisso.');
    }

    final actor = activeViewer;
    final respUid = responsibleUid ?? actor.uid;
    final respName = resolvePartnerDisplayName(respUid);
    final participants = participantUids ??
        (visibility == VisibilityScope.shared
            ? [bluePartnerProfile.uid, pinkPartnerProfile.uid]
            : [respUid]);
    final now = DateTime.now();

    if (!isAuthenticated) {
      final demoEv = DetailedPlanningEventModel(
        id: _nextLocalId('demo_ev'),
        coupleId: 'demo_couple',
        title: cleanTitle,
        description: description.trim(),
        eventDate: DateTime(eventDate.year, eventDate.month, eventDate.day),
        startTimeMinutes: startTimeMinutes,
        endTimeMinutes: endTimeMinutes,
        location: location.trim(),
        category: category,
        ownerUid: actor.uid,
        responsibleUid: respUid,
        responsibleName: respName,
        participantUids: participants,
        reminderMinutesBefore: reminderMinutesBefore ??
            _notificationPreferences.defaultReminderMinutesBefore,
        recurrence: recurrence,
        customIntervalDays: customIntervalDays,
        excludedDateKeys: const [],
        isCancelled: false,
        scope: visibility,
        createdAt: now,
        updatedAt: now,
        updatedByUid: actor.uid,
      );
      _demoDetailedPlanningEvents.add(demoEv);
      notifyListeners();
      return Future.value(demoEv);
    }

    final coupleId = _requireActiveCoupleId();
    final event = DetailedPlanningEventModel(
      id: _nextLocalId('ev'),
      coupleId: coupleId,
      title: cleanTitle,
      description: description.trim(),
      eventDate: DateTime(eventDate.year, eventDate.month, eventDate.day),
      startTimeMinutes: startTimeMinutes,
      endTimeMinutes: endTimeMinutes,
      location: location.trim(),
      category: category,
      ownerUid: actor.uid,
      responsibleUid: respUid,
      responsibleName: respName,
      participantUids: participants,
      reminderMinutesBefore: reminderMinutesBefore ??
          _notificationPreferences.defaultReminderMinutesBefore,
      recurrence: recurrence,
      customIntervalDays: customIntervalDays,
      excludedDateKeys: const [],
      isCancelled: false,
      scope: visibility,
      createdAt: now,
      updatedAt: now,
      updatedByUid: actor.uid,
    );

    return _runGuarded(() async {
      final saved = await _planningRepository.createEvent(event: event);
      await _notificationService.showLocalNotification(
        preferences: _notificationPreferences,
        uniqueKey: 'ev_created_${saved.id}',
        title: 'Novo compromisso: ${saved.title}',
        body: '${saved.category} • ${saved.timeRangeLabel}',
      );
      return saved;
    });
  }

  Future<void> updateDetailedPlanningEvent({
    required DetailedPlanningEventModel updatedEvent,
    RecurringEditScope editScope = RecurringEditScope.entireSeries,
    String? occurrenceDateKey,
  }) async {
    final actorUid = activeViewer.uid;
    if (!isAuthenticated) {
      final masterId = updatedEvent.parentSeriesId ?? updatedEvent.id;
      final idx =
          _demoDetailedPlanningEvents.indexWhere((e) => e.id == masterId);
      if (idx >= 0) {
        if (editScope == RecurringEditScope.singleOccurrence &&
            updatedEvent.isRecurring &&
            occurrenceDateKey != null) {
          final master = _demoDetailedPlanningEvents[idx];
          _demoDetailedPlanningEvents[idx] = master.copyWith(
            excludedDateKeys: <String>{
              ...master.excludedDateKeys,
              occurrenceDateKey,
            }.toList(),
            updatedAt: DateTime.now(),
            updatedByUid: actorUid,
          );
          _demoDetailedPlanningEvents.add(
            updatedEvent.copyWith(
              id: _nextLocalId('demo_ev_single'),
              recurrence: EventRecurrenceType.none,
              excludedDateKeys: const [],
              parentSeriesId: masterId,
              updatedAt: DateTime.now(),
              updatedByUid: actorUid,
            ),
          );
        } else {
          _demoDetailedPlanningEvents[idx] = updatedEvent.copyWith(
            id: masterId,
            updatedAt: DateTime.now(),
            updatedByUid: actorUid,
          );
        }
        notifyListeners();
      }
      return;
    }

    return _runGuarded(
      () => _planningRepository.updateEvent(
        updatedEvent: updatedEvent,
        actorUid: actorUid,
        editScope: editScope,
        occurrenceDateKey: occurrenceDateKey,
      ),
    );
  }

  Future<void> cancelDetailedPlanningEvent({
    required DetailedPlanningEventModel event,
    RecurringEditScope scope = RecurringEditScope.entireSeries,
    String? occurrenceDateKey,
  }) {
    final cancelled = event.copyWith(
      isCancelled: true,
      updatedAt: DateTime.now(),
      updatedByUid: activeViewer.uid,
    );
    return updateDetailedPlanningEvent(
      updatedEvent: cancelled,
      editScope: scope,
      occurrenceDateKey: occurrenceDateKey,
    );
  }

  Future<void> deleteDetailedPlanningEvent({
    required DetailedPlanningEventModel event,
    RecurringEditScope deleteScope = RecurringEditScope.entireSeries,
    String? occurrenceDateKey,
  }) async {
    final actorUid = activeViewer.uid;
    if (!isAuthenticated) {
      final masterId = event.parentSeriesId ?? event.id;
      final idx =
          _demoDetailedPlanningEvents.indexWhere((e) => e.id == masterId);
      if (deleteScope == RecurringEditScope.singleOccurrence &&
          event.isRecurring &&
          occurrenceDateKey != null &&
          idx >= 0) {
        final master = _demoDetailedPlanningEvents[idx];
        _demoDetailedPlanningEvents[idx] = master.copyWith(
          excludedDateKeys: <String>{
            ...master.excludedDateKeys,
            occurrenceDateKey,
          }.toList(),
          updatedAt: DateTime.now(),
          updatedByUid: actorUid,
        );
      } else {
        _demoDetailedPlanningEvents.removeWhere((e) => e.id == masterId);
      }
      notifyListeners();
      return;
    }

    return _runGuarded(
      () => _planningRepository.deleteEvent(
        event: event,
        actorUid: actorUid,
        deleteScope: deleteScope,
        occurrenceDateKey: occurrenceDateKey,
      ),
    );
  }

  Future<DetailedTaskModel> createDetailedTask({
    required String title,
    String description = '',
    String? assignedToUid,
    DateTime? dueDate,
    TaskPriority priority = TaskPriority.medium,
    String category = 'Casa & Rotina',
    String? listId,
    String? listName,
    VisibilityScope visibility = VisibilityScope.shared,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw ArgumentError('Informe um título para a tarefa.');
    }

    final actor = activeViewer;
    final targetUid = assignedToUid ?? actor.uid;
    final targetName = resolvePartnerDisplayName(targetUid);
    final now = DateTime.now();

    final initialLog = TaskChangeLogEntry(
      id: _nextLocalId('tlog'),
      actorUid: actor.uid,
      actorName: actor.displayName,
      actionLabel: 'Criou a tarefa e atribuiu a $targetName',
      timestamp: now,
    );

    if (!isAuthenticated) {
      final demoTask = DetailedTaskModel(
        id: _nextLocalId('demo_task'),
        coupleId: 'demo_couple',
        title: cleanTitle,
        description: description.trim(),
        ownerUid: actor.uid,
        ownerName: actor.displayName,
        assignedToUid: targetUid,
        assignedToName: targetName,
        dueDate: dueDate,
        priority: priority,
        category: category,
        listId: listId,
        listName: listName,
        status: TaskWorkflowStatus.pending,
        scope: visibility,
        changeLog: [initialLog],
        createdAt: now,
        updatedAt: now,
        updatedByUid: actor.uid,
      );
      _demoDetailedTasks.insert(0, demoTask);
      notifyListeners();
      return Future.value(demoTask);
    }

    final coupleId = _requireActiveCoupleId();
    final task = DetailedTaskModel(
      id: _nextLocalId('task'),
      coupleId: coupleId,
      title: cleanTitle,
      description: description.trim(),
      ownerUid: actor.uid,
      ownerName: actor.displayName,
      assignedToUid: targetUid,
      assignedToName: targetName,
      dueDate: dueDate,
      priority: priority,
      category: category,
      listId: listId,
      listName: listName,
      status: TaskWorkflowStatus.pending,
      scope: visibility,
      changeLog: [initialLog],
      createdAt: now,
      updatedAt: now,
      updatedByUid: actor.uid,
    );

    return _runGuarded(() async {
      final saved = await _planningRepository.createTask(task: task);
      if (targetUid != actor.uid &&
          _notificationPreferences.notifyOnTaskAssigned) {
        await _notificationService.showLocalNotification(
          preferences: _notificationPreferences,
          uniqueKey: 'task_assigned_${saved.id}',
          title: 'Nova tarefa atribuída a $targetName',
          body: saved.title,
        );
      }
      return saved;
    });
  }

  Future<DetailedTaskModel> updateTaskStatus({
    required DetailedTaskModel task,
    required TaskWorkflowStatus newStatus,
  }) {
    final actor = activeViewer;
    final now = DateTime.now();
    final isNowCompleted = newStatus == TaskWorkflowStatus.completed;
    final logEntry = TaskChangeLogEntry(
      id: _nextLocalId('tlog'),
      actorUid: actor.uid,
      actorName: actor.displayName,
      actionLabel: 'Alterou status para "${newStatus.label}"',
      timestamp: now,
    );

    final updated = task.copyWith(
      status: newStatus,
      completedAt: isNowCompleted ? now : null,
      clearCompletedAt: !isNowCompleted,
      changeLog: [...task.changeLog, logEntry],
      updatedAt: now,
      updatedByUid: actor.uid,
    );

    if (!isAuthenticated) {
      final idx = _demoDetailedTasks.indexWhere((t) => t.id == task.id);
      if (idx >= 0) {
        _demoDetailedTasks[idx] = updated;
        notifyListeners();
      }
      return Future.value(updated);
    }

    return _runGuarded(() => _planningRepository.updateTask(task: updated));
  }

  Future<DetailedTaskModel> updateDetailedTask({
    required DetailedTaskModel updatedTask,
    String? customLogMessage,
  }) {
    final actor = activeViewer;
    final now = DateTime.now();
    final logEntry = TaskChangeLogEntry(
      id: _nextLocalId('tlog'),
      actorUid: actor.uid,
      actorName: actor.displayName,
      actionLabel: customLogMessage ?? 'Editou os detalhes da tarefa',
      timestamp: now,
    );

    final toSave = updatedTask.copyWith(
      changeLog: [...updatedTask.changeLog, logEntry],
      updatedAt: now,
      updatedByUid: actor.uid,
    );

    if (!isAuthenticated) {
      final idx = _demoDetailedTasks.indexWhere((t) => t.id == toSave.id);
      if (idx >= 0) {
        _demoDetailedTasks[idx] = toSave;
        notifyListeners();
      }
      return Future.value(toSave);
    }

    return _runGuarded(() => _planningRepository.updateTask(task: toSave));
  }

  Future<void> deleteDetailedTask(DetailedTaskModel task) async {
    final actorUid = activeViewer.uid;
    if (!isAuthenticated) {
      _demoDetailedTasks.removeWhere((t) => t.id == task.id);
      notifyListeners();
      return;
    }

    return _runGuarded(
      () => _planningRepository.deleteTask(
        coupleId: task.coupleId,
        taskId: task.id,
        actorUid: actorUid,
        taskTitle: task.title,
        scope: task.scope,
      ),
    );
  }

  Future<SharedTaskListModel> upsertSharedTaskList({
    String? id,
    required String name,
    String description = '',
    String colorHex = '#F078B5',
    VisibilityScope visibility = VisibilityScope.shared,
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Informe um nome para a lista personalizada.');
    }
    final actorUid = activeViewer.uid;
    final now = DateTime.now();

    if (!isAuthenticated) {
      final listId = id ?? _nextLocalId('tlist');
      final model = SharedTaskListModel(
        id: listId,
        coupleId: 'demo_couple',
        name: cleanName,
        description: description.trim(),
        colorHex: colorHex,
        ownerUid: actorUid,
        scope: visibility,
        createdAt: now,
        updatedAt: now,
        updatedByUid: actorUid,
      );
      _demoTaskLists.removeWhere((l) => l.id == listId);
      _demoTaskLists.add(model);
      notifyListeners();
      return Future.value(model);
    }

    final coupleId = _requireActiveCoupleId();
    final model = SharedTaskListModel(
      id: id ?? _nextLocalId('tlist'),
      coupleId: coupleId,
      name: cleanName,
      description: description.trim(),
      colorHex: colorHex,
      ownerUid: actorUid,
      scope: visibility,
      createdAt: now,
      updatedAt: now,
      updatedByUid: actorUid,
    );

    return _runGuarded(() => _planningRepository.upsertTaskList(taskList: model));
  }

  Future<void> deleteSharedTaskList(String listId) async {
    if (!isAuthenticated) {
      _demoTaskLists.removeWhere((l) => l.id == listId);
      if (_selectedTaskListIdFilter == listId) {
        _selectedTaskListIdFilter = null;
      }
      notifyListeners();
      return;
    }
    final coupleId = _requireActiveCoupleId();
    return _runGuarded(() async {
      await _planningRepository.deleteTaskList(
        coupleId: coupleId,
        listId: listId,
        actorUid: activeViewer.uid,
      );
      if (_selectedTaskListIdFilter == listId) {
        _selectedTaskListIdFilter = null;
      }
    });
  }

  Future<WorkShiftModel> upsertManualWorkShift({
    String? id,
    required String memberUid,
    required DateTime date,
    required int startTimeMinutes,
    required int endTimeMinutes,
    int breakDurationMinutes = 60,
    required WorkShiftType shiftType,
    String notes = '',
    VisibilityScope visibility = VisibilityScope.shared,
  }) {
    final actorUid = activeViewer.uid;
    final memberName = resolvePartnerDisplayName(memberUid);
    final normalizedDate = DateTime(date.year, date.month, date.day);
    final now = DateTime.now();

    final shiftId = id ??
        'shift_${memberUid}_${WorkShiftModel.formatDateKey(normalizedDate)}';

    if (!isAuthenticated) {
      final shift = WorkShiftModel(
        id: shiftId,
        coupleId: 'demo_couple',
        memberUid: memberUid,
        memberName: memberName,
        date: normalizedDate,
        startTimeMinutes: startTimeMinutes,
        endTimeMinutes: endTimeMinutes,
        breakDurationMinutes: breakDurationMinutes,
        shiftType: shiftType,
        notes: notes.trim(),
        scope: visibility,
        sourceType: 'manual',
        createdAt: now,
        updatedAt: now,
        updatedByUid: actorUid,
      );
      _demoWorkShifts.removeWhere(
        (s) =>
            s.id == shiftId ||
            (s.memberUid == memberUid && s.dateKey == shift.dateKey),
      );
      _demoWorkShifts.add(shift);
      notifyListeners();
      return Future.value(shift);
    }

    final coupleId = _requireActiveCoupleId();
    final shift = WorkShiftModel(
      id: shiftId,
      coupleId: coupleId,
      memberUid: memberUid,
      memberName: memberName,
      date: normalizedDate,
      startTimeMinutes: startTimeMinutes,
      endTimeMinutes: endTimeMinutes,
      breakDurationMinutes: breakDurationMinutes,
      shiftType: shiftType,
      notes: notes.trim(),
      scope: visibility,
      sourceType: 'manual',
      createdAt: now,
      updatedAt: now,
      updatedByUid: actorUid,
    );

    return _runGuarded(() => _planningRepository.upsertWorkShift(shift: shift));
  }

  Future<void> deleteWorkShift(String shiftId) async {
    if (!isAuthenticated) {
      _demoWorkShifts.removeWhere((s) => s.id == shiftId);
      notifyListeners();
      return;
    }
    final coupleId = _requireActiveCoupleId();
    return _runGuarded(
      () => _planningRepository.deleteWorkShift(
        coupleId: coupleId,
        shiftId: shiftId,
        actorUid: activeViewer.uid,
      ),
    );
  }

  /// Seleciona imagem da galeria ou câmera e processa OCR via Google ML Kit,
  /// retornando os dados extraídos para a Tela de Revisão Manual (SEM salvar no Firestore).
  Future<OcrExtractionResult?> pickAndParseOcrSchedule({
    required bool fromCamera,
  }) {
    return _runGuarded(
      () => _ocrService.pickAndRecognizeSchedule(
        fromCamera: fromCamera,
        referenceMonth: _selectedPlanningMonth,
      ),
    );
  }

  /// Analisa texto bruto de escala (OCR) retornando rascunhos para revisão manual.
  OcrExtractionResult parseScheduleTextWithOcr(String rawText) {
    return _ocrService.parseRawScheduleText(
      rawText,
      referenceMonth: _selectedPlanningMonth,
    );
  }

  /// Salva no Firestore APENAS após confirmação explícita do usuário na Tela de Revisão Manual (Seção 5.2 e 10).
  Future<List<WorkShiftModel>> confirmAndSaveOcrDraftShifts({
    required String memberUid,
    required List<OcrDraftShiftRow> draftRows,
    VisibilityScope visibility = VisibilityScope.shared,
  }) {
    final included = draftRows.where((r) => r.isIncluded).toList();
    if (included.isEmpty) {
      throw ArgumentError(
        'Selecione ao menos um dia/turno revisado para salvar a escala.',
      );
    }

    for (final row in included) {
      if (!row.isReadyToSave) {
        throw StateError(
          'Existem linhas com data ou horário incompleto (${row.rawLineText}). Corrija ou desmarque antes de confirmar.',
        );
      }
    }

    final actorUid = activeViewer.uid;
    final memberName = resolvePartnerDisplayName(memberUid);
    final now = DateTime.now();
    final coupleId = isAuthenticated ? _requireActiveCoupleId() : 'demo_couple';

    final List<WorkShiftModel> shiftsToSave = included.map((row) {
      final date = DateTime(row.date!.year, row.date!.month, row.date!.day);
      final dateKey = WorkShiftModel.formatDateKey(date);
      return WorkShiftModel(
        id: 'shift_${memberUid}_$dateKey',
        coupleId: coupleId,
        memberUid: memberUid,
        memberName: memberName,
        date: date,
        startTimeMinutes: row.startTimeMinutes ?? 0,
        endTimeMinutes: row.endTimeMinutes ?? 0,
        breakDurationMinutes: row.breakDurationMinutes,
        shiftType: row.shiftType,
        notes: 'Importado via OCR e revisado manualmente',
        scope: visibility,
        sourceType: 'ocr',
        createdAt: now,
        updatedAt: now,
        updatedByUid: actorUid,
      );
    }).toList();

    if (!isAuthenticated) {
      for (final s in shiftsToSave) {
        _demoWorkShifts.removeWhere(
          (existing) =>
              existing.id == s.id ||
              (existing.memberUid == s.memberUid &&
                  existing.dateKey == s.dateKey),
        );
        _demoWorkShifts.add(s);
      }
      notifyListeners();
      return Future.value(shiftsToSave);
    }

    return _runGuarded(
      () => _planningRepository.saveConfirmedOcrShifts(
        shifts: shiftsToSave,
        actorUid: actorUid,
      ),
    );
  }

  Future<TripPlanModel> upsertTripPlan({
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
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Informe um nome para a viagem ou passeio.');
    }
    if (returnDate.isBefore(
      DateTime(departureDate.year, departureDate.month, departureDate.day),
    )) {
      throw ArgumentError('A data de volta não pode ser anterior à data de ida.');
    }

    final actorUid = activeViewer.uid;
    final now = DateTime.now();
    final tripId = id ?? _nextLocalId('trip');
    final coupleId = isAuthenticated ? _requireActiveCoupleId() : 'demo_couple';

    final trip = TripPlanModel(
      id: tripId,
      coupleId: coupleId,
      name: cleanName,
      destination: destination.trim(),
      departureDate: departureDate,
      returnDate: returnDate,
      plannedBudget: plannedBudget,
      notes: notes.trim(),
      checklist: checklist,
      linkedTaskIds: linkedTaskIds,
      linkedEventIds: linkedEventIds,
      ownerUid: actorUid,
      scope: visibility,
      createdAt: now,
      updatedAt: now,
      updatedByUid: actorUid,
    );

    if (!isAuthenticated) {
      _demoTripPlans.removeWhere((t) => t.id == tripId);
      _demoTripPlans.add(trip);
      notifyListeners();
      return Future.value(trip);
    }

    return _runGuarded(() => _planningRepository.upsertTripPlan(trip: trip));
  }

  Future<TripPlanModel> toggleTripChecklistItem({
    required TripPlanModel trip,
    required String checklistItemId,
  }) {
    final updatedChecklist = trip.checklist.map((item) {
      if (item.id == checklistItemId) {
        return item.copyWith(isChecked: !item.isChecked);
      }
      return item;
    }).toList();

    return upsertTripPlan(
      id: trip.id,
      name: trip.name,
      destination: trip.destination,
      departureDate: trip.departureDate,
      returnDate: trip.returnDate,
      plannedBudget: trip.plannedBudget,
      notes: trip.notes,
      checklist: updatedChecklist,
      linkedTaskIds: trip.linkedTaskIds,
      linkedEventIds: trip.linkedEventIds,
      visibility: trip.scope,
    );
  }

  Future<void> deleteTripPlan(String tripId) async {
    if (!isAuthenticated) {
      _demoTripPlans.removeWhere((t) => t.id == tripId);
      notifyListeners();
      return;
    }
    final coupleId = _requireActiveCoupleId();
    return _runGuarded(
      () => _planningRepository.deleteTripPlan(
        coupleId: coupleId,
        tripId: tripId,
        actorUid: activeViewer.uid,
      ),
    );
  }

  /// Reconcilia encontros compartilhados já encerrados criando solicitações de
  /// avaliação ("Como foi nosso encontro?") e desbloqueando respostas mútuas.
  Future<void> reconcileEndedEncounters() async {
    final endedList = routineStatusSnapshot.recentlyEndedEncounters;
    final existingReqs = _allEvaluationRequests;
    final existingIds = existingReqs.map((r) => r.id).toSet();
    final blue = bluePartnerProfile;
    final pink = pinkPartnerProfile;
    final myUid = activeViewer.uid;
    final knownParticipantUids = <String>{
      for (final m in _coupleMembers)
        if (_isValidEvaluationUid(m.userId)) m.userId,
      if (_isValidEvaluationUid(blue.uid)) blue.uid,
      if (_isValidEvaluationUid(pink.uid)) pink.uid,
      if (isAuthenticated && _isValidEvaluationUid(myUid)) myUid,
    }.toList();
    bool addedDemoReq = false;

    for (final occ in endedList) {
      final masterId = occ.parentSeriesId ?? occ.id;
      final evalReqId = 'evalreq_${masterId}_${occ.dateKey}';
      if (existingIds.contains(evalReqId) ||
          _reconcilingEvalKeys.contains(evalReqId)) {
        continue;
      }

      final participantList = knownParticipantUids.isNotEmpty
          ? knownParticipantUids
          : occ.participantUids.where(_isValidEvaluationUid).toList();
      final now = currentLocalTime;
      final req = EncounterEvaluationRequestModel(
        id: evalReqId,
        coupleId: occ.coupleId,
        eventId: masterId,
        occurrenceDateKey: occ.dateKey,
        eventTitle: occ.title,
        eventLocation: occ.location,
        eventStartAt: occ.startDateTime,
        eventEndAt: occ.endDateTime,
        participantUids: participantList,
        submittedUids: const [],
        reminderEnabledForUids: participantList,
        reminderIntervalHours: 6,
        notificationSentAt: now,
        ownerUid: occ.ownerUid.isNotEmpty ? occ.ownerUid : myUid,
        createdAt: now,
        updatedAt: now,
        updatedByUid: myUid,
      );

      if (!isAuthenticated) {
        _demoEvaluationRequests.add(req);
        addedDemoReq = true;
        await _notificationService.showLocalNotification(
          preferences: _notificationPreferences,
          uniqueKey: 'eval_req_$evalReqId',
          title: 'Como foi nosso encontro?',
          body: 'O encontro "${occ.title}" terminou! Conte como você se sentiu.',
        );
      } else {
        _reconcilingEvalKeys.add(evalReqId);
        try {
          await _planningRepository.ensureEvaluationRequest(request: req);
          await _notificationService.showLocalNotification(
            preferences: _notificationPreferences,
            uniqueKey: 'eval_req_$evalReqId',
            title: 'Como foi nosso encontro?',
            body: 'O encontro "${occ.title}" terminou! Conte como você se sentiu.',
          );
        } catch (_) {
          // Mantém resiliente caso ocorra concorrência entre os dois aparelhos.
        } finally {
          _reconcilingEvalKeys.remove(evalReqId);
        }
      }
    }

    if (addedDemoReq) {
      notifyListeners();
    }

    // Auto-repara evalReqs antigos/inconsistentes sem apagar respostas e destranca
    // a avaliação própria do viewer assim que ambos tiverem respondido.
    if (isAuthenticated) {
      for (final req in existingReqs) {
        final visibleForKey = _liveEvaluationResponses
            .where((r) =>
                r.encounterKey == req.encounterKey &&
                _isValidEvaluationUid(r.authorUid))
            .toList();
        final confirmedSubmitted =
            visibleForKey.map((r) => r.authorUid).toSet();
        final existingSubs = req.normalizedSubmittedUids.toSet();
        final existingParts =
            req.participantUids.where(_isValidEvaluationUid).toSet();
        final missingSubs = confirmedSubmitted.difference(existingSubs);
        final missingParts =
            knownParticipantUids.toSet().difference(existingParts);

        if ((missingSubs.isNotEmpty || missingParts.isNotEmpty) &&
            !_repairingEvalReqIds.contains(req.id)) {
          _repairingEvalReqIds.add(req.id);
          try {
            await _planningRepository.repairEvaluationRequestState(
              request: req.copyWith(
                participantUids: <String>{
                  ...existingParts,
                  ...knownParticipantUids,
                }.toList(),
              ),
              confirmedSubmittedUids: <String>{
                ...existingSubs,
                ...confirmedSubmitted,
              }.toList(),
              actorUid: myUid,
            );
          } catch (_) {
            // Mantém resiliente para tentar novamente na próxima sincronização.
          } finally {
            _repairingEvalReqIds.remove(req.id);
          }
        }

        final bool effectiveCompleted =
            (<String>{...existingSubs, ...confirmedSubmitted}).length >= 2;
        if (!effectiveCompleted) continue;

        final myPrivateResp = visibleForKey
            .where((r) =>
                r.authorUid == myUid && r.scope == VisibilityScope.privateScope)
            .firstOrNull;
        if (myPrivateResp != null &&
            !_unlockingEvalRespIds.contains(myPrivateResp.id)) {
          _unlockingEvalRespIds.add(myPrivateResp.id);
          try {
            await _planningRepository.unlockOwnEvaluation(
              evaluation: myPrivateResp,
            );
          } finally {
            _unlockingEvalRespIds.remove(myPrivateResp.id);
          }
        }
      }
    }
  }

  void _reconcileEndedEncountersIfNeeded() {
    if (!isAuthenticated && !showDemoData) return;
    unawaited(reconcileEndedEncounters());
  }

  /// Salva de uma vez as alterações de dias de folga de [memberUid] no mês [month],
  /// mantendo compatibilidade com escalas legadas que possuam horários em outros dias.
  Future<List<WorkShiftModel>> saveMemberDayOffsForMonth({
    required String memberUid,
    required DateTime month,
    required Set<String> selectedDateKeys,
    String sourceType = 'calendar_dayoff',
    VisibilityScope visibility = VisibilityScope.shared,
    bool notifyPartner = true,
  }) async {
    if (memberUid.isEmpty || memberUid.startsWith('pending_')) {
      throw const CoupleSpaceException(
        'Vincule o segundo integrante ao espaço do casal antes de salvar as folgas dele(a).',
      );
    }

    final actor = activeViewer;
    final memberName = resolvePartnerDisplayName(memberUid);
    final monthKey = DayOffChangeHistoryEntry.formatMonthKey(month);
    final monthPrefix = '$monthKey-';
    final now = currentLocalTime;
    final coupleId = isAuthenticated ? _requireActiveCoupleId() : 'demo_couple';

    final existingShiftsInMonth = visibleWorkShifts
        .where((s) => s.memberUid == memberUid && s.dateKey.startsWith(monthPrefix))
        .toList();

    final existingDayOffKeys = <String>{};
    final existingShiftByDateKey = <String, WorkShiftModel>{};
    for (final s in existingShiftsInMonth) {
      existingShiftByDateKey[s.dateKey] = s;
      if (s.isDayOffOrVacation) {
        existingDayOffKeys.add(s.dateKey);
      }
    }

    final addedKeys =
        selectedDateKeys.where((k) => !existingDayOffKeys.contains(k)).toList()
          ..sort();
    final removedKeys =
        existingDayOffKeys.where((k) => !selectedDateKeys.contains(k)).toList()
          ..sort();

    final List<WorkShiftModel> shiftsToUpsert = [];
    for (final k in addedKeys) {
      final parsedDate = DateTime.tryParse(k);
      if (parsedDate == null) continue;
      final existing = existingShiftByDateKey[k];
      shiftsToUpsert.add(
        WorkShiftModel(
          id: existing?.id ?? 'shift_${memberUid}_$k',
          coupleId: coupleId,
          memberUid: memberUid,
          memberName: memberName,
          date: DateTime(parsedDate.year, parsedDate.month, parsedDate.day),
          startTimeMinutes: 0,
          endTimeMinutes: 0,
          breakDurationMinutes: 0,
          shiftType: WorkShiftType.dayOff,
          notes: 'Folga selecionada no calendário mensal',
          scope: visibility,
          sourceType: sourceType,
          createdAt: existing?.createdAt ?? now,
          updatedAt: now,
          updatedByUid: actor.uid,
        ),
      );
    }

    final List<String> shiftIdsToDelete = [];
    for (final k in removedKeys) {
      final existing = existingShiftByDateKey[k];
      if (existing != null && existing.id.isNotEmpty) {
        shiftIdsToDelete.add(existing.id);
      }
    }

    if (shiftsToUpsert.isEmpty && shiftIdsToDelete.isEmpty) {
      return const [];
    }

    final List<String> parts = [];
    if (addedKeys.isNotEmpty) {
      parts.add('+${addedKeys.length} folga(s)');
    }
    if (removedKeys.isNotEmpty) {
      parts.add('-${removedKeys.length} removida(s)');
    }
    final summary =
        '$memberName ($monthKey): ${parts.join(" • ")}';

    if (!isAuthenticated) {
      for (final delId in shiftIdsToDelete) {
        _demoWorkShifts.removeWhere((s) => s.id == delId);
      }
      for (final s in shiftsToUpsert) {
        _demoWorkShifts.removeWhere(
          (existing) =>
              existing.id == s.id ||
              (existing.memberUid == s.memberUid &&
                  existing.dateKey == s.dateKey),
        );
        _demoWorkShifts.add(s);
      }
      _demoDayOffHistory.insert(
        0,
        DayOffChangeHistoryEntry(
          id: _nextLocalId('dofh'),
          coupleId: coupleId,
          memberUid: memberUid,
          memberName: memberName,
          actorUid: actor.uid,
          actorName: actor.displayName,
          monthKey: monthKey,
          addedDateKeys: addedKeys,
          removedDateKeys: removedKeys,
          sourceType: sourceType,
          summary: summary,
          createdAt: now,
          scope: visibility,
        ),
      );
      notifyListeners();
      return shiftsToUpsert;
    }

    return _runGuarded(() async {
      final saved = await _planningRepository.saveDayOffCalendarBatch(
        coupleId: coupleId,
        memberUid: memberUid,
        memberName: memberName,
        actorUid: actor.uid,
        actorName: actor.displayName,
        monthKey: monthKey,
        shiftsToUpsert: shiftsToUpsert,
        shiftIdsToDelete: shiftIdsToDelete,
        addedDateKeys: addedKeys,
        removedDateKeys: removedKeys,
        sourceType: sourceType,
        summary: summary,
        scope: visibility,
        notifyPartner: notifyPartner,
      );
      return saved;
    });
  }

  /// Serviço de interpretação por texto (usado em "Adicionar por texto" e preparado para o OUR AI).
  ScheduleInterpretationResult interpretDayOffText({
    required String text,
    required String memberUid,
    int? referenceMonth,
    int? referenceYear,
    bool explicitlyConfirmedMonthYear = false,
  }) {
    return _scheduleInterpretationService.interpretFromText(
      ScheduleInterpretationRequest(
        rawText: text,
        memberUid: memberUid,
        memberName: resolvePartnerDisplayName(memberUid),
        referenceMonth: referenceMonth,
        referenceYear: referenceYear,
        explicitlyConfirmedMonthYear: explicitlyConfirmedMonthYear,
        now: currentLocalTime,
      ),
    );
  }

  /// Serviço reutilizável de interpretação de escala por fotografia (preparado para o OUR AI, Seção 6B).
  Future<ScheduleInterpretationResult> interpretScheduleImage({
    required String memberUid,
    String? filePath,
    bool fromCamera = false,
    int? referenceMonth,
    int? referenceYear,
  }) {
    return _runGuarded(
      () => _scheduleInterpretationService.interpretFromImage(
        ScheduleInterpretationRequest(
          imageFilePath: filePath,
          memberUid: memberUid,
          memberName: resolvePartnerDisplayName(memberUid),
          referenceMonth: referenceMonth ?? _selectedPlanningMonth.month,
          referenceYear: referenceYear ?? _selectedPlanningMonth.year,
          now: currentLocalTime,
        ),
        fromCamera: fromCamera,
      ),
    );
  }

  /// Aplica no calendário + Firestore um resultado interpretado APÓS revisão e confirmação manual.
  /// Nunca salva datas quando houver ambiguidade pendente de esclarecimento.
  Future<List<WorkShiftModel>> applyInterpretedScheduleResult({
    required ScheduleInterpretationResult result,
    VisibilityScope visibility = VisibilityScope.shared,
    String sourceType = 'text_dayoff',
  }) async {
    if (result.needsClarification) {
      throw StateError(
        result.clarificationPrompt ??
            'Confirme o mês e o ano antes de salvar as datas interpretadas.',
      );
    }
    final included = result.includedEntries;
    if (included.isEmpty) {
      throw ArgumentError('Nenhuma data válida selecionada para salvar.');
    }
    if (result.memberUid.startsWith('pending_')) {
      throw const CoupleSpaceException(
        'Vincule o segundo integrante antes de salvar escalas para ele(a).',
      );
    }

    final now = currentLocalTime;
    final actor = activeViewer;
    final memberUid = result.memberUid;
    final memberName = result.memberName;
    final coupleId = isAuthenticated ? _requireActiveCoupleId() : 'demo_couple';

    final List<WorkShiftModel> shiftsToUpsert = [];
    final List<String> addedDayOffKeys = [];

    for (final entry in included) {
      final dt = DateTime(entry.date!.year, entry.date!.month, entry.date!.day);
      final dateKey = WorkShiftModel.formatDateKey(dt);
      final shiftType = entry.kind.toWorkShiftType();
      final isOff = shiftType.isOff;
      if (isOff) {
        addedDayOffKeys.add(dateKey);
      }

      shiftsToUpsert.add(
        WorkShiftModel(
          id: 'shift_${memberUid}_$dateKey',
          coupleId: coupleId,
          memberUid: memberUid,
          memberName: memberName,
          date: dt,
          startTimeMinutes: isOff ? 0 : (entry.startTimeMinutes ?? 8 * 60),
          endTimeMinutes: isOff ? 0 : (entry.endTimeMinutes ?? 17 * 60),
          breakDurationMinutes: isOff ? 0 : 60,
          shiftType: shiftType,
          notes: 'Adicionado por ${result.sourceKind == "image" ? "imagem" : "texto"} após confirmação',
          scope: visibility,
          sourceType: isOff
              ? sourceType
              : (entry.hasExplicitHours ? sourceType : 'text_work_all_day'),
          createdAt: now,
          updatedAt: now,
          updatedByUid: actor.uid,
        ),
      );
    }

    final firstDate = included.first.date!;
    final monthKey = DayOffChangeHistoryEntry.formatMonthKey(firstDate);
    final summary =
        '$memberName ($monthKey): +${shiftsToUpsert.length} dia(s) via ${result.sourceKind == "image" ? "imagem" : "texto"}';

    if (!isAuthenticated) {
      for (final s in shiftsToUpsert) {
        _demoWorkShifts.removeWhere(
          (existing) =>
              existing.id == s.id ||
              (existing.memberUid == s.memberUid &&
                  existing.dateKey == s.dateKey),
        );
        _demoWorkShifts.add(s);
      }
      _demoDayOffHistory.insert(
        0,
        DayOffChangeHistoryEntry(
          id: _nextLocalId('dofh'),
          coupleId: coupleId,
          memberUid: memberUid,
          memberName: memberName,
          actorUid: actor.uid,
          actorName: actor.displayName,
          monthKey: monthKey,
          addedDateKeys: addedDayOffKeys,
          removedDateKeys: const [],
          sourceType: sourceType,
          summary: summary,
          createdAt: now,
          scope: visibility,
        ),
      );
      notifyListeners();
      return shiftsToUpsert;
    }

    return _runGuarded(
      () => _planningRepository.saveDayOffCalendarBatch(
        coupleId: coupleId,
        memberUid: memberUid,
        memberName: memberName,
        actorUid: actor.uid,
        actorName: actor.displayName,
        monthKey: monthKey,
        shiftsToUpsert: shiftsToUpsert,
        shiftIdsToDelete: const [],
        addedDateKeys: addedDayOffKeys,
        removedDateKeys: const [],
        sourceType: sourceType,
        summary: summary,
        scope: visibility,
      ),
    );
  }

  /// Envia a avaliação individual do integrante ativo para o encontro finalizado.
  Future<EncounterEvaluationSummary> submitMyEncounterEvaluation({
    required EncounterEvaluationRequestModel request,
    required int rating,
    required String whatLikedMost,
    required List<String> likedTags,
    required String howFelt,
    required List<String> feelingTags,
    required String whatCouldBeBetter,
    required List<String> improvementTags,
    String messageToPartner = '',
  }) async {
    if (rating < 1 || rating > 5) {
      throw ArgumentError('Escolha uma nota de 1 a 5 estrelas.');
    }

    final actor = activeViewer;
    final encounterKey = request.encounterKey;
    if (_submittingEvaluationKeys.contains(encounterKey)) {
      throw const CoupleSpaceException(
        'Você já enviou sua avaliação para este encontro.',
        code: 'already-exists',
      );
    }

    final existingSummary = encounterEvaluations
        .where((e) =>
            e.request.id == request.id ||
            e.request.encounterKey == encounterKey)
        .firstOrNull;
    final effectiveRequest = existingSummary?.request ?? request;

    if (existingSummary?.myEvaluation != null ||
        effectiveRequest.hasSubmitted(actor.uid)) {
      if (isAuthenticated &&
          existingSummary?.myEvaluation != null &&
          !request.hasSubmitted(actor.uid)) {
        await _planningRepository.repairEvaluationRequestState(
          request: effectiveRequest,
          confirmedSubmittedUids: <String>[
            ...effectiveRequest.normalizedSubmittedUids,
            actor.uid,
          ],
          actorUid: actor.uid,
        );
      }
      throw const CoupleSpaceException(
        'Você já enviou sua avaliação para este encontro.',
        code: 'already-exists',
      );
    }

    _submittingEvaluationKeys.add(encounterKey);
    try {
      final now = currentLocalTime;
      final respId = 'evalresp_${encounterKey}_${actor.uid}';

      final response = EncounterPartnerEvaluationModel(
        id: respId,
        coupleId: effectiveRequest.coupleId,
        encounterKey: encounterKey,
        eventId: effectiveRequest.eventId,
        occurrenceDateKey: effectiveRequest.occurrenceDateKey,
        eventTitle: effectiveRequest.eventTitle,
        authorUid: actor.uid,
        authorName: actor.displayName,
        rating: rating,
        whatLikedMost: whatLikedMost.trim(),
        likedTags: likedTags,
        howFelt: howFelt.trim(),
        feelingTags: feelingTags,
        whatCouldBeBetter: whatCouldBeBetter.trim(),
        improvementTags: improvementTags,
        messageToPartner: messageToPartner.trim(),
        submittedAt: now,
        updatedAt: now,
        scope: VisibilityScope.privateScope,
      );

      final partnerUids = <String>{
        for (final m in _coupleMembers)
          if (_isValidEvaluationUid(m.userId)) m.userId,
        if (_isValidEvaluationUid(bluePartnerProfile.uid))
          bluePartnerProfile.uid,
        if (_isValidEvaluationUid(pinkPartnerProfile.uid))
          pinkPartnerProfile.uid,
        for (final u in effectiveRequest.participantUids)
          if (_isValidEvaluationUid(u)) u,
        if (_isValidEvaluationUid(actor.uid)) actor.uid,
      }.toList();

      if (!isAuthenticated) {
        final subs = <String>{
          ...effectiveRequest.normalizedSubmittedUids,
          actor.uid,
        }.toList();
        final both = subs.length >= 2;
        final reqIdx = _demoEvaluationRequests
            .indexWhere((r) => r.id == effectiveRequest.id);
        final updatedReq = effectiveRequest.copyWith(
          participantUids: partnerUids,
          submittedUids: subs,
          updatedAt: now,
          updatedByUid: actor.uid,
        );
        if (reqIdx >= 0) {
          _demoEvaluationRequests[reqIdx] = updatedReq;
        } else {
          _demoEvaluationRequests.add(updatedReq);
        }

        final savedResp = response.copyWith(
          scope: both
              ? VisibilityScope.individualTransparent
              : VisibilityScope.privateScope,
        );
        _demoEvaluationResponses.removeWhere((r) => r.id == respId);
        _demoEvaluationResponses.add(savedResp);
        if (both) {
          for (int i = 0; i < _demoEvaluationResponses.length; i++) {
            if (_demoEvaluationResponses[i].encounterKey == encounterKey) {
              _demoEvaluationResponses[i] =
                  _demoEvaluationResponses[i].copyWith(
                scope: VisibilityScope.individualTransparent,
              );
            }
          }
        }
        notifyListeners();
        return encounterEvaluations
            .firstWhere((e) => e.request.id == effectiveRequest.id);
      }

      await _runGuarded(
        () => _planningRepository.submitEncounterEvaluation(
          request: effectiveRequest,
          response: response,
          partnerUids: partnerUids,
        ),
      );
      return encounterEvaluations
              .where((e) => e.request.id == effectiveRequest.id)
              .firstOrNull ??
          EncounterEvaluationSummary(
            request: effectiveRequest.copyWith(
              submittedUids: <String>{
                ...effectiveRequest.normalizedSubmittedUids,
                actor.uid,
              }.toList(),
            ),
            myEvaluation: response,
            partnerEvaluation: null,
          );
    } finally {
      _submittingEvaluationKeys.remove(encounterKey);
    }
  }

  Future<void> updateEncounterReminder({
    required EncounterEvaluationRequestModel request,
    required bool enabled,
    required int intervalHours,
    bool sendReminderNow = false,
  }) async {
    final actor = activeViewer;
    final partnerName = otherPartnerProfile.displayName;
    final reminderMsg = sendReminderNow
        ? '${actor.displayName} está aguardando sua resposta em "Como foi nosso encontro?" (${request.eventTitle}).'
        : null;

    if (!isAuthenticated) {
      final idx = _demoEvaluationRequests.indexWhere((r) => r.id == request.id);
      if (idx >= 0) {
        final remSet = <String>{...request.reminderEnabledForUids};
        if (enabled) {
          remSet.addAll(request.participantUids);
        } else {
          remSet.remove(actor.uid);
        }
        _demoEvaluationRequests[idx] = request.copyWith(
          reminderEnabledForUids: remSet.toList(),
          reminderIntervalHours: intervalHours,
          lastReminderSentAt:
              sendReminderNow ? currentLocalTime : request.lastReminderSentAt,
          updatedAt: currentLocalTime,
          updatedByUid: actor.uid,
        );
      }
      if (reminderMsg != null) {
        await _notificationService.showLocalNotification(
          preferences: _notificationPreferences,
          uniqueKey: 'ev_rem_now_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Lembrete para $partnerName',
          body: reminderMsg,
        );
      }
      notifyListeners();
      return;
    }

    return _runGuarded(
      () => _planningRepository.updateEvaluationReminderPreferences(
        request: request,
        actorUid: actor.uid,
        enabled: enabled,
        intervalHours: intervalHours,
        notifyPartnerMessage: reminderMsg,
      ),
    );
  }

  @override
  void dispose() {
    _routineClockTimer?.cancel();
    _authSub?.cancel();
    _cancelCoupleStreams();
    coupleExperienceController.dispose();
    communicationController.dispose();
    ourAiController.dispose();
    unawaited(_pushCoordinator.dispose());
    super.dispose();
  }

  void _initDemonstrativeData() {
    final now = DateTime.now();
    final currentMonthDate = DateTime(now.year, now.month, 10);

    _demoCategories = FinanceCategoryModel.defaultCategories(
      coupleId: 'demo_couple',
      ownerUid: partnerA.uid,
    );

    _demoGoalCategories = GoalCategoryModel.defaultCategories(
      coupleId: 'demo_couple',
      ownerUid: partnerA.uid,
    );

    _demoBudgets = {
      _selectedFinanceMonthKey: FinanceBudgetModel(
        id: _selectedFinanceMonthKey,
        coupleId: 'demo_couple',
        monthKey: _selectedFinanceMonthKey,
        overallMonthlyLimit: 3500.00,
        categoryLimits: const {
          'Moradia': 1200.00,
          'Alimentação': 900.00,
          'Presentes': 400.00,
        },
        audit: AuditMetadata(
          ownerUid: partnerA.uid,
          createdBy: partnerA.uid,
          updatedBy: partnerB.uid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.shared,
        ),
      ),
    };

    _demoDetailedTransactions = [
      FinanceTransactionModel(
        id: 'demo_fin_1',
        coupleId: 'demo_couple',
        title: '[DEMO] Reserva Mensal do Casal',
        categoryName: 'Moradia',
        amount: 4200.00,
        isIncome: true,
        transactionDate: currentMonthDate,
        responsibleUid: partnerA.uid,
        notes: 'Aporte mensal conjunto para despesas e investimentos',
        incomeSource: 'Salário Conjunto',
        audit: AuditMetadata(
          ownerUid: partnerA.uid,
          createdBy: partnerA.uid,
          updatedBy: partnerB.uid,
          createdAt: now.subtract(const Duration(days: 2)),
          updatedAt: now.subtract(const Duration(hours: 3)),
          visibility: VisibilityScope.shared,
        ),
      ),
      FinanceTransactionModel(
        id: 'demo_fin_2',
        coupleId: 'demo_couple',
        title: '[DEMO] Mercado & Casa',
        categoryName: 'Alimentação',
        amount: 950.00,
        isIncome: false,
        transactionDate: currentMonthDate.subtract(const Duration(days: 1)),
        responsibleUid: partnerB.uid,
        notes: 'Compras do mês divididas 50/50',
        paymentMethod: 'Cartão de Crédito',
        split: ExpenseSplitBreakdown.equal5050(
          totalAmount: 950.00,
          partnerAUid: partnerA.uid,
          partnerBUid: partnerB.uid,
          partnerAPaidAmount: 475.00,
          partnerBPaidAmount: 475.00,
        ),
        audit: AuditMetadata(
          ownerUid: partnerB.uid,
          createdBy: partnerB.uid,
          updatedBy: partnerB.uid,
          createdAt: now.subtract(const Duration(days: 1)),
          updatedAt: now.subtract(const Duration(days: 1)),
          visibility: VisibilityScope.shared,
        ),
      ),
      FinanceTransactionModel(
        id: 'demo_fin_3',
        coupleId: 'demo_couple',
        title: '[DEMO] Carteira Pessoal (Azul)',
        categoryName: 'Outros',
        amount: 1850.00,
        isIncome: true,
        transactionDate: currentMonthDate.subtract(const Duration(days: 3)),
        responsibleUid: partnerA.uid,
        notes: 'Renda individual visível com transparência',
        incomeSource: 'Salário / Freelance',
        audit: AuditMetadata(
          ownerUid: partnerA.uid,
          createdBy: partnerA.uid,
          updatedBy: partnerA.uid,
          createdAt: now.subtract(const Duration(days: 4)),
          updatedAt: now.subtract(const Duration(days: 4)),
          visibility: VisibilityScope.individualTransparent,
        ),
      ),
      FinanceTransactionModel(
        id: 'demo_fin_4',
        coupleId: 'demo_couple',
        title: '[DEMO] Carteira Pessoal (Rosa)',
        categoryName: 'Outros',
        amount: 1920.00,
        isIncome: true,
        transactionDate: currentMonthDate.subtract(const Duration(days: 3)),
        responsibleUid: partnerB.uid,
        notes: 'Renda individual visível com transparência',
        incomeSource: 'Salário / Bônus',
        audit: AuditMetadata(
          ownerUid: partnerB.uid,
          createdBy: partnerB.uid,
          updatedBy: partnerB.uid,
          createdAt: now.subtract(const Duration(days: 4)),
          updatedAt: now.subtract(const Duration(days: 4)),
          visibility: VisibilityScope.individualTransparent,
        ),
      ),
      FinanceTransactionModel(
        id: 'demo_fin_5',
        coupleId: 'demo_couple',
        title: '[DEMO] Surpresa de Aniversário (Secreta)',
        categoryName: 'Presentes',
        amount: 380.00,
        isIncome: false,
        transactionDate: currentMonthDate,
        responsibleUid: partnerA.uid,
        notes: 'Presente surpresa visível apenas ao Perfil Azul',
        paymentMethod: 'PIX',
        split: ExpenseSplitBreakdown.singleResponsible(
          totalAmount: 380.00,
          responsibleUid: partnerA.uid,
          partnerAUid: partnerA.uid,
          partnerBUid: partnerB.uid,
        ),
        audit: AuditMetadata(
          ownerUid: partnerA.uid,
          createdBy: partnerA.uid,
          updatedBy: partnerA.uid,
          createdAt: now.subtract(const Duration(hours: 2)),
          updatedAt: now.subtract(const Duration(hours: 2)),
          visibility: VisibilityScope.privateScope,
        ),
      ),
    ];

    _demoDetailedGoals = [
      DetailedGoalModel(
        id: 'demo_goal_1',
        coupleId: 'demo_couple',
        title: '[DEMO] Viagem dos Sonhos • Inverno',
        description: 'Meta conjunta com aportes mensais dos dois',
        coverImageKey: 'cover_travel',
        categoryName: 'Viagens',
        targetAmount: 10000.00,
        initialSavedAmount: 3000.00,
        currentAmount: 6800.00,
        startDate: now.subtract(const Duration(days: 45)),
        endDate: now.add(const Duration(days: 150)),
        responsibleUid: partnerA.uid,
        isSharedType: true,
        colorHex: '#F078B5',
        isArchived: false,
        contributions: [
          GoalContributionModel(
            id: 'demo_gc_1',
            goalId: 'demo_goal_1',
            coupleId: 'demo_couple',
            authorUid: partnerA.uid,
            authorName: partnerA.displayName,
            amount: 2000.00,
            isWithdrawal: false,
            description: 'Aporte passagens aéreas',
            operationDate: now.subtract(const Duration(days: 15)),
            createdAt: now.subtract(const Duration(days: 15)),
            updatedAt: now.subtract(const Duration(days: 15)),
          ),
          GoalContributionModel(
            id: 'demo_gc_2',
            goalId: 'demo_goal_1',
            coupleId: 'demo_couple',
            authorUid: partnerB.uid,
            authorName: partnerB.displayName,
            amount: 1800.00,
            isWithdrawal: false,
            description: 'Aporte hospedagem chalé',
            operationDate: now.subtract(const Duration(days: 5)),
            createdAt: now.subtract(const Duration(days: 5)),
            updatedAt: now.subtract(const Duration(days: 5)),
          ),
        ],
        audit: AuditMetadata(
          ownerUid: partnerA.uid,
          createdBy: partnerA.uid,
          updatedBy: partnerB.uid,
          createdAt: now.subtract(const Duration(days: 45)),
          updatedAt: now.subtract(const Duration(days: 1)),
          visibility: VisibilityScope.shared,
        ),
      ),
      DetailedGoalModel(
        id: 'demo_goal_2',
        coupleId: 'demo_couple',
        title: '[DEMO] Upgrade Setup & Estudos',
        description: 'Meta individual visível ao casal',
        coverImageKey: 'cover_tech',
        categoryName: 'Estudos',
        targetAmount: 4000.00,
        initialSavedAmount: 2400.00,
        currentAmount: 2400.00,
        startDate: now.subtract(const Duration(days: 20)),
        endDate: now.add(const Duration(days: 90)),
        responsibleUid: partnerB.uid,
        isSharedType: false,
        colorHex: '#5C8DF6',
        isArchived: false,
        contributions: const [],
        audit: AuditMetadata(
          ownerUid: partnerB.uid,
          createdBy: partnerB.uid,
          updatedBy: partnerB.uid,
          createdAt: now.subtract(const Duration(days: 20)),
          updatedAt: now.subtract(const Duration(days: 3)),
          visibility: VisibilityScope.individualTransparent,
        ),
      ),
      DetailedGoalModel(
        id: 'demo_goal_3',
        coupleId: 'demo_couple',
        title: '[DEMO] Fundo Surpresa Aliança',
        description: 'Visível exclusivamente ao Perfil Azul',
        coverImageKey: 'cover_ring',
        categoryName: 'Presentes',
        targetAmount: 2500.00,
        initialSavedAmount: 1500.00,
        currentAmount: 1500.00,
        startDate: now.subtract(const Duration(days: 10)),
        endDate: now.add(const Duration(days: 60)),
        responsibleUid: partnerA.uid,
        isSharedType: false,
        colorHex: '#E57399',
        isArchived: false,
        contributions: const [],
        audit: AuditMetadata(
          ownerUid: partnerA.uid,
          createdBy: partnerA.uid,
          updatedBy: partnerA.uid,
          createdAt: now.subtract(const Duration(days: 10)),
          updatedAt: now.subtract(const Duration(days: 1)),
          visibility: VisibilityScope.privateScope,
        ),
      ),
    ];

    _demoEvents = [
      PlanningEventItem(
        id: 'demo_evt_1',
        title: '[DEMO] Jantar & Revisão Mensal do Casal',
        dateTimeLabel: 'Sexta, 20:00',
        locationOrNote: 'Revisar metas e planejar fim de semana',
        typeLabel: 'Compromisso Conjunto',
        audit: AuditMetadata(
          ownerUid: partnerB.uid,
          createdBy: partnerB.uid,
          updatedBy: partnerA.uid,
          createdAt: now.subtract(const Duration(days: 3)),
          updatedAt: now.subtract(const Duration(hours: 6)),
          visibility: VisibilityScope.shared,
        ),
      ),
      PlanningEventItem(
        id: 'demo_evt_2',
        title: '[DEMO] Manutenção Preventiva & Compras Casa',
        dateTimeLabel: 'Sábado, 10:30',
        locationOrNote: 'Lista compartilhada sincronizada',
        typeLabel: 'Tarefa / Rotina',
        audit: AuditMetadata(
          ownerUid: partnerA.uid,
          createdBy: partnerA.uid,
          updatedBy: partnerA.uid,
          createdAt: now.subtract(const Duration(days: 2)),
          updatedAt: now.subtract(const Duration(days: 2)),
          visibility: VisibilityScope.shared,
        ),
      ),
    ];

    _demoActivities = [
      ActivityLogItem(
        id: 'demo_act_1',
        actionTitle: '[DEMO] Atualizou aporte em "Viagem dos Sonhos"',
        moduleName: 'Metas',
        timeAgoLabel: 'Há 2 horas',
        audit: AuditMetadata(
          ownerUid: partnerA.uid,
          createdBy: partnerA.uid,
          updatedBy: partnerB.uid,
          createdAt: now.subtract(const Duration(hours: 2)),
          updatedAt: now.subtract(const Duration(hours: 2)),
          visibility: VisibilityScope.shared,
        ),
      ),
      ActivityLogItem(
        id: 'demo_act_2',
        actionTitle: '[DEMO] Registrou despesa "Mercado & Casa"',
        moduleName: 'Finanças',
        timeAgoLabel: 'Ontem',
        audit: AuditMetadata(
          ownerUid: partnerB.uid,
          createdBy: partnerB.uid,
          updatedBy: partnerB.uid,
          createdAt: now.subtract(const Duration(days: 1)),
          updatedAt: now.subtract(const Duration(days: 1)),
          visibility: VisibilityScope.shared,
        ),
      ),
      ActivityLogItem(
        id: 'demo_act_3',
        actionTitle: '[DEMO] Registrou item privado em Finanças',
        moduleName: 'Finanças (Privado)',
        timeAgoLabel: 'Há 2 horas',
        audit: AuditMetadata(
          ownerUid: partnerA.uid,
          createdBy: partnerA.uid,
          updatedBy: partnerA.uid,
          createdAt: now.subtract(const Duration(hours: 2)),
          updatedAt: now.subtract(const Duration(hours: 2)),
          visibility: VisibilityScope.privateScope,
        ),
      ),
    ];

    final today = DateTime(now.year, now.month, now.day);
    _demoDetailedPlanningEvents = [
      DetailedPlanningEventModel(
        id: 'demo_pev_1',
        coupleId: 'demo_couple',
        title: '[DEMO] Jantar & Revisão Mensal do Casal',
        description: 'Revisar metas do mês e planejar roteiro do fim de semana',
        eventDate: today.add(const Duration(days: 1)),
        startTimeMinutes: 20 * 60,
        endTimeMinutes: 22 * 60,
        location: 'Bistrô Jardim Floral',
        category: 'Encontro',
        ownerUid: partnerB.uid,
        responsibleUid: partnerB.uid,
        responsibleName: partnerB.displayName,
        participantUids: [partnerA.uid, partnerB.uid],
        reminderMinutesBefore: 60,
        recurrence: EventRecurrenceType.none,
        customIntervalDays: 7,
        excludedDateKeys: const [],
        isCancelled: false,
        scope: VisibilityScope.shared,
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(hours: 5)),
        updatedByUid: partnerA.uid,
      ),
      DetailedPlanningEventModel(
        id: 'demo_pev_2',
        coupleId: 'demo_couple',
        title: '[DEMO] Aniversário de Namoro • Especial',
        description: 'Comemoração mensal recorrente do casal',
        eventDate: today.add(const Duration(days: 5)),
        startTimeMinutes: 19 * 60 + 30,
        endTimeMinutes: 22 * 60 + 30,
        location: 'Mirante da Serra',
        category: 'Aniversário',
        ownerUid: partnerA.uid,
        responsibleUid: partnerA.uid,
        responsibleName: partnerA.displayName,
        participantUids: [partnerA.uid, partnerB.uid],
        reminderMinutesBefore: 120,
        recurrence: EventRecurrenceType.monthly,
        customIntervalDays: 30,
        excludedDateKeys: const [],
        isCancelled: false,
        scope: VisibilityScope.shared,
        createdAt: now.subtract(const Duration(days: 10)),
        updatedAt: now.subtract(const Duration(days: 2)),
        updatedByUid: partnerA.uid,
      ),
      DetailedPlanningEventModel(
        id: 'demo_pev_3',
        coupleId: 'demo_couple',
        title: '[DEMO] Encomenda Surpresa Joalheria',
        description: 'Compromisso privado visível apenas ao Perfil Azul',
        eventDate: today.add(const Duration(days: 3)),
        startTimeMinutes: 14 * 60,
        endTimeMinutes: 15 * 60,
        location: 'Shopping Central',
        category: 'Outros',
        ownerUid: partnerA.uid,
        responsibleUid: partnerA.uid,
        responsibleName: partnerA.displayName,
        participantUids: [partnerA.uid],
        reminderMinutesBefore: 30,
        recurrence: EventRecurrenceType.none,
        customIntervalDays: 7,
        excludedDateKeys: const [],
        isCancelled: false,
        scope: VisibilityScope.privateScope,
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now.subtract(const Duration(days: 1)),
        updatedByUid: partnerA.uid,
      ),
    ];

    _demoTaskLists = [
      SharedTaskListModel(
        id: 'tlist_demo_casa',
        coupleId: 'demo_couple',
        name: 'Compras & Casa',
        description: 'Itens essenciais de mercado e organização semanal',
        colorHex: '#F078B5',
        ownerUid: partnerA.uid,
        scope: VisibilityScope.shared,
        createdAt: now.subtract(const Duration(days: 7)),
        updatedAt: now.subtract(const Duration(days: 1)),
        updatedByUid: partnerB.uid,
      ),
      SharedTaskListModel(
        id: 'tlist_demo_viagem',
        coupleId: 'demo_couple',
        name: 'Preparativos Serra Gaúcha',
        description: 'Checklist antes do embarque do casal',
        colorHex: '#397BFA',
        ownerUid: partnerB.uid,
        scope: VisibilityScope.shared,
        createdAt: now.subtract(const Duration(days: 5)),
        updatedAt: now.subtract(const Duration(days: 1)),
        updatedByUid: partnerB.uid,
      ),
    ];

    _demoDetailedTasks = [
      DetailedTaskModel(
        id: 'demo_task_1',
        coupleId: 'demo_couple',
        title: '[DEMO] Confirmar reserva da pousada para a folga conjunta',
        description: 'Garantir check-in antecipado para sábado',
        ownerUid: partnerA.uid,
        ownerName: partnerA.displayName,
        assignedToUid: partnerB.uid,
        assignedToName: partnerB.displayName,
        dueDate: today.add(const Duration(days: 1)),
        priority: TaskPriority.high,
        category: 'Viagem',
        listId: 'tlist_demo_viagem',
        listName: 'Preparativos Serra Gaúcha',
        status: TaskWorkflowStatus.inProgress,
        scope: VisibilityScope.shared,
        changeLog: [
          TaskChangeLogEntry(
            id: 'log_1',
            actorUid: partnerA.uid,
            actorName: partnerA.displayName,
            actionLabel: 'Criou e atribuiu a Perfil Rosa',
            timestamp: now.subtract(const Duration(days: 2)),
          ),
        ],
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(hours: 4)),
        updatedByUid: partnerB.uid,
      ),
      DetailedTaskModel(
        id: 'demo_task_2',
        coupleId: 'demo_couple',
        title: '[DEMO] Reposição semanal de frutas e café especial',
        description: 'Passar no empório após o expediente',
        ownerUid: partnerB.uid,
        ownerName: partnerB.displayName,
        assignedToUid: partnerA.uid,
        assignedToName: partnerA.displayName,
        dueDate: today.subtract(const Duration(days: 1)),
        priority: TaskPriority.urgent,
        category: 'Compras',
        listId: 'tlist_demo_casa',
        listName: 'Compras & Casa',
        status: TaskWorkflowStatus.pending,
        scope: VisibilityScope.shared,
        changeLog: [
          TaskChangeLogEntry(
            id: 'log_2',
            actorUid: partnerB.uid,
            actorName: partnerB.displayName,
            actionLabel: 'Criou tarefa na lista Compras & Casa',
            timestamp: now.subtract(const Duration(days: 3)),
          ),
        ],
        createdAt: now.subtract(const Duration(days: 3)),
        updatedAt: now.subtract(const Duration(days: 1)),
        updatedByUid: partnerB.uid,
      ),
    ];

    // Escalas demonstrativas para os próximos 7 dias (com folgas em comum no fim de semana)
    _demoWorkShifts = [];
    for (int offset = 0; offset < 7; offset++) {
      final d = today.add(Duration(days: offset));
      final isWeekend =
          d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
      final dateKey = WorkShiftModel.formatDateKey(d);
      _demoWorkShifts.add(
        WorkShiftModel(
          id: 'shift_${partnerA.uid}_$dateKey',
          coupleId: 'demo_couple',
          memberUid: partnerA.uid,
          memberName: partnerA.displayName,
          date: d,
          startTimeMinutes: isWeekend ? 0 : 8 * 60,
          endTimeMinutes: isWeekend ? 0 : 17 * 60,
          breakDurationMinutes: isWeekend ? 0 : 60,
          shiftType: isWeekend ? WorkShiftType.dayOff : WorkShiftType.work,
          notes: isWeekend ? 'Folga fim de semana' : 'Turno comercial',
          scope: VisibilityScope.shared,
          sourceType: 'manual',
          createdAt: now,
          updatedAt: now,
          updatedByUid: partnerA.uid,
        ),
      );
      _demoWorkShifts.add(
        WorkShiftModel(
          id: 'shift_${partnerB.uid}_$dateKey',
          coupleId: 'demo_couple',
          memberUid: partnerB.uid,
          memberName: partnerB.displayName,
          date: d,
          startTimeMinutes: isWeekend ? 0 : 9 * 60,
          endTimeMinutes: isWeekend ? 0 : 18 * 60,
          breakDurationMinutes: isWeekend ? 0 : 60,
          shiftType: isWeekend ? WorkShiftType.dayOff : WorkShiftType.remote,
          notes: isWeekend ? 'Folga conjunta' : 'Expediente remoto',
          scope: VisibilityScope.shared,
          sourceType: 'manual',
          createdAt: now,
          updatedAt: now,
          updatedByUid: partnerB.uid,
        ),
      );
    }

    _demoTripPlans = [
      TripPlanModel(
        id: 'trip_demo_1',
        coupleId: 'demo_couple',
        name: '[DEMO] Escapada Romântica de Fim de Semana',
        destination: 'Campos do Jordão • SP',
        departureDate: today.add(const Duration(days: 2)),
        returnDate: today.add(const Duration(days: 4)),
        plannedBudget: 1850.00,
        notes: 'Aproveitar a próxima folga em comum identificada na escala',
        checklist: const [
          TripChecklistItem(
            id: 'chk_1',
            label: 'Documentos e reservas impressas/PDF',
            isChecked: true,
          ),
          TripChecklistItem(
            id: 'chk_2',
            label: 'Casacos térmicos e calçados confortáveis',
            isChecked: false,
          ),
          TripChecklistItem(
            id: 'chk_3',
            label: 'Carregadores portáteis e câmera',
            isChecked: false,
          ),
        ],
        linkedTaskIds: const ['demo_task_1'],
        linkedEventIds: const ['demo_pev_1'],
        ownerUid: partnerA.uid,
        scope: VisibilityScope.shared,
        createdAt: now.subtract(const Duration(days: 4)),
        updatedAt: now.subtract(const Duration(hours: 6)),
        updatedByUid: partnerB.uid,
      ),
    ];
  }
}
