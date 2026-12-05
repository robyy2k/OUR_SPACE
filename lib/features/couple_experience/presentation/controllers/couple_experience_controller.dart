import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../data/models/couple_activity_model.dart';
import '../../data/models/couple_memory_model.dart';
import '../../data/models/couple_task_model.dart';
import '../../data/models/couple_tree_model.dart';
import '../../data/models/daily_question_model.dart';
import '../../data/models/daily_vibe_model.dart';
import '../../data/models/flash_challenge_model.dart';
import '../../data/models/home_layout_config_model.dart';
import '../../data/models/open_when_letter_model.dart';
import '../../data/models/partner_guide_model.dart';
import '../../data/models/pulse_touch_model.dart';
import '../../data/models/routine_status_model.dart';
import '../../data/models/shared_list_model.dart';
import '../../data/models/soundtrack_track_model.dart';
import '../../data/models/special_date_model.dart';
import '../../data/models/sync_level_model.dart';
import '../../data/models/time_capsule_model.dart';
import '../../data/models/wishlist_model.dart';
import '../../data/repositories/activities_repository.dart';
import '../../data/repositories/couple_experience_repository.dart';
import '../../data/repositories/lists_and_wishlist_repository.dart';
import '../../data/repositories/memories_repository.dart';
import '../../data/services/soundtrack_ai_meaning_service.dart';
import '../../data/services/soundtrack_preview_service.dart';
import '../../../../core/utils/image_sync_codec.dart';

/// Controlador das Etapas 2, 3, 4 e 5 — Contador de Dias Juntos, Marcos/Datas Especiais,
/// Motor Modular da Home, Guia do Parceiro, Listas Compartilhadas, Wishlist com Reserva Secreta,
/// Memórias do Casal, Linha do Tempo, Atividades, Roleta de Decisões e Sugestões de Encontros.
class CoupleExperienceController extends ChangeNotifier {
  CoupleExperienceController({
    CoupleExperienceRepository? repository,
    ListsAndWishlistRepository? listsAndWishlistRepository,
    MemoriesRepository? memoriesRepository,
    ActivitiesRepository? activitiesRepository,
    SoundtrackAiMeaningService? soundtrackAiService,
    SoundtrackPreviewService? soundtrackPreviewService,
  })  : _repository = repository ?? CoupleExperienceRepository(),
        _listsAndWishlistRepo =
            listsAndWishlistRepository ?? ListsAndWishlistRepository(),
        _memoriesRepo = memoriesRepository ?? MemoriesRepository(),
        _activitiesRepo = activitiesRepository ?? ActivitiesRepository(),
        _soundtrackAiService =
            soundtrackAiService ?? SoundtrackAiMeaningService(),
        _soundtrackPreviewService =
            soundtrackPreviewService ?? SoundtrackPreviewService();

  final CoupleExperienceRepository _repository;
  final SoundtrackAiMeaningService _soundtrackAiService;
  final SoundtrackPreviewService _soundtrackPreviewService;
  final ListsAndWishlistRepository _listsAndWishlistRepo;
  final MemoriesRepository _memoriesRepo;
  final ActivitiesRepository _activitiesRepo;

  String? _activeCoupleId;
  String? _activeUserUid;
  String? _partnerUid;

  /// Data civil (`YYYY-MM-DD`) de início do relacionamento.
  /// Nunca é inventada: começa `null` até o casal configurar.
  String? _relationshipStartDateIso;

  /// Callback opcional acionado sempre que `relationshipStartDateIso` é alterado
  /// localmente ou sincronizado, mantendo `CoupleWorkspaceController` em sincronia imediata.
  void Function(String? startDateIso)? onRelationshipStartDateChanged;

  /// Callback opcional acionado quando um integrante envia resposta na Pergunta Diária.
  void Function(
    DailyQuestionSessionModel session,
    String actorUid,
    String actorName,
  )? onDailyQuestionAnswered;

  /// Marcos e datas especiais em memória/sincronizados.
  List<SpecialDateModel> _specialDates = <SpecialDateModel>[];

  /// Guias compartilhados por `ownerUid`.
  final Map<String, PartnerSharedGuideModel> _sharedGuidesByOwner = {};

  /// Notas privadas do Guia por `ownerUid` (nunca misturadas às compartilhadas).
  final Map<String, PartnerPrivateGuideNotesModel> _privateNotesByOwner = {};

  /// Personalização da Home por `uid`.
  final Map<String, HomeLayoutConfig> _homeLayoutsByUser = {};

  /// Listas compartilhadas do casal (Etapa 3).
  List<SharedListModel> _sharedLists = <SharedListModel>[];

  /// Tarefas do casal com responsável e prazo (`/couples/{coupleId}/couple_tasks`).
  List<CoupleTaskModel> _coupleTasks = <CoupleTaskModel>[];

  /// Desejos públicos da Wishlist (Etapa 3 — NUNCA contêm `reservedByUid`).
  List<WishlistItemModel> _wishlistItems = <WishlistItemModel>[];

  /// Reservas secretas em modo local/demo (privado: NUNCA exposto por getters).
  final Map<String, String> _localReserverByWishId = <String, String>{};

  /// IDs de desejos reservados pelo usuário autenticado atual (vindo da query filtrada do Firestore).
  Set<String> _myFirestoreReservedWishIds = <String>{};

  /// Trava em memória contra condições de corrida locais em reservas simultâneas.
  final Set<String> _inFlightReservationWishIds = <String>{};

  /// Memórias do casal (Etapa 4 — somente metadados sincronizados no Firestore).
  List<CoupleMemoryModel> _memories = <CoupleMemoryModel>[];

  /// Caminhos locais de fotos mantidos exclusivamente no dispositivo de quem selecionou.
  final Map<String, String> _localPhotoPathByMemoryId = <String, String>{};

  /// Atividades do casal (Etapa 5).
  List<CoupleActivityModel> _activities = <CoupleActivityModel>[];

  /// IDs de sugestões de encontros favoritadas por usuário (Etapa 5).
  final Map<String, Set<String>> _favoriteSuggestionIdsByUser =
      <String, Set<String>>{};

  /// Sessões da Pergunta Diária do Casal indexadas por `dateKey` (`YYYY-MM-DD`).
  final Map<String, DailyQuestionSessionModel> _dailyQuestionsByDateKey =
      <String, DailyQuestionSessionModel>{};

  /// Consentimento individual para perguntas de categoria `intima` (`uid -> bool`).
  /// A categoria `intima` só é desbloqueada se AMBOS os integrantes consentirem.
  final Map<String, bool> _intimateQuestionsConsentByUid = <String, bool>{};

  /// Humor / "Vibe" do Dia por integrante (`uid -> DailyVibeModel`).
  final Map<String, DailyVibeModel> _dailyVibesByUid =
      <String, DailyVibeModel>{};

  /// Cartinhas "Abra Quando..." (`/couples/{coupleId}/open_when_letters`).
  List<OpenWhenLetterModel> _openWhenLetters = <OpenWhenLetterModel>[];

  /// Cápsulas do Tempo (`/couples/{coupleId}/time_capsules`).
  List<TimeCapsuleModel> _timeCapsules = <TimeCapsuleModel>[];

  /// Datas de nascimento opcionais dos integrantes (`uid -> YYYY-MM-DD`).
  final Map<String, String> _memberBirthDatesByUid = <String, String>{};

  String? _lastSyncError;
  String? get lastSyncError => _lastSyncError;

  StreamSubscription<List<SpecialDateModel>>? _specialDatesSub;
  StreamSubscription<PartnerSharedGuideModel?>? _myGuideSub;
  StreamSubscription<PartnerSharedGuideModel?>? _partnerGuideSub;
  StreamSubscription<PartnerPrivateGuideNotesModel>? _privateNotesSub;
  StreamSubscription<HomeLayoutConfig>? _homeLayoutSub;
  StreamSubscription<List<SharedListModel>>? _sharedListsSub;
  StreamSubscription<List<CoupleTaskModel>>? _coupleTasksSub;
  StreamSubscription<List<WishlistItemModel>>? _wishlistItemsSub;
  StreamSubscription<Set<String>>? _myReservationsSub;
  StreamSubscription<List<CoupleMemoryModel>>? _memoriesSub;
  StreamSubscription<List<CoupleActivityModel>>? _activitiesSub;
  StreamSubscription<Set<String>>? _favoriteSuggestionsSub;
  StreamSubscription<List<DailyQuestionSessionModel>>? _dailyQuestionsSub;
  StreamSubscription<List<DailyVibeModel>>? _dailyVibesSub;
  StreamSubscription<List<OpenWhenLetterModel>>? _openWhenLettersSub;
  StreamSubscription<List<TimeCapsuleModel>>? _timeCapsulesSub;
  StreamSubscription<List<PulseTouchEvent>>? _pulseTouchesSub;
  StreamSubscription<Map<String, PartnerRoutineStatus>>? _routineStatusesSub;
  StreamSubscription<List<FlashChallengeModel>>? _flashChallengesSub;
  StreamSubscription<List<SoundtrackTrackModel>>? _soundtrackSub;
  StreamSubscription<CoupleTreeCustomizationModel>? _treeSub;

  void Function(PulseTouchEvent touch)? onPulseTouchReceived;
  DateTime? _pulseSessionStartedAt;
  final Set<String> _seenPulseTouchIds = <String>{};
  PulseTouchEvent? _latestPulseTouch;
  final Map<String, PartnerRoutineStatus> _routineStatusByUid = {};
  List<FlashChallengeModel> _flashChallenges = <FlashChallengeModel>[];
  List<SoundtrackTrackModel> _soundtrackTracks = <SoundtrackTrackModel>[];
  CoupleTreeCustomizationModel _treeCustomization =
      CoupleTreeCustomizationModel.defaults();
  int _syncPoints = 40;
  int _availableSyncPoints = 40;
  final Set<String> _rebasedCoupleIds = <String>{};

  PulseTouchEvent? get latestPulseTouch => _latestPulseTouch;
  PartnerRoutineStatus? routineStatusFor(String uid) => _routineStatusByUid[uid];
  List<FlashChallengeModel> get flashChallenges =>
      List.unmodifiable(_flashChallenges);
  int get completedFlashChallengesCount =>
      _flashChallenges.where((c) => c.isCompleted).length;
  int get dailyQuestionAwardedCount =>
      _dailyQuestionsByDateKey.values.where((s) => s.pointsAwarded).length;
  CoupleTreeCustomizationModel get treeCustomization => _treeCustomization;
  int get spentSyncPoints => _treeCustomization.spentSyncPoints;
  int get availableSyncPoints => _availableSyncPoints;
  List<SoundtrackTrackModel> get soundtrackTracks =>
      List.unmodifiable(_soundtrackTracks);
  SoundtrackTrackModel? get featuredSoundtrackTrack =>
      _soundtrackTracks.isNotEmpty ? _soundtrackTracks.first : null;

  String? get relationshipStartDateIso => _relationshipStartDateIso;

  RelationshipMilestoneSummary? milestoneSummary({DateTime? now}) =>
      RelationshipMilestoneSummary.compute(_relationshipStartDateIso, now: now);

  /// Atualiza a data vinda diretamente do documento `/couples/{coupleId}` (sync em tempo real).
  /// Se `startDateIso` vier nulo do documento do casal mas já existir um marco compartilhado
  /// de categoria `SpecialDateCategory.relationshipStart`, preserva a data do marco.
  void syncRelationshipStartDateFromCouple(String? startDateIso) {
    var normalized =
        CivilDateUtils.parseIso(startDateIso) != null ? startDateIso : null;
    if (normalized == null) {
      final fallbackMilestone = _specialDates
          .where((d) => d.category == SpecialDateCategory.relationshipStart)
          .firstOrNull;
      if (fallbackMilestone != null &&
          CivilDateUtils.parseIso(fallbackMilestone.dateIso) != null) {
        normalized = fallbackMilestone.dateIso;
      }
    }
    if (_relationshipStartDateIso == normalized) return;
    _relationshipStartDateIso = normalized;
    onRelationshipStartDateChanged?.call(normalized);
    notifyListeners();
  }

  /// Conecta os streams do Firestore quando o usuário autenticado entra em um casal.
  void bindAuthenticatedSession({
    required String? userUid,
    required String? coupleId,
    required String? partnerUid,
    required String? coupleRelationshipStartDate,
  }) {
    final changedCouple = _activeCoupleId != coupleId;
    final changedSession = _activeUserUid != userUid ||
        changedCouple ||
        _partnerUid != partnerUid;

    syncRelationshipStartDateFromCouple(coupleRelationshipStartDate);

    if (!changedSession) return;

    _cancelStreams();
    if (changedCouple) {
      // Limpa estados em memória de outra sessão/demo (ex.: 'couple_preview_01')
      // para nunca contaminar o coupleId real nem sortear perguntas divergentes.
      _dailyQuestionsByDateKey.clear();
      _intimateQuestionsConsentByUid.clear();
      _dailyVibesByUid.clear();
      _openWhenLetters = <OpenWhenLetterModel>[];
      _timeCapsules = <TimeCapsuleModel>[];
      _memories = <CoupleMemoryModel>[];
      _specialDates = <SpecialDateModel>[];
      _sharedLists = <SharedListModel>[];
      _coupleTasks = <CoupleTaskModel>[];
      _wishlistItems = <WishlistItemModel>[];
      _myFirestoreReservedWishIds = <String>{};
      _activities = <CoupleActivityModel>[];
    }
    _lastSyncError = null;
    _activeUserUid = userUid;
    _activeCoupleId = coupleId;
    _partnerUid = partnerUid;

    if (userUid == null || userUid.isEmpty) {
      notifyListeners();
      return;
    }

    // Preferências privadas do usuário (Home Modular + Notas Privadas do Guia)
    _homeLayoutSub = _repository.watchHomeLayout(userUid).listen(
      (config) {
        _homeLayoutsByUser[userUid] = config;
        notifyListeners();
      },
      onError: (_) {},
    );

    _privateNotesSub = _repository.watchPartnerPrivateNotes(userUid).listen(
      (notes) {
        _privateNotesByOwner[userUid] = notes;
        notifyListeners();
      },
      onError: (_) {},
    );

    _favoriteSuggestionsSub =
        _activitiesRepo.watchFavoriteSuggestionIds(userUid).listen(
      (ids) {
        _favoriteSuggestionIdsByUser[userUid] = ids;
        notifyListeners();
      },
      onError: (_) {},
    );

    if (coupleId != null && coupleId.isNotEmpty) {
      _specialDatesSub = _repository
          .watchSpecialDates(coupleId: coupleId, currentUid: userUid)
          .listen(
        (items) {
          _specialDates = items;
          if (_relationshipStartDateIso == null) {
            final startMilestone = items
                .where(
                  (d) => d.category == SpecialDateCategory.relationshipStart,
                )
                .firstOrNull;
            if (startMilestone != null &&
                CivilDateUtils.parseIso(startMilestone.dateIso) != null) {
              _relationshipStartDateIso = startMilestone.dateIso;
              onRelationshipStartDateChanged?.call(_relationshipStartDateIso);
            }
          }
          notifyListeners();
        },
        onError: (_) {},
      );

      _myGuideSub = _repository
          .watchPartnerSharedGuide(coupleId: coupleId, ownerUid: userUid)
          .listen(
        (guide) {
          if (guide != null) {
            _sharedGuidesByOwner[userUid] = guide;
            notifyListeners();
          }
        },
        onError: (_) {},
      );

      if (partnerUid != null && partnerUid.isNotEmpty && partnerUid != userUid) {
        _partnerGuideSub = _repository
            .watchPartnerSharedGuide(coupleId: coupleId, ownerUid: partnerUid)
            .listen(
          (guide) {
            if (guide != null && guide.isSharedWithPartner) {
              _sharedGuidesByOwner[partnerUid] = guide;
            } else {
              _sharedGuidesByOwner.remove(partnerUid);
            }
            notifyListeners();
          },
          onError: (_) {
            // Se o parceiro desativou o compartilhamento, a regra de segurança
            // bloqueia a leitura — garantimos remoção local imediata.
            _sharedGuidesByOwner.remove(partnerUid);
            notifyListeners();
          },
        );
      }

      // Etapa 3: Listas Compartilhadas + Tarefas do Casal + Wishlist + Reservas Secretas
      _sharedListsSub = _listsAndWishlistRepo.watchSharedLists(coupleId).listen(
        (lists) {
          _sharedLists = lists;
          notifyListeners();
        },
        onError: (_) {},
      );

      _coupleTasksSub = _listsAndWishlistRepo.watchCoupleTasks(coupleId).listen(
        (tasks) {
          _coupleTasks = tasks;
          _lastSyncError = null;
          notifyListeners();
        },
        onError: (Object err) {
          _lastSyncError = err.toString();
          notifyListeners();
        },
      );

      _wishlistItemsSub =
          _listsAndWishlistRepo.watchWishlistItems(coupleId).listen(
        (items) {
          _wishlistItems = items;
          notifyListeners();
        },
        onError: (_) {},
      );

      _myReservationsSub = _listsAndWishlistRepo
          .watchMyReservedWishIds(coupleId: coupleId, currentUid: userUid)
          .listen(
        (ids) {
          _myFirestoreReservedWishIds = ids;
          notifyListeners();
        },
        onError: (_) {},
      );

      // Etapa 4: Memórias do Casal (metadados)
      _memoriesSub = _memoriesRepo
          .watchMemories(coupleId: coupleId, currentUid: userUid)
          .listen(
        (items) {
          _memories = items;
          _lastSyncError = null;
          notifyListeners();
        },
        onError: (Object err) {
          _lastSyncError = err.toString();
          notifyListeners();
        },
      );

      // Etapa 5: Experiências e Atividades do Casal
      _activitiesSub = _activitiesRepo
          .watchActivities(coupleId: coupleId, currentUid: userUid)
          .listen(
        (items) {
          _activities = items;
          notifyListeners();
        },
        onError: (Object err) {
          _lastSyncError = err.toString();
          notifyListeners();
        },
      );

      // Pergunta Diária do Casal (/couples/{coupleId}/daily_questions)
      _dailyQuestionsSub = _repository.watchDailyQuestions(coupleId).listen(
        (sessions) {
          final remoteKeys = <String>{};
          for (final session in sessions) {
            remoteKeys.add(session.dateKey);
            _dailyQuestionsByDateKey[session.dateKey] = session;
            for (final entry in session.intimateConsentByUid.entries) {
              _intimateQuestionsConsentByUid[entry.key] = entry.value;
            }
          }
          // Remove sessões antigas com respostas se foram excluídas/reconciliadas no servidor
          _dailyQuestionsByDateKey.removeWhere(
            (k, v) => v.answers.isNotEmpty && !remoteKeys.contains(k),
          );
          _lastSyncError = null;
          notifyListeners();
        },
        onError: (Object err) {
          _lastSyncError = err.toString();
          notifyListeners();
        },
      );

      // Humor / Vibe do Dia (/couples/{coupleId}/daily_vibes/{uid})
      _dailyVibesSub = _repository.watchDailyVibes(coupleId).listen(
        (vibes) {
          _dailyVibesByUid
            ..clear()
            ..addEntries(vibes.map((v) => MapEntry(v.memberUid, v)));
          _lastSyncError = null;
          notifyListeners();
        },
        onError: (Object err) {
          _lastSyncError = err.toString();
          notifyListeners();
        },
      );

      // Cartinhas "Abra Quando..." (/couples/{coupleId}/open_when_letters)
      try {
        _openWhenLettersSub = _repository.watchOpenWhenLetters(coupleId).listen(
          (letters) {
            _openWhenLetters = letters;
            _lastSyncError = null;
            notifyListeners();
          },
          onError: (Object err) {
            _lastSyncError = err.toString();
            notifyListeners();
          },
        );
      } catch (_) {}

      // Cápsulas do Tempo (/couples/{coupleId}/time_capsules)
      try {
        _timeCapsulesSub = _repository.watchTimeCapsules(coupleId).listen(
          (capsules) {
            _timeCapsules = capsules;
            _lastSyncError = null;
            notifyListeners();
          },
          onError: (Object err) {
            _lastSyncError = err.toString();
            notifyListeners();
          },
        );
      } catch (_) {}

      // Toque Fantasma (/couples/{coupleId}/pulse_touches)
      _pulseSessionStartedAt = DateTime.now();
      _seenPulseTouchIds.clear();
      try {
        _pulseTouchesSub = _repository.watchPulseTouches(coupleId).listen(
          (touches) {
            if (touches.isNotEmpty) {
              _latestPulseTouch = touches.first;
            }
            for (final touch in touches) {
              final firstSeen = _seenPulseTouchIds.add(touch.id);
              if (firstSeen &&
                  touch.toUid == userUid &&
                  _pulseSessionStartedAt != null &&
                  touch.createdAt.isAfter(_pulseSessionStartedAt!)) {
                onPulseTouchReceived?.call(touch);
              }
            }
            notifyListeners();
          },
          onError: (_) {},
        );
      } catch (_) {}

      // Status de Rotina (/couples/{coupleId}/members)
      try {
        _routineStatusesSub =
            _repository.watchMembersRoutineStatus(coupleId).listen(
          (map) {
            _routineStatusByUid
              ..clear()
              ..addAll(map);
            notifyListeners();
          },
          onError: (_) {},
        );
      } catch (_) {}

      // Desafios Relâmpago 24h (/couples/{coupleId}/flash_challenges)
      try {
        _flashChallengesSub =
            _repository.watchFlashChallenges(coupleId).listen(
          (items) {
            _flashChallenges = items;
            notifyListeners();
          },
          onError: (_) {},
        );
      } catch (_) {}

      // Trilha Sonora do Casal (/couples/{coupleId}/soundtrack)
      try {
        _soundtrackSub = _repository.watchSoundtrack(coupleId).listen(
          (tracks) {
            _soundtrackTracks = tracks;
            notifyListeners();
          },
          onError: (_) {},
        );
      } catch (_) {}

      // Árvore do Casal (/couples/{coupleId}/tree_customization/main)
      try {
        _treeSub = _repository.watchTreeCustomization(coupleId).listen(
          (tree) {
            _treeCustomization = tree;
            notifyListeners();
          },
          onError: (_) {},
        );
      } catch (_) {}
    }

    notifyListeners();
  }

  void _cancelStreams() {
    _specialDatesSub?.cancel();
    _myGuideSub?.cancel();
    _partnerGuideSub?.cancel();
    _privateNotesSub?.cancel();
    _homeLayoutSub?.cancel();
    _sharedListsSub?.cancel();
    _coupleTasksSub?.cancel();
    _wishlistItemsSub?.cancel();
    _myReservationsSub?.cancel();
    _memoriesSub?.cancel();
    _activitiesSub?.cancel();
    _favoriteSuggestionsSub?.cancel();
    _dailyQuestionsSub?.cancel();
    _dailyVibesSub?.cancel();
    _openWhenLettersSub?.cancel();
    _timeCapsulesSub?.cancel();
    _pulseTouchesSub?.cancel();
    _routineStatusesSub?.cancel();
    _flashChallengesSub?.cancel();
    _soundtrackSub?.cancel();
    _treeSub?.cancel();
    _specialDatesSub = null;
    _myGuideSub = null;
    _partnerGuideSub = null;
    _privateNotesSub = null;
    _homeLayoutSub = null;
    _sharedListsSub = null;
    _coupleTasksSub = null;
    _wishlistItemsSub = null;
    _myReservationsSub = null;
    _memoriesSub = null;
    _activitiesSub = null;
    _favoriteSuggestionsSub = null;
    _dailyQuestionsSub = null;
    _dailyVibesSub = null;
    _openWhenLettersSub = null;
    _timeCapsulesSub = null;
    _pulseTouchesSub = null;
    _routineStatusesSub = null;
    _flashChallengesSub = null;
    _soundtrackSub = null;
  }

  // =========================================================================
  // TOQUE FANTASMA, STATUS DE ROTINA E DESAFIOS RELÂMPAGO (v1.2.0)
  // =========================================================================

  int get syncPoints => _syncPoints;

  SyncLevelInfo get syncLevel => SyncLevelInfo.fromPoints(_syncPoints);

  /// Sincroniza os pontos do documento `/couples/{coupleId}` e aplica o
  /// reajuste idempotente para `40` pontos na v1.3.2 caso ainda não aplicado.
  Future<void> syncCouplePointsFromSpace({
    required String coupleId,
    int? remoteSyncPoints,
    int? remoteAvailableSyncPoints,
    required bool pointsRebasedTo40,
  }) async {
    if (!pointsRebasedTo40 && !_rebasedCoupleIds.contains(coupleId)) {
      _rebasedCoupleIds.add(coupleId);
      _syncPoints = 40;
      _availableSyncPoints = 40;
      _treeCustomization = _treeCustomization.copyWith(spentSyncPoints: 0);
      notifyListeners();
      await _repository.rebaseCouplePointsTo40(coupleId);
      return;
    }

    var changed = false;
    if (remoteSyncPoints != null && remoteSyncPoints != _syncPoints) {
      _syncPoints = remoteSyncPoints;
      changed = true;
    }
    if (remoteAvailableSyncPoints != null &&
        remoteAvailableSyncPoints != _availableSyncPoints) {
      _availableSyncPoints = remoteAvailableSyncPoints;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Compra um item da Loja Progressiva da Árvore usando `availableSyncPoints`
  /// (sem reduzir `syncPoints` acumulado nem regredir de nível) e já o equipa.
  Future<bool> buyTreeItem(
    CoupleTreeItem item, {
    required String actorUid,
  }) async {
    if (syncLevel.level < item.minLevel) return false;
    if (_treeCustomization.isUnlocked(item.id)) {
      await toggleEquipTreeItem(item, actorUid: actorUid);
      return true;
    }
    if (_availableSyncPoints < item.cost) return false;

    final nextUnlocked = List<String>.from(_treeCustomization.unlockedItemIds);
    if (!nextUnlocked.contains(item.id)) nextUnlocked.add(item.id);

    final nextEquipped =
        _equipItemInList(_treeCustomization.equippedItemIds, item, equip: true);
    _availableSyncPoints = (_availableSyncPoints - item.cost).clamp(0, 999999);
    final nextTree = _treeCustomization.copyWith(
      unlockedItemIds: nextUnlocked,
      equippedItemIds: nextEquipped,
      selectedTreeModel: item.slot == TreeItemSlot.species
          ? item.id
          : _treeCustomization.selectedTreeModel,
      spentSyncPoints: _treeCustomization.spentSyncPoints + item.cost,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );
    _treeCustomization = nextTree;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.saveTreeCustomization(
        coupleId: _activeCoupleId!,
        tree: nextTree,
        syncPoints: _syncPoints,
        availableSyncPoints: _availableSyncPoints,
      );
    }
    return true;
  }

  /// Equipa ou desequipa um item já comprado na Árvore do Casal.
  Future<void> toggleEquipTreeItem(
    CoupleTreeItem item, {
    required String actorUid,
  }) async {
    if (!_treeCustomization.isUnlocked(item.id)) return;
    final currentlyEquipped = _treeCustomization.isEquipped(item.id);
    final nextEquipped = _equipItemInList(
      _treeCustomization.equippedItemIds,
      item,
      equip: item.slot.singleSelect ? true : !currentlyEquipped,
    );
    final nextTree = _treeCustomization.copyWith(
      equippedItemIds: nextEquipped,
      selectedTreeModel: item.slot == TreeItemSlot.species
          ? item.id
          : _treeCustomization.selectedTreeModel,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );
    _treeCustomization = nextTree;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.saveTreeCustomization(
        coupleId: _activeCoupleId!,
        tree: nextTree,
        syncPoints: syncPoints,
        availableSyncPoints: availableSyncPoints,
      );
    }
  }

  /// Adiciona ou move um enfeite 3D posicionado nos galhos, topo ou base.
  Future<void> placeOrMoveTreeOrnament(
    PlacedTreeOrnament ornament, {
    required String actorUid,
  }) async {
    final nextPlaced = List<PlacedTreeOrnament>.from(
      _treeCustomization.placedOrnaments,
    );
    final idx = nextPlaced.indexWhere(
      (o) => o.instanceId == ornament.instanceId,
    );
    if (idx >= 0) {
      nextPlaced[idx] = ornament;
    } else {
      if (nextPlaced.length >= 120) return;
      nextPlaced.add(ornament);
    }

    final nextTree = _treeCustomization.copyWith(
      placedOrnaments: nextPlaced,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );
    _treeCustomization = nextTree;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.saveTreeCustomization(
        coupleId: _activeCoupleId!,
        tree: nextTree,
        syncPoints: syncPoints,
        availableSyncPoints: availableSyncPoints,
      );
    }
  }

  /// Remove um enfeite 3D posicionado e o devolve para a bandeja ("Guardar").
  Future<void> removePlacedTreeOrnament(
    String instanceId, {
    required String actorUid,
  }) async {
    final nextPlaced = _treeCustomization.placedOrnaments
        .where((o) => o.instanceId != instanceId)
        .toList();
    final nextTree = _treeCustomization.copyWith(
      placedOrnaments: nextPlaced,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );
    _treeCustomization = nextTree;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.saveTreeCustomization(
        coupleId: _activeCoupleId!,
        tree: nextTree,
        syncPoints: syncPoints,
        availableSyncPoints: availableSyncPoints,
      );
    }
  }

  /// Distribui automaticamente os itens comprados de galho, topo e base.
  Future<void> autoDecoratePlacedOrnaments({
    required String actorUid,
  }) async {
    final unlocked = _treeCustomization.unlockedItemIds
        .map(findTreeItemById)
        .whereType<CoupleTreeItem>()
        .where(
          (i) =>
              i.id != 'top_none' &&
              i.id != 'ornament_none' &&
              (i.slot == TreeItemSlot.top ||
                  i.slot == TreeItemSlot.ornament ||
                  i.slot == TreeItemSlot.companion),
        )
        .toList();

    final generated = <PlacedTreeOrnament>[];
    var branchIdx = 0;
    var groundIdx = 0;
    final stamp = DateTime.now().millisecondsSinceEpoch;

    for (final item in unlocked) {
      if (item.slot == TreeItemSlot.top) {
        generated.add(
          PlacedTreeOrnament(
            instanceId: 'auto_${item.id}_$stamp',
            itemId: item.id,
            meshIndex: 0,
            x: 0.0,
            y: 3.1,
            z: 0.0,
            scale: 1.0,
          ),
        );
      } else if (item.slot == TreeItemSlot.companion) {
        final angle = groundIdx * 1.35 + 0.4;
        final radius = 1.25 + (groundIdx % 2) * 0.35;
        generated.add(
          PlacedTreeOrnament(
            instanceId: 'auto_${item.id}_$stamp',
            itemId: item.id,
            meshIndex: groundIdx % 8,
            x: double.parse((radius * _cosApprox(angle)).toStringAsFixed(3)),
            y: 0.05,
            z: double.parse((radius * _sinApprox(angle)).toStringAsFixed(3)),
            scale: 1.0,
            rotationY: -angle,
          ),
        );
        groundIdx++;
      } else {
        for (var copy = 0; copy < 3; copy++) {
          final angle = (branchIdx * 1.15) + copy * 2.09;
          final y = 1.35 + ((branchIdx + copy) % 4) * 0.38;
          final r = 0.85 - ((y - 1.3) * 0.25).clamp(0.0, 0.45);
          generated.add(
            PlacedTreeOrnament(
              instanceId: 'auto_${item.id}_${copy}_$stamp',
              itemId: item.id,
              meshIndex: (branchIdx + copy) % 8,
              x: double.parse((r * _cosApprox(angle)).toStringAsFixed(3)),
              y: double.parse(y.toStringAsFixed(3)),
              z: double.parse((r * _sinApprox(angle)).toStringAsFixed(3)),
              scale: 1.0,
              rotationY: angle,
            ),
          );
        }
        branchIdx++;
      }
    }

    final nextTree = _treeCustomization.copyWith(
      placedOrnaments: generated,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );
    _treeCustomization = nextTree;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.saveTreeCustomization(
        coupleId: _activeCoupleId!,
        tree: nextTree,
        syncPoints: syncPoints,
        availableSyncPoints: availableSyncPoints,
      );
    }
  }

  static double _cosApprox(double a) => math.cos(a);
  static double _sinApprox(double a) => math.sin(a);

  static List<String> _equipItemInList(
    List<String> current,
    CoupleTreeItem item, {
    required bool equip,
  }) {
    final next = List<String>.from(current);
    if (item.slot.singleSelect) {
      next.removeWhere((id) => findTreeItemById(id)?.slot == item.slot);
      if (equip) next.add(item.id);
      return next;
    }
    if (equip) {
      if (!next.contains(item.id)) next.add(item.id);
    } else {
      next.remove(item.id);
    }
    return next;
  }

  Future<PulseTouchEvent> sendPulseTouch({
    required String fromUid,
    required String fromName,
    required String toUid,
    String type = 'heartbeat',
  }) async {
    final now = DateTime.now();
    final touch = PulseTouchEvent(
      id: 'pulse_${now.millisecondsSinceEpoch}_$fromUid',
      fromUid: fromUid,
      fromName: fromName,
      toUid: toUid,
      type: type,
      createdAt: now,
    );
    _latestPulseTouch = touch;
    _seenPulseTouchIds.add(touch.id);
    notifyListeners();
    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.sendPulseTouch(
        coupleId: _activeCoupleId!,
        touch: touch,
      );
    }
    return touch;
  }

  Future<void> setRoutineStatus({
    required String memberUid,
    required PartnerRoutineStatus status,
  }) async {
    _routineStatusByUid[memberUid] = status;
    notifyListeners();
    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.saveMemberRoutineStatus(
        coupleId: _activeCoupleId!,
        memberUid: memberUid,
        status: status,
      );
    }
  }

  static const int maxFlashChallengesPerDay = 3;

  static String _localDateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  int flashChallengesCompletedTodayCount({DateTime? now}) {
    final todayKey = _localDateKey(now ?? DateTime.now());
    return _flashChallenges.where((c) {
      if (!c.isCompleted || c.completedAt == null) return false;
      return _localDateKey(c.completedAt!) == todayKey;
    }).length;
  }

  bool canCreateFlashChallengeToday({DateTime? now}) =>
      flashChallengesCompletedTodayCount(now: now) < maxFlashChallengesPerDay;

  Future<FlashChallengeModel> createFlashChallenge({
    required String actorUid,
    String? customTitle,
    DateTime? now,
  }) async {
    final timestamp = now ?? DateTime.now();
    if (!canCreateFlashChallengeToday(now: timestamp)) {
      throw StateError(
        'Limite diário de 3 desafios atingido! Voltem amanhã para ganhar mais pontos.',
      );
    }
    final isCustom = customTitle != null && customTitle.trim().isNotEmpty;
    final title = isCustom
        ? customTitle.trim()
        : FlashChallengeModel.catalog[
            timestamp.millisecondsSinceEpoch % FlashChallengeModel.catalog.length];
    final challenge = FlashChallengeModel(
      id: 'flash_${timestamp.millisecondsSinceEpoch}',
      coupleId: _activeCoupleId ?? 'demo_couple',
      title: title,
      createdByUid: actorUid,
      createdAt: timestamp,
      expiresAt: timestamp.add(const Duration(hours: 24)),
      isCustom: isCustom,
    );
    _flashChallenges = [challenge, ..._flashChallenges];
    notifyListeners();
    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.saveFlashChallenge(
        coupleId: _activeCoupleId!,
        challenge: challenge,
      );
    }
    return challenge;
  }

  Future<FlashChallengeModel> completeFlashChallenge({
    required String challengeId,
    required String actorUid,
    DateTime? now,
  }) async {
    final idx = _flashChallenges.indexWhere((c) => c.id == challengeId);
    if (idx < 0) throw StateError('Desafio não encontrado.');
    if (_flashChallenges[idx].isCompleted) return _flashChallenges[idx];
    final timestamp = now ?? DateTime.now();
    if (!canCreateFlashChallengeToday(now: timestamp)) {
      throw StateError(
        'Limite diário de 3 desafios atingido! Voltem amanhã para ganhar mais pontos.',
      );
    }
    final updated = _flashChallenges[idx].copyWith(
      isCompleted: true,
      completedByUid: actorUid,
      completedAt: timestamp,
    );
    _flashChallenges = List<FlashChallengeModel>.from(_flashChallenges)
      ..[idx] = updated;
    _syncPoints += 10;
    _availableSyncPoints += 10;
    notifyListeners();
    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.saveFlashChallenge(
        coupleId: _activeCoupleId!,
        challenge: updated,
      );
      await _repository.saveFlashChallengeDailyCount(
        coupleId: _activeCoupleId!,
        dateKey: _localDateKey(timestamp),
        count: flashChallengesCompletedTodayCount(now: timestamp),
      );
      await _repository.saveCouplePoints(
        coupleId: _activeCoupleId!,
        syncPoints: _syncPoints,
        availableSyncPoints: _availableSyncPoints,
      );
    }
    return updated;
  }

  Future<void> deleteFlashChallenge(String challengeId) async {
    _flashChallenges =
        _flashChallenges.where((c) => c.id != challengeId).toList();
    notifyListeners();
    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.deleteFlashChallenge(
        coupleId: _activeCoupleId!,
        challengeId: challengeId,
      );
    }
  }

  // =========================================================================
  // TRILHA SONORA DO CASAL (SPOTIFY)
  // =========================================================================

  Future<SoundtrackTrackModel> addSoundtrackTrack({
    required String title,
    required String artist,
    String? rawSpotifyUrl,
    String dedicationNote = '',
    required String addedByUid,
    required String addedByName,
    DateTime? now,
  }) async {
    final timestamp = now ?? DateTime.now();
    final track = SoundtrackTrackModel(
      id: 'track_${timestamp.millisecondsSinceEpoch}',
      coupleId: _activeCoupleId ?? 'demo_couple',
      title: title.trim(),
      artist: artist.trim(),
      spotifyUrl: SoundtrackTrackModel.buildSpotifyUrl(
        rawUrl: rawSpotifyUrl,
        title: title,
        artist: artist,
      ),
      dedicationNote: dedicationNote.trim(),
      addedByUid: addedByUid,
      addedByName: addedByName.trim().isNotEmpty ? addedByName.trim() : 'Você',
      createdAt: timestamp,
    );
    _soundtrackTracks = [track, ..._soundtrackTracks];
    notifyListeners();
    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.saveSoundtrackTrack(
        coupleId: _activeCoupleId!,
        track: track,
      );
      unawaited(ensureSoundtrackTrackMeaning(track));
      unawaited(fetchAndCacheSoundtrackPreview(track));
    }
    return track;
  }

  /// Busca capa e prévia MP3 de 30s no Spotify e salva no documento para cache.
  Future<SoundtrackTrackModel> fetchAndCacheSoundtrackPreview(
    SoundtrackTrackModel track,
  ) async {
    if (track.previewAudioUrl != null &&
        track.previewAudioUrl!.trim().isNotEmpty) {
      return track;
    }
    final meta = await _soundtrackPreviewService.fetchMetadata(track.spotifyUrl);
    if (!meta.hasAny) return track;

    final current = _soundtrackTracks.firstWhere(
      (t) => t.id == track.id,
      orElse: () => track,
    );
    final updated = current.copyWith(
      previewAudioUrl: meta.previewAudioUrl ?? current.previewAudioUrl,
      coverUrl: meta.coverUrl ?? current.coverUrl,
    );
    _soundtrackTracks = _soundtrackTracks
        .map((t) => t.id == updated.id ? updated : t)
        .toList();
    notifyListeners();
    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.saveSoundtrackTrack(
          coupleId: _activeCoupleId!,
          track: updated,
        );
      } catch (e) {
        debugPrint('[CoupleExperience] Falha ao salvar preview/cover: $e');
      }
    }
    return updated;
  }

  /// Gera (se ainda não existir) e persiste o significado romântico da faixa via OUR AI.
  Future<SoundtrackMeaningResult> ensureSoundtrackTrackMeaning(
    SoundtrackTrackModel track, {
    String coupleName = 'Nosso Espaço',
    String partnerName = 'Seu par',
    String partnerTheme = 'blue',
  }) async {
    final existing = track.aiMeaningSummary?.trim() ?? '';
    if (existing.isNotEmpty) {
      return SoundtrackMeaningResult(summary: existing, fromAi: true);
    }

    final result = await _soundtrackAiService.generateTrackMeaning(
      coupleId: _activeCoupleId ?? track.coupleId,
      track: track,
      coupleName: coupleName,
      partnerName: partnerName,
      partnerTheme: partnerTheme,
      actorUid: _activeUserUid,
    );

    if (result.fromAi && result.summary.trim().isNotEmpty) {
      final updated = track.copyWith(aiMeaningSummary: result.summary.trim());
      _soundtrackTracks = _soundtrackTracks
          .map((t) => t.id == updated.id ? updated : t)
          .toList();
      notifyListeners();
      if (_activeCoupleId != null && _activeUserUid != null) {
        try {
          await _repository.saveSoundtrackTrack(
            coupleId: _activeCoupleId!,
            track: updated,
          );
        } catch (e) {
          debugPrint('[CoupleExperience] Falha ao salvar aiMeaningSummary: $e');
        }
      }
    }
    return result;
  }

  Future<void> deleteSoundtrackTrack(String trackId) async {
    _soundtrackTracks =
        _soundtrackTracks.where((t) => t.id != trackId).toList();
    notifyListeners();
    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.deleteSoundtrackTrack(
        coupleId: _activeCoupleId!,
        trackId: trackId,
      );
    }
  }

  // =========================================================================
  // 1. CONTADOR DE DIAS JUNTOS
  // =========================================================================

  Future<void> setRelationshipStartDate({
    required DateTime? date,
    required String actorUid,
  }) async {
    final previousIso = _relationshipStartDateIso;
    final iso = date == null
        ? null
        : CivilDateUtils.formatIso(DateTime(date.year, date.month, date.day));
    _relationshipStartDateIso = iso;
    onRelationshipStartDateChanged?.call(iso);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.updateRelationshipStartDate(
          coupleId: _activeCoupleId!,
          startDateIso: iso,
          actorUid: actorUid,
        );
      } catch (e) {
        _relationshipStartDateIso = previousIso;
        onRelationshipStartDateChanged?.call(previousIso);
        notifyListeners();
        rethrow;
      }
    }

    // Se já existir um marco de categoria `relationshipStart` em Datas Especiais,
    // mantém sua data sincronizada sem duplicar registros.
    final existingStartIdx = _specialDates.indexWhere(
      (d) => d.category == SpecialDateCategory.relationshipStart,
    );
    if (existingStartIdx >= 0) {
      final existing = _specialDates[existingStartIdx];
      if (iso == null) {
        _specialDates = List<SpecialDateModel>.from(_specialDates)
          ..removeAt(existingStartIdx);
        notifyListeners();
        if (_activeCoupleId != null && _activeUserUid != null) {
          await _repository.deleteSpecialDate(
            coupleId: _activeCoupleId!,
            dateId: existing.id,
          );
        }
      } else if (existing.dateIso != iso) {
        final updatedMilestone = existing.copyWith(
          dateIso: iso,
          audit: existing.audit.copyWithUpdate(
            updatedBy: actorUid,
            updatedAt: DateTime.now(),
          ),
        );
        _specialDates = List<SpecialDateModel>.from(_specialDates)
          ..[existingStartIdx] = updatedMilestone;
        notifyListeners();
        if (_activeCoupleId != null && _activeUserUid != null) {
          await _repository.saveSpecialDate(
            coupleId: _activeCoupleId!,
            specialDate: updatedMilestone,
          );
        }
      }
    }
  }

  // =========================================================================
  // 2. MARCOS E DATAS ESPECIAIS
  // =========================================================================

  List<SpecialDateModel> visibleSpecialDatesFor(
    String viewerUid, {
    DateTime? now,
  }) {
    final filtered = _specialDates.where((item) {
      if (item.audit.visibility == VisibilityScope.shared) return true;
      return item.audit.ownerUid == viewerUid;
    }).toList();
    filtered.sort(
      (a, b) => a.daysUntilNext(now: now).compareTo(b.daysUntilNext(now: now)),
    );
    return List.unmodifiable(filtered);
  }

  SpecialDateModel? nextUpcomingSpecialDateFor(
    String viewerUid, {
    DateTime? now,
  }) {
    final items = visibleSpecialDatesFor(viewerUid, now: now);
    for (final item in items) {
      if (item.daysUntilNext(now: now) >= 0) return item;
    }
    return items.isEmpty ? null : items.first;
  }

  Future<SpecialDateModel> saveSpecialDate({
    String? existingId,
    required String title,
    required DateTime date,
    required SpecialDateCategory category,
    String description = '',
    bool isRecurringYearly = true,
    VisibilityScope visibility = VisibilityScope.shared,
    required String actorUid,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('O título do marco é obrigatório.');
    }
    final now = DateTime.now();

    // Evita duplicar marcos da categoria `relationshipStart` ("Início do namoro"):
    // se não foi informado `existingId`, reutiliza o registro existente dessa categoria.
    String? resolvedExistingId = existingId;
    if (resolvedExistingId == null &&
        category == SpecialDateCategory.relationshipStart) {
      final existingRelationshipStart = _specialDates
          .where((e) => e.category == SpecialDateCategory.relationshipStart)
          .firstOrNull;
      resolvedExistingId = existingRelationshipStart?.id;
    }

    final id = resolvedExistingId ?? 'sd_${now.microsecondsSinceEpoch}';
    final existingIdx = _specialDates.indexWhere((e) => e.id == id);

    final AuditMetadata audit;
    if (existingIdx >= 0) {
      final prev = _specialDates[existingIdx];
      // Impede alterar registro privado de outro usuário
      if (prev.audit.visibility == VisibilityScope.privateScope &&
          prev.audit.ownerUid != actorUid) {
        throw StateError('Sem permissão para editar marco privado do parceiro.');
      }
      audit = prev.audit.copyWithUpdate(
        updatedBy: actorUid,
        updatedAt: now,
        newVisibility: prev.audit.ownerUid == actorUid
            ? visibility
            : prev.audit.visibility,
      );
    } else {
      audit = AuditMetadata(
        ownerUid: actorUid,
        createdBy: actorUid,
        updatedBy: actorUid,
        createdAt: now,
        updatedAt: now,
        visibility: visibility,
      );
    }

    final normalizedDate = DateTime(date.year, date.month, date.day);
    final formattedIso = CivilDateUtils.formatIso(normalizedDate);

    final model = SpecialDateModel(
      id: id,
      title: trimmedTitle,
      dateIso: formattedIso,
      category: category,
      description: description.trim(),
      isRecurringYearly: isRecurringYearly,
      audit: audit,
    );

    final previousSpecialDates = List<SpecialDateModel>.from(_specialDates);
    final previousStartIso = _relationshipStartDateIso;

    if (existingIdx >= 0) {
      _specialDates = List<SpecialDateModel>.from(_specialDates)
        ..[existingIdx] = model;
    } else {
      _specialDates = [..._specialDates, model];
    }

    // Se o marco salvo é da categoria "Início do namoro" (`relationshipStart`),
    // sincroniza automaticamente a Fonte Única da Verdade (`relationshipStartDateIso`
    // e `/couples/{coupleId}.relationshipStartDate`).
    if (category == SpecialDateCategory.relationshipStart) {
      _relationshipStartDateIso = formattedIso;
      onRelationshipStartDateChanged?.call(formattedIso);
    }
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.saveSpecialDate(
          coupleId: _activeCoupleId!,
          specialDate: model,
        );
        if (category == SpecialDateCategory.relationshipStart) {
          await _repository.updateRelationshipStartDate(
            coupleId: _activeCoupleId!,
            startDateIso: formattedIso,
            actorUid: actorUid,
          );
        }
      } catch (e) {
        _specialDates = previousSpecialDates;
        _relationshipStartDateIso = previousStartIso;
        onRelationshipStartDateChanged?.call(previousStartIso);
        notifyListeners();
        rethrow;
      }
    }
    return model;
  }

  Future<void> deleteSpecialDate({
    required String dateId,
    required String actorUid,
  }) async {
    final existingIdx = _specialDates.indexWhere((e) => e.id == dateId);
    if (existingIdx >= 0) {
      final prev = _specialDates[existingIdx];
      if (prev.audit.visibility == VisibilityScope.privateScope &&
          prev.audit.ownerUid != actorUid) {
        throw StateError(
          'Sem permissão para excluir marco privado do parceiro.',
        );
      }
      _specialDates = List<SpecialDateModel>.from(_specialDates)
        ..removeAt(existingIdx);
      notifyListeners();
    }

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repository.deleteSpecialDate(
        coupleId: _activeCoupleId!,
        dateId: dateId,
      );
    }
  }

  // =========================================================================
  // 3. MOTOR MODULAR DA HOME (HomeOrder)
  // =========================================================================

  HomeLayoutConfig homeLayoutFor(String userUid) {
    return _homeLayoutsByUser[userUid] ?? HomeLayoutConfig.defaults();
  }

  Future<void> _updateHomeLayout(
    String userUid,
    HomeLayoutConfig nextConfig,
  ) async {
    _homeLayoutsByUser[userUid] = nextConfig;
    notifyListeners();

    if (_activeUserUid != null && _activeUserUid == userUid) {
      await _repository.saveHomeLayout(uid: userUid, config: nextConfig);
    }
  }

  Future<void> toggleHomeCardVisibility({
    required String userUid,
    required HomeCardId cardId,
  }) {
    final current = homeLayoutFor(userUid);
    return _updateHomeLayout(userUid, current.toggleVisibility(cardId));
  }

  Future<void> toggleHomeCardWidth({
    required String userUid,
    required HomeCardId cardId,
  }) {
    final current = homeLayoutFor(userUid);
    return _updateHomeLayout(userUid, current.toggleWidth(cardId));
  }

  Future<void> moveHomeCardUp({
    required String userUid,
    required HomeCardId cardId,
  }) {
    final current = homeLayoutFor(userUid);
    return _updateHomeLayout(userUid, current.moveUp(cardId));
  }

  Future<void> moveHomeCardDown({
    required String userUid,
    required HomeCardId cardId,
  }) {
    final current = homeLayoutFor(userUid);
    return _updateHomeLayout(userUid, current.moveDown(cardId));
  }

  Future<void> reorderHomeCards({
    required String userUid,
    required int oldIndex,
    required int newIndex,
  }) {
    final current = homeLayoutFor(userUid);
    return _updateHomeLayout(userUid, current.reorder(oldIndex, newIndex));
  }

  Future<void> resetHomeLayoutToDefault({required String userUid}) {
    return _updateHomeLayout(userUid, HomeLayoutConfig.defaults());
  }

  // =========================================================================
  // 4. GUIA DO PARCEIRO (Compartilhado vs Privado — Isolamento Estrito)
  // =========================================================================

  /// Retorna o guia editável do próprio usuário [viewerUid].
  PartnerSharedGuideModel mySharedGuideFor(String viewerUid) {
    return _sharedGuidesByOwner[viewerUid] ??
        PartnerSharedGuideModel.empty(viewerUid);
  }

  /// Retorna o guia compartilhado do parceiro SOMENTE se ele habilitou compartilhamento.
  PartnerSharedGuideModel? visiblePartnerGuideFor({
    required String viewerUid,
    required String? partnerUid,
  }) {
    if (partnerUid == null || partnerUid.isEmpty || partnerUid == viewerUid) {
      return null;
    }
    final guide = _sharedGuidesByOwner[partnerUid];
    if (guide == null || !guide.isSharedWithPartner) return null;
    return guide;
  }

  /// Indica se o parceiro possui dados mas optou por manter privado (`isSharedWithPartner == false`).
  bool isPartnerGuideHiddenByPrivacy({
    required String viewerUid,
    required String? partnerUid,
  }) {
    if (partnerUid == null || partnerUid.isEmpty || partnerUid == viewerUid) {
      return false;
    }
    final guide = _sharedGuidesByOwner[partnerUid];
    return guide != null && !guide.isSharedWithPartner;
  }

  /// Retorna notas estritamente privadas do próprio usuário [viewerUid].
  /// Nunca aceita consultar notas privadas de outro UID.
  PartnerPrivateGuideNotesModel myPrivateNotesFor(String viewerUid) {
    return _privateNotesByOwner[viewerUid] ??
        PartnerPrivateGuideNotesModel.empty(viewerUid);
  }

  /// Salva o guia compartilhado — bloqueia edição por terceiros.
  Future<void> saveMySharedGuide({
    required String actorUid,
    required PartnerSharedGuideModel guide,
  }) async {
    if (guide.ownerUid != actorUid) {
      throw StateError(
        'Apenas o próprio integrante pode atualizar seu Guia do Parceiro.',
      );
    }
    final stamped = guide.copyWith(updatedAt: DateTime.now());
    _sharedGuidesByOwner[actorUid] = stamped;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid == actorUid) {
      await _repository.savePartnerSharedGuide(
        coupleId: _activeCoupleId!,
        guide: stamped,
      );
    }
  }

  /// Salva notas estritamente privadas — armazenadas em caminho separado do guia compartilhado.
  Future<void> saveMyPrivateNotes({
    required String actorUid,
    required String privateNotes,
  }) async {
    final model = PartnerPrivateGuideNotesModel(
      ownerUid: actorUid,
      privateNotes: privateNotes.trim(),
      updatedAt: DateTime.now(),
    );
    _privateNotesByOwner[actorUid] = model;
    notifyListeners();

    if (_activeUserUid == actorUid) {
      await _repository.savePartnerPrivateNotes(model);
    }
  }

  // =========================================================================
  // 5. LISTAS COMPARTILHADAS (ETAPA 3)
  // =========================================================================

  List<SharedListModel> get sharedLists => List.unmodifiable(_sharedLists);

  SharedListModel? findSharedListById(String listId) {
    for (final list in _sharedLists) {
      if (list.id == listId) return list;
    }
    return null;
  }

  SharedListModel? findSharedListByTitle(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    for (final list in _sharedLists) {
      if (list.title.toLowerCase() == normalized) return list;
    }
    for (final list in _sharedLists) {
      if (list.title.toLowerCase().contains(normalized)) return list;
    }
    return null;
  }

  Future<SharedListModel> saveSharedList({
    String? existingId,
    required String title,
    String description = '',
    SharedListCategory category = SharedListCategory.compras,
    required String actorUid,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('O nome da lista é obrigatório.');
    }
    final now = DateTime.now();
    final id = existingId ?? 'slist_${now.microsecondsSinceEpoch}';
    final existingIdx = _sharedLists.indexWhere((l) => l.id == id);

    final SharedListModel model;
    if (existingIdx >= 0) {
      model = _sharedLists[existingIdx].copyWith(
        title: trimmed,
        description: description.trim(),
        category: category,
        updatedBy: actorUid,
        updatedAt: now,
      );
      _sharedLists = List<SharedListModel>.from(_sharedLists)
        ..[existingIdx] = model;
    } else {
      model = SharedListModel(
        id: id,
        title: trimmed,
        description: description.trim(),
        category: category,
        ownerUid: actorUid,
        createdBy: actorUid,
        updatedBy: actorUid,
        createdAt: now,
        updatedAt: now,
      );
      _sharedLists = [model, ..._sharedLists];
    }
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _listsAndWishlistRepo.saveSharedList(
        coupleId: _activeCoupleId!,
        list: model,
      );
    }
    return model;
  }

  Future<void> deleteSharedList(String listId) async {
    _sharedLists = _sharedLists.where((l) => l.id != listId).toList();
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _listsAndWishlistRepo.deleteSharedList(
        coupleId: _activeCoupleId!,
        listId: listId,
      );
    }
  }

  Future<SharedListItemModel> saveSharedListItem({
    required String listId,
    String? existingItemId,
    required String title,
    String quantity = '',
    String notes = '',
    required String actorUid,
    required String actorName,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('O nome do item é obrigatório.');
    }
    final listIdx = _sharedLists.indexWhere((l) => l.id == listId);
    if (listIdx < 0) {
      throw StateError('Lista não encontrada.');
    }
    final list = _sharedLists[listIdx];
    final now = DateTime.now();
    final itemId = existingItemId ?? 'sitem_${now.microsecondsSinceEpoch}';
    final itemIdx = list.items.indexWhere((i) => i.id == itemId);

    final SharedListItemModel item;
    final List<SharedListItemModel> nextItems;
    if (itemIdx >= 0) {
      item = list.items[itemIdx].copyWith(
        title: trimmed,
        quantity: quantity.trim(),
        notes: notes.trim(),
        updatedAt: now,
      );
      nextItems = List<SharedListItemModel>.from(list.items)..[itemIdx] = item;
    } else {
      item = SharedListItemModel(
        id: itemId,
        listId: listId,
        title: trimmed,
        quantity: quantity.trim(),
        notes: notes.trim(),
        isCompleted: false,
        addedByUid: actorUid,
        addedByName: actorName.trim().isEmpty ? 'Integrante' : actorName.trim(),
        createdAt: now,
        updatedAt: now,
      );
      nextItems = [...list.items, item];
    }

    _sharedLists = List<SharedListModel>.from(_sharedLists)
      ..[listIdx] = list.copyWith(
        items: nextItems,
        updatedBy: actorUid,
        updatedAt: now,
      );
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _listsAndWishlistRepo.saveSharedListItem(
        coupleId: _activeCoupleId!,
        item: item,
      );
    }
    return item;
  }

  Future<SharedListItemModel> toggleSharedListItem({
    required String listId,
    required String itemId,
    required String actorUid,
  }) async {
    final listIdx = _sharedLists.indexWhere((l) => l.id == listId);
    if (listIdx < 0) throw StateError('Lista não encontrada.');
    final list = _sharedLists[listIdx];
    final itemIdx = list.items.indexWhere((i) => i.id == itemId);
    if (itemIdx < 0) throw StateError('Item não encontrado.');

    final now = DateTime.now();
    final prev = list.items[itemIdx];
    final nextCompleted = !prev.isCompleted;
    final updated = prev.copyWith(
      isCompleted: nextCompleted,
      completedByUid: nextCompleted ? actorUid : null,
      clearCompletedBy: !nextCompleted,
      updatedAt: now,
    );

    final nextItems = List<SharedListItemModel>.from(list.items)
      ..[itemIdx] = updated;
    _sharedLists = List<SharedListModel>.from(_sharedLists)
      ..[listIdx] = list.copyWith(
        items: nextItems,
        updatedBy: actorUid,
        updatedAt: now,
      );
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _listsAndWishlistRepo.saveSharedListItem(
        coupleId: _activeCoupleId!,
        item: updated,
      );
    }
    return updated;
  }

  Future<void> deleteSharedListItem({
    required String listId,
    required String itemId,
    required String actorUid,
  }) async {
    final listIdx = _sharedLists.indexWhere((l) => l.id == listId);
    if (listIdx < 0) return;
    final list = _sharedLists[listIdx];
    final nextItems = list.items.where((i) => i.id != itemId).toList();
    _sharedLists = List<SharedListModel>.from(_sharedLists)
      ..[listIdx] = list.copyWith(
        items: nextItems,
        updatedBy: actorUid,
        updatedAt: DateTime.now(),
      );
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _listsAndWishlistRepo.deleteSharedListItem(
        coupleId: _activeCoupleId!,
        listId: listId,
        itemId: itemId,
      );
    }
  }

  // =========================================================================
  // 6. WISHLIST & SISTEMA DE RESERVA SECRETA (ETAPA 3)
  // =========================================================================

  List<WishlistItemModel> get wishlistItems => List.unmodifiable(_wishlistItems);

  /// Retorna APENAS o estado visual autorizado para [viewerUid].
  ///
  /// GARANTIA DE SIGILO:
  /// - O dono do desejo (`wish.ownerUid == viewerUid`) NUNCA recebe `myReservation`
  ///   nem qualquer pista sobre quem reservou — vê apenas `reservedInSecret`.
  /// - Em contexto compartilhado (`forSharedContext == true`, ex.: Chat Compartilhado OUR AI),
  ///   NUNCA retorna `myReservation` para evitar vazamento indireto.
  WishlistReservationDisplayState reservationStateFor({
    required WishlistItemModel wish,
    required String viewerUid,
    bool forSharedContext = false,
  }) {
    if (!wish.isReserved) {
      return WishlistReservationDisplayState.available;
    }
    if (wish.ownerUid == viewerUid || forSharedContext) {
      return WishlistReservationDisplayState.reservedInSecret;
    }
    final isMyReservation = _activeCoupleId != null && _activeUserUid == viewerUid
        ? _myFirestoreReservedWishIds.contains(wish.id)
        : _localReserverByWishId[wish.id] == viewerUid;
    return isMyReservation
        ? WishlistReservationDisplayState.myReservation
        : WishlistReservationDisplayState.reservedInSecret;
  }

  bool canViewerReserveWish({
    required WishlistItemModel wish,
    required String viewerUid,
  }) {
    if (wish.ownerUid == viewerUid) return false;
    return !wish.isReserved;
  }

  bool canViewerCancelReservation({
    required WishlistItemModel wish,
    required String viewerUid,
  }) {
    if (!wish.isReserved || wish.ownerUid == viewerUid) return false;
    return reservationStateFor(wish: wish, viewerUid: viewerUid) ==
        WishlistReservationDisplayState.myReservation;
  }

  Future<WishlistItemModel> saveWishlistItem({
    String? existingId,
    required String title,
    String description = '',
    WishlistCategory category = WishlistCategory.outros,
    WishlistPriority priority = WishlistPriority.medium,
    double? estimatedPrice,
    String externalLink = '',
    String imageUrl = '',
    String? photoBase64,
    String? localPhotoFilePath,
    bool clearPhotoBase64 = false,
    bool isSharedWish = false,
    required String actorUid,
    required String actorName,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('O título do desejo é obrigatório.');
    }
    final now = DateTime.now();
    final id = existingId ?? 'wish_${now.microsecondsSinceEpoch}';
    final existingIdx = _wishlistItems.indexWhere((w) => w.id == id);

    String? resolvedPhotoBase64 = photoBase64;
    if (!clearPhotoBase64 &&
        (resolvedPhotoBase64 == null || resolvedPhotoBase64.isEmpty) &&
        localPhotoFilePath != null &&
        localPhotoFilePath.isNotEmpty) {
      try {
        resolvedPhotoBase64 = (await ImageSyncCodec.compressFileForFirestore(
          localPhotoFilePath,
        ))
            .base64Data;
      } catch (e) {
        debugPrint('[OUR SPACE] Falha ao comprimir foto do desejo: $e');
        resolvedPhotoBase64 = null;
      }
    }
    if (resolvedPhotoBase64 != null &&
        (resolvedPhotoBase64.isEmpty ||
            resolvedPhotoBase64.length >
                ImageSyncCodec.maxFirestoreBase64Length)) {
      resolvedPhotoBase64 = null;
    }

    final previousItems = List<WishlistItemModel>.from(_wishlistItems);
    final WishlistItemModel model;
    if (existingIdx >= 0) {
      final prev = _wishlistItems[existingIdx];
      if (prev.ownerUid != actorUid) {
        throw StateError('Apenas o dono do desejo pode editá-lo.');
      }
      model = prev.copyWith(
        title: trimmed,
        description: description.trim(),
        category: category,
        priority: priority,
        estimatedPrice: estimatedPrice,
        clearEstimatedPrice: estimatedPrice == null,
        externalLink: externalLink.trim(),
        imageUrl: imageUrl.trim(),
        photoBase64: resolvedPhotoBase64,
        clearPhotoBase64: clearPhotoBase64,
        isSharedWish: isSharedWish,
        updatedBy: actorUid,
        updatedAt: now,
      );
      _wishlistItems = List<WishlistItemModel>.from(_wishlistItems)
        ..[existingIdx] = model;
    } else {
      model = WishlistItemModel(
        id: id,
        title: trimmed,
        description: description.trim(),
        category: category,
        priority: priority,
        estimatedPrice: estimatedPrice,
        externalLink: externalLink.trim(),
        imageUrl: imageUrl.trim(),
        photoBase64: clearPhotoBase64 ? null : resolvedPhotoBase64,
        isSharedWish: isSharedWish,
        ownerUid: actorUid,
        ownerName: actorName.trim().isEmpty ? 'Integrante' : actorName.trim(),
        isReserved: false,
        createdBy: actorUid,
        updatedBy: actorUid,
        createdAt: now,
        updatedAt: now,
      );
      _wishlistItems = [model, ..._wishlistItems];
    }
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _listsAndWishlistRepo.saveWishlistItem(
          coupleId: _activeCoupleId!,
          item: model,
        );
      } catch (e) {
        _wishlistItems = previousItems;
        notifyListeners();
        rethrow;
      }
    }
    return model;
  }

  // =========================================================================
  // 6.B. TAREFAS DO CASAL (`/couples/{coupleId}/couple_tasks/{taskId}`)
  // =========================================================================

  List<CoupleTaskModel> get coupleTasks => List.unmodifiable(_coupleTasks);

  int get pendingCoupleTasksCount =>
      _coupleTasks.where((t) => !t.isCompleted).length;

  int get completedCoupleTasksCount =>
      _coupleTasks.where((t) => t.isCompleted).length;

  int overdueCoupleTasksCount({DateTime? now}) =>
      _coupleTasks.where((t) => t.isOverdue(now: now)).length;

  Future<CoupleTaskModel> saveCoupleTask({
    String? existingId,
    required String title,
    String notes = '',
    CoupleTaskAssigneeType assigneeType = CoupleTaskAssigneeType.both,
    String? assigneeUid,
    DateTime? dueDate,
    bool clearDueDate = false,
    required String actorUid,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('O título da tarefa é obrigatório.');
    }
    final now = DateTime.now();
    final id = existingId ?? 'ctask_${now.microsecondsSinceEpoch}';
    final coupleId = (_activeCoupleId != null && _activeCoupleId!.isNotEmpty)
        ? _activeCoupleId!
        : 'couple_preview_01';
    final existingIdx = _coupleTasks.indexWhere((t) => t.id == id);

    final String? normalizedAssigneeUid =
        assigneeType == CoupleTaskAssigneeType.both
            ? null
            : ((assigneeUid != null && assigneeUid.trim().isNotEmpty)
                ? assigneeUid.trim()
                : null);

    final previousTasks = List<CoupleTaskModel>.from(_coupleTasks);
    final CoupleTaskModel model;
    if (existingIdx >= 0) {
      final prev = _coupleTasks[existingIdx];
      model = prev.copyWith(
        coupleId: coupleId,
        title: trimmedTitle,
        notes: notes.trim(),
        assigneeType: assigneeType,
        assigneeUid: normalizedAssigneeUid,
        clearAssigneeUid: normalizedAssigneeUid == null,
        dueDateIso: dueDate != null ? CivilDateUtils.formatIso(dueDate) : null,
        clearDueDate: clearDueDate || dueDate == null,
        updatedAt: now,
      );
      _coupleTasks = List<CoupleTaskModel>.from(_coupleTasks)
        ..[existingIdx] = model;
    } else {
      model = CoupleTaskModel(
        id: id,
        coupleId: coupleId,
        title: trimmedTitle,
        notes: notes.trim(),
        assigneeType: assigneeType,
        assigneeUid: normalizedAssigneeUid,
        dueDateIso: dueDate != null ? CivilDateUtils.formatIso(dueDate) : null,
        isCompleted: false,
        completedByUid: null,
        completedAt: null,
        createdByUid: actorUid,
        createdAt: now,
        updatedAt: now,
      );
      _coupleTasks = [model, ..._coupleTasks];
    }
    _sortCoupleTasksInPlace();
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _listsAndWishlistRepo.saveCoupleTask(
          coupleId: _activeCoupleId!,
          task: model,
        );
      } catch (e) {
        _coupleTasks = previousTasks;
        notifyListeners();
        rethrow;
      }
    }
    return model;
  }

  Future<CoupleTaskModel> toggleCoupleTaskCompleted({
    required String taskId,
    required String actorUid,
    bool? completedOverride,
  }) async {
    final idx = _coupleTasks.indexWhere((t) => t.id == taskId);
    if (idx < 0) {
      throw StateError('Tarefa não encontrada.');
    }
    final prev = _coupleTasks[idx];
    final nextCompleted = completedOverride ?? !prev.isCompleted;
    final now = DateTime.now();
    final updated = prev.copyWith(
      isCompleted: nextCompleted,
      completedByUid: nextCompleted ? actorUid : null,
      clearCompletedBy: !nextCompleted,
      completedAt: nextCompleted ? now : null,
      clearCompletedAt: !nextCompleted,
      updatedAt: now,
    );

    final previousTasks = List<CoupleTaskModel>.from(_coupleTasks);
    _coupleTasks = List<CoupleTaskModel>.from(_coupleTasks)..[idx] = updated;
    _sortCoupleTasksInPlace();
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _listsAndWishlistRepo.saveCoupleTask(
          coupleId: _activeCoupleId!,
          task: updated,
        );
      } catch (e) {
        _coupleTasks = previousTasks;
        notifyListeners();
        rethrow;
      }
    }
    return updated;
  }

  Future<void> deleteCoupleTask({
    required String taskId,
    required String actorUid,
  }) async {
    final idx = _coupleTasks.indexWhere((t) => t.id == taskId);
    if (idx < 0) return;
    final previousTasks = List<CoupleTaskModel>.from(_coupleTasks);
    _coupleTasks = List<CoupleTaskModel>.from(_coupleTasks)..removeAt(idx);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _listsAndWishlistRepo.deleteCoupleTask(
          coupleId: _activeCoupleId!,
          taskId: taskId,
        );
      } catch (e) {
        _coupleTasks = previousTasks;
        notifyListeners();
        rethrow;
      }
    }
  }

  void _sortCoupleTasksInPlace() {
    _coupleTasks = List<CoupleTaskModel>.from(_coupleTasks)
      ..sort((a, b) {
        if (a.isCompleted != b.isCompleted) {
          return a.isCompleted ? 1 : -1;
        }
        final aDue = a.dueDateIso ?? '9999-99-99';
        final bDue = b.dueDateIso ?? '9999-99-99';
        final cmp = aDue.compareTo(bDue);
        if (cmp != 0) return cmp;
        return b.updatedAt.compareTo(a.updatedAt);
      });
  }

  Future<void> deleteWishlistItem({
    required String wishId,
    required String actorUid,
  }) async {
    final idx = _wishlistItems.indexWhere((w) => w.id == wishId);
    if (idx < 0) return;
    if (_wishlistItems[idx].ownerUid != actorUid) {
      throw StateError('Apenas o dono do desejo pode excluí-lo.');
    }
    _wishlistItems = List<WishlistItemModel>.from(_wishlistItems)
      ..removeAt(idx);
    _localReserverByWishId.remove(wishId);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _listsAndWishlistRepo.deleteWishlistItem(
        coupleId: _activeCoupleId!,
        wishId: wishId,
      );
    }
  }

  /// Reserva em segredo um desejo do parceiro.
  /// Impede auto-reserva, reservas duplicadas e condições de corrida.
  Future<void> reserveWishSecretly({
    required String wishId,
    required String reserverUid,
  }) async {
    if (_inFlightReservationWishIds.contains(wishId)) {
      throw StateError('Este desejo já está sendo reservado.');
    }
    final idx = _wishlistItems.indexWhere((w) => w.id == wishId);
    if (idx < 0) {
      throw StateError('Desejo não encontrado.');
    }
    final wish = _wishlistItems[idx];
    if (wish.ownerUid == reserverUid) {
      throw StateError('Você não pode reservar o seu próprio desejo.');
    }
    if (wish.isReserved || _localReserverByWishId.containsKey(wishId)) {
      throw StateError('Este desejo já foi reservado.');
    }

    _inFlightReservationWishIds.add(wishId);
    try {
      if (_activeCoupleId != null && _activeUserUid != null) {
        await _listsAndWishlistRepo.reserveWishSecretly(
          coupleId: _activeCoupleId!,
          wishId: wishId,
          reserverUid: reserverUid,
        );
        _myFirestoreReservedWishIds = {..._myFirestoreReservedWishIds, wishId};
      } else {
        _localReserverByWishId[wishId] = reserverUid;
      }

      // Atualiza APENAS `isReserved` no modelo público (NUNCA altera `updatedBy`!).
      final latestIdx = _wishlistItems.indexWhere((w) => w.id == wishId);
      if (latestIdx >= 0) {
        _wishlistItems = List<WishlistItemModel>.from(_wishlistItems)
          ..[latestIdx] = _wishlistItems[latestIdx].copyWith(isReserved: true);
      }
      notifyListeners();
    } finally {
      _inFlightReservationWishIds.remove(wishId);
    }
  }

  /// Cancela a própria reserva secreta. Bloqueia cancelamento por terceiros ou pelo dono do desejo.
  Future<void> cancelSecretReservation({
    required String wishId,
    required String actorUid,
  }) async {
    if (_inFlightReservationWishIds.contains(wishId)) {
      throw StateError('Operação de reserva já em andamento.');
    }
    final idx = _wishlistItems.indexWhere((w) => w.id == wishId);
    if (idx < 0) {
      throw StateError('Desejo não encontrado.');
    }
    final wish = _wishlistItems[idx];
    if (!canViewerCancelReservation(wish: wish, viewerUid: actorUid)) {
      throw StateError('Apenas quem reservou pode cancelar esta reserva.');
    }

    _inFlightReservationWishIds.add(wishId);
    try {
      if (_activeCoupleId != null && _activeUserUid != null) {
        await _listsAndWishlistRepo.cancelSecretReservation(
          coupleId: _activeCoupleId!,
          wishId: wishId,
          actorUid: actorUid,
        );
        _myFirestoreReservedWishIds = Set<String>.from(_myFirestoreReservedWishIds)
          ..remove(wishId);
      } else {
        _localReserverByWishId.remove(wishId);
      }

      final latestIdx = _wishlistItems.indexWhere((w) => w.id == wishId);
      if (latestIdx >= 0) {
        _wishlistItems = List<WishlistItemModel>.from(_wishlistItems)
          ..[latestIdx] = _wishlistItems[latestIdx].copyWith(isReserved: false);
      }
      notifyListeners();
    } finally {
      _inFlightReservationWishIds.remove(wishId);
    }
  }

  // =========================================================================
  // 7. MEMÓRIAS DO CASAL & LINHA DO TEMPO (ETAPA 4)
  // =========================================================================

  List<CoupleMemoryModel> visibleMemoriesFor(
    String viewerUid, {
    CoupleMemoryCategory? category,
    bool onlyFavorites = false,
    String query = '',
    String? yearMonthKey,
    bool newestFirst = true,
    bool forSharedContext = false,
  }) {
    final q = query.trim().toLowerCase();
    final filtered = _memories.where((m) {
      final canSee = m.audit.visibility == VisibilityScope.shared ||
          (!forSharedContext && m.audit.ownerUid == viewerUid);
      if (!canSee) return false;
      if (category != null && m.category != category) return false;
      if (onlyFavorites && !m.isFavorite) return false;
      if (yearMonthKey != null &&
          yearMonthKey.trim().isNotEmpty &&
          m.yearMonthKey != yearMonthKey.trim()) {
        return false;
      }
      if (q.isNotEmpty) {
        final haystack =
            '${m.title} ${m.description} ${m.location} ${m.category.label}'
                .toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      final cmp = a.eventDateIso.compareTo(b.eventDateIso);
      return newestFirst ? -cmp : cmp;
    });
    return List.unmodifiable(filtered);
  }

  List<CoupleMemoryModel> memoriesLinkedToSpecialDate({
    required String specialDateId,
    required String viewerUid,
  }) {
    return visibleMemoriesFor(viewerUid)
        .where((m) => m.linkedSpecialDateId == specialDateId)
        .toList(growable: false);
  }

  /// Retorna o caminho local da foto SOMENTE se ela pertencer ao dispositivo atual
  /// (mesmo `viewerUid`) e o arquivo ainda existir localmente.
  String? localPhotoPathForMemory({
    required CoupleMemoryModel memory,
    required String viewerUid,
  }) {
    if (!memory.hasLocalPhoto) return null;
    if (memory.localPhotoOwnerUid != viewerUid) return null;
    final path = _localPhotoPathByMemoryId[memory.id];
    if (path == null || path.isEmpty) return null;
    return File(path).existsSync() ? path : null;
  }

  List<RelationshipTimelineEntry> buildTimelineFor(
    String viewerUid, {
    bool newestFirst = true,
    DateTime? now,
    bool forSharedContext = false,
  }) {
    final visibleDates = visibleSpecialDatesFor(viewerUid, now: now).where((d) {
      if (!forSharedContext) return true;
      return d.audit.visibility == VisibilityScope.shared;
    }).toList(growable: false);

    final visibleMems = visibleMemoriesFor(
      viewerUid,
      newestFirst: newestFirst,
      forSharedContext: forSharedContext,
    );

    return RelationshipTimelineBuilder.build(
      relationshipStartDateIso: _relationshipStartDateIso,
      specialDates: visibleDates,
      memories: visibleMems,
      newestFirst: newestFirst,
      now: now,
    );
  }

  Future<CoupleMemoryModel> saveMemory({
    String? existingId,
    required String title,
    String description = '',
    required DateTime eventDate,
    CoupleMemoryCategory category = CoupleMemoryCategory.others,
    String location = '',
    bool isFavorite = false,
    String? linkedSpecialDateId,
    VisibilityScope visibility = VisibilityScope.shared,
    MemoryLocalPhotoInfo? localPhoto,
    bool clearLocalPhoto = false,
    String? stampId,
    bool clearStamp = false,
    required String actorUid,
    required String actorName,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('O título da memória é obrigatório.');
    }
    final now = DateTime.now();
    final id = existingId ?? 'mem_${now.microsecondsSinceEpoch}';
    final existingIdx = _memories.indexWhere((m) => m.id == id);

    final AuditMetadata audit;
    Map<String, String> reactions = const <String, String>{};
    bool hasLocalPhoto = false;
    String localPhotoFileName = '';
    String localPhotoOwnerUid = '';
    String localPhotoSha256 = '';
    String? photoBase64;

    if (existingIdx >= 0) {
      final prev = _memories[existingIdx];
      if (prev.audit.visibility == VisibilityScope.privateScope &&
          prev.audit.ownerUid != actorUid) {
        throw StateError('Sem permissão para editar memória privada do parceiro.');
      }
      audit = prev.audit.copyWithUpdate(
        updatedBy: actorUid,
        updatedAt: now,
        newVisibility: prev.audit.ownerUid == actorUid
            ? visibility
            : prev.audit.visibility,
      );
      reactions = prev.reactions;
      hasLocalPhoto = prev.hasLocalPhoto;
      localPhotoFileName = prev.localPhotoFileName;
      localPhotoOwnerUid = prev.localPhotoOwnerUid;
      localPhotoSha256 = prev.localPhotoSha256;
      photoBase64 = prev.photoBase64;
    } else {
      audit = AuditMetadata(
        ownerUid: actorUid,
        createdBy: actorUid,
        updatedBy: actorUid,
        createdAt: now,
        updatedAt: now,
        visibility: visibility,
      );
    }

    if (clearLocalPhoto) {
      hasLocalPhoto = false;
      localPhotoFileName = '';
      localPhotoOwnerUid = '';
      localPhotoSha256 = '';
      photoBase64 = null;
      _localPhotoPathByMemoryId.remove(id);
    } else if (localPhoto != null) {
      hasLocalPhoto = true;
      localPhotoFileName = localPhoto.fileName;
      localPhotoOwnerUid = localPhoto.ownerUid;
      localPhotoSha256 = localPhoto.sha256;
      if (localPhoto.localFilePath != null &&
          localPhoto.localFilePath!.isNotEmpty) {
        _localPhotoPathByMemoryId[id] = localPhoto.localFilePath!;
      }
      // Foto comprimida (<= 220 KB) sincronizada pelo Firestore (plano Spark).
      String? compressed = localPhoto.photoBase64;
      if ((compressed == null || compressed.isEmpty) &&
          localPhoto.localFilePath != null &&
          localPhoto.localFilePath!.isNotEmpty) {
        try {
          compressed = (await ImageSyncCodec.compressFileForFirestore(
            localPhoto.localFilePath!,
          ))
              .base64Data;
        } catch (e) {
          debugPrint('[OUR SPACE] Falha ao comprimir foto da memória: $e');
          compressed = null;
        }
      }
      photoBase64 = (compressed != null &&
              compressed.isNotEmpty &&
              compressed.length <= ImageSyncCodec.maxFirestoreBase64Length)
          ? compressed
          : null;
    }

    final model = CoupleMemoryModel(
      id: id,
      title: trimmedTitle,
      description: description.trim(),
      eventDateIso: CivilDateUtils.formatIso(eventDate),
      category: category,
      location: location.trim(),
      reactions: reactions,
      isFavorite: isFavorite,
      linkedSpecialDateId: linkedSpecialDateId,
      hasLocalPhoto: hasLocalPhoto,
      localPhotoFileName: localPhotoFileName,
      localPhotoOwnerUid: localPhotoOwnerUid,
      localPhotoSha256: localPhotoSha256,
      photoBase64: photoBase64,
      stampId: clearStamp
          ? null
          : (stampId ?? (existingIdx >= 0 ? _memories[existingIdx].stampId : null)),
      createdByName: existingIdx >= 0
          ? _memories[existingIdx].createdByName
          : (actorName.trim().isEmpty ? 'Integrante' : actorName.trim()),
      audit: audit,
    );

    final previousMemories = List<CoupleMemoryModel>.from(_memories);
    if (existingIdx >= 0) {
      _memories = List<CoupleMemoryModel>.from(_memories)..[existingIdx] = model;
    } else {
      _memories = [model, ..._memories];
    }
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _memoriesRepo.saveMemory(
          coupleId: _activeCoupleId!,
          memory: model,
        );
      } catch (e) {
        _memories = previousMemories;
        notifyListeners();
        rethrow;
      }
    }
    return model;
  }

  Future<CoupleMemoryModel> toggleMemoryFavorite({
    required String memoryId,
    required String actorUid,
  }) async {
    final idx = _memories.indexWhere((m) => m.id == memoryId);
    if (idx < 0) throw StateError('Memória não encontrada.');
    final prev = _memories[idx];
    if (prev.audit.visibility == VisibilityScope.privateScope &&
        prev.audit.ownerUid != actorUid) {
      throw StateError('Sem permissão para alterar memória privada do parceiro.');
    }
    final previousMemories = List<CoupleMemoryModel>.from(_memories);
    final updated = prev.copyWith(
      isFavorite: !prev.isFavorite,
      audit: prev.audit.copyWithUpdate(updatedBy: actorUid),
    );
    _memories = List<CoupleMemoryModel>.from(_memories)..[idx] = updated;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _memoriesRepo.saveMemory(
          coupleId: _activeCoupleId!,
          memory: updated,
        );
      } catch (e) {
        _memories = previousMemories;
        notifyListeners();
        rethrow;
      }
    }
    return updated;
  }

  Future<CoupleMemoryModel> setMemoryReaction({
    required String memoryId,
    required String actorUid,
    required String? emoji,
  }) async {
    final idx = _memories.indexWhere((m) => m.id == memoryId);
    if (idx < 0) throw StateError('Memória não encontrada.');
    final prev = _memories[idx];
    if (prev.audit.visibility == VisibilityScope.privateScope &&
        prev.audit.ownerUid != actorUid) {
      throw StateError('Sem permissão para reagir à memória privada do parceiro.');
    }
    final previousMemories = List<CoupleMemoryModel>.from(_memories);
    final nextReactions = Map<String, String>.from(prev.reactions);
    if (emoji == null || emoji.trim().isEmpty || nextReactions[actorUid] == emoji.trim()) {
      nextReactions.remove(actorUid);
    } else {
      nextReactions[actorUid] = emoji.trim();
    }
    final updated = prev.copyWith(
      reactions: nextReactions,
      audit: prev.audit.copyWithUpdate(updatedBy: actorUid),
    );
    _memories = List<CoupleMemoryModel>.from(_memories)..[idx] = updated;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _memoriesRepo.saveMemory(
          coupleId: _activeCoupleId!,
          memory: updated,
        );
      } catch (e) {
        _memories = previousMemories;
        notifyListeners();
        rethrow;
      }
    }
    return updated;
  }

  Future<void> deleteMemory({
    required String memoryId,
    required String actorUid,
  }) async {
    final previousMemories = List<CoupleMemoryModel>.from(_memories);
    final idx = _memories.indexWhere((m) => m.id == memoryId);
    if (idx >= 0) {
      final prev = _memories[idx];
      if (prev.audit.visibility == VisibilityScope.privateScope &&
          prev.audit.ownerUid != actorUid) {
        throw StateError('Sem permissão para excluir memória privada do parceiro.');
      }
      _memories = List<CoupleMemoryModel>.from(_memories)..removeAt(idx);
      _localPhotoPathByMemoryId.remove(memoryId);
      notifyListeners();
    }

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _memoriesRepo.deleteMemory(
          coupleId: _activeCoupleId!,
          memoryId: memoryId,
        );
      } catch (e) {
        _memories = previousMemories;
        notifyListeners();
        rethrow;
      }
    }
  }

  // =========================================================================
  // 8. ETAPA 5 — ATIVIDADES DO CASAL, ROLETA E SUGESTÕES DE ENCONTROS
  // =========================================================================

  List<CoupleActivityModel> visibleActivitiesFor(
    String viewerUid, {
    CoupleActivityCategory? category,
    CoupleActivityStatus? status,
    String query = '',
    bool forSharedContext = false,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    final filtered = _activities.where((a) {
      if (forSharedContext) {
        if (a.audit.visibility != VisibilityScope.shared) return false;
      } else {
        if (a.audit.visibility == VisibilityScope.privateScope &&
            a.audit.ownerUid != viewerUid) {
          return false;
        }
      }
      if (category != null && a.category != category) return false;
      if (status != null && a.status != status) return false;
      if (normalizedQuery.isNotEmpty) {
        final hay =
            '${a.title} ${a.description} ${a.location} ${a.category.label} ${a.suggestedByName}'
                .toLowerCase();
        if (!hay.contains(normalizedQuery)) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      // Planejadas com data mais próxima primeiro, depois em andamento, ideias e concluídas
      int rank(CoupleActivityStatus s) {
        switch (s) {
          case CoupleActivityStatus.inProgress:
            return 0;
          case CoupleActivityStatus.planned:
            return 1;
          case CoupleActivityStatus.idea:
            return 2;
          case CoupleActivityStatus.completed:
            return 3;
        }
      }

      final cmpRank = rank(a.status).compareTo(rank(b.status));
      if (cmpRank != 0) return cmpRank;
      if (a.plannedDateIso != null && b.plannedDateIso != null) {
        final cmpDate = a.plannedDateIso!.compareTo(b.plannedDateIso!);
        if (cmpDate != 0) return cmpDate;
      } else if (a.plannedDateIso != null) {
        return -1;
      } else if (b.plannedDateIso != null) {
        return 1;
      }
      return b.audit.updatedAt.compareTo(a.audit.updatedAt);
    });

    return List.unmodifiable(filtered);
  }

  List<CoupleActivityModel> completedActivitiesHistoryFor(
    String viewerUid, {
    bool forSharedContext = false,
  }) {
    final completed = visibleActivitiesFor(
      viewerUid,
      status: CoupleActivityStatus.completed,
      forSharedContext: forSharedContext,
    ).toList();
    completed.sort((a, b) {
      final aDate = a.completedAt ?? a.audit.updatedAt;
      final bDate = b.completedAt ?? b.audit.updatedAt;
      return bDate.compareTo(aDate);
    });
    return List.unmodifiable(completed);
  }

  CoupleActivityModel? nextPlannedActivityFor(
    String viewerUid, {
    DateTime? now,
    bool forSharedContext = false,
  }) {
    final todayIso = CivilDateUtils.formatIso(now ?? DateTime.now());
    final planned = visibleActivitiesFor(
      viewerUid,
      forSharedContext: forSharedContext,
    ).where((a) =>
        a.status == CoupleActivityStatus.planned ||
        a.status == CoupleActivityStatus.inProgress);

    CoupleActivityModel? bestUpcoming;
    CoupleActivityModel? fallback;
    for (final a in planned) {
      fallback ??= a;
      final iso = a.plannedDateIso;
      if (iso != null && iso.compareTo(todayIso) >= 0) {
        if (bestUpcoming == null ||
            iso.compareTo(bestUpcoming.plannedDateIso!) < 0) {
          bestUpcoming = a;
        }
      }
    }
    return bestUpcoming ?? fallback;
  }

  CoupleActivityModel? findActivityById(String activityId) {
    for (final a in _activities) {
      if (a.id == activityId) return a;
    }
    return null;
  }

  CoupleActivityModel? findActivityByCalendarEventId(String calendarEventId) {
    for (final a in _activities) {
      if (a.linkedCalendarEventId == calendarEventId) return a;
    }
    return null;
  }

  Future<CoupleActivityModel> saveActivity({
    String? existingId,
    required String title,
    String description = '',
    CoupleActivityCategory category = CoupleActivityCategory.romanticDates,
    String imageUrl = '',
    int estimatedDurationMinutes = 120,
    double? estimatedCost,
    String location = '',
    DateTime? plannedDate,
    bool clearPlannedDate = false,
    String? linkedCalendarEventId,
    CoupleActivityPriority priority = CoupleActivityPriority.medium,
    CoupleActivityStatus status = CoupleActivityStatus.idea,
    VisibilityScope visibility = VisibilityScope.shared,
    required String actorUid,
    required String actorName,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('O título da atividade é obrigatório.');
    }

    final existingIdx = existingId == null
        ? -1
        : _activities.indexWhere((a) => a.id == existingId);
    final now = DateTime.now();

    if (existingIdx >= 0) {
      final prev = _activities[existingIdx];
      if (prev.audit.visibility == VisibilityScope.privateScope &&
          prev.audit.ownerUid != actorUid) {
        throw StateError('Sem permissão para editar atividade privada do parceiro.');
      }
    }

    final id = existingIdx >= 0
        ? _activities[existingIdx].id
        : 'act_${now.microsecondsSinceEpoch}';

    final prev = existingIdx >= 0 ? _activities[existingIdx] : null;
    final audit = prev != null
        ? AuditMetadata(
            ownerUid: prev.audit.ownerUid,
            createdBy: prev.audit.createdBy,
            updatedBy: actorUid,
            createdAt: prev.audit.createdAt,
            updatedAt: now,
            visibility: visibility,
          )
        : AuditMetadata(
            ownerUid: actorUid,
            createdBy: actorUid,
            updatedBy: actorUid,
            createdAt: now,
            updatedAt: now,
            visibility: visibility,
          );

    final String? plannedDateIso;
    if (clearPlannedDate) {
      plannedDateIso = null;
    } else if (plannedDate != null) {
      plannedDateIso = CivilDateUtils.formatIso(plannedDate);
    } else {
      plannedDateIso = prev?.plannedDateIso;
    }

    final DateTime? completedAt;
    if (status == CoupleActivityStatus.completed) {
      completedAt = prev?.completedAt ?? now;
    } else {
      completedAt = null;
    }

    final model = CoupleActivityModel(
      id: id,
      title: trimmedTitle,
      description: description.trim(),
      category: category,
      imageUrl: imageUrl.trim(),
      estimatedDurationMinutes: estimatedDurationMinutes.clamp(5, 10080),
      estimatedCost: estimatedCost != null && estimatedCost >= 0
          ? estimatedCost
          : null,
      location: location.trim(),
      plannedDateIso: plannedDateIso,
      linkedCalendarEventId: linkedCalendarEventId ?? prev?.linkedCalendarEventId,
      priority: priority,
      status: status,
      suggestedByUid: prev?.suggestedByUid ?? actorUid,
      suggestedByName: prev?.suggestedByName ??
          (actorName.trim().isEmpty ? 'Integrante' : actorName.trim()),
      completedAt: completedAt,
      audit: audit,
    );

    if (existingIdx >= 0) {
      _activities = List<CoupleActivityModel>.from(_activities)
        ..[existingIdx] = model;
    } else {
      _activities = [model, ..._activities];
    }
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _activitiesRepo.saveActivity(
        coupleId: _activeCoupleId!,
        activity: model,
      );
    }
    return model;
  }

  Future<CoupleActivityModel> updateActivityStatus({
    required String activityId,
    required CoupleActivityStatus status,
    required String actorUid,
  }) async {
    final idx = _activities.indexWhere((a) => a.id == activityId);
    if (idx < 0) throw StateError('Atividade não encontrada.');
    final prev = _activities[idx];
    if (prev.audit.visibility == VisibilityScope.privateScope &&
        prev.audit.ownerUid != actorUid) {
      throw StateError('Sem permissão para alterar atividade privada do parceiro.');
    }

    final now = DateTime.now();
    final updated = prev.copyWith(
      status: status,
      completedAt: status == CoupleActivityStatus.completed
          ? (prev.completedAt ?? now)
          : null,
      clearCompletedAt: status != CoupleActivityStatus.completed,
      audit: prev.audit.copyWithUpdate(updatedBy: actorUid),
    );

    _activities = List<CoupleActivityModel>.from(_activities)..[idx] = updated;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _activitiesRepo.saveActivity(
        coupleId: _activeCoupleId!,
        activity: updated,
      );
    }
    return updated;
  }

  Future<CoupleActivityModel> planActivityOnDate({
    required String activityId,
    required DateTime date,
    required String actorUid,
    Future<String> Function(CoupleActivityModel activity, DateTime date)?
        syncCalendarEventFn,
  }) async {
    final idx = _activities.indexWhere((a) => a.id == activityId);
    if (idx < 0) throw StateError('Atividade não encontrada.');
    final prev = _activities[idx];
    if (prev.audit.visibility == VisibilityScope.privateScope &&
        prev.audit.ownerUid != actorUid) {
      throw StateError('Sem permissão para planejar atividade privada do parceiro.');
    }

    final iso = CivilDateUtils.formatIso(date);
    String? linkedEventId = prev.linkedCalendarEventId;
    if (syncCalendarEventFn != null) {
      linkedEventId = await syncCalendarEventFn(prev, date);
    }

    final updated = prev.copyWith(
      plannedDateIso: iso,
      linkedCalendarEventId: linkedEventId,
      status: prev.status == CoupleActivityStatus.completed
          ? CoupleActivityStatus.completed
          : CoupleActivityStatus.planned,
      audit: prev.audit.copyWithUpdate(updatedBy: actorUid),
    );

    _activities = List<CoupleActivityModel>.from(_activities)..[idx] = updated;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _activitiesRepo.saveActivity(
        coupleId: _activeCoupleId!,
        activity: updated,
      );
    }
    return updated;
  }

  Future<void> deleteActivity({
    required String activityId,
    required String actorUid,
  }) async {
    final idx = _activities.indexWhere((a) => a.id == activityId);
    if (idx >= 0) {
      final prev = _activities[idx];
      if (prev.audit.visibility == VisibilityScope.privateScope &&
          prev.audit.ownerUid != actorUid) {
        throw StateError('Sem permissão para excluir atividade privada do parceiro.');
      }
      _activities = List<CoupleActivityModel>.from(_activities)..removeAt(idx);
      notifyListeners();
    }

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _activitiesRepo.deleteActivity(
        coupleId: _activeCoupleId!,
        activityId: activityId,
      );
    }
  }

  Set<String> favoriteSuggestionIdsFor(String userUid) =>
      Set<String>.unmodifiable(_favoriteSuggestionIdsByUser[userUid] ?? const {});

  bool isSuggestionFavorited({
    required String userUid,
    required String suggestionId,
  }) =>
      (_favoriteSuggestionIdsByUser[userUid] ?? const <String>{})
          .contains(suggestionId);

  Future<bool> toggleFavoriteSuggestion({
    required String userUid,
    required String suggestionId,
  }) async {
    final next = Set<String>.from(
      _favoriteSuggestionIdsByUser[userUid] ?? const <String>{},
    );
    final bool isNowFavorite;
    if (next.contains(suggestionId)) {
      next.remove(suggestionId);
      isNowFavorite = false;
    } else {
      next.add(suggestionId);
      isNowFavorite = true;
    }
    _favoriteSuggestionIdsByUser[userUid] = next;
    notifyListeners();

    if (_activeUserUid != null) {
      await _activitiesRepo.saveFavoriteSuggestionIds(
        uid: userUid,
        suggestionIds: next,
      );
    }
    return isNowFavorite;
  }

  Future<CoupleActivityModel> addActivityFromSuggestion({
    required DateSuggestionIdeaModel suggestion,
    required String actorUid,
    required String actorName,
    DateTime? plannedDate,
  }) {
    return saveActivity(
      title: suggestion.name,
      description: '${suggestion.description} (Ideia genérica — personalize como quiser.)',
      category: suggestion.category,
      estimatedDurationMinutes: suggestion.estimatedDurationMinutes,
      plannedDate: plannedDate,
      status: plannedDate != null
          ? CoupleActivityStatus.planned
          : CoupleActivityStatus.idea,
      priority: CoupleActivityPriority.medium,
      visibility: VisibilityScope.shared,
      actorUid: actorUid,
      actorName: actorName,
    );
  }

  // =========================================================================
  // 9. PERGUNTA DIÁRIA DO CASAL (DAILY QUESTION — SIGILO MÚTUO E CATEGORIAS)
  // =========================================================================

  String _resolveDailyQuestionDateKey({DateTime? now, String? dateKey}) {
    if (dateKey != null && CivilDateUtils.parseIso(dateKey) != null) {
      return dateKey;
    }
    final d = now ?? DateTime.now();
    return CivilDateUtils.formatIso(DateTime(d.year, d.month, d.day));
  }

  bool hasIntimateQuestionConsent(String uid) =>
      _intimateQuestionsConsentByUid[uid] == true;

  /// Perguntas da categoria `intima` exigem consentimento explícito de AMBOS os parceiros.
  bool isIntimateQuestionUnlockedForCouple({
    required String viewerUid,
    String? partnerUid,
  }) {
    if (!hasIntimateQuestionConsent(viewerUid)) return false;
    final candidatePartner =
        DailyQuestionSessionModel.isValidPartnerUid(partnerUid, viewerUid)
            ? partnerUid!.trim()
            : (DailyQuestionSessionModel.isValidPartnerUid(
                _partnerUid,
                viewerUid,
              )
                ? _partnerUid!.trim()
                : '');
    if (candidatePartner.isNotEmpty) {
      return hasIntimateQuestionConsent(candidatePartner);
    }
    return _intimateQuestionsConsentByUid.entries.any(
      (e) =>
          DailyQuestionSessionModel.isValidPartnerUid(e.key, viewerUid) &&
          e.value == true,
    );
  }

  /// Obtém ou inicializa deterministicamente a sessão da Pergunta Diária para `dateKey`.
  DailyQuestionSessionModel currentDailyQuestionSession({
    required String viewerUid,
    String? partnerUid,
    DateTime? now,
    String? dateKey,
  }) {
    final key = _resolveDailyQuestionDateKey(now: now, dateKey: dateKey);
    final coupleId = _activeCoupleId ?? 'couple_preview_01';
    final cached = _dailyQuestionsByDateKey[key];
    // Descarta sessão local se foi inicializada antes do coupleId real carregar
    final existing =
        (cached != null && cached.coupleId == coupleId) ? cached : null;
    final allowIntimate = isIntimateQuestionUnlockedForCouple(
      viewerUid: viewerUid,
      partnerUid: partnerUid,
    );

    if (existing != null) {
      // Se a pergunta atual for `intima`, mas o consentimento mútuo não estiver ativo
      // e a pergunta ainda não tiver sido revelada, re-seleciona uma pergunta não-íntima.
      if (existing.category.isIntimate &&
          !allowIntimate &&
          !existing.isRevealedForCouple(
            viewerUid: viewerUid,
            partnerUid: partnerUid,
          )) {
        final safePrompt = DailyQuestionCatalog.selectForDay(
          coupleId: coupleId,
          dateKey: key,
          allowIntimate: false,
          skipCount: existing.skipCount,
          excludedIds: {...existing.skippedQuestionIds, existing.questionId},
        );
        final adjusted = existing.copyWith(
          questionId: safePrompt.id,
          category: safePrompt.category,
          questionText: safePrompt.questionText,
          intimateConsentByUid: Map<String, bool>.from(
            _intimateQuestionsConsentByUid,
          ),
        );
        _dailyQuestionsByDateKey[key] = adjusted;
        return adjusted;
      }
      return existing;
    }

    final prompt = DailyQuestionCatalog.selectForDay(
      coupleId: coupleId,
      dateKey: key,
      allowIntimate: allowIntimate,
      skipCount: 0,
    );
    final created = DailyQuestionSessionModel(
      dateKey: key,
      coupleId: coupleId,
      questionId: prompt.id,
      category: prompt.category,
      questionText: prompt.questionText,
      skipCount: 0,
      skippedQuestionIds: const <String>[],
      answers: const <String, DailyQuestionAnswer>{},
      intimateConsentByUid: Map<String, bool>.from(
        _intimateQuestionsConsentByUid,
      ),
      updatedBy: viewerUid,
      updatedAt: now ?? DateTime.now(),
    );
    _dailyQuestionsByDateKey[key] = created;
    return created;
  }

  /// Retorna a projeção segura para a UI ou OUR AI (com sigilo garantido antes de ambos responderem).
  DailyQuestionViewSnapshot currentDailyQuestionView({
    required String viewerUid,
    String? partnerUid,
    String viewerName = 'Você',
    String partnerName = 'Seu par',
    DateTime? now,
    String? dateKey,
  }) {
    final effectivePartner =
        DailyQuestionSessionModel.isValidPartnerUid(partnerUid, viewerUid)
            ? partnerUid
            : _partnerUid;
    final session = currentDailyQuestionSession(
      viewerUid: viewerUid,
      partnerUid: effectivePartner,
      now: now,
      dateKey: dateKey,
    );
    return session.buildSafeViewFor(
      viewerUid: viewerUid,
      partnerUid: effectivePartner,
      viewerName: viewerName,
      partnerName: partnerName,
      globalConsentOverride: _intimateQuestionsConsentByUid,
    );
  }

  /// Atualiza o consentimento individual para perguntas íntimas (`intima`).
  Future<void> setIntimateQuestionsConsent({
    required String actorUid,
    String? partnerUid,
    required bool allow,
    DateTime? now,
  }) async {
    final previousConsent = _intimateQuestionsConsentByUid[actorUid];
    final key = _resolveDailyQuestionDateKey(now: now);
    final previousSession = _dailyQuestionsByDateKey[key];

    _intimateQuestionsConsentByUid[actorUid] = allow;
    var session = currentDailyQuestionSession(
      viewerUid: actorUid,
      partnerUid: partnerUid,
      now: now,
      dateKey: key,
    );
    final nextConsents = Map<String, bool>.from(session.intimateConsentByUid)
      ..addAll(_intimateQuestionsConsentByUid)
      ..[actorUid] = allow;

    final allowIntimateNow = isIntimateQuestionUnlockedForCouple(
      viewerUid: actorUid,
      partnerUid: partnerUid,
    );

    final revokedActiveIntimate = !allowIntimateNow &&
        session.category.isIntimate &&
        !session.isRevealedForCouple(
          viewerUid: actorUid,
          partnerUid: partnerUid,
        );

    if (revokedActiveIntimate) {
      final safePrompt = DailyQuestionCatalog.selectForDay(
        coupleId: session.coupleId,
        dateKey: key,
        allowIntimate: false,
        skipCount: session.skipCount,
        excludedIds: {...session.skippedQuestionIds, session.questionId},
      );
      session = session.copyWith(
        questionId: safePrompt.id,
        category: safePrompt.category,
        questionText: safePrompt.questionText,
        answers: const <String, DailyQuestionAnswer>{},
        intimateConsentByUid: nextConsents,
        updatedBy: actorUid,
        updatedAt: now ?? DateTime.now(),
      );
    } else {
      session = session.copyWith(
        intimateConsentByUid: nextConsents,
        updatedBy: actorUid,
        updatedAt: now ?? DateTime.now(),
      );
    }

    _dailyQuestionsByDateKey[key] = session;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.upsertDailyQuestionConsent(
          coupleId: _activeCoupleId!,
          session: session,
          actorUid: actorUid,
          allow: allow,
        );
      } catch (e) {
        if (previousConsent == null) {
          _intimateQuestionsConsentByUid.remove(actorUid);
        } else {
          _intimateQuestionsConsentByUid[actorUid] = previousConsent;
        }
        if (previousSession == null) {
          _dailyQuestionsByDateKey.remove(key);
        } else {
          _dailyQuestionsByDateKey[key] = previousSession;
        }
        notifyListeners();
        rethrow;
      }
    }
  }

  /// Registra ou atualiza a resposta do integrante para a Pergunta Diária.
  Future<DailyQuestionSessionModel> submitDailyQuestionAnswer({
    required String actorUid,
    required String actorName,
    String? partnerUid,
    required String answerText,
    DateTime? now,
    String? dateKey,
  }) async {
    final trimmed = answerText.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Escreva uma resposta antes de enviar.');
    }

    final timestamp = now ?? DateTime.now();
    final key = _resolveDailyQuestionDateKey(now: timestamp, dateKey: dateKey);
    final previousSession = _dailyQuestionsByDateKey[key];
    final current = currentDailyQuestionSession(
      viewerUid: actorUid,
      partnerUid: partnerUid,
      now: timestamp,
      dateKey: key,
    );

    final answer = DailyQuestionAnswer(
      uid: actorUid,
      authorName: actorName.trim().isEmpty ? 'Integrante' : actorName.trim(),
      answerText: trimmed,
      answeredAt: timestamp,
    );
    final nextAnswers = Map<String, DailyQuestionAnswer>.from(current.answers)
      ..[actorUid] = answer;

    final nextConsents = Map<String, bool>.from(current.intimateConsentByUid)
      ..addAll(_intimateQuestionsConsentByUid);

    var updated = current.copyWith(
      answers: nextAnswers,
      intimateConsentByUid: nextConsents,
      updatedBy: actorUid,
      updatedAt: timestamp,
    );
    var awardedNow = false;
    if (!updated.pointsAwarded &&
        updated.isRevealedForCouple(
          viewerUid: actorUid,
          partnerUid: partnerUid,
        )) {
      updated = updated.copyWith(pointsAwarded: true);
      awardedNow = true;
      _syncPoints += 25;
      _availableSyncPoints += 25;
    }

    _dailyQuestionsByDateKey[key] = updated;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.upsertDailyQuestionAnswer(
          coupleId: _activeCoupleId!,
          session: updated,
          actorUid: actorUid,
          answer: answer,
          actorConsent: _intimateQuestionsConsentByUid[actorUid],
        );
        if (awardedNow) {
          await _repository.saveCouplePoints(
            coupleId: _activeCoupleId!,
            syncPoints: _syncPoints,
            availableSyncPoints: _availableSyncPoints,
          );
        }
      } catch (e) {
        if (previousSession == null) {
          _dailyQuestionsByDateKey.remove(key);
        } else {
          _dailyQuestionsByDateKey[key] = previousSession;
        }
        notifyListeners();
        rethrow;
      }
    }
    onDailyQuestionAnswered?.call(
      updated,
      actorUid,
      answer.authorName,
    );
    return updated;
  }

  /// Pula a pergunta do dia (limite de `DailyQuestionCatalog.maxSkipsPerDay` = 2 pulos por dia).
  Future<DailyQuestionSessionModel> skipDailyQuestion({
    required String actorUid,
    String? partnerUid,
    DailyQuestionCategory? preferredCategory,
    DateTime? now,
    String? dateKey,
  }) async {
    final timestamp = now ?? DateTime.now();
    final key = _resolveDailyQuestionDateKey(now: timestamp, dateKey: dateKey);
    final previousSession = _dailyQuestionsByDateKey[key];
    final current = currentDailyQuestionSession(
      viewerUid: actorUid,
      partnerUid: partnerUid,
      now: timestamp,
      dateKey: key,
    );

    if (current.isRevealedForCouple(
      viewerUid: actorUid,
      partnerUid: partnerUid,
    )) {
      throw StateError(
        'A pergunta de hoje já foi respondida e revelada pelos dois.',
      );
    }

    if (current.skipCount >= DailyQuestionCatalog.maxSkipsPerDay) {
      throw StateError(
        'Limite de ${DailyQuestionCatalog.maxSkipsPerDay} trocas de pergunta por dia atingido.',
      );
    }

    final allowIntimate = isIntimateQuestionUnlockedForCouple(
      viewerUid: actorUid,
      partnerUid: partnerUid,
    );
    if (preferredCategory != null &&
        preferredCategory.isIntimate &&
        !allowIntimate) {
      throw StateError(
        'Perguntas íntimas exigem consentimento mútuo dos dois parceiros.',
      );
    }

    final nextSkipCount = current.skipCount + 1;
    final nextSkippedIds = <String>{
      ...current.skippedQuestionIds,
      current.questionId,
    }.toList(growable: false);

    final nextPrompt = DailyQuestionCatalog.selectForDay(
      coupleId: current.coupleId,
      dateKey: key,
      allowIntimate: allowIntimate,
      skipCount: nextSkipCount,
      excludedIds: nextSkippedIds.toSet(),
      preferredCategory: preferredCategory,
    );

    final nextConsents = Map<String, bool>.from(current.intimateConsentByUid)
      ..addAll(_intimateQuestionsConsentByUid);

    final updated = current.copyWith(
      questionId: nextPrompt.id,
      category: nextPrompt.category,
      questionText: nextPrompt.questionText,
      skipCount: nextSkipCount,
      skippedQuestionIds: nextSkippedIds,
      answers: const <String, DailyQuestionAnswer>{},
      intimateConsentByUid: nextConsents,
      updatedBy: actorUid,
      updatedAt: timestamp,
    );

    _dailyQuestionsByDateKey[key] = updated;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.skipDailyQuestionSession(
          coupleId: _activeCoupleId!,
          skippedSession: updated,
          actorUid: actorUid,
          actorConsent: _intimateQuestionsConsentByUid[actorUid],
        );
      } catch (e) {
        if (previousSession == null) {
          _dailyQuestionsByDateKey.remove(key);
        } else {
          _dailyQuestionsByDateKey[key] = previousSession;
        }
        notifyListeners();
        rethrow;
      }
    }
    return updated;
  }

  /// Lista o histórico de Perguntas Diárias (ordenadas da mais recente para a mais antiga),
  /// sempre usando `buildSafeViewFor` para garantir sigilo de dias não revelados.
  List<DailyQuestionViewSnapshot> dailyQuestionHistoryFor({
    required String viewerUid,
    String? partnerUid,
    String viewerName = 'Você',
    String partnerName = 'Seu par',
  }) {
    final sessions = _dailyQuestionsByDateKey.values
        .where((s) => s.answers.isNotEmpty)
        .toList()
      ..sort((a, b) => b.dateKey.compareTo(a.dateKey));

    return sessions
        .map(
          (s) => s.buildSafeViewFor(
            viewerUid: viewerUid,
            partnerUid: partnerUid ?? _partnerUid,
            viewerName: viewerName,
            partnerName: partnerName,
            globalConsentOverride: _intimateQuestionsConsentByUid,
          ),
        )
        .toList(growable: false);
  }

  // =========================================================================
  // 10. HUMOR / "VIBE" DO DIA + MARCOS AUTOMÁTICOS & SUGESTÕES DA WISHLIST
  // =========================================================================

  /// Retorna o Humor / Vibe do Dia atual do integrante [memberUid], ou `null` se não definido.
  DailyVibeModel? dailyVibeFor(String memberUid) =>
      _dailyVibesByUid[memberUid];

  /// Atualiza o Humor / Vibe do Dia do próprio integrante (`actorUid`).
  ///
  /// SEGURANÇA: Bloqueia qualquer tentativa de gravar em nome de outro UID.
  Future<DailyVibeModel> updateMyDailyVibe({
    required String actorUid,
    required DailyMoodOption mood,
    String note = '',
    DateTime? now,
  }) async {
    final trimmedUid = actorUid.trim();
    if (trimmedUid.isEmpty) {
      throw ArgumentError('actorUid obrigatório para atualizar o humor do dia.');
    }
    if (_activeUserUid != null &&
        _activeUserUid!.isNotEmpty &&
        _activeUserUid != trimmedUid) {
      throw StateError('Você só pode atualizar o seu próprio humor do dia.');
    }

    final timestamp = now ?? DateTime.now();
    final previous = _dailyVibesByUid[trimmedUid];
    final model = DailyVibeModel(
      memberUid: trimmedUid,
      moodKey: mood.moodKey,
      emoji: mood.emoji,
      label: mood.label,
      note: DailyVibeModel.clampNote(note),
      updatedAt: timestamp,
    );

    _dailyVibesByUid[trimmedUid] = model;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.saveDailyVibe(
          coupleId: _activeCoupleId!,
          vibe: model,
        );
      } catch (e) {
        if (previous == null) {
          _dailyVibesByUid.remove(trimmedUid);
        } else {
          _dailyVibesByUid[trimmedUid] = previous;
        }
        notifyListeners();
        rethrow;
      }
    }
    return model;
  }

  /// Registra opcionalmente a data civil de nascimento (`YYYY-MM-DD`) de um integrante
  /// para cálculo automático de contagem regressiva de aniversário.
  void setMemberBirthDate({
    required String memberUid,
    required String? birthDateIso,
  }) {
    final parsed = CivilDateUtils.parseIso(birthDateIso);
    if (parsed == null) {
      if (_memberBirthDatesByUid.remove(memberUid) != null) {
        notifyListeners();
      }
      return;
    }
    final normalized = CivilDateUtils.formatIso(parsed);
    if (_memberBirthDatesByUid[memberUid] == normalized) return;
    _memberBirthDatesByUid[memberUid] = normalized;
    notifyListeners();
  }

  String? memberBirthDateFor(String memberUid) =>
      _memberBirthDatesByUid[memberUid];

  /// Calcula automaticamente os próximos marcos do casal e aniversários ordenados por proximidade:
  /// - Próximo múltiplo de 100 dias juntos (100, 200, 300, 400, 500...)
  /// - Próximo aniversário anual de namoro
  /// - Aniversários individuais (cadastrados nos perfis ou na coleção `special_dates`)
  List<UpcomingCoupleMilestone> upcomingAutomaticMilestones({
    required String viewerUid,
    String? partnerUid,
    String? viewerName,
    String? partnerName,
    String? viewerBirthDateIso,
    String? partnerBirthDateIso,
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final todayCivil = DateTime(today.year, today.month, today.day);
    final items = <UpcomingCoupleMilestone>[];

    // 1. Marcos a partir da data de início do relacionamento (múltiplo de 100 dias + aniversário anual)
    final start = CivilDateUtils.parseIso(_relationshipStartDateIso);
    if (start != null) {
      final elapsed = CivilDateUtils.daysBetween(start, todayCivil);
      final daysTogether = elapsed < 0 ? 0 : elapsed;
      final nextHundredDays = ((daysTogether ~/ 100) + 1) * 100;
      final hundredUtc = DateTime.utc(start.year, start.month, start.day)
          .add(Duration(days: nextHundredDays));
      final hundredCivil =
          DateTime(hundredUtc.year, hundredUtc.month, hundredUtc.day);
      final daysToHundred =
          CivilDateUtils.daysBetween(todayCivil, hundredCivil);

      items.add(
        UpcomingCoupleMilestone(
          kind: UpcomingCoupleMilestoneKind.roundDays,
          title: '$nextHundredDays dias juntos',
          targetDate: hundredCivil,
          daysUntil: daysToHundred,
        ),
      );

      var nextAnnivYear = todayCivil.year;
      var nextAnniv = CivilDateUtils.safeDateForYear(
        nextAnnivYear,
        start.month,
        start.day,
      );
      if (CivilDateUtils.daysBetween(todayCivil, nextAnniv) < 0) {
        nextAnnivYear += 1;
        nextAnniv = CivilDateUtils.safeDateForYear(
          nextAnnivYear,
          start.month,
          start.day,
        );
      }
      final annivYears = nextAnnivYear - start.year;
      if (annivYears > 0) {
        final daysToAnniv = CivilDateUtils.daysBetween(todayCivil, nextAnniv);
        items.add(
          UpcomingCoupleMilestone(
            kind: UpcomingCoupleMilestoneKind.relationshipAnniversary,
            title: annivYears == 1
                ? '1 ano de namoro'
                : '$annivYears anos de namoro',
            targetDate: nextAnniv,
            daysUntil: daysToAnniv,
          ),
        );
      }
    }

    // 2. Aniversários individuais cadastrados nos perfis
    void addProfileBirthday(String? birthIso, String labelName) {
      final birth = CivilDateUtils.parseIso(birthIso);
      if (birth == null) return;
      var targetYear = todayCivil.year;
      var nextBday = CivilDateUtils.safeDateForYear(
        targetYear,
        birth.month,
        birth.day,
      );
      if (CivilDateUtils.daysBetween(todayCivil, nextBday) < 0) {
        targetYear += 1;
        nextBday = CivilDateUtils.safeDateForYear(
          targetYear,
          birth.month,
          birth.day,
        );
      }
      final daysUntil = CivilDateUtils.daysBetween(todayCivil, nextBday);
      final title = 'Aniversário de $labelName';
      final alreadyListed = items.any(
        (m) =>
            m.kind == UpcomingCoupleMilestoneKind.partnerBirthday &&
            m.targetDate == nextBday &&
            m.title.toLowerCase() == title.toLowerCase(),
      );
      if (!alreadyListed) {
        items.add(
          UpcomingCoupleMilestone(
            kind: UpcomingCoupleMilestoneKind.partnerBirthday,
            title: title,
            targetDate: nextBday,
            daysUntil: daysUntil,
          ),
        );
      }
    }

    final effectivePartnerUid = partnerUid ?? _partnerUid;
    addProfileBirthday(
      partnerBirthDateIso ??
          (effectivePartnerUid != null
              ? _memberBirthDatesByUid[effectivePartnerUid]
              : null),
      (partnerName != null && partnerName.trim().isNotEmpty)
          ? partnerName.trim()
          : 'seu par',
    );
    addProfileBirthday(
      viewerBirthDateIso ?? _memberBirthDatesByUid[viewerUid],
      (viewerName != null && viewerName.trim().isNotEmpty)
          ? viewerName.trim()
          : 'você',
    );

    // 3. Datas especiais e aniversários cadastrados em special_dates
    for (final sd in visibleSpecialDatesFor(viewerUid)) {
      if (sd.category == SpecialDateCategory.relationshipStart) continue;
      final occ = sd.nextOccurrence(now: todayCivil);
      if (occ == null) continue;
      final daysUntil = CivilDateUtils.daysBetween(todayCivil, occ);
      if (daysUntil < 0) continue;
      final kind = sd.category == SpecialDateCategory.birthday
          ? UpcomingCoupleMilestoneKind.partnerBirthday
          : UpcomingCoupleMilestoneKind.specialDate;
      final duplicate = items.any(
        (m) =>
            m.targetDate == occ &&
            m.title.toLowerCase() == sd.title.trim().toLowerCase(),
      );
      if (!duplicate) {
        items.add(
          UpcomingCoupleMilestone(
            kind: kind,
            title: sd.title,
            targetDate: occ,
            daysUntil: daysUntil,
          ),
        );
      }
    }

    items.sort((a, b) => a.daysUntil.compareTo(b.daysUntil));
    return List.unmodifiable(items);
  }

  /// Retorna sugestões seguras de presente da Wishlist do parceiro:
  /// - Filtra estritamente `item.ownerUid == partnerUid && !item.isReserved`.
  /// - NUNCA inclui desejos já reservados (`isReserved == true`), preservando 100% o sigilo da Reserva Secreta.
  List<WishlistItemModel> unreservedPartnerWishlistSuggestions({
    required String viewerUid,
    String? partnerUid,
  }) {
    final effectivePartnerUid = partnerUid ?? _partnerUid;
    final filtered = _wishlistItems.where((item) {
      if (item.isReserved) return false;
      if (effectivePartnerUid != null && effectivePartnerUid.isNotEmpty) {
        return item.ownerUid == effectivePartnerUid;
      }
      return item.ownerUid != viewerUid;
    }).toList();

    // Prioriza desejos de alta prioridade primeiro
    int priorityRank(WishlistPriority p) => switch (p) {
          WishlistPriority.high => 0,
          WishlistPriority.medium => 1,
          WishlistPriority.low => 2,
        };
    filtered.sort((a, b) {
      final cmp = priorityRank(a.priority).compareTo(priorityRank(b.priority));
      if (cmp != 0) return cmp;
      return b.updatedAt.compareTo(a.updatedAt);
    });

    return List.unmodifiable(filtered);
  }

  // =========================================================================
  // 11. CARTINHAS "ABRA QUANDO..." & CÁPSULA DO TEMPO DO CASAL
  // =========================================================================

  List<OpenWhenLetterModel> get openWhenLetters =>
      List.unmodifiable(_openWhenLetters);

  List<OpenWhenLetterModel> openWhenLettersFor(String viewerUid) =>
      List.unmodifiable(_openWhenLetters);

  List<OpenWhenLetterModel> receivedUnopenedLettersFor(String viewerUid) =>
      _openWhenLetters
          .where((l) => l.recipientUid == viewerUid && !l.isOpened)
          .toList(growable: false);

  Future<OpenWhenLetterModel> saveOpenWhenLetter({
    String? existingId,
    required OpenWhenTrigger trigger,
    String customTitle = '',
    required String message,
    String? photoBase64,
    bool clearPhotoBase64 = false,
    String? stampId,
    bool clearStamp = false,
    required String senderUid,
    required String senderName,
    required String recipientUid,
  }) async {
    final trimmedMessage = message.trim();
    if (trimmedMessage.isEmpty) {
      throw ArgumentError('Escreva uma mensagem para a cartinha.');
    }
    if (trigger == OpenWhenTrigger.custom && customTitle.trim().isEmpty) {
      throw ArgumentError('Informe um título para o gatilho personalizado.');
    }
    final now = DateTime.now();
    final id = existingId ?? 'letter_${now.microsecondsSinceEpoch}';
    final coupleId = (_activeCoupleId != null && _activeCoupleId!.isNotEmpty)
        ? _activeCoupleId!
        : 'couple_preview_01';
    final existingIdx = _openWhenLetters.indexWhere((l) => l.id == id);

    final safePhoto = (photoBase64 != null &&
            photoBase64.isNotEmpty &&
            photoBase64.length <= ImageSyncCodec.maxFirestoreBase64Length)
        ? photoBase64
        : null;

    final previous = List<OpenWhenLetterModel>.from(_openWhenLetters);
    final OpenWhenLetterModel model;
    if (existingIdx >= 0) {
      final prev = _openWhenLetters[existingIdx];
      if (prev.senderUid != senderUid) {
        throw StateError('Apenas quem escreveu pode editar esta cartinha.');
      }
      model = prev.copyWith(
        trigger: trigger,
        customTitle: customTitle.trim(),
        message: trimmedMessage,
        photoBase64: safePhoto,
        clearPhotoBase64: clearPhotoBase64,
        stampId: stampId,
        clearStamp: clearStamp,
        updatedAt: now,
      );
      _openWhenLetters = List<OpenWhenLetterModel>.from(_openWhenLetters)
        ..[existingIdx] = model;
    } else {
      model = OpenWhenLetterModel(
        id: id,
        coupleId: coupleId,
        trigger: trigger,
        customTitle: customTitle.trim(),
        message: trimmedMessage,
        photoBase64: clearPhotoBase64 ? null : safePhoto,
        stampId: clearStamp ? null : stampId,
        senderUid: senderUid,
        senderName:
            senderName.trim().isEmpty ? 'Integrante' : senderName.trim(),
        recipientUid: recipientUid,
        isOpened: false,
        openedAt: null,
        createdAt: now,
        updatedAt: now,
      );
      _openWhenLetters = [model, ..._openWhenLetters];
    }
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.saveOpenWhenLetter(
          coupleId: _activeCoupleId!,
          letter: model,
        );
      } catch (e) {
        _openWhenLetters = previous;
        notifyListeners();
        rethrow;
      }
    }
    return model;
  }

  /// Abre uma cartinha destinada a [actorUid] marcando `isOpened = true` e `openedAt`.
  Future<OpenWhenLetterModel> openOpenWhenLetter({
    required String letterId,
    required String actorUid,
    DateTime? now,
  }) async {
    final idx = _openWhenLetters.indexWhere((l) => l.id == letterId);
    if (idx < 0) {
      throw StateError('Cartinha não encontrada.');
    }
    final prev = _openWhenLetters[idx];
    if (prev.senderUid == actorUid && prev.recipientUid != actorUid) {
      throw StateError(
        'Apenas o destinatário pode abrir o envelope desta cartinha.',
      );
    }
    if (prev.isOpened) return prev;

    final ts = now ?? DateTime.now();
    final updated = prev.copyWith(
      isOpened: true,
      openedAt: ts,
      updatedAt: ts,
    );
    final previous = List<OpenWhenLetterModel>.from(_openWhenLetters);
    _openWhenLetters = List<OpenWhenLetterModel>.from(_openWhenLetters)
      ..[idx] = updated;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.saveOpenWhenLetter(
          coupleId: _activeCoupleId!,
          letter: updated,
        );
      } catch (e) {
        _openWhenLetters = previous;
        notifyListeners();
        rethrow;
      }
    }
    return updated;
  }

  Future<void> deleteOpenWhenLetter({
    required String letterId,
    required String actorUid,
  }) async {
    final idx = _openWhenLetters.indexWhere((l) => l.id == letterId);
    if (idx < 0) return;
    final prev = _openWhenLetters[idx];
    if (prev.senderUid != actorUid) {
      throw StateError('Apenas o remetente pode excluir esta cartinha.');
    }
    final previous = List<OpenWhenLetterModel>.from(_openWhenLetters);
    _openWhenLetters = List<OpenWhenLetterModel>.from(_openWhenLetters)
      ..removeAt(idx);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.deleteOpenWhenLetter(
          coupleId: _activeCoupleId!,
          letterId: letterId,
        );
      } catch (e) {
        _openWhenLetters = previous;
        notifyListeners();
        rethrow;
      }
    }
  }

  List<TimeCapsuleModel> get timeCapsules => List.unmodifiable(_timeCapsules);

  Future<TimeCapsuleModel> saveTimeCapsule({
    String? existingId,
    required String title,
    required String message,
    String? photoBase64,
    bool clearPhotoBase64 = false,
    bool isJoint = true,
    required DateTime unlockDate,
    required String authorUid,
    required String authorName,
  }) async {
    final trimmedTitle = title.trim();
    final trimmedMsg = message.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('O título da cápsula é obrigatório.');
    }
    if (trimmedMsg.isEmpty) {
      throw ArgumentError('Escreva uma mensagem para guardar na cápsula.');
    }
    final now = DateTime.now();
    final id = existingId ?? 'capsule_${now.microsecondsSinceEpoch}';
    final coupleId = (_activeCoupleId != null && _activeCoupleId!.isNotEmpty)
        ? _activeCoupleId!
        : 'couple_preview_01';
    final existingIdx = _timeCapsules.indexWhere((c) => c.id == id);

    final safePhoto = (photoBase64 != null &&
            photoBase64.isNotEmpty &&
            photoBase64.length <= ImageSyncCodec.maxFirestoreBase64Length)
        ? photoBase64
        : null;

    final previous = List<TimeCapsuleModel>.from(_timeCapsules);
    final TimeCapsuleModel model;
    if (existingIdx >= 0) {
      final prev = _timeCapsules[existingIdx];
      model = prev.copyWith(
        title: trimmedTitle,
        message: trimmedMsg,
        photoBase64: safePhoto,
        clearPhotoBase64: clearPhotoBase64,
        isJoint: isJoint,
        unlockDateIso: CivilDateUtils.formatIso(unlockDate),
        updatedAt: now,
      );
      _timeCapsules = List<TimeCapsuleModel>.from(_timeCapsules)
        ..[existingIdx] = model;
    } else {
      model = TimeCapsuleModel(
        id: id,
        coupleId: coupleId,
        title: trimmedTitle,
        message: trimmedMsg,
        photoBase64: clearPhotoBase64 ? null : safePhoto,
        isJoint: isJoint,
        authorUid: authorUid,
        authorName:
            authorName.trim().isEmpty ? 'Casal' : authorName.trim(),
        unlockDateIso: CivilDateUtils.formatIso(unlockDate),
        isUnlocked: false,
        unlockedAt: null,
        unlockedByUid: null,
        createdAt: now,
        updatedAt: now,
      );
      _timeCapsules = [model, ..._timeCapsules]
        ..sort((a, b) => a.unlockDateIso.compareTo(b.unlockDateIso));
    }
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.saveTimeCapsule(
          coupleId: _activeCoupleId!,
          capsule: model,
        );
      } catch (e) {
        _timeCapsules = previous;
        notifyListeners();
        rethrow;
      }
    }
    return model;
  }

  /// Destranca uma Cápsula do Tempo somente se `hoje >= unlockDateIso`.
  Future<TimeCapsuleModel> unlockTimeCapsule({
    required String capsuleId,
    required String actorUid,
    DateTime? now,
  }) async {
    final idx = _timeCapsules.indexWhere((c) => c.id == capsuleId);
    if (idx < 0) {
      throw StateError('Cápsula do tempo não encontrada.');
    }
    final prev = _timeCapsules[idx];
    final refNow = now ?? DateTime.now();
    if (!prev.isReadyToUnlock(now: refNow)) {
      final remaining = prev.daysUntilUnlock(now: refNow);
      throw StateError(
        'Esta cápsula ainda está selada. Faltam $remaining dia(s) para abrir.',
      );
    }
    if (prev.isUnlocked) return prev;

    final updated = prev.copyWith(
      isUnlocked: true,
      unlockedAt: refNow,
      unlockedByUid: actorUid,
      updatedAt: refNow,
    );
    final previous = List<TimeCapsuleModel>.from(_timeCapsules);
    _timeCapsules = List<TimeCapsuleModel>.from(_timeCapsules)..[idx] = updated;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.saveTimeCapsule(
          coupleId: _activeCoupleId!,
          capsule: updated,
        );
      } catch (e) {
        _timeCapsules = previous;
        notifyListeners();
        rethrow;
      }
    }
    return updated;
  }

  Future<void> deleteTimeCapsule({
    required String capsuleId,
    required String actorUid,
  }) async {
    final idx = _timeCapsules.indexWhere((c) => c.id == capsuleId);
    if (idx < 0) return;
    final previous = List<TimeCapsuleModel>.from(_timeCapsules);
    _timeCapsules = List<TimeCapsuleModel>.from(_timeCapsules)..removeAt(idx);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repository.deleteTimeCapsule(
          coupleId: _activeCoupleId!,
          capsuleId: capsuleId,
        );
      } catch (e) {
        _timeCapsules = previous;
        notifyListeners();
        rethrow;
      }
    }
  }

  @override
  void dispose() {
    _cancelStreams();
    super.dispose();
  }
}
