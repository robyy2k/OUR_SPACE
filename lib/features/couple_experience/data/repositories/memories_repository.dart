import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/couple_memory_model.dart';

/// Repositório Firestore de Memórias do Casal (`/couples/{coupleId}/couple_memories`).
///
/// Compatível com Firebase Spark (somente metadados leves, sem Firebase Storage).
class MemoriesRepository {
  MemoriesRepository({this.firestore});

  final FirebaseFirestore? firestore;

  FirebaseFirestore get _db => firestore ?? FirebaseFirestore.instance;

  Stream<List<CoupleMemoryModel>> watchMemories({
    required String coupleId,
    required String currentUid,
  }) {
    final ref = _db
        .collection('couples')
        .doc(coupleId)
        .collection('couple_memories');

    final sharedStream =
        ref.where('visibility', isEqualTo: 'shared').snapshots();
    final privateStream = ref
        .where('visibility', isEqualTo: 'private')
        .where('ownerUid', isEqualTo: currentUid)
        .snapshots();

    return Stream<List<CoupleMemoryModel>>.multi((controller) {
      List<CoupleMemoryModel> latestShared = const [];
      List<CoupleMemoryModel> latestPrivate = const [];

      void emit() {
        final byId = <String, CoupleMemoryModel>{};
        for (final item in latestShared) {
          byId[item.id] = item;
        }
        for (final item in latestPrivate) {
          byId[item.id] = item;
        }
        final merged = byId.values.toList()
          ..sort((a, b) => b.eventDateIso.compareTo(a.eventDateIso));
        if (!controller.isClosed) controller.add(merged);
      }

      final sub1 = sharedStream.listen(
        (snap) {
          latestShared = snap.docs
              .map((d) => CoupleMemoryModel.fromFirestore(d.id, d.data()))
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
              .map((d) => CoupleMemoryModel.fromFirestore(d.id, d.data()))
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

  Future<void> saveMemory({
    required String coupleId,
    required CoupleMemoryModel memory,
  }) async {
    try {
      await _db
          .collection('couples')
          .doc(coupleId)
          .collection('couple_memories')
          .doc(memory.id)
          .set(
            memory.toFirestoreMap(coupleId: coupleId),
            SetOptions(merge: true),
          );
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(e, 'salvar a memória');
    }
  }

  Future<void> deleteMemory({
    required String coupleId,
    required String memoryId,
  }) async {
    try {
      await _db
          .collection('couples')
          .doc(coupleId)
          .collection('couple_memories')
          .doc(memoryId)
          .delete();
    } on FirebaseException catch (e) {
      throw _mapFirestoreError(e, 'excluir a memória');
    }
  }

  StateError _mapFirestoreError(FirebaseException e, String action) {
    if (e.code == 'permission-denied') {
      return StateError(
        'Permissão negada no Firestore ao $action. '
        'Verifique se as regras atualizadas do Firestore foram publicadas no console Firebase.',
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
}
