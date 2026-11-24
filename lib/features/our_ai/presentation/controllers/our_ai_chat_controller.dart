import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../core/models/visibility_scope.dart';
import '../../../finance/data/models/finance_transaction_model.dart';
import '../../../goals/data/models/detailed_goal_model.dart';
import '../../../planning/data/models/planning_event_model.dart';
import '../../../planning/data/models/planning_task_model.dart';
import '../../../planning/data/models/trip_plan_model.dart';
import '../../../planning/data/services/couple_routine_status_service.dart';
import '../../../planning/data/services/schedule_comparison_service.dart';
import '../../data/models/our_ai_attachment_model.dart';
import '../../data/models/our_ai_memory_model.dart';
import '../../data/models/our_ai_message_model.dart';
import '../../data/models/our_ai_thread_summary_model.dart';
import '../../data/models/our_ai_usage_model.dart';
import '../../data/repositories/our_ai_gateway_repository.dart';
import '../../data/repositories/our_ai_repository.dart';
import '../../data/services/our_ai_action_confirmation_service.dart';
import '../../data/services/our_ai_attachment_native_channel.dart';
import '../../data/services/our_ai_attachment_processor_service.dart';
import '../../data/services/our_ai_context_builder_service.dart';
import '../../data/services/our_ai_memory_service.dart';
import '../../data/services/our_ai_orchestrator_service.dart';
import '../../data/services/our_ai_proactive_suggestions_service.dart';
import '../../data/services/our_ai_tool_dispatcher_service.dart';
import '../../data/services/our_ai_tool_registry.dart';
import '../../data/services/our_ai_tool_validators.dart';
import '../../data/services/our_ai_workspace_bridge.dart';
import '../../data/services/our_ai_write_tools.dart';
import '../../data/models/our_ai_pending_action_model.dart';

/// Dados de contexto atuais dos módulos já concluídos do OUR SPACE (Início,
/// Finanças, Metas e Planejamento), sem acoplar diretamente a UI ao controller raiz.
class OurAiWorkspaceContextData {
  const OurAiWorkspaceContextData({
    required this.coupleName,
    required this.visibleTransactions,
    required this.visibleGoals,
    required this.visibleEvents,
    required this.visibleTasks,
    required this.visibleTrips,
    required this.sharedBalance,
    this.viewerIndividualBalance,
    this.nextSharedEncounter,
    this.availabilityReport,
  });

  final String coupleName;
  final List<FinanceTransactionModel> visibleTransactions;
  final List<DetailedGoalModel> visibleGoals;
  final List<DetailedPlanningEventModel> visibleEvents;
  final List<DetailedTaskModel> visibleTasks;
  final List<TripPlanModel> visibleTrips;
  final double sharedBalance;
  final double? viewerIndividualBalance;
  final NextEncounterSummary? nextSharedEncounter;
  final CoupleAvailabilityReport? availabilityReport;
}

/// Controlador completo da OUR AI (Fase 3):
/// - Gerencia alternância entre Chat Individual e Chat Compartilhado.
/// - Mantém sincronização em tempo real com Firestore (`FirebaseOurAiRepository`).
/// - Conecta-se ao Cloudflare Worker Gateway (`EdgeOpenAiGatewayRepository`) quando autenticado.
/// - Gerencia memórias privadas e compartilhadas sem vazamentos.
class OurAiChatController extends ChangeNotifier {
  OurAiChatController({
    required this.repository,
    OurAiGatewayRepository? authenticatedGatewayRepository,
    OurAiGatewayRepository? simulatedGatewayRepository,
    this.memoryService = const OurAiMemoryService(),
    this.contextBuilderService = const OurAiContextBuilderService(),
    OurAiToolDispatcherService? toolDispatcherService,
    OurAiActionConfirmationService? actionConfirmationService,
    OurAiAttachmentProcessorService? attachmentProcessorService,
    this.autoPruneAttachmentCache = true,
    this.workspaceContextProvider,
    this.workspaceBridgeProvider,
  })  : _authenticatedGatewayRepository =
            authenticatedGatewayRepository ?? EdgeOpenAiGatewayRepository(),
        _injectedSimulatedGatewayRepository = simulatedGatewayRepository,
        toolDispatcherService =
            toolDispatcherService ?? OurAiToolDispatcherService(),
        actionConfirmationService =
            actionConfirmationService ?? OurAiActionConfirmationService(),
        attachmentProcessorService =
            attachmentProcessorService ?? OurAiAttachmentProcessorService();

  final OurAiRepository repository;
  final OurAiGatewayRepository _authenticatedGatewayRepository;
  final OurAiGatewayRepository? _injectedSimulatedGatewayRepository;
  late final OurAiGatewayRepository _simulatedGatewayRepository =
      _injectedSimulatedGatewayRepository ??
          SimulatedOurAiGatewayRepository(
            toolDispatcherService: toolDispatcherService,
            workspaceBridgeProvider: () => workspaceBridgeProvider?.call(),
          );
  final OurAiMemoryService memoryService;
  final OurAiContextBuilderService contextBuilderService;
  final OurAiToolDispatcherService toolDispatcherService;
  late final OurAiOrchestratorService orchestratorService =
      OurAiOrchestratorService(dispatcher: toolDispatcherService);
  final OurAiProactiveSuggestionsService proactiveSuggestionsService =
      const OurAiProactiveSuggestionsService();

  bool _proactiveSuggestionsEnabled = true;
  bool get proactiveSuggestionsEnabled => _proactiveSuggestionsEnabled;

  void setProactiveSuggestionsEnabled(bool enabled) {
    if (_proactiveSuggestionsEnabled == enabled) return;
    _proactiveSuggestionsEnabled = enabled;
    notifyListeners();
  }

  List<OurAiOrchestrationStep> _lastOrchestrationSteps = const [];
  List<OurAiOrchestrationStep> get lastOrchestrationSteps =>
      _lastOrchestrationSteps;

  List<OurAiProactiveSuggestion> get proactiveSuggestions {
    final bridge = workspaceBridgeProvider?.call();
    if (bridge == null) return const [];
    return proactiveSuggestionsService.buildSuggestions(
      bridge: bridge,
      threadKind: activeThreadKind,
      enabled: _proactiveSuggestionsEnabled,
    );
  }
  final OurAiActionConfirmationService actionConfirmationService;
  final OurAiAttachmentProcessorService attachmentProcessorService;
  final bool autoPruneAttachmentCache;

  OurAiWorkspaceContextData Function()? workspaceContextProvider;
  OurAiWorkspaceBridge Function()? workspaceBridgeProvider;

  OurAiThreadKind _activeThreadKind = OurAiThreadKind.individual;
  OurAiThreadKind get activeThreadKind => _activeThreadKind;

  /// No Chat Compartilhado, mensagens entre os integrantes NÃO acionam a IA por padrão.
  /// A IA só é chamada quando o usuário ativa esta opção, usa `@ourai` / `/ai`,
  /// ou envia uma sugestão rápida/reenvio explícito.
  bool _askAiInSharedThread = false;
  bool get askAiInSharedThread => _askAiInSharedThread;

  String? _boundCoupleId;
  String? _boundViewerUid;
  String _viewerName = 'Integrante';
  bool _viewerIsBlueTheme = true;
  bool _isAuthenticatedSession = false;
  bool _hasCoupleSpace = false;

  String? get boundCoupleId => _boundCoupleId;
  String? get boundViewerUid => _boundViewerUid;
  String get viewerName => _viewerName;
  bool get viewerIsBlueTheme => _viewerIsBlueTheme;
  bool get isAuthenticatedSession => _isAuthenticatedSession;
  bool get hasCoupleSpace => _hasCoupleSpace;
  bool get canChat =>
      !_isAuthenticatedSession || (_hasCoupleSpace && _boundCoupleId != null);

  bool _isSending = false;

  /// IDs de mensagens (`clientMessageId`) com chamada à IA em andamento. Impede
  /// envios/reenvios concorrentes do mesmo turno (causa de `DUPLICATE_REQUEST_IN_FLIGHT`).
  final Set<String> _inFlightAiMessageIds = <String>{};
  bool _isSendInProgress = false;
  bool get isSending => _isSending;

  bool _isLoadingThread = false;
  bool get isLoadingThread => _isLoadingThread;

  bool _isProcessingAttachment = false;
  bool get isProcessingAttachment => _isProcessingAttachment;

  OurAiAttachmentPickerSource? _processingAttachmentSource;
  OurAiAttachmentPickerSource? get processingAttachmentSource =>
      _processingAttachmentSource;

  OurAiProcessedAttachmentBundle? _pendingAttachment;
  OurAiProcessedAttachmentBundle? get pendingAttachment => _pendingAttachment;

  final Map<String, OurAiGatewayImageAttachment> _pendingGatewayImagesByMsgId =
      {};
  bool _initialPrivateLoaded = false;
  bool _initialSharedLoaded = false;
  bool _hasPrunedThisSession = false;

  String? _lastErrorMessage;
  String? get lastErrorMessage => _lastErrorMessage;

  OurAiMessageModel? _failedRetryMessage;
  OurAiMessageModel? get failedRetryMessage => _failedRetryMessage;

  List<OurAiMessageModel> _privateMessages = const [];
  List<OurAiMessageModel> get privateMessages => _privateMessages;

  List<OurAiMessageModel> _sharedMessages = const [];
  List<OurAiMessageModel> get sharedMessages => _sharedMessages;

  List<OurAiMessageModel> get activeMessages =>
      _activeThreadKind == OurAiThreadKind.shared
          ? _sharedMessages
          : _privateMessages;

  List<OurAiMemoryModel> _privateMemories = const [];
  List<OurAiMemoryModel> get privateMemories => _privateMemories;

  List<OurAiMemoryModel> _sharedMemories = const [];
  List<OurAiMemoryModel> get sharedMemories => _sharedMemories;

  List<OurAiMemoryModel> get allAccessibleMemories =>
      memoryService.filterVisibleMemories(
        privateMemories: _privateMemories,
        sharedMemories: _sharedMemories,
        viewerUid: _boundViewerUid ?? '',
      );

  OurAiThreadSummaryModel? _privateSummary;
  OurAiThreadSummaryModel? _sharedSummary;
  OurAiThreadSummaryModel? get activeThreadSummary =>
      _activeThreadKind == OurAiThreadKind.shared
          ? _sharedSummary
          : _privateSummary;

  OurAiUsageModel? _monthlyUsage;
  OurAiUsageModel? get monthlyUsage => _monthlyUsage;

  OurAiQuotaSnapshot? _latestQuotaSnapshot;
  OurAiQuotaSnapshot? get latestQuotaSnapshot => _latestQuotaSnapshot;

  StreamSubscription<List<OurAiMessageModel>>? _privateMsgSub;
  StreamSubscription<List<OurAiMessageModel>>? _sharedMsgSub;
  StreamSubscription<List<OurAiMemoryModel>>? _privateMemSub;
  StreamSubscription<List<OurAiMemoryModel>>? _sharedMemSub;
  StreamSubscription<OurAiThreadSummaryModel?>? _privateSummarySub;
  StreamSubscription<OurAiThreadSummaryModel?>? _sharedSummarySub;
  StreamSubscription<OurAiUsageModel?>? _usageSub;

  int _idSequence = 0;
  final Set<String> _busyActionIds = <String>{};
  OurAiGatewayHealth? _gatewayHealth;
  bool _disposed = false;

  bool isActionBusy(String actionId) => _busyActionIds.contains(actionId);
  OurAiGatewayHealth? get gatewayHealth => _gatewayHealth;
  bool get isLiveAiActive {
    if (!_isAuthenticatedSession) return false;
    if (_gatewayHealth == null) return true;
    return _gatewayHealth!.liveAiEnabled ||
        _gatewayHealth!.mode == 'gemini_live' ||
        _gatewayHealth!.mode == 'openai_live';
  }
  String get activeModelName => _gatewayHealth?.model ?? 'gemini-2.5-flash';

  OurAiGatewayRepository get activeGateway => _isAuthenticatedSession
      ? _authenticatedGatewayRepository
      : _simulatedGatewayRepository;

  String _nextMessageId() {
    _idSequence += 1;
    final cleanUid =
        (_boundViewerUid ?? 'anon').replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final uidSuffix =
        cleanUid.length > 8 ? cleanUid.substring(0, 8) : cleanUid;
    return 'msg_${DateTime.now().millisecondsSinceEpoch}_${_idSequence}_$uidSuffix';
  }

  /// Sincroniza sessão autenticada (ou modo demo) com os streams em tempo real.
  void syncSession({
    required String? coupleId,
    required String? viewerUid,
    required String viewerName,
    required bool viewerIsBlueTheme,
    required bool isAuthenticated,
    required bool hasCoupleSpace,
  }) {
    _viewerName = viewerName;
    _viewerIsBlueTheme = viewerIsBlueTheme;
    _isAuthenticatedSession = isAuthenticated;
    _hasCoupleSpace = hasCoupleSpace;

    final effectiveCoupleId =
        isAuthenticated ? coupleId : (coupleId ?? 'demo_couple');
    final effectiveViewerUid = viewerUid;

    if (effectiveCoupleId == null ||
        effectiveCoupleId.isEmpty ||
        effectiveViewerUid == null ||
        effectiveViewerUid.isEmpty) {
      if (_boundCoupleId != null || _boundViewerUid != null) {
        _unbindStreams();
        notifyListeners();
      }
      return;
    }

    if (_boundCoupleId == effectiveCoupleId &&
        _boundViewerUid == effectiveViewerUid) {
      if (isAuthenticated && hasCoupleSpace && _gatewayHealth == null) {
        unawaited(refreshGatewayHealth());
      }
      notifyListeners();
      return;
    }

    _unbindStreams();
    _boundCoupleId = effectiveCoupleId;
    _boundViewerUid = effectiveViewerUid;
    _isLoadingThread = true;

    final monthKey = OurAiUsageModel.formatMonthKey(DateTime.now());

    _privateMsgSub = repository
        .watchPrivateMessages(
          coupleId: effectiveCoupleId,
          viewerUid: effectiveViewerUid,
        )
        .listen(
      (items) {
        _privateMessages = items;
        _initialPrivateLoaded = true;
        _isLoadingThread = false;
        notifyListeners();
        _maybePruneAttachmentCache();
      },
      onError: _onStreamError,
    );

    _sharedMsgSub =
        repository.watchSharedMessages(coupleId: effectiveCoupleId).listen(
      (items) {
        _sharedMessages = items;
        _initialSharedLoaded = true;
        _isLoadingThread = false;
        notifyListeners();
        _maybePruneAttachmentCache();
      },
      onError: _onStreamError,
    );

    _privateMemSub = repository
        .watchPrivateMemories(
          coupleId: effectiveCoupleId,
          viewerUid: effectiveViewerUid,
        )
        .listen(
      (items) {
        _privateMemories = items;
        notifyListeners();
      },
      onError: _onStreamError,
    );

    _sharedMemSub =
        repository.watchSharedMemories(coupleId: effectiveCoupleId).listen(
      (items) {
        _sharedMemories = items;
        notifyListeners();
      },
      onError: _onStreamError,
    );

    _privateSummarySub = repository
        .watchThreadSummary(
          coupleId: effectiveCoupleId,
          threadKind: OurAiThreadKind.individual,
          viewerUid: effectiveViewerUid,
        )
        .listen(
      (summary) {
        _privateSummary = summary;
        notifyListeners();
      },
      onError: _onStreamError,
    );

    _sharedSummarySub = repository
        .watchThreadSummary(
          coupleId: effectiveCoupleId,
          threadKind: OurAiThreadKind.shared,
          viewerUid: effectiveViewerUid,
        )
        .listen(
      (summary) {
        _sharedSummary = summary;
        notifyListeners();
      },
      onError: _onStreamError,
    );

    _usageSub = repository
        .watchMonthlyUsage(coupleId: effectiveCoupleId, monthKey: monthKey)
        .listen(
      (usage) {
        _monthlyUsage = usage;
        notifyListeners();
      },
      onError: _onStreamError,
    );

    if (isAuthenticated && hasCoupleSpace) {
      unawaited(refreshGatewayHealth());
    }
    notifyListeners();
  }

  void _onStreamError(Object error) {
    _isLoadingThread = false;
    _lastErrorMessage = 'Erro de sincronização da OUR AI: $error';
    notifyListeners();
  }

  void _unbindStreams() {
    _boundCoupleId = null;
    _boundViewerUid = null;
    _privateMsgSub?.cancel();
    _sharedMsgSub?.cancel();
    _privateMemSub?.cancel();
    _sharedMemSub?.cancel();
    _privateSummarySub?.cancel();
    _sharedSummarySub?.cancel();
    _usageSub?.cancel();
    _privateMessages = const [];
    _sharedMessages = const [];
    _privateMemories = const [];
    _sharedMemories = const [];
    _privateSummary = null;
    _sharedSummary = null;
    _monthlyUsage = null;
    _latestQuotaSnapshot = null;
    _failedRetryMessage = null;
    _lastErrorMessage = null;
    _isLoadingThread = false;
    _pendingAttachment = null;
    _isProcessingAttachment = false;
    _processingAttachmentSource = null;
    _initialPrivateLoaded = false;
    _initialSharedLoaded = false;
    _hasPrunedThisSession = false;
    _pendingGatewayImagesByMsgId.clear();
  }

  void _maybePruneAttachmentCache() {
    if (!autoPruneAttachmentCache ||
        _hasPrunedThisSession ||
        !_initialPrivateLoaded ||
        !_initialSharedLoaded) {
      return;
    }
    final coupleId = _boundCoupleId;
    if (coupleId == null) return;
    _hasPrunedThisSession = true;
    unawaited(
      attachmentProcessorService
          .pruneUnusedCacheIfSafe(
            privateMessages: _privateMessages,
            sharedMessages: _sharedMessages,
            isPrivateThreadLoaded: _initialPrivateLoaded,
            isSharedThreadLoaded: _initialSharedLoaded,
          )
          .catchError(
            (_) => const NativeCachePruneReport(deletedCount: 0, freedBytes: 0),
          ),
    );
  }

  void setThreadKind(OurAiThreadKind kind) {
    if (_activeThreadKind == kind) return;
    _activeThreadKind = kind;
    _pendingAttachment = null;
    _lastErrorMessage = null;
    notifyListeners();
  }

  /// Seleciona, processa localmente e prepara um anexo para prévia antes do envio.
  Future<bool> pickPendingAttachment(OurAiAttachmentPickerSource source) async {
    final coupleId = _boundCoupleId;
    final viewerUid = _boundViewerUid;
    if (coupleId == null || viewerUid == null || !canChat) {
      _lastErrorMessage =
          'Crie ou entre em um Espaço do Casal antes de enviar anexos.';
      notifyListeners();
      return false;
    }
    if (_isProcessingAttachment || _isSending) return false;

    _isProcessingAttachment = true;
    _processingAttachmentSource = source;
    _lastErrorMessage = null;
    notifyListeners();

    try {
      final bundle = await attachmentProcessorService.pickAndProcessAttachment(
        source: source,
        coupleId: coupleId,
        threadKind: _activeThreadKind,
        includeMicroThumbnail: true,
        prepareGatewayImage: source != OurAiAttachmentPickerSource.document,
      );
      if (bundle == null) {
        return false;
      }
      _pendingAttachment = bundle;
      return true;
    } on OurAiAttachmentException catch (e) {
      _lastErrorMessage = e.message;
      return false;
    } catch (_) {
      _lastErrorMessage =
          'Não foi possível processar o arquivo selecionado. Tente outro arquivo.';
      return false;
    } finally {
      _isProcessingAttachment = false;
      _processingAttachmentSource = null;
      notifyListeners();
    }
  }

  /// Define um anexo já processado como rascunho pendente para o próximo envio.
  void attachPreparedBundle(OurAiProcessedAttachmentBundle bundle) {
    _pendingAttachment = bundle;
    _lastErrorMessage = null;
    notifyListeners();
  }

  /// Remove o anexo em prévia antes do envio.
  void clearPendingAttachment() {
    if (_pendingAttachment == null) return;
    _pendingAttachment = null;
    notifyListeners();
  }

  void setAskAiInSharedThread(bool value) {
    if (_askAiInSharedThread == value) return;
    _askAiInSharedThread = value;
    notifyListeners();
  }

  void clearError() {
    _lastErrorMessage = null;
    _failedRetryMessage = null;
    notifyListeners();
  }

  /// Remove qualquer vazamento acidental de identificadores internos
  /// (`UID`, `coupleId`, `ownerUid`, `actorUid`) antes de exibir a resposta ao usuário.
  static String sanitizeVisibleReplyText(
    String rawText, {
    List<String> sensitiveIds = const [],
  }) {
    var sanitized = rawText
        .replaceAll(RegExp(r'\s*\(\s*uid\b[^)]*\)', caseSensitive: false), '')
        .replaceAll(
          RegExp(
            r'\b(?:uid|coupleId|ownerUid|actorUid)\s*[:=]\s*[A-Za-z0-9_-]+\b',
            caseSensitive: false,
          ),
          '',
        );

    for (final rawId in sensitiveIds) {
      final id = rawId.trim();
      if (id.length < 6) continue;
      sanitized = sanitized.replaceAll(
        RegExp('\\b${RegExp.escape(id)}\\b'),
        '',
      );
    }

    return sanitized
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .replaceAll(RegExp(r'[ \t]+([.,!?;:])'), r'$1')
        .trim();
  }

  /// Detecta solicitação explícita de invocação da IA em mensagens do Chat Compartilhado.
  static bool hasExplicitAiMention(String rawText) {
    final lower = rawText.trim().toLowerCase();
    return lower.startsWith('/ai ') ||
        lower == '/ai' ||
        lower.startsWith('/ourai ') ||
        lower.contains('@ourai') ||
        lower.contains('@our ai') ||
        lower.contains('our ai,') ||
        lower.startsWith('our ai ');
  }

  /// Envia mensagem no modo ativo (`individual` ou `shared`).
  ///
  /// - No Chat Individual, sempre solicita resposta à OUR AI via gateway.
  /// - No Chat Compartilhado, mensagens normais entre integrantes são persistidas
  ///   e sincronizadas sem chamar a IA; a IA só responde quando explicitamente solicitada
  ///   (`askAiInSharedThread == true`, `forceAskAi == true`, ou menção explícita).
  Future<bool> sendMessage(
    String rawText, {
    bool forceAskAi = false,
  }) async {
    final cleanText = rawText.trim();
    final draftBundle = _pendingAttachment;
    if (cleanText.isEmpty && draftBundle == null) return false;
    // Bloqueia duplo toque / Enter repetido enquanto um envio ainda está sendo
    // salvo ou aguardando a IA (antes de `_isSending` ser marcado).
    if (_isSending || _isSendInProgress) return false;

    final coupleId = _boundCoupleId;
    final viewerUid = _boundViewerUid;
    if (coupleId == null || viewerUid == null || !canChat) {
      _lastErrorMessage =
          'Crie ou entre em um Espaço do Casal na aba Início antes de conversar com a OUR AI.';
      notifyListeners();
      return false;
    }

    final effectiveText = cleanText.isNotEmpty
        ? cleanText
        : 'Anexo enviado: ${draftBundle!.attachment.fileName}';

    if (effectiveText.length > 4000) {
      _lastErrorMessage = 'A mensagem deve ter no máximo 4000 caracteres.';
      notifyListeners();
      return false;
    }

    final threadKind = _activeThreadKind;
    final bool shouldTriggerAi = threadKind == OurAiThreadKind.individual ||
        forceAskAi ||
        _askAiInSharedThread ||
        hasExplicitAiMention(effectiveText);

    final now = DateTime.now();
    final msgId = _nextMessageId();
    final userMsg = OurAiMessageModel(
      id: msgId,
      coupleId: coupleId,
      ownerUid: viewerUid,
      visibility: threadKind == OurAiThreadKind.shared
          ? VisibilityScope.shared
          : VisibilityScope.privateScope,
      threadKind: threadKind,
      senderUid: viewerUid,
      senderRole: OurAiSenderRole.fromPartnerTheme(_viewerIsBlueTheme),
      senderName: _viewerName,
      aiRequested: shouldTriggerAi,
      text: effectiveText,
      attachmentJson: draftBundle?.attachment.toFirestoreAttachmentJson(),
      createdBy: viewerUid,
      createdAt: now,
      updatedBy: viewerUid,
      updatedAt: now,
    );

    _lastErrorMessage = null;
    _failedRetryMessage = null;

    _isSendInProgress = true;
    try {
      await repository.saveMessage(message: userMsg);
    } catch (_) {
      _isSendInProgress = false;
      _lastErrorMessage =
          'Não foi possível enviar sua mensagem agora. Verifique a conexão e tente novamente.';
      notifyListeners();
      return false;
    }

    _pendingAttachment = null;
    if (shouldTriggerAi && draftBundle?.inMemoryGatewayImageBase64 != null) {
      _pendingGatewayImagesByMsgId[msgId] = OurAiGatewayImageAttachment(
        mimeType: draftBundle!.inMemoryGatewayImageMime ?? 'image/jpeg',
        base64Data: draftBundle.inMemoryGatewayImageBase64!,
        fileName: draftBundle.attachment.fileName,
      );
    }
    notifyListeners();

    // Conversa normal entre os integrantes no Chat Compartilhado: não aciona a IA.
    if (!shouldTriggerAi) {
      _isSendInProgress = false;
      return true;
    }

    try {
      return await _executeAiTurn(
        userMessage: userMsg,
        coupleId: coupleId,
        viewerUid: viewerUid,
      );
    } finally {
      _isSendInProgress = false;
    }
  }

  /// Reenvia uma chamada que falhou reaproveitando o mesmo `clientMessageId`
  /// (garantindo idempotência no Worker Cloudflare).
  Future<bool> retryFailedMessage([OurAiMessageModel? targetMessage]) async {
    final msg = targetMessage ?? _failedRetryMessage;
    final coupleId = _boundCoupleId;
    final viewerUid = _boundViewerUid;
    if (msg == null || coupleId == null || viewerUid == null) return false;
    // Nunca reenvia enquanto este mesmo turno (ou outro envio) ainda está em andamento.
    if (_isSending || _inFlightAiMessageIds.contains(msg.id)) return false;

    return _executeAiTurn(
      userMessage: msg,
      coupleId: coupleId,
      viewerUid: viewerUid,
    );
  }

  Future<bool> _executeAiTurn({
    required OurAiMessageModel userMessage,
    required String coupleId,
    required String viewerUid,
  }) async {
    if (_inFlightAiMessageIds.contains(userMessage.id)) return false;
    _inFlightAiMessageIds.add(userMessage.id);
    _isSending = true;
    _lastErrorMessage = null;
    notifyListeners();

    try {
      final ws = workspaceContextProvider?.call() ??
          const OurAiWorkspaceContextData(
            coupleName: 'Nosso Espaço',
            visibleTransactions: [],
            visibleGoals: [],
            visibleEvents: [],
            visibleTasks: [],
            visibleTrips: [],
            sharedBalance: 0.0,
          );

      final threadKind = userMessage.threadKind;
      final threadSummary = threadKind == OurAiThreadKind.shared
          ? _sharedSummary
          : _privateSummary;
      final sourceMessages = threadKind == OurAiThreadKind.shared
          ? _sharedMessages
          : _privateMessages;

      final activeAttachment =
          OurAiAttachmentModel.tryFromJsonString(userMessage.attachmentJson);
      final recentAttachments =
          OurAiContextBuilderService.extractAuthorizedRecentAttachments(
        messages: sourceMessages,
        threadKind: threadKind,
        viewerUid: viewerUid,
      );
      final contextAttachments = <OurAiAttachmentModel>[
        ?activeAttachment,
        ...recentAttachments.where(
          (a) =>
              activeAttachment == null ||
              (a.id != activeAttachment.id && a.sha256 != activeAttachment.sha256),
        ),
      ];

      final contextPayload = contextBuilderService.buildContext(
        threadKind: threadKind,
        coupleName: ws.coupleName,
        viewerUid: viewerUid,
        viewerName: _viewerName,
        viewerIsBlueTheme: _viewerIsBlueTheme,
        privateMemories: _privateMemories,
        sharedMemories: _sharedMemories,
        threadSummary: threadSummary,
        visibleTransactions: ws.visibleTransactions,
        visibleGoals: ws.visibleGoals,
        visibleEvents: ws.visibleEvents,
        visibleTasks: ws.visibleTasks,
        visibleTrips: ws.visibleTrips,
        nextSharedEncounter: ws.nextSharedEncounter,
        availabilityReport: ws.availabilityReport,
        sharedBalance: ws.sharedBalance,
        viewerIndividualBalance: ws.viewerIndividualBalance,
        recentAttachments: contextAttachments,
      );

      final history = contextBuilderService.buildHistoryTurns(
        messages: sourceMessages,
        threadKind: threadKind,
        viewerUid: viewerUid,
        excludeMessageId: userMessage.id,
      );

      final request = OurAiGatewayRequest(
        clientMessageId: userMessage.id,
        coupleId: coupleId,
        threadKind: threadKind,
        userMessage: userMessage.text,
        history: history,
        context: contextPayload,
        actorUid: viewerUid,
        tools: OurAiToolRegistry.toGatewayToolSpecs(threadKind),
        imageAttachment: _pendingGatewayImagesByMsgId[userMessage.id],
        activeAttachment: activeAttachment,
        recentAttachments: contextAttachments,
      );

      final response = await activeGateway.respond(request: request);
      if (!response.tokenUsage.isSimulated) {
        _gatewayHealth = OurAiGatewayHealth(
          ok: true,
          service: _gatewayHealth?.service ?? 'our-space-ai-gateway',
          mode: response.provider == 'gemini_generate_content'
              ? 'gemini_live'
              : 'openai_live',
          model: response.model,
          liveOpenAiEnabled: true,
          firebaseProjectId: _gatewayHealth?.firebaseProjectId ?? 'our-space-20d65',
        );
      }

      var replyText = response.outputText;
      var pendingActionJson = response.pendingActionJson;

      final bridge = workspaceBridgeProvider?.call();
      if (bridge != null && !response.handledByLocalDispatcher) {
        if (response.tokenUsage.isSimulated) {
          final localDispatch = await toolDispatcherService.processUserRequest(
            rawMessage: userMessage.text,
            bridge: bridge,
            threadKind: threadKind,
            activeAttachment: activeAttachment,
            recentAttachments: recentAttachments,
            isSimulatedMode: true,
          );
          if (localDispatch.handled) {
            replyText = localDispatch.replyText;
            pendingActionJson = localDispatch.pendingActionJson;
            _lastOrchestrationSteps = const [];
          } else {
            final isMultiStepPlanRequest =
                RegExp(r'planej|agend|organiz|mont', caseSensitive: false)
                        .hasMatch(userMessage.text) &&
                    RegExp(r'encontro|passeio|date|sair', caseSensitive: false)
                        .hasMatch(userMessage.text) &&
                    RegExp(r'folga|livre|or[çc]amento|r\$|\d+',
                            caseSensitive: false)
                        .hasMatch(userMessage.text);
            if (isMultiStepPlanRequest) {
              final orch = await orchestratorService.orchestrate(
                userMessage: userMessage.text,
                bridge: bridge,
                threadKind: threadKind,
              );
              if (orch.handled) {
                replyText = orch.replyText;
                pendingActionJson = orch.pendingAction?.toJsonString();
                _lastOrchestrationSteps = orch.steps;
              }
            } else if (response.pendingActionJson != null) {
              final gatewayDispatch =
                  await toolDispatcherService.tryDispatchRawGatewayToolPayload(
                rawToolCallJson: response.pendingActionJson,
                bridge: bridge,
                threadKind: threadKind,
              );
              if (gatewayDispatch != null && gatewayDispatch.handled) {
                replyText = gatewayDispatch.replyText;
                pendingActionJson = gatewayDispatch.pendingActionJson;
              }
            }
          }
        } else {
          // Provedor real (OpenAI Responses API): preserva integralmente a resposta
          // do gpt-6-luna e converte somente `toolCalls` estruturadas emitidas pelo modelo.
          pendingActionJson = null;
          final rawCalls = response.toolCalls.isNotEmpty
              ? response.toolCalls.map(jsonEncode).toList()
              : (response.pendingActionJson != null
                  ? <String>[response.pendingActionJson!]
                  : const <String>[]);
          final readOutputs = <String>[];
          for (final rawCall in rawCalls) {
            final gatewayDispatch =
                await toolDispatcherService.tryDispatchRawGatewayToolPayload(
              rawToolCallJson: rawCall,
              bridge: bridge,
              threadKind: threadKind,
            );
            if (gatewayDispatch == null || !gatewayDispatch.handled) continue;
            if (gatewayDispatch.pendingAction != null) {
              pendingActionJson = gatewayDispatch.pendingActionJson;
              if (replyText.trim().isEmpty) {
                replyText = gatewayDispatch.replyText;
              }
              break;
            }
            if (gatewayDispatch.needsClarification) {
              replyText = gatewayDispatch.replyText;
              break;
            }
            readOutputs.add(gatewayDispatch.replyText);
          }
          if (pendingActionJson == null && readOutputs.isNotEmpty) {
            final joinedRead = readOutputs.join('\n\n');
            replyText = replyText.trim().isEmpty
                ? joinedRead
                : '${replyText.trim()}\n\n$joinedRead';
          }
        }
      }

      replyText = sanitizeVisibleReplyText(
        replyText,
        sensitiveIds: [
          viewerUid,
          coupleId,
          if (bridge != null && bridge.partnerUid.isNotEmpty) bridge.partnerUid,
        ],
      );

      if (response.tokenUsage.isSimulated &&
          !replyText.contains('Modo Simulado')) {
        final modeLabel = threadKind == OurAiThreadKind.shared
            ? 'Modo Simulado • Chat Compartilhado'
            : 'Modo Simulado • Chat Individual';
        replyText = '[$modeLabel]\n$replyText';
      }

      final replyNow = DateTime.now();
      final replyMessage = OurAiMessageModel(
        id: 'ai_${userMessage.id}',
        coupleId: coupleId,
        ownerUid: viewerUid,
        visibility: threadKind == OurAiThreadKind.shared
            ? VisibilityScope.shared
            : VisibilityScope.privateScope,
        threadKind: threadKind,
        senderUid: 'our_ai',
        senderRole: OurAiSenderRole.assistant,
        senderName: 'OUR AI',
        aiRequested: true,
        text: replyText,
        replyToMessageId: userMessage.id,
        pendingActionJson: pendingActionJson,
        actionStatus:
            pendingActionJson != null ? OurAiActionStatus.pending : null,
        tokenUsage: response.tokenUsage,
        createdBy: viewerUid,
        createdAt: replyNow,
        updatedBy: viewerUid,
        updatedAt: replyNow,
      );

      await repository.saveMessage(message: replyMessage);
      _pendingGatewayImagesByMsgId.remove(userMessage.id);

      if (!response.idempotentReplay) {
        final monthKey = OurAiUsageModel.formatMonthKey(replyNow);
        await repository.recordUsageDelta(
          coupleId: coupleId,
          actorUid: viewerUid,
          monthKey: monthKey,
          tokenUsage: response.tokenUsage,
        );
      }

      if (response.quota != null) {
        _latestQuotaSnapshot = response.quota;
      }

      await _updateRollingSummaryIfNeeded(
        coupleId: coupleId,
        viewerUid: viewerUid,
        threadKind: threadKind,
        latestUserMsg: userMessage,
        latestAiMsg: replyMessage,
      );

      _failedRetryMessage = null;
      _isSending = false;
      notifyListeners();
      return true;
    } on OurAiGatewayException catch (e) {
      _isSending = false;
      _failedRetryMessage = userMessage;
      // Erro original identificável (código + mensagem), sem esconder a causa.
      _lastErrorMessage = e.code == 'DUPLICATE_REQUEST_IN_FLIGHT'
          ? 'Esta mensagem ainda está sendo processada pela OUR AI. Aguarde alguns segundos antes de tentar novamente. [${e.code}]'
          : '${e.message} [${e.code}${e.statusCode != null ? ' • HTTP ${e.statusCode}' : ''}]';
      notifyListeners();
      return false;
    } catch (e) {
      _isSending = false;
      _failedRetryMessage = userMessage;
      _lastErrorMessage =
          'Erro inesperado ao consultar a OUR AI. Tente novamente ($e).';
      notifyListeners();
      return false;
    } finally {
      _inFlightAiMessageIds.remove(userMessage.id);
    }
  }

  Future<void> _updateRollingSummaryIfNeeded({
    required String coupleId,
    required String viewerUid,
    required OurAiThreadKind threadKind,
    required OurAiMessageModel latestUserMsg,
    required OurAiMessageModel latestAiMsg,
  }) async {
    final existing = threadKind == OurAiThreadKind.shared
        ? _sharedSummary
        : _privateSummary;
    final messagesCount = (threadKind == OurAiThreadKind.shared
            ? _sharedMessages.length
            : _privateMessages.length) +
        1;
    if (existing != null &&
        messagesCount - existing.coveredMessageCount < 4) {
      return;
    }

    final summaryId = OurAiThreadSummaryModel.resolveDocumentId(
      threadKind: threadKind,
      ownerUid: viewerUid,
    );
    final now = DateTime.now();
    final snippet =
        'Último tópico (${latestUserMsg.senderName}): "${_truncate(latestUserMsg.text, 120)}" '
        '-> OUR AI respondeu sobre: "${_truncate(latestAiMsg.text, 160)}".';

    final mergedText = existing == null || existing.summaryText.trim().isEmpty
        ? snippet
        : _truncate('${existing.summaryText.trim()}\n$snippet', 2800);

    final nextSummary = OurAiThreadSummaryModel(
      id: summaryId,
      coupleId: coupleId,
      ownerUid: viewerUid,
      visibility: threadKind == OurAiThreadKind.shared
          ? VisibilityScope.shared
          : VisibilityScope.privateScope,
      threadKind: threadKind,
      summaryText: mergedText,
      coveredMessageCount: messagesCount,
      lastMessageCreatedAt: latestAiMsg.createdAt,
      createdBy: existing?.createdBy ?? viewerUid,
      createdAt: existing?.createdAt ?? now,
      updatedBy: viewerUid,
      updatedAt: now,
    );

    try {
      await repository.upsertThreadSummary(summary: nextSummary);
    } catch (_) {
      // Falha não-crítica de resumo não deve bloquear o chat.
    }
  }

  String _truncate(String input, int maxLen) {
    final clean = input.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= maxLen) return clean;
    return '${clean.substring(0, maxLen - 1)}…';
  }

  Future<OurAiMemoryModel?> createPrivateMemory({
    required OurAiMemoryCategory category,
    required String content,
    bool isPinned = false,
  }) async {
    final coupleId = _boundCoupleId;
    final viewerUid = _boundViewerUid;
    if (coupleId == null || viewerUid == null || !canChat) return null;

    return memoryService.createMemory(
      repository: repository,
      coupleId: coupleId,
      actorUid: viewerUid,
      visibility: VisibilityScope.privateScope,
      category: category,
      content: content,
      sourceThreadKind: OurAiThreadKind.individual,
      isPinned: isPinned,
    );
  }

  Future<OurAiMemoryModel?> createSharedMemory({
    required OurAiMemoryCategory category,
    required String content,
    bool isPinned = false,
  }) async {
    final coupleId = _boundCoupleId;
    final viewerUid = _boundViewerUid;
    if (coupleId == null || viewerUid == null || !canChat) return null;

    return memoryService.createMemory(
      repository: repository,
      coupleId: coupleId,
      actorUid: viewerUid,
      visibility: VisibilityScope.shared,
      category: category,
      content: content,
      sourceThreadKind: _activeThreadKind,
      isPinned: isPinned,
    );
  }

  Future<OurAiMemoryModel?> updateMemory({
    required OurAiMemoryModel existing,
    required String newContent,
    OurAiMemoryCategory? newCategory,
    bool? isPinned,
  }) async {
    final viewerUid = _boundViewerUid;
    if (viewerUid == null) return null;

    return memoryService.updateMemory(
      repository: repository,
      existing: existing,
      actorUid: viewerUid,
      newContent: newContent,
      newCategory: newCategory,
      isPinned: isPinned,
    );
  }

  Future<void> deleteMemory(OurAiMemoryModel memory) async {
    final viewerUid = _boundViewerUid;
    if (viewerUid == null) return;
    await memoryService.deleteMemory(
      repository: repository,
      memory: memory,
      actorUid: viewerUid,
    );
  }

  /// Confirma explicitamente uma prévia de ação gerada pela OUR AI,
  /// validando assinatura, expiração, permissão e duplicidade antes de gravar.
  Future<OurAiActionConfirmationOutcome> confirmPendingAction(
    OurAiMessageModel message, {
    DateTime? nowOverride,
  }) async {
    final bridge = workspaceBridgeProvider?.call();
    if (bridge == null) {
      const outcome = OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Espaço do casal indisponível para confirmar a operação.',
      );
      _lastErrorMessage = outcome.message;
      notifyListeners();
      return outcome;
    }

    final actionId =
        OurAiPendingActionModel.tryFromJsonString(message.pendingActionJson)
                ?.actionId ??
            message.id;
    if (_busyActionIds.contains(actionId)) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Esta ação já está sendo processada. Aguarde um instante.',
      );
    }

    _busyActionIds.add(actionId);
    _lastErrorMessage = null;
    notifyListeners();

    try {
      final outcome = await actionConfirmationService.confirmPendingAction(
        message: message,
        bridge: bridge,
        aiRepository: repository,
        memoryService: memoryService,
        activeThreadKind: _activeThreadKind,
        nowOverride: nowOverride,
      );
      if (!outcome.accepted) {
        _lastErrorMessage = outcome.message;
      }
      return outcome;
    } finally {
      _busyActionIds.remove(actionId);
      notifyListeners();
    }
  }

  /// Cancela uma prévia de ação pendente sem executar qualquer gravação.
  Future<OurAiActionConfirmationOutcome> cancelPendingAction(
    OurAiMessageModel message,
  ) async {
    final bridge = workspaceBridgeProvider?.call();
    if (bridge == null) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Espaço do casal indisponível para cancelar a operação.',
      );
    }

    final actionId =
        OurAiPendingActionModel.tryFromJsonString(message.pendingActionJson)
                ?.actionId ??
            message.id;
    if (_busyActionIds.contains(actionId)) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Aguarde o término do processamento atual.',
      );
    }

    _busyActionIds.add(actionId);
    notifyListeners();

    try {
      final outcome = await actionConfirmationService.cancelPendingAction(
        message: message,
        bridge: bridge,
        aiRepository: repository,
      );
      if (!outcome.accepted) {
        _lastErrorMessage = outcome.message;
      }
      return outcome;
    } finally {
      _busyActionIds.remove(actionId);
      notifyListeners();
    }
  }

  /// Atualiza uma prévia pendente de despesa/receita (ex.: extraída de comprovante)
  /// gerando uma nova prévia assinada e cancelando a anterior, sem gravar no módulo Finanças.
  Future<OurAiActionConfirmationOutcome> replacePendingFinanceAction({
    required OurAiMessageModel originalMessage,
    required bool isIncome,
    required String title,
    required double amount,
    required String categoryName,
    required DateTime transactionDate,
    required VisibilityScope visibility,
    required String splitMode,
    String notes = '',
  }) async {
    final bridge = workspaceBridgeProvider?.call();
    if (bridge == null) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Espaço do casal indisponível para editar a prévia.',
      );
    }

    final originalAction =
        OurAiPendingActionModel.tryFromJsonString(originalMessage.pendingActionJson);
    if (originalAction == null ||
        (originalAction.toolName != 'create_finance_expense' &&
            originalAction.toolName != 'create_finance_income')) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Esta prévia não suporta edição direta.',
      );
    }

    if (originalAction.requestedByUid != bridge.viewerUid) {
      return OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message:
            'Somente ${originalAction.requestedByName} pode editar esta prévia.',
      );
    }

    if (_busyActionIds.contains(originalAction.actionId)) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Aguarde o processamento atual terminar.',
      );
    }

    _busyActionIds.add(originalAction.actionId);
    _lastErrorMessage = null;
    notifyListeners();

    try {
      final updatedAction = const OurAiWriteTools().prepareCreateTransactionPreview(
        bridge: bridge,
        threadKind: originalMessage.threadKind,
        isIncome: isIncome,
        title: title,
        amount: amount,
        categoryName: categoryName,
        transactionDate: transactionDate,
        requestedVisibility: visibility,
        splitMode: splitMode,
        notes: notes,
      );

      final cancelOutcome = await actionConfirmationService.cancelPendingAction(
        message: originalMessage,
        bridge: bridge,
        aiRepository: repository,
      );
      if (!cancelOutcome.accepted) {
        _lastErrorMessage = cancelOutcome.message;
        return cancelOutcome;
      }

      final now = DateTime.now();
      final msgId = _nextMessageId();
      final replacementMessage = OurAiMessageModel(
        id: msgId,
        coupleId: originalMessage.coupleId,
        ownerUid: originalMessage.ownerUid,
        visibility: originalMessage.threadKind == OurAiThreadKind.shared
            ? VisibilityScope.shared
            : VisibilityScope.privateScope,
        threadKind: originalMessage.threadKind,
        senderUid: 'our_ai',
        senderRole: OurAiSenderRole.assistant,
        senderName: 'OUR AI',
        aiRequested: true,
        text:
            'Prévia atualizada conforme sua edição. Revise os dados abaixo e confirme para salvar em Finanças:',
        replyToMessageId: originalMessage.id,
        pendingActionJson: updatedAction.toJsonString(),
        actionStatus: OurAiActionStatus.pending,
        createdBy: bridge.viewerUid,
        createdAt: now,
        updatedBy: bridge.viewerUid,
        updatedAt: now,
      );
      await repository.saveMessage(message: replacementMessage);

      return const OurAiActionConfirmationOutcome(
        accepted: true,
        status: OurAiActionStatus.pending,
        message: 'Prévia atualizada. Toque em Confirmar quando estiver pronto.',
      );
    } on OurAiToolValidationException catch (e) {
      _lastErrorMessage = e.message;
      return OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: e.message,
      );
    } catch (_) {
      _lastErrorMessage = 'Não foi possível atualizar a prévia financeira.';
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Não foi possível atualizar a prévia financeira.',
      );
    } finally {
      _busyActionIds.remove(originalAction.actionId);
      notifyListeners();
    }
  }

  Future<void> refreshGatewayHealth() async {
    try {
      final health = await activeGateway.checkHealth();
      if (_disposed) return;
      _gatewayHealth = health;
      notifyListeners();
    } catch (_) {
      // Falha silenciosa mantém selo conservador atual
    }
  }

  Future<void> refreshGatewayQuota() async {
    final coupleId = _boundCoupleId;
    if (coupleId == null || !canChat) return;
    try {
      final quota = await activeGateway.fetchUsage(coupleId: coupleId);
      if (_disposed) return;
      _latestQuotaSnapshot = quota;
      notifyListeners();
    } catch (_) {
      // Silencioso no refresh secundário de cota
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pendingGatewayImagesByMsgId.clear();
    _unbindStreams();
    super.dispose();
  }
}
