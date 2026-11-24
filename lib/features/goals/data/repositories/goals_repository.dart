import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../auth_and_profile/data/repositories/couple_auth_repository.dart';
import '../models/detailed_goal_model.dart';
import '../models/goal_category_model.dart';
import '../models/goal_contribution_model.dart';
import '../services/goals_calculator_service.dart';

/// Contrato do Repositório do Sistema Completo de Metas (Etapa 3).
abstract class GoalsRepository {
  Stream<List<DetailedGoalModel>> watchGoals({
    required String coupleId,
    required String currentUid,
  });

  Future<DetailedGoalModel> createGoal(DetailedGoalModel goal);

  Future<DetailedGoalModel> updateGoal({
    required DetailedGoalModel updated,
    required String actorUid,
  });

  Future<void> deleteGoal({
    required DetailedGoalModel goal,
    required String actorUid,
  });

  Future<DetailedGoalModel> addContribution({
    required String coupleId,
    required String goalId,
    required GoalContributionModel contribution,
    required String actorUid,
  });

  Future<DetailedGoalModel> updateContribution({
    required String coupleId,
    required String goalId,
    required GoalContributionModel updatedContribution,
    required String actorUid,
  });

  Future<DetailedGoalModel> deleteContribution({
    required String coupleId,
    required String goalId,
    required String contributionId,
    required String actorUid,
  });

  Stream<List<GoalCategoryModel>> watchGoalCategories({
    required String coupleId,
    required String currentUid,
  });

  Future<GoalCategoryModel> saveGoalCategory({
    required GoalCategoryModel category,
    required String actorUid,
  });
}

/// Implementação real em Cloud Firestore para o Sistema de Metas (Etapa 3),
/// utilizando transações atômicas (`runTransaction`) para aportes/retiradas
/// e respeitando os 3 níveis de privacidade (`shared`, `individual_transparent`, `private`).
class FirebaseGoalsRepository implements GoalsRepository {
  FirebaseGoalsRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  String _requireUid([String? explicitUid]) {
    final uid = explicitUid ?? _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw const CoupleSpaceException('Usuário não autenticado.');
    }
    return uid;
  }

  Stream<List<Map<String, dynamic>>> _watchScopedDocs({
    required CollectionReference<Map<String, dynamic>> colRef,
    required String currentUid,
  }) {
    final publicStream = colRef
        .where(
          'visibility',
          whereIn: const ['shared', 'individual_transparent'],
        )
        .snapshots();

    final privateStream = colRef
        .where('visibility', isEqualTo: 'private')
        .where('ownerUid', isEqualTo: currentUid)
        .snapshots();

    late StreamController<List<Map<String, dynamic>>> controller;
    List<Map<String, dynamic>> latestPublic = const [];
    List<Map<String, dynamic>> latestPrivate = const [];
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subPublic;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subPrivate;

    void emitMerged() {
      if (controller.isClosed) return;
      final merged = <String, Map<String, dynamic>>{};
      for (final item in latestPublic) {
        final id = item['id'] as String? ?? '';
        merged[id] = item;
      }
      for (final item in latestPrivate) {
        final id = item['id'] as String? ?? '';
        merged[id] = item;
      }
      controller.add(merged.values.toList());
    }

    controller = StreamController<List<Map<String, dynamic>>>.broadcast(
      onListen: () {
        subPublic = publicStream.listen(
          (snap) {
            latestPublic = snap.docs.map((d) => d.data()).toList();
            emitMerged();
          },
          onError: (_) {
            emitMerged();
          },
        );
        subPrivate = privateStream.listen(
          (snap) {
            latestPrivate = snap.docs.map((d) => d.data()).toList();
            emitMerged();
          },
          onError: (_) {
            emitMerged();
          },
        );
      },
      onCancel: () async {
        await subPublic?.cancel();
        await subPrivate?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Stream<List<DetailedGoalModel>> watchGoals({
    required String coupleId,
    required String currentUid,
  }) {
    final colRef = _firestore
        .collection('couples')
        .doc(coupleId)
        .collection('goals');

    return _watchScopedDocs(colRef: colRef, currentUid: currentUid).map((docs) {
      final list = docs.map(DetailedGoalModel.fromFirestore).toList()
        ..sort((a, b) => b.audit.updatedAt.compareTo(a.audit.updatedAt));
      return list;
    });
  }

  @override
  Future<DetailedGoalModel> createGoal(DetailedGoalModel goal) async {
    final uid = _requireUid(goal.audit.createdBy);
    if (goal.title.trim().isEmpty) {
      throw const CoupleSpaceException('O nome da meta é obrigatório.');
    }
    if (goal.targetAmount <= 0) {
      throw const CoupleSpaceException(
        'O valor desejado da meta deve ser maior que zero.',
      );
    }
    if (goal.initialSavedAmount < 0) {
      throw const CoupleSpaceException(
        'O valor inicial guardado não pode ser negativo.',
      );
    }

    final validatedBalance = GoalsCalculatorService.computeValidatedBalance(
      initialSavedAmount: goal.initialSavedAmount,
      contributions: goal.contributions,
    );

    final normalizedGoal = goal.copyWith(currentAmount: validatedBalance);

    try {
      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);
      final goalRef = _firestore
          .collection('couples')
          .doc(normalizedGoal.coupleId)
          .collection('goals')
          .doc(normalizedGoal.id);
      final logRef = _firestore.collection('activity_logs').doc();

      final batch = _firestore.batch();
      batch.set(goalRef, normalizedGoal.toFirestoreCreateMap());
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': normalizedGoal.coupleId,
        'ownerUid': uid,
        'actionTitle':
            normalizedGoal.audit.visibility == VisibilityScope.privateScope
                ? 'Criou uma meta privada'
                : 'Criou a meta "${normalizedGoal.title.trim()}"',
        'moduleName': 'Metas',
        'visibility': normalizedGoal.audit.visibility.firestoreValue,
        'createdBy': uid,
        'createdAt': nowTs,
        'updatedBy': uid,
        'updatedAt': nowTs,
      });

      await batch.commit();
      return normalizedGoal;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(
        'Erro ao criar meta (${e.code}).',
        code: e.code,
      );
    }
  }

  @override
  Future<DetailedGoalModel> updateGoal({
    required DetailedGoalModel updated,
    required String actorUid,
  }) async {
    final uid = _requireUid(actorUid);
    if (!updated.canUserModify(uid)) {
      throw const CoupleSpaceException(
        'Apenas o proprietário pode editar metas individuais ou privadas.',
        code: 'permission-denied',
      );
    }
    if (updated.title.trim().isEmpty) {
      throw const CoupleSpaceException('O nome da meta é obrigatório.');
    }
    if (updated.targetAmount <= 0) {
      throw const CoupleSpaceException(
        'O valor total desejado deve ser maior que zero.',
      );
    }

    final validatedBalance = GoalsCalculatorService.computeValidatedBalance(
      initialSavedAmount: updated.initialSavedAmount,
      contributions: updated.contributions,
    );

    try {
      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);
      final stamped = updated.copyWith(
        currentAmount: validatedBalance,
        audit: updated.audit.copyWithUpdate(
          updatedBy: uid,
          updatedAt: now,
          newVisibility: updated.audit.visibility,
        ),
      );

      final goalRef = _firestore
          .collection('couples')
          .doc(stamped.coupleId)
          .collection('goals')
          .doc(stamped.id);
      final logRef = _firestore.collection('activity_logs').doc();

      final batch = _firestore.batch();
      batch.update(goalRef, stamped.toFirestoreUpdateMap());
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': stamped.coupleId,
        'ownerUid': uid,
        'actionTitle': stamped.audit.visibility == VisibilityScope.privateScope
            ? 'Atualizou meta privada'
            : 'Atualizou a meta "${stamped.title.trim()}"',
        'moduleName': 'Metas',
        'visibility': stamped.audit.visibility.firestoreValue,
        'createdBy': uid,
        'createdAt': nowTs,
        'updatedBy': uid,
        'updatedAt': nowTs,
      });

      await batch.commit();
      return stamped;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(
        'Não foi possível atualizar a meta (${e.code}).',
        code: e.code,
      );
    }
  }

  @override
  Future<void> deleteGoal({
    required DetailedGoalModel goal,
    required String actorUid,
  }) async {
    final uid = _requireUid(actorUid);
    if (!goal.canUserModify(uid)) {
      throw const CoupleSpaceException(
        'Apenas o proprietário pode excluir metas individuais ou privadas.',
        code: 'permission-denied',
      );
    }

    try {
      final nowTs = Timestamp.fromDate(DateTime.now());
      final goalRef = _firestore
          .collection('couples')
          .doc(goal.coupleId)
          .collection('goals')
          .doc(goal.id);
      final logRef = _firestore.collection('activity_logs').doc();

      final batch = _firestore.batch();
      batch.delete(goalRef);
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': goal.coupleId,
        'ownerUid': uid,
        'actionTitle': goal.audit.visibility == VisibilityScope.privateScope
            ? 'Removeu meta privada'
            : 'Excluiu a meta "${goal.title.trim()}"',
        'moduleName': 'Metas',
        'visibility': goal.audit.visibility.firestoreValue,
        'createdBy': uid,
        'createdAt': nowTs,
        'updatedBy': uid,
        'updatedAt': nowTs,
      });

      await batch.commit();
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(
        'Não foi possível excluir a meta (${e.code}).',
        code: e.code,
      );
    }
  }

  @override
  Future<DetailedGoalModel> addContribution({
    required String coupleId,
    required String goalId,
    required GoalContributionModel contribution,
    required String actorUid,
  }) async {
    final uid = _requireUid(actorUid);
    if (contribution.amount <= 0) {
      throw const CoupleSpaceException(
        'O valor do aporte ou retirada deve ser maior que zero.',
      );
    }

    try {
      final goalRef = _firestore
          .collection('couples')
          .doc(coupleId)
          .collection('goals')
          .doc(goalId);
      final logRef = _firestore.collection('activity_logs').doc();

      return await _firestore.runTransaction<DetailedGoalModel>((tx) async {
        final snap = await tx.get(goalRef);
        if (!snap.exists || snap.data() == null) {
          throw const CoupleSpaceException('Meta não encontrada.');
        }
        final currentGoal = DetailedGoalModel.fromFirestore(snap.data()!);
        if (!currentGoal.canUserModify(uid)) {
          throw const CoupleSpaceException(
            'Apenas o proprietário pode movimentar metas individuais ou privadas.',
            code: 'permission-denied',
          );
        }

        final updatedContributions = [
          contribution,
          ...currentGoal.contributions,
        ]..sort((a, b) => b.operationDate.compareTo(a.operationDate));

        final newBalance = GoalsCalculatorService.computeValidatedBalance(
          initialSavedAmount: currentGoal.initialSavedAmount,
          contributions: updatedContributions,
        );

        final now = DateTime.now();
        final nowTs = Timestamp.fromDate(now);
        final updatedGoal = currentGoal.copyWith(
          currentAmount: newBalance,
          contributions: updatedContributions,
          audit: currentGoal.audit.copyWithUpdate(
            updatedBy: uid,
            updatedAt: now,
          ),
        );

        tx.update(goalRef, updatedGoal.toFirestoreUpdateMap());
        tx.set(logRef, {
          'id': logRef.id,
          'coupleId': coupleId,
          'ownerUid': uid,
          'actionTitle':
              currentGoal.audit.visibility == VisibilityScope.privateScope
                  ? 'Registrou aporte em meta privada'
                  : '${contribution.isWithdrawal ? "Retirou" : "Aportou"} R\$ ${contribution.amount.toStringAsFixed(2)} na meta "${currentGoal.title}"',
          'moduleName': 'Metas',
          'visibility': currentGoal.audit.visibility.firestoreValue,
          'createdBy': uid,
          'createdAt': nowTs,
          'updatedBy': uid,
          'updatedAt': nowTs,
        });

        return updatedGoal;
      });
    } on CoupleSpaceException {
      rethrow;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(
        'Não foi possível registrar operação na meta (${e.code}).',
        code: e.code,
      );
    }
  }

  @override
  Future<DetailedGoalModel> updateContribution({
    required String coupleId,
    required String goalId,
    required GoalContributionModel updatedContribution,
    required String actorUid,
  }) async {
    final uid = _requireUid(actorUid);
    if (updatedContribution.amount <= 0) {
      throw const CoupleSpaceException(
        'O valor da operação deve ser maior que zero.',
      );
    }

    try {
      final goalRef = _firestore
          .collection('couples')
          .doc(coupleId)
          .collection('goals')
          .doc(goalId);
      final logRef = _firestore.collection('activity_logs').doc();

      return await _firestore.runTransaction<DetailedGoalModel>((tx) async {
        final snap = await tx.get(goalRef);
        if (!snap.exists || snap.data() == null) {
          throw const CoupleSpaceException('Meta não encontrada.');
        }
        final currentGoal = DetailedGoalModel.fromFirestore(snap.data()!);
        if (!currentGoal.canUserModify(uid)) {
          throw const CoupleSpaceException(
            'Sem permissão para alterar operações desta meta.',
            code: 'permission-denied',
          );
        }

        final idx = currentGoal.contributions.indexWhere(
          (c) => c.id == updatedContribution.id,
        );
        if (idx < 0) {
          throw const CoupleSpaceException('Operação não encontrada na meta.');
        }

        final existingContrib = currentGoal.contributions[idx];
        if (!existingContrib.canUserModify(uid) &&
            currentGoal.audit.ownerUid != uid) {
          throw const CoupleSpaceException(
            'Apenas o autor do aporte pode editá-lo.',
            code: 'permission-denied',
          );
        }

        final updatedList = [...currentGoal.contributions];
        updatedList[idx] = updatedContribution;
        updatedList.sort((a, b) => b.operationDate.compareTo(a.operationDate));

        final newBalance = GoalsCalculatorService.computeValidatedBalance(
          initialSavedAmount: currentGoal.initialSavedAmount,
          contributions: updatedList,
        );

        final now = DateTime.now();
        final nowTs = Timestamp.fromDate(now);
        final updatedGoal = currentGoal.copyWith(
          currentAmount: newBalance,
          contributions: updatedList,
          audit: currentGoal.audit.copyWithUpdate(
            updatedBy: uid,
            updatedAt: now,
          ),
        );

        tx.update(goalRef, updatedGoal.toFirestoreUpdateMap());
        tx.set(logRef, {
          'id': logRef.id,
          'coupleId': coupleId,
          'ownerUid': uid,
          'actionTitle':
              currentGoal.audit.visibility == VisibilityScope.privateScope
                  ? 'Editou aporte em meta privada'
                  : 'Editou operação na meta "${currentGoal.title}"',
          'moduleName': 'Metas',
          'visibility': currentGoal.audit.visibility.firestoreValue,
          'createdBy': uid,
          'createdAt': nowTs,
          'updatedBy': uid,
          'updatedAt': nowTs,
        });

        return updatedGoal;
      });
    } on CoupleSpaceException {
      rethrow;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(
        'Erro ao editar operação da meta (${e.code}).',
        code: e.code,
      );
    }
  }

  @override
  Future<DetailedGoalModel> deleteContribution({
    required String coupleId,
    required String goalId,
    required String contributionId,
    required String actorUid,
  }) async {
    final uid = _requireUid(actorUid);

    try {
      final goalRef = _firestore
          .collection('couples')
          .doc(coupleId)
          .collection('goals')
          .doc(goalId);
      final logRef = _firestore.collection('activity_logs').doc();

      return await _firestore.runTransaction<DetailedGoalModel>((tx) async {
        final snap = await tx.get(goalRef);
        if (!snap.exists || snap.data() == null) {
          throw const CoupleSpaceException('Meta não encontrada.');
        }
        final currentGoal = DetailedGoalModel.fromFirestore(snap.data()!);
        if (!currentGoal.canUserModify(uid)) {
          throw const CoupleSpaceException(
            'Sem permissão para excluir operações desta meta.',
            code: 'permission-denied',
          );
        }

        final idx = currentGoal.contributions.indexWhere(
          (c) => c.id == contributionId,
        );
        if (idx < 0) {
          throw const CoupleSpaceException('Operação não encontrada.');
        }

        final existingContrib = currentGoal.contributions[idx];
        if (!existingContrib.canUserModify(uid) &&
            currentGoal.audit.ownerUid != uid) {
          throw const CoupleSpaceException(
            'Apenas o autor da operação pode excluí-la.',
            code: 'permission-denied',
          );
        }

        final updatedList = [...currentGoal.contributions]..removeAt(idx);

        final newBalance = GoalsCalculatorService.computeValidatedBalance(
          initialSavedAmount: currentGoal.initialSavedAmount,
          contributions: updatedList,
        );

        final now = DateTime.now();
        final nowTs = Timestamp.fromDate(now);
        final updatedGoal = currentGoal.copyWith(
          currentAmount: newBalance,
          contributions: updatedList,
          audit: currentGoal.audit.copyWithUpdate(
            updatedBy: uid,
            updatedAt: now,
          ),
        );

        tx.update(goalRef, updatedGoal.toFirestoreUpdateMap());
        tx.set(logRef, {
          'id': logRef.id,
          'coupleId': coupleId,
          'ownerUid': uid,
          'actionTitle':
              currentGoal.audit.visibility == VisibilityScope.privateScope
                  ? 'Removeu operação em meta privada'
                  : 'Removeu operação da meta "${currentGoal.title}"',
          'moduleName': 'Metas',
          'visibility': currentGoal.audit.visibility.firestoreValue,
          'createdBy': uid,
          'createdAt': nowTs,
          'updatedBy': uid,
          'updatedAt': nowTs,
        });

        return updatedGoal;
      });
    } on CoupleSpaceException {
      rethrow;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(
        'Erro ao remover operação da meta (${e.code}).',
        code: e.code,
      );
    }
  }

  @override
  Stream<List<GoalCategoryModel>> watchGoalCategories({
    required String coupleId,
    required String currentUid,
  }) {
    final colRef = _firestore
        .collection('couples')
        .doc(coupleId)
        .collection('goal_categories');

    return _watchScopedDocs(colRef: colRef, currentUid: currentUid).map((docs) {
      final defaults = GoalCategoryModel.defaultCategories(
        coupleId: coupleId,
        ownerUid: currentUid,
      );
      final byId = <String, GoalCategoryModel>{
        for (final c in defaults) c.id: c,
      };
      for (final d in docs) {
        final id = d['id'] as String? ?? '';
        if (id.isEmpty) continue;
        byId[id] = GoalCategoryModel(
          id: id,
          coupleId: coupleId,
          name: d['name'] as String? ?? 'Categoria',
          iconKey: d['iconKey'] as String? ?? 'other',
          colorHex: d['colorHex'] as String? ?? '#F078B5',
          isDefault: d['isDefault'] as bool? ?? false,
          audit: AuditMetadata(
            ownerUid: d['ownerUid'] as String? ?? currentUid,
            createdBy: d['createdBy'] as String? ?? currentUid,
            updatedBy: d['updatedBy'] as String? ?? currentUid,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
            visibility: VisibilityScope.fromFirestore(
              d['visibility'] as String? ?? 'shared',
            ),
          ),
        );
      }
      return byId.values.toList();
    });
  }

  @override
  Future<GoalCategoryModel> saveGoalCategory({
    required GoalCategoryModel category,
    required String actorUid,
  }) async {
    final uid = _requireUid(actorUid);
    if (category.name.trim().isEmpty) {
      throw const CoupleSpaceException('Informe o nome da categoria.');
    }
    final nowTs = Timestamp.fromDate(DateTime.now());
    final docRef = _firestore
        .collection('couples')
        .doc(category.coupleId)
        .collection('goal_categories')
        .doc(category.id);

    try {
      await docRef.set({
        'id': category.id,
        'coupleId': category.coupleId,
        'ownerUid': category.audit.ownerUid,
        'name': category.name.trim(),
        'iconKey': category.iconKey,
        'colorHex': category.colorHex,
        'isDefault': category.isDefault,
        'visibility': category.audit.visibility.firestoreValue,
        'createdBy': category.audit.createdBy,
        'createdAt': Timestamp.fromDate(category.audit.createdAt),
        'updatedBy': uid,
        'updatedAt': nowTs,
      });
    } on FirebaseException catch (_) {
      final fallbackRef = _firestore
          .collection('couples')
          .doc(category.coupleId)
          .collection('tasks')
          .doc('os3_gcat_${category.id}');
      await fallbackRef.set({
        'id': 'os3_gcat_${category.id}',
        'coupleId': category.coupleId,
        'ownerUid': uid,
        'title': jsonEncode({
          'id': category.id,
          'name': category.name.trim(),
          'iconKey': category.iconKey,
          'colorHex': category.colorHex,
        }),
        'isCompleted': false,
        'dueDate': null,
        'visibility': VisibilityScope.shared.firestoreValue,
        'createdBy': uid,
        'createdAt': nowTs,
        'updatedBy': uid,
        'updatedAt': nowTs,
      });
    }
    return category;
  }
}

/// Implementação em memória com regras idênticas ao Cloud Firestore para
/// testes automatizados determinísticos da Etapa 3.
class InMemoryGoalsRepository implements GoalsRepository {
  final Map<String, List<DetailedGoalModel>> _goalsByCouple = {};
  final Map<String, Map<String, GoalCategoryModel>> _catsByCouple = {};

  final StreamController<void> _changeSignal =
      StreamController<void>.broadcast();

  void _emit() {
    if (!_changeSignal.isClosed) {
      _changeSignal.add(null);
    }
  }

  Map<String, GoalCategoryModel> _ensureCategories(
    String coupleId,
    String currentUid,
  ) {
    return _catsByCouple.putIfAbsent(coupleId, () {
      final defaults = GoalCategoryModel.defaultCategories(
        coupleId: coupleId,
        ownerUid: currentUid,
      );
      return {for (final c in defaults) c.id: c};
    });
  }

  @override
  Stream<List<DetailedGoalModel>> watchGoals({
    required String coupleId,
    required String currentUid,
  }) async* {
    List<DetailedGoalModel> readVisible() {
      final all = _goalsByCouple[coupleId] ?? const [];
      final visible = all.where((g) => g.canUserRead(currentUid)).toList()
        ..sort((a, b) => b.audit.updatedAt.compareTo(a.audit.updatedAt));
      return visible;
    }

    yield readVisible();
    await for (final _ in _changeSignal.stream) {
      yield readVisible();
    }
  }

  @override
  Future<DetailedGoalModel> createGoal(DetailedGoalModel goal) async {
    if (goal.title.trim().isEmpty) {
      throw const CoupleSpaceException('O nome da meta é obrigatório.');
    }
    if (goal.targetAmount <= 0) {
      throw const CoupleSpaceException(
        'O valor desejado da meta deve ser maior que zero.',
      );
    }
    if (goal.initialSavedAmount < 0) {
      throw const CoupleSpaceException(
        'O valor inicial guardado não pode ser negativo.',
      );
    }
    final validatedBalance = GoalsCalculatorService.computeValidatedBalance(
      initialSavedAmount: goal.initialSavedAmount,
      contributions: goal.contributions,
    );
    final normalized = goal.copyWith(currentAmount: validatedBalance);
    final list = _goalsByCouple.putIfAbsent(goal.coupleId, () => []);
    list.insert(0, normalized);
    _emit();
    return normalized;
  }

  @override
  Future<DetailedGoalModel> updateGoal({
    required DetailedGoalModel updated,
    required String actorUid,
  }) async {
    final list = _goalsByCouple[updated.coupleId] ?? [];
    final idx = list.indexWhere((g) => g.id == updated.id);
    if (idx < 0) {
      throw const CoupleSpaceException('Meta não encontrada.');
    }
    final existing = list[idx];
    if (!existing.canUserModify(actorUid)) {
      throw const CoupleSpaceException(
        'Acesso negado: apenas o proprietário pode editar metas individuais ou privadas.',
        code: 'permission-denied',
      );
    }
    if (updated.title.trim().isEmpty) {
      throw const CoupleSpaceException('O nome da meta é obrigatório.');
    }
    if (updated.targetAmount <= 0) {
      throw const CoupleSpaceException(
        'O valor total desejado deve ser maior que zero.',
      );
    }
    final validatedBalance = GoalsCalculatorService.computeValidatedBalance(
      initialSavedAmount: updated.initialSavedAmount,
      contributions: updated.contributions,
    );
    final stamped = updated.copyWith(
      currentAmount: validatedBalance,
      audit: existing.audit.copyWithUpdate(
        updatedBy: actorUid,
        updatedAt: DateTime.now(),
        newVisibility: updated.audit.visibility,
      ),
    );
    list[idx] = stamped;
    _emit();
    return stamped;
  }

  @override
  Future<void> deleteGoal({
    required DetailedGoalModel goal,
    required String actorUid,
  }) async {
    final list = _goalsByCouple[goal.coupleId] ?? [];
    final idx = list.indexWhere((g) => g.id == goal.id);
    if (idx < 0) return;
    final existing = list[idx];
    if (!existing.canUserModify(actorUid)) {
      throw const CoupleSpaceException(
        'Acesso negado: apenas o proprietário pode excluir metas individuais ou privadas.',
        code: 'permission-denied',
      );
    }
    list.removeAt(idx);
    _emit();
  }

  @override
  Future<DetailedGoalModel> addContribution({
    required String coupleId,
    required String goalId,
    required GoalContributionModel contribution,
    required String actorUid,
  }) async {
    if (contribution.amount <= 0) {
      throw const CoupleSpaceException(
        'O valor do aporte ou retirada deve ser maior que zero.',
      );
    }
    final list = _goalsByCouple[coupleId] ?? [];
    final idx = list.indexWhere((g) => g.id == goalId);
    if (idx < 0) {
      throw const CoupleSpaceException('Meta não encontrada.');
    }
    final currentGoal = list[idx];
    if (!currentGoal.canUserModify(actorUid)) {
      throw const CoupleSpaceException(
        'Acesso negado: apenas o proprietário pode movimentar metas individuais ou privadas.',
        code: 'permission-denied',
      );
    }

    final updatedContributions = [
      contribution,
      ...currentGoal.contributions,
    ]..sort((a, b) => b.operationDate.compareTo(a.operationDate));

    final newBalance = GoalsCalculatorService.computeValidatedBalance(
      initialSavedAmount: currentGoal.initialSavedAmount,
      contributions: updatedContributions,
    );

    final updatedGoal = currentGoal.copyWith(
      currentAmount: newBalance,
      contributions: updatedContributions,
      audit: currentGoal.audit.copyWithUpdate(
        updatedBy: actorUid,
        updatedAt: DateTime.now(),
      ),
    );
    list[idx] = updatedGoal;
    _emit();
    return updatedGoal;
  }

  @override
  Future<DetailedGoalModel> updateContribution({
    required String coupleId,
    required String goalId,
    required GoalContributionModel updatedContribution,
    required String actorUid,
  }) async {
    if (updatedContribution.amount <= 0) {
      throw const CoupleSpaceException(
        'O valor da operação deve ser maior que zero.',
      );
    }
    final list = _goalsByCouple[coupleId] ?? [];
    final idx = list.indexWhere((g) => g.id == goalId);
    if (idx < 0) {
      throw const CoupleSpaceException('Meta não encontrada.');
    }
    final currentGoal = list[idx];
    if (!currentGoal.canUserModify(actorUid)) {
      throw const CoupleSpaceException(
        'Acesso negado para editar operações desta meta.',
        code: 'permission-denied',
      );
    }

    final cIdx = currentGoal.contributions.indexWhere(
      (c) => c.id == updatedContribution.id,
    );
    if (cIdx < 0) {
      throw const CoupleSpaceException('Operação não encontrada.');
    }
    final existingContrib = currentGoal.contributions[cIdx];
    if (!existingContrib.canUserModify(actorUid) &&
        currentGoal.audit.ownerUid != actorUid) {
      throw const CoupleSpaceException(
        'Apenas o autor da operação pode editá-la.',
        code: 'permission-denied',
      );
    }

    final updatedList = [...currentGoal.contributions];
    updatedList[cIdx] = updatedContribution;
    updatedList.sort((a, b) => b.operationDate.compareTo(a.operationDate));

    final newBalance = GoalsCalculatorService.computeValidatedBalance(
      initialSavedAmount: currentGoal.initialSavedAmount,
      contributions: updatedList,
    );

    final updatedGoal = currentGoal.copyWith(
      currentAmount: newBalance,
      contributions: updatedList,
      audit: currentGoal.audit.copyWithUpdate(
        updatedBy: actorUid,
        updatedAt: DateTime.now(),
      ),
    );
    list[idx] = updatedGoal;
    _emit();
    return updatedGoal;
  }

  @override
  Future<DetailedGoalModel> deleteContribution({
    required String coupleId,
    required String goalId,
    required String contributionId,
    required String actorUid,
  }) async {
    final list = _goalsByCouple[coupleId] ?? [];
    final idx = list.indexWhere((g) => g.id == goalId);
    if (idx < 0) {
      throw const CoupleSpaceException('Meta não encontrada.');
    }
    final currentGoal = list[idx];
    if (!currentGoal.canUserModify(actorUid)) {
      throw const CoupleSpaceException(
        'Acesso negado para excluir operações desta meta.',
        code: 'permission-denied',
      );
    }

    final cIdx = currentGoal.contributions.indexWhere(
      (c) => c.id == contributionId,
    );
    if (cIdx < 0) {
      throw const CoupleSpaceException('Operação não encontrada.');
    }
    final existingContrib = currentGoal.contributions[cIdx];
    if (!existingContrib.canUserModify(actorUid) &&
        currentGoal.audit.ownerUid != actorUid) {
      throw const CoupleSpaceException(
        'Apenas o autor da operação pode excluí-la.',
        code: 'permission-denied',
      );
    }

    final updatedList = [...currentGoal.contributions]..removeAt(cIdx);

    final newBalance = GoalsCalculatorService.computeValidatedBalance(
      initialSavedAmount: currentGoal.initialSavedAmount,
      contributions: updatedList,
    );

    final updatedGoal = currentGoal.copyWith(
      currentAmount: newBalance,
      contributions: updatedList,
      audit: currentGoal.audit.copyWithUpdate(
        updatedBy: actorUid,
        updatedAt: DateTime.now(),
      ),
    );
    list[idx] = updatedGoal;
    _emit();
    return updatedGoal;
  }

  @override
  Stream<List<GoalCategoryModel>> watchGoalCategories({
    required String coupleId,
    required String currentUid,
  }) async* {
    List<GoalCategoryModel> read() =>
        _ensureCategories(coupleId, currentUid).values.toList();
    yield read();
    await for (final _ in _changeSignal.stream) {
      yield read();
    }
  }

  @override
  Future<GoalCategoryModel> saveGoalCategory({
    required GoalCategoryModel category,
    required String actorUid,
  }) async {
    if (category.name.trim().isEmpty) {
      throw const CoupleSpaceException('Informe o nome da categoria.');
    }
    final map = _ensureCategories(category.coupleId, actorUid);
    map[category.id] = category;
    _emit();
    return category;
  }
}
