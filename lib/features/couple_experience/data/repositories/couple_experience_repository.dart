import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/daily_question_model.dart';
import '../models/home_layout_config_model.dart';
import '../models/partner_guide_model.dart';
import '../models/special_date_model.dart';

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
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('special_dates')
        .doc(specialDate.id)
        .set(specialDate.toFirestoreMap(), SetOptions(merge: false));
  }

  Future<void> deleteSpecialDate({
    required String coupleId,
    required String dateId,
  }) async {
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

  Future<void> saveDailyQuestionSession({
    required String coupleId,
    required DailyQuestionSessionModel session,
  }) async {
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('daily_questions')
        .doc(session.dateKey)
        .set(session.toFirestoreMap(), SetOptions(merge: false));
  }
}
