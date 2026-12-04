import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';
import '../../../../core/services/linux_firestore_rest_client.dart';
import '../../../../core/utils/platform_runtime.dart';
import '../models/couple_tree_model.dart';
import '../models/daily_question_model.dart';
import '../models/daily_vibe_model.dart';
import '../models/flash_challenge_model.dart';
import '../models/home_layout_config_model.dart';
import '../models/open_when_letter_model.dart';
import '../models/partner_guide_model.dart';
import '../models/pulse_touch_model.dart';
import '../models/routine_status_model.dart';
import '../models/soundtrack_track_model.dart';
import '../models/special_date_model.dart';
import '../models/time_capsule_model.dart';

/// Repositório Firestore da Etapa 2 (Contador de Dias Juntos, Marcos/Datas Especiais,
/// Home Modular e Guia do Parceiro). Compatível com Firebase Spark e cache offline.
class CoupleExperienceRepository {
  CoupleExperienceRepository({this.firestore});

  final FirebaseFirestore? firestore;

  FirebaseFirestore get _db => firestore ?? FirebaseFirestore.instance;

  /// Atualiza a data civil de início do relacionamento (`YYYY-MM-DD` ou `null`)
  /// diretamente em `/couples/{coupleId}` sem gerar leituras extras.
  Future<void> updateRelationshipStartDate({
    required String coupleId,
    required String? startDateIso,
    required String actorUid,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId',
        {
          'relationshipStartDate': startDateIso,
          'updatedBy': actorUid,
          'updatedAt': DateTime.now(),
        },
        updateMaskFields: const ['relationshipStartDate', 'updatedBy', 'updatedAt'],
      );
      return;
    }
    try {
      await _db.collection('couples').doc(coupleId).update({
        'relationshipStartDate': startDateIso,
        'updatedBy': actorUid,
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw StateError(
          'Permissão negada no Firestore ao salvar a data de início do relacionamento. '
          'Verifique se sua conta pertence ao casal e se as regras atualizadas do Firestore estão publicadas.',
        );
      }
      if (e.code == 'unavailable' || e.code == 'network-request-failed') {
        throw StateError(
          'Sem conexão com o servidor para salvar a data agora. Verifique sua internet e tente novamente.',
        );
      }
      throw StateError(
        'Não foi possível salvar a data de início do relacionamento (${e.code}). Tente novamente.',
      );
    }
  }

  // =========================================================================
  // MARCOS E DATAS ESPECIAIS (/couples/{coupleId}/special_dates)
  // =========================================================================

  Stream<List<SpecialDateModel>> watchSpecialDates({
    required String coupleId,
    required String currentUid,
  }) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/special_dates')
          .map((docs) {
        final list = docs
            .map((d) => SpecialDateModel.fromFirestore('${d['id'] ?? ''}', d))
            .where((s) =>
                s.audit.visibility != VisibilityScope.privateScope ||
                s.audit.ownerUid == currentUid)
            .toList()
          ..sort((a, b) => a.daysUntilNext().compareTo(b.daysUntilNext()));
        return list;
      });
    }
    final sharedStream = _db
        .collection('couples')
        .doc(coupleId)
        .collection('special_dates')
        .where('visibility', isEqualTo: 'shared')
        .snapshots();

    final privateStream = _db
        .collection('couples')
        .doc(coupleId)
        .collection('special_dates')
        .where('visibility', isEqualTo: 'private')
        .where('ownerUid', isEqualTo: currentUid)
        .snapshots();

    // Combina snapshots sem depender de RxDart
    return Stream<List<SpecialDateModel>>.multi((controller) {
      List<SpecialDateModel> latestShared = const [];
      List<SpecialDateModel> latestPrivate = const [];

      void emit() {
        final byId = <String, SpecialDateModel>{};
        for (final item in latestShared) {
          byId[item.id] = item;
        }
        for (final item in latestPrivate) {
          byId[item.id] = item;
        }
        final merged = byId.values.toList()
          ..sort((a, b) => a.daysUntilNext().compareTo(b.daysUntilNext()));
        if (!controller.isClosed) controller.add(merged);
      }

      final sub1 = sharedStream.listen(
        (snap) {
          latestShared = snap.docs
              .map((d) => SpecialDateModel.fromFirestore(d.id, d.data()))
              .toList(growable: false);
          emit();
        },
        onError: (Object e, StackTrace st) {
          if (!controller.isClosed) controller.addError(e, st);
        },
      );

      final sub2 = privateStream.listen(
        (snap) {
          latestPrivate = snap.docs
              .map((d) => SpecialDateModel.fromFirestore(d.id, d.data()))
              .toList(growable: false);
          emit();
        },
        onError: (Object e, StackTrace st) {
          if (!controller.isClosed) controller.addError(e, st);
        },
      );

      controller.onCancel = () async {
        await sub1.cancel();
        await sub2.cancel();
      };
    });
  }

  Future<void> saveSpecialDate({
    required String coupleId,
    required SpecialDateModel specialDate,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/special_dates/${specialDate.id}',
        specialDate.toFirestoreMap(coupleId: coupleId),
      );
      return;
    }
    try {
      await _db
          .collection('couples')
          .doc(coupleId)
          .collection('special_dates')
          .doc(specialDate.id)
          .set(
            specialDate.toFirestoreMap(coupleId: coupleId),
            SetOptions(merge: true),
          );
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(e, 'salvar a data especial');
    }
  }

  Future<void> deleteSpecialDate({
    required String coupleId,
    required String dateId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/special_dates/$dateId',
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('special_dates')
        .doc(dateId)
        .delete();
  }

  // =========================================================================
  // GUIA DO PARCEIRO — COMPARTILHADO (/couples/{coupleId}/partner_guides/{uid})
  // =========================================================================

  Stream<PartnerSharedGuideModel?> watchPartnerSharedGuide({
    required String coupleId,
    required String ownerUid,
  }) {
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('partner_guides')
        .doc(ownerUid)
        .snapshots()
        .map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return PartnerSharedGuideModel.fromFirestore(doc.id, doc.data()!);
    });
  }

  Future<void> savePartnerSharedGuide({
    required String coupleId,
    required PartnerSharedGuideModel guide,
  }) async {
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('partner_guides')
        .doc(guide.ownerUid)
        .set(guide.toFirestoreMap(), SetOptions(merge: false));
  }

  // =========================================================================
  // GUIA DO PARCEIRO — NOTAS PRIVADAS (/users/{uid}/preferences/partner_guide_private)
  // =========================================================================

  Stream<PartnerPrivateGuideNotesModel> watchPartnerPrivateNotes(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('preferences')
        .doc('partner_guide_private')
        .snapshots()
        .map((doc) => PartnerPrivateGuideNotesModel.fromFirestore(
              uid,
              doc.data(),
            ));
  }

  Future<void> savePartnerPrivateNotes(
    PartnerPrivateGuideNotesModel notes,
  ) async {
    await _db
        .collection('users')
        .doc(notes.ownerUid)
        .collection('preferences')
        .doc('partner_guide_private')
        .set(notes.toFirestoreMap(), SetOptions(merge: false));
  }

  // =========================================================================
  // HOME MODULAR (/users/{uid}/preferences/home_layout)
  // =========================================================================

  Stream<HomeLayoutConfig> watchHomeLayout(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('preferences')
        .doc('home_layout')
        .snapshots()
        .map((doc) => HomeLayoutConfig.fromFirestore(doc.data()));
  }

  Future<void> saveHomeLayout({
    required String uid,
    required HomeLayoutConfig config,
  }) async {
    await _db
        .collection('users')
        .doc(uid)
        .collection('preferences')
        .doc('home_layout')
        .set(config.toFirestoreMap(), SetOptions(merge: false));
  }

  // =========================================================================
  // PERGUNTA DIÁRIA DO CASAL (/couples/{coupleId}/daily_questions/{dateKey})
  // =========================================================================

  Stream<List<DailyQuestionSessionModel>> watchDailyQuestions(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/daily_questions')
          .map((docs) {
        final list = docs
            .map((d) => DailyQuestionSessionModel.fromFirestore('${d['id'] ?? ''}', d))
            .toList()
          ..sort((a, b) => b.dateKey.compareTo(a.dateKey));
        return list;
      });
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('daily_questions')
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => DailyQuestionSessionModel.fromFirestore(d.id, d.data()))
          .toList();
      list.sort((a, b) => b.dateKey.compareTo(a.dateKey));
      return list;
    });
  }

  /// Grava de forma direcionada (com `SetOptions(merge: true)`) apenas a resposta do
  /// próprio integrante (`answers.<actorUid>`), evitando sobrescrever a resposta do par.
  Future<void> upsertDailyQuestionAnswer({
    required String coupleId,
    required DailyQuestionSessionModel session,
    required String actorUid,
    required DailyQuestionAnswer answer,
    bool? actorConsent,
  }) async {
    if (isLinuxDesktopRuntime) {
      final path = 'couples/$coupleId/daily_questions/${session.dateKey}';
      final existing = await LinuxFirestoreRestClient.instance.getDocument(path);
      final mergedAnswers = Map<String, dynamic>.from(
        (existing?['answers'] as Map?) ?? const {},
      );
      mergedAnswers[actorUid] = answer.toFirestoreMap();
      final mergedConsents = Map<String, dynamic>.from(
        (existing?['intimateConsentByUid'] as Map?) ?? const {},
      );
      if (actorConsent != null) mergedConsents[actorUid] = actorConsent;
      await LinuxFirestoreRestClient.instance.setDocument(path, {
        'dateKey': session.dateKey,
        'coupleId': coupleId,
        'questionId': session.questionId,
        'category': session.category.firestoreValue,
        'questionText': session.questionText.trim(),
        'skipCount': session.skipCount,
        'skippedQuestionIds': session.skippedQuestionIds,
        'answers': mergedAnswers,
        if (mergedConsents.isNotEmpty) 'intimateConsentByUid': mergedConsents,
        'pointsAwarded': session.pointsAwarded,
        'updatedBy': actorUid,
        'updatedAt': session.updatedAt,
      });
      return;
    }
    try {
      await _db
          .collection('couples')
          .doc(coupleId)
          .collection('daily_questions')
          .doc(session.dateKey)
          .set(
        {
          'dateKey': session.dateKey,
          'coupleId': coupleId,
          'questionId': session.questionId,
          'category': session.category.firestoreValue,
          'questionText': session.questionText.trim(),
          'skipCount': session.skipCount,
          'skippedQuestionIds': session.skippedQuestionIds,
          'answers': {
            actorUid: answer.toFirestoreMap(),
          },
          if (actorConsent != null)
            'intimateConsentByUid': {
              actorUid: actorConsent,
            },
          'pointsAwarded': session.pointsAwarded,
          'updatedBy': actorUid,
          'updatedAt': Timestamp.fromDate(session.updatedAt),
        },
        SetOptions(merge: true),
      );
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(e, 'salvar sua resposta na Pergunta Diária');
    }
  }

  /// Atualiza apenas o consentimento de perguntas íntimas do próprio usuário (`intimateConsentByUid.<actorUid>`).
  Future<void> upsertDailyQuestionConsent({
    required String coupleId,
    required DailyQuestionSessionModel session,
    required String actorUid,
    required bool allow,
  }) async {
    try {
      await _db
          .collection('couples')
          .doc(coupleId)
          .collection('daily_questions')
          .doc(session.dateKey)
          .set(
        {
          'dateKey': session.dateKey,
          'coupleId': coupleId,
          'questionId': session.questionId,
          'category': session.category.firestoreValue,
          'questionText': session.questionText.trim(),
          'skipCount': session.skipCount,
          'skippedQuestionIds': session.skippedQuestionIds,
          'intimateConsentByUid': {
            actorUid: allow,
          },
          'updatedBy': actorUid,
          'updatedAt': Timestamp.fromDate(session.updatedAt),
        },
        SetOptions(merge: true),
      );
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(
        e,
        'atualizar o consentimento de perguntas íntimas',
      );
    }
  }

  /// Registra o pulo da pergunta do dia limpando `answers` atomicamente e preservando
  /// os consentimentos existentes sem violar `firestore.rules`.
  Future<void> skipDailyQuestionSession({
    required String coupleId,
    required DailyQuestionSessionModel skippedSession,
    required String actorUid,
    bool? actorConsent,
  }) async {
    try {
      final docRef = _db
          .collection('couples')
          .doc(coupleId)
          .collection('daily_questions')
          .doc(skippedSession.dateKey);

      await _db.runTransaction<void>((tx) async {
        final existingSnap = await tx.get(docRef);
        final mergedConsents = <String, bool>{};
        final existingData = existingSnap.data();
        if (existingData != null && existingData['intimateConsentByUid'] is Map) {
          (existingData['intimateConsentByUid'] as Map).forEach((k, v) {
            if (k is String && v is bool) {
              mergedConsents[k] = v;
            }
          });
        }
        if (actorConsent != null) {
          mergedConsents[actorUid] = actorConsent;
        }

        tx.set(
          docRef,
          {
            'dateKey': skippedSession.dateKey,
            'coupleId': coupleId,
            'questionId': skippedSession.questionId,
            'category': skippedSession.category.firestoreValue,
            'questionText': skippedSession.questionText.trim(),
            'skipCount': skippedSession.skipCount,
            'skippedQuestionIds': skippedSession.skippedQuestionIds,
            'answers': <String, dynamic>{},
            'intimateConsentByUid': mergedConsents,
            'updatedBy': actorUid,
            'updatedAt': Timestamp.fromDate(skippedSession.updatedAt),
          },
          SetOptions(merge: false),
        );
      });
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(e, 'pular a Pergunta Diária');
    }
  }

  // =========================================================================
  // HUMOR / "VIBE" DO DIA (/couples/{coupleId}/daily_vibes/{uid})
  // =========================================================================

  Stream<List<DailyVibeModel>> watchDailyVibes(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/daily_vibes')
          .map(
            (docs) => docs
                .map((d) => DailyVibeModel.fromFirestore('${d['id'] ?? ''}', d))
                .toList(growable: false),
          );
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('daily_vibes')
        .snapshots()
        .map((snap) {
      return snap.docs
          .map((d) => DailyVibeModel.fromFirestore(d.id, d.data()))
          .toList(growable: false);
    });
  }

  Future<void> saveDailyVibe({
    required String coupleId,
    required DailyVibeModel vibe,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/daily_vibes/${vibe.memberUid}',
        vibe.toFirestoreMap(),
      );
      return;
    }
    try {
      await _db
          .collection('couples')
          .doc(coupleId)
          .collection('daily_vibes')
          .doc(vibe.memberUid)
          .set(vibe.toFirestoreMap(), SetOptions(merge: false));
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(e, 'salvar seu humor do dia');
    }
  }

  // =========================================================================
  // CARTINHAS "ABRA QUANDO..." (/couples/{coupleId}/open_when_letters/{letterId})
  // =========================================================================

  Stream<List<OpenWhenLetterModel>> watchOpenWhenLetters(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/open_when_letters')
          .map((docs) {
        final list = docs
            .map((d) => OpenWhenLetterModel.fromFirestore('${d['id'] ?? ''}', d))
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        return list;
      });
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('open_when_letters')
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => OpenWhenLetterModel.fromFirestore(d.id, d.data()))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    });
  }

  Future<void> saveOpenWhenLetter({
    required String coupleId,
    required OpenWhenLetterModel letter,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/open_when_letters/${letter.id}',
        letter.toFirestoreMap(coupleIdOverride: coupleId),
      );
      return;
    }
    try {
      await _db
          .collection('couples')
          .doc(coupleId)
          .collection('open_when_letters')
          .doc(letter.id)
          .set(
            letter.toFirestoreMap(coupleIdOverride: coupleId),
            SetOptions(merge: false),
          );
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(e, 'salvar a cartinha');
    }
  }

  Future<void> deleteOpenWhenLetter({
    required String coupleId,
    required String letterId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/open_when_letters/$letterId',
      );
      return;
    }
    try {
      await _db
          .collection('couples')
          .doc(coupleId)
          .collection('open_when_letters')
          .doc(letterId)
          .delete();
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(e, 'excluir a cartinha');
    }
  }

  // =========================================================================
  // CÁPSULA DO TEMPO (/couples/{coupleId}/time_capsules/{capsuleId})
  // =========================================================================

  Stream<List<TimeCapsuleModel>> watchTimeCapsules(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/time_capsules')
          .map((docs) {
        final list = docs
            .map((d) => TimeCapsuleModel.fromFirestore('${d['id'] ?? ''}', d))
            .toList()
          ..sort((a, b) => a.unlockDateIso.compareTo(b.unlockDateIso));
        return list;
      });
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('time_capsules')
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => TimeCapsuleModel.fromFirestore(d.id, d.data()))
          .toList()
        ..sort((a, b) => a.unlockDateIso.compareTo(b.unlockDateIso));
      return list;
    });
  }

  Future<void> saveTimeCapsule({
    required String coupleId,
    required TimeCapsuleModel capsule,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/time_capsules/${capsule.id}',
        capsule.toFirestoreMap(coupleIdOverride: coupleId),
      );
      return;
    }
    try {
      await _db
          .collection('couples')
          .doc(coupleId)
          .collection('time_capsules')
          .doc(capsule.id)
          .set(
            capsule.toFirestoreMap(coupleIdOverride: coupleId),
            SetOptions(merge: false),
          );
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(e, 'salvar a cápsula do tempo');
    }
  }

  Future<void> deleteTimeCapsule({
    required String coupleId,
    required String capsuleId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/time_capsules/$capsuleId',
      );
      return;
    }
    try {
      await _db
          .collection('couples')
          .doc(coupleId)
          .collection('time_capsules')
          .doc(capsuleId)
          .delete();
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(e, 'excluir a cápsula do tempo');
    }
  }

  StateError _mapFirestoreError(FirebaseException e, String action) {
    if (e.code == 'permission-denied') {
      return StateError(
        'Permissão negada no Firestore ao $action. '
        'Publique as regras atualizadas de firebase/firestore.rules no console Firebase.',
      );
    }
    if (e.code == 'unavailable' || e.code == 'network-request-failed') {
      return StateError(
        'Sem conexão com o servidor ao $action. Verifique sua internet e tente novamente.',
      );
    }
    return StateError(
      'Não foi possível $action (${e.code}). Tente novamente.',
    );
  }

  // =========================================================================
  // TOQUE FANTASMA (/couples/{coupleId}/pulse_touches/{touchId})
  // =========================================================================

  Stream<List<PulseTouchEvent>> watchPulseTouches(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/pulse_touches')
          .map((docs) {
        final list = docs
            .map((d) => PulseTouchEvent.fromFirestore('${d['id'] ?? ''}', d))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list.take(15).toList();
      });
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('pulse_touches')
        .orderBy('createdAt', descending: true)
        .limit(15)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => PulseTouchEvent.fromFirestore(d.id, d.data()))
              .toList(growable: false),
        );
  }

  Future<void> sendPulseTouch({
    required String coupleId,
    required PulseTouchEvent touch,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/pulse_touches/${touch.id}',
        touch.toRestMap(),
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('pulse_touches')
        .doc(touch.id)
        .set(touch.toFirestoreMap());
  }

  // =========================================================================
  // STATUS DE ROTINA (/couples/{coupleId}/members/{uid})
  // =========================================================================

  Stream<Map<String, PartnerRoutineStatus>> watchMembersRoutineStatus(
    String coupleId,
  ) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/members')
          .map((docs) {
        final result = <String, PartnerRoutineStatus>{};
        for (final d in docs) {
          final uid = '${d['userId'] ?? d['id'] ?? ''}';
          final status =
              PartnerRoutineStatus.fromCode(d['routineStatus'] as String?);
          if (uid.isNotEmpty && status != null) {
            result[uid] = status;
          }
        }
        return result;
      });
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('members')
        .snapshots()
        .map((snap) {
      final result = <String, PartnerRoutineStatus>{};
      for (final doc in snap.docs) {
        final status = PartnerRoutineStatus.fromCode(
          doc.data()['routineStatus'] as String?,
        );
        if (status != null) {
          result[doc.id] = status;
        }
      }
      return result;
    });
  }

  Future<void> saveMemberRoutineStatus({
    required String coupleId,
    required String memberUid,
    required PartnerRoutineStatus status,
  }) async {
    final now = DateTime.now();
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/members/$memberUid',
        {
          'routineStatus': status.code,
          'routineUpdatedAt': now,
        },
        updateMaskFields: const ['routineStatus', 'routineUpdatedAt'],
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('members')
        .doc(memberUid)
        .set(
      {
        'routineStatus': status.code,
        'routineUpdatedAt': Timestamp.fromDate(now),
      },
      SetOptions(merge: true),
    );
  }

  // =========================================================================
  // DESAFIOS RELÂMPAGO 24H (/couples/{coupleId}/flash_challenges/{id})
  // =========================================================================

  Stream<List<FlashChallengeModel>> watchFlashChallenges(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/flash_challenges')
          .map((docs) {
        final list = docs
            .map((d) => FlashChallengeModel.fromFirestore('${d['id'] ?? ''}', d))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      });
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('flash_challenges')
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => FlashChallengeModel.fromFirestore(d.id, d.data()))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> saveFlashChallenge({
    required String coupleId,
    required FlashChallengeModel challenge,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/flash_challenges/${challenge.id}',
        challenge.toRestMap(coupleIdOverride: coupleId),
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('flash_challenges')
        .doc(challenge.id)
        .set(
          challenge.toFirestoreMap(coupleIdOverride: coupleId),
          SetOptions(merge: false),
        );
  }

  Future<void> deleteFlashChallenge({
    required String coupleId,
    required String challengeId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/flash_challenges/$challengeId',
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('flash_challenges')
        .doc(challengeId)
        .delete();
  }

  Future<void> saveFlashChallengeDailyCount({
    required String coupleId,
    required String dateKey,
    required int count,
  }) async {
    if (isLinuxDesktopRuntime) {
      try {
        await LinuxFirestoreRestClient.instance.setDocument(
          'couples/$coupleId',
          {
            'flashChallengesCompletedDate': dateKey,
            'flashChallengesCompletedToday': count,
          },
          updateMaskFields: const [
            'flashChallengesCompletedDate',
            'flashChallengesCompletedToday',
          ],
        );
      } catch (_) {}
      return;
    }
    try {
      await _db.collection('couples').doc(coupleId).update({
        'flashChallengesCompletedDate': dateKey,
        'flashChallengesCompletedToday': count,
      });
    } catch (_) {}
  }

  // =========================================================================
  // TRILHA SONORA DO CASAL - SPOTIFY (/couples/{coupleId}/soundtrack/{id})
  // =========================================================================

  Stream<List<SoundtrackTrackModel>> watchSoundtrack(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/soundtrack')
          .map((docs) {
        final list = docs
            .map((d) => SoundtrackTrackModel.fromFirestore('${d['id'] ?? ''}', d))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      });
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('soundtrack')
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => SoundtrackTrackModel.fromFirestore(d.id, d.data()))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> saveSoundtrackTrack({
    required String coupleId,
    required SoundtrackTrackModel track,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/soundtrack/${track.id}',
        track.toRestMap(coupleIdOverride: coupleId),
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('soundtrack')
        .doc(track.id)
        .set(
          track.toFirestoreMap(coupleIdOverride: coupleId),
          SetOptions(merge: false),
        );
  }

  Future<void> deleteSoundtrackTrack({
    required String coupleId,
    required String trackId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/soundtrack/$trackId',
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('soundtrack')
        .doc(trackId)
        .delete();
  }

  // =========================================================================
  // ÁRVORE DO CASAL & ECONOMIA DE PONTOS (/couples/{coupleId}/tree_customization)
  // =========================================================================

  Stream<CoupleTreeCustomizationModel> watchTreeCustomization(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/tree_customization')
          .map((docs) {
        if (docs.isEmpty) return CoupleTreeCustomizationModel.defaults();
        final mainDoc = docs.firstWhere(
          (d) => d['id'] == 'main',
          orElse: () => docs.first,
        );
        return CoupleTreeCustomizationModel.fromFirestore(mainDoc);
      });
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('tree_customization')
        .doc('main')
        .snapshots()
        .map((snap) {
      final data = snap.data();
      if (!snap.exists || data == null) {
        return CoupleTreeCustomizationModel.defaults();
      }
      return CoupleTreeCustomizationModel.fromFirestore(data);
    });
  }

  Future<void> saveTreeCustomization({
    required String coupleId,
    required CoupleTreeCustomizationModel tree,
    int? syncPoints,
    int? availableSyncPoints,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/tree_customization/main',
        tree.toRestMap(),
      );
      if (syncPoints != null && availableSyncPoints != null) {
        try {
          await LinuxFirestoreRestClient.instance.setDocument(
            'couples/$coupleId',
            {
              'syncPoints': syncPoints,
              'availableSyncPoints': availableSyncPoints,
              'spentSyncPoints': tree.spentSyncPoints,
              'unlockedTreeItems': tree.unlockedItemIds,
            },
            updateMaskFields: const [
              'syncPoints',
              'availableSyncPoints',
              'spentSyncPoints',
              'unlockedTreeItems',
            ],
          );
        } catch (_) {}
      }
      return;
    }

    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('tree_customization')
        .doc('main')
        .set(tree.toFirestoreMap(), SetOptions(merge: true));

    if (syncPoints != null && availableSyncPoints != null) {
      try {
        await _db.collection('couples').doc(coupleId).update({
          'syncPoints': syncPoints,
          'availableSyncPoints': availableSyncPoints,
          'spentSyncPoints': tree.spentSyncPoints,
          'unlockedTreeItems': tree.unlockedItemIds,
        });
      } catch (_) {}
    }
  }

  /// Normaliza uma única vez (idempotente) o saldo do casal para 40 pontos (`v1.3.2`).
  Future<void> rebaseCouplePointsTo40(String coupleId) async {
    if (isLinuxDesktopRuntime) {
      try {
        await LinuxFirestoreRestClient.instance.setDocument(
          'couples/$coupleId',
          const {
            'syncPoints': 40,
            'availableSyncPoints': 40,
            'spentSyncPoints': 0,
            'pointsRebasedTo40_v132': true,
          },
          updateMaskFields: const [
            'syncPoints',
            'availableSyncPoints',
            'spentSyncPoints',
            'pointsRebasedTo40_v132',
          ],
        );
      } catch (_) {}
      return;
    }
    try {
      await _db.collection('couples').doc(coupleId).update({
        'syncPoints': 40,
        'availableSyncPoints': 40,
        'spentSyncPoints': 0,
        'pointsRebasedTo40_v132': true,
      });
    } catch (_) {}
  }

  Future<void> saveCouplePoints({
    required String coupleId,
    required int syncPoints,
    required int availableSyncPoints,
  }) async {
    if (isLinuxDesktopRuntime) {
      try {
        await LinuxFirestoreRestClient.instance.setDocument(
          'couples/$coupleId',
          {
            'syncPoints': syncPoints,
            'availableSyncPoints': availableSyncPoints,
          },
          updateMaskFields: const ['syncPoints', 'availableSyncPoints'],
        );
      } catch (_) {}
      return;
    }
    try {
      await _db.collection('couples').doc(coupleId).update({
        'syncPoints': syncPoints,
        'availableSyncPoints': availableSyncPoints,
      });
    } catch (_) {}
  }
}
