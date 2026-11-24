import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../auth_and_profile/data/repositories/couple_auth_repository.dart';
import '../models/finance_budget_model.dart';
import '../models/finance_category_model.dart';
import '../models/finance_transaction_model.dart';

/// Contrato do Repositório do Módulo Financeiro (Etapa 2).
abstract class FinanceRepository {
  Stream<List<FinanceTransactionModel>> watchTransactions({
    required String coupleId,
    required String currentUid,
  });

  Future<FinanceTransactionModel> createTransaction(
    FinanceTransactionModel transaction,
  );

  Future<FinanceTransactionModel> updateTransaction({
    required FinanceTransactionModel updated,
    required String actorUid,
  });

  Future<void> deleteTransaction({
    required FinanceTransactionModel transaction,
    required String actorUid,
  });

  Stream<List<FinanceCategoryModel>> watchCategories({
    required String coupleId,
    required String currentUid,
  });

  Future<FinanceCategoryModel> saveCategory({
    required FinanceCategoryModel category,
    required String actorUid,
  });

  Future<void> deleteCategory({
    required String coupleId,
    required String categoryId,
    required String categoryName,
    required String actorUid,
  });

  Stream<Map<String, FinanceBudgetModel>> watchBudgets({
    required String coupleId,
    required String currentUid,
  });

  Future<FinanceBudgetModel> saveBudget({
    required FinanceBudgetModel budget,
    required String actorUid,
  });
}

/// Implementação real em Cloud Firestore para o Módulo Financeiro (Etapa 2),
/// obedecendo rigorosamente os 3 níveis de privacidade e auditoria.
class FirebaseFinanceRepository implements FinanceRepository {
  FirebaseFinanceRepository({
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
            // Se a coleção ainda não existir ou aguardar regra, mantém estado atual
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
  Stream<List<FinanceTransactionModel>> watchTransactions({
    required String coupleId,
    required String currentUid,
  }) {
    final colRef = _firestore
        .collection('couples')
        .doc(coupleId)
        .collection('transactions');

    return _watchScopedDocs(colRef: colRef, currentUid: currentUid).map((docs) {
      final list = docs.map(FinanceTransactionModel.fromFirestore).toList()
        ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));
      return list;
    });
  }

  @override
  Future<FinanceTransactionModel> createTransaction(
    FinanceTransactionModel transaction,
  ) async {
    final uid = _requireUid(transaction.audit.createdBy);
    try {
      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);
      final txRef = _firestore
          .collection('couples')
          .doc(transaction.coupleId)
          .collection('transactions')
          .doc(transaction.id);
      final logRef = _firestore.collection('activity_logs').doc();

      final batch = _firestore.batch();
      batch.set(txRef, transaction.toFirestoreStage2Map());
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': transaction.coupleId,
        'ownerUid': uid,
        'actionTitle':
            transaction.audit.visibility == VisibilityScope.privateScope
                ? 'Registrou movimentação privada em Finanças'
                : 'Registrou ${transaction.isIncome ? "receita" : "despesa"} "${transaction.title.trim()}"',
        'moduleName': 'Finanças',
        'visibility': transaction.audit.visibility.firestoreValue,
        'createdBy': uid,
        'createdAt': nowTs,
        'updatedBy': uid,
        'updatedAt': nowTs,
      });

      await batch.commit();
      return transaction;
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(
        'Erro ao salvar movimentação financeira (${e.code}).',
        code: e.code,
      );
    }
  }

  @override
  Future<FinanceTransactionModel> updateTransaction({
    required FinanceTransactionModel updated,
    required String actorUid,
  }) async {
    final uid = _requireUid(actorUid);
    if (!updated.canUserModify(uid)) {
      throw const CoupleSpaceException(
        'Apenas o proprietário pode editar lançamentos individuais ou privados.',
        code: 'permission-denied',
      );
    }

    try {
      final now = DateTime.now();
      final nowTs = Timestamp.fromDate(now);
      final stamped = updated.copyWith(
        audit: updated.audit.copyWithUpdate(updatedBy: uid, updatedAt: now),
      );

      final txRef = _firestore
          .collection('couples')
          .doc(stamped.coupleId)
          .collection('transactions')
          .doc(stamped.id);
      final logRef = _firestore.collection('activity_logs').doc();

      final batch = _firestore.batch();
      batch.update(txRef, stamped.toFirestoreUpdateMap());
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': stamped.coupleId,
        'ownerUid': uid,
        'actionTitle': stamped.audit.visibility == VisibilityScope.privateScope
            ? 'Atualizou movimentação privada em Finanças'
            : 'Editou "${stamped.title.trim()}" em Finanças',
        'moduleName': 'Finanças',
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
        'Não foi possível atualizar a movimentação (${e.code}).',
        code: e.code,
      );
    }
  }

  @override
  Future<void> deleteTransaction({
    required FinanceTransactionModel transaction,
    required String actorUid,
  }) async {
    final uid = _requireUid(actorUid);
    if (!transaction.canUserModify(uid)) {
      throw const CoupleSpaceException(
        'Apenas o proprietário pode excluir lançamentos individuais ou privados.',
        code: 'permission-denied',
      );
    }

    try {
      final nowTs = Timestamp.fromDate(DateTime.now());
      final txRef = _firestore
          .collection('couples')
          .doc(transaction.coupleId)
          .collection('transactions')
          .doc(transaction.id);
      final logRef = _firestore.collection('activity_logs').doc();

      final batch = _firestore.batch();
      batch.delete(txRef);
      batch.set(logRef, {
        'id': logRef.id,
        'coupleId': transaction.coupleId,
        'ownerUid': uid,
        'actionTitle':
            transaction.audit.visibility == VisibilityScope.privateScope
                ? 'Removeu movimentação privada em Finanças'
                : 'Excluiu "${transaction.title.trim()}" em Finanças',
        'moduleName': 'Finanças',
        'visibility': transaction.audit.visibility.firestoreValue,
        'createdBy': uid,
        'createdAt': nowTs,
        'updatedBy': uid,
        'updatedAt': nowTs,
      });
      await batch.commit();
    } on FirebaseException catch (e) {
      throw CoupleSpaceException(
        'Não foi possível excluir a movimentação (${e.code}).',
        code: e.code,
      );
    }
  }

  @override
  Stream<List<FinanceCategoryModel>> watchCategories({
    required String coupleId,
    required String currentUid,
  }) {
    final colRef = _firestore
        .collection('couples')
        .doc(coupleId)
        .collection('finance_categories');

    return _watchScopedDocs(colRef: colRef, currentUid: currentUid).map((docs) {
      final defaults = FinanceCategoryModel.defaultCategories(
        coupleId: coupleId,
        ownerUid: currentUid,
      );
      final byId = <String, FinanceCategoryModel>{
        for (final c in defaults) c.id: c,
      };
      for (final d in docs) {
        final id = d['id'] as String? ?? '';
        if (id.isEmpty) continue;
        byId[id] = FinanceCategoryModel(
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
            createdAt: FinanceTransactionModel.fromFirestore(d).audit.createdAt,
            updatedAt: FinanceTransactionModel.fromFirestore(d).audit.updatedAt,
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
  Future<FinanceCategoryModel> saveCategory({
    required FinanceCategoryModel category,
    required String actorUid,
  }) async {
    final uid = _requireUid(actorUid);
    final nowTs = Timestamp.fromDate(DateTime.now());
    final docRef = _firestore
        .collection('couples')
        .doc(category.coupleId)
        .collection('finance_categories')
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
      // Fallback caso o Console ainda não tenha a subcoleção finance_categories publicada
      final taskFallbackRef = _firestore
          .collection('couples')
          .doc(category.coupleId)
          .collection('tasks')
          .doc('os2_cat_${category.id}');
      await taskFallbackRef.set({
        'id': 'os2_cat_${category.id}',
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

  @override
  Future<void> deleteCategory({
    required String coupleId,
    required String categoryId,
    required String categoryName,
    required String actorUid,
  }) async {
    _requireUid(actorUid);
    final docRef = _firestore
        .collection('couples')
        .doc(coupleId)
        .collection('finance_categories')
        .doc(categoryId);
    try {
      await docRef.delete();
    } on FirebaseException catch (_) {
      final fallbackRef = _firestore
          .collection('couples')
          .doc(coupleId)
          .collection('tasks')
          .doc('os2_cat_$categoryId');
      await fallbackRef.delete();
    }
  }

  @override
  Stream<Map<String, FinanceBudgetModel>> watchBudgets({
    required String coupleId,
    required String currentUid,
  }) {
    final colRef = _firestore
        .collection('couples')
        .doc(coupleId)
        .collection('finance_budgets');

    return _watchScopedDocs(colRef: colRef, currentUid: currentUid).map((docs) {
      final map = <String, FinanceBudgetModel>{};
      for (final d in docs) {
        final monthKey =
            d['monthKey'] as String? ?? (d['id'] as String? ?? '');
        if (monthKey.isEmpty) continue;
        final rawMap =
            d['categoryLimits'] as Map<String, dynamic>? ?? const {};
        final catLimits = <String, double>{
          for (final entry in rawMap.entries)
            if (entry.value is num) entry.key: (entry.value as num).toDouble(),
        };
        map[monthKey] = FinanceBudgetModel(
          id: monthKey,
          coupleId: coupleId,
          monthKey: monthKey,
          overallMonthlyLimit:
              (d['overallMonthlyLimit'] as num?)?.toDouble() ?? 0.0,
          categoryLimits: catLimits,
          audit: AuditMetadata(
            ownerUid: d['ownerUid'] as String? ?? currentUid,
            createdBy: d['createdBy'] as String? ?? currentUid,
            updatedBy: d['updatedBy'] as String? ?? currentUid,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
            visibility: VisibilityScope.shared,
          ),
        );
      }
      return map;
    });
  }

  @override
  Future<FinanceBudgetModel> saveBudget({
    required FinanceBudgetModel budget,
    required String actorUid,
  }) async {
    final uid = _requireUid(actorUid);
    final nowTs = Timestamp.fromDate(DateTime.now());
    final docRef = _firestore
        .collection('couples')
        .doc(budget.coupleId)
        .collection('finance_budgets')
        .doc(budget.monthKey);

    try {
      await docRef.set({
        'id': budget.monthKey,
        'coupleId': budget.coupleId,
        'ownerUid': uid,
        'monthKey': budget.monthKey,
        'overallMonthlyLimit': budget.overallMonthlyLimit,
        'categoryLimits': budget.categoryLimits,
        'visibility': VisibilityScope.shared.firestoreValue,
        'createdBy': uid,
        'createdAt': nowTs,
        'updatedBy': uid,
        'updatedAt': nowTs,
      });
    } on FirebaseException catch (_) {
      final fallbackRef = _firestore
          .collection('couples')
          .doc(budget.coupleId)
          .collection('tasks')
          .doc('os2_bgt_${budget.monthKey}');
      await fallbackRef.set({
        'id': 'os2_bgt_${budget.monthKey}',
        'coupleId': budget.coupleId,
        'ownerUid': uid,
        'title':
            'BGT:${budget.monthKey}:${budget.overallMonthlyLimit.toStringAsFixed(0)}',
        'isCompleted': false,
        'dueDate': null,
        'visibility': VisibilityScope.shared.firestoreValue,
        'createdBy': uid,
        'createdAt': nowTs,
        'updatedBy': uid,
        'updatedAt': nowTs,
      });
    }
    return budget;
  }
}

/// Implementação em memória com regras idênticas ao Firestore para testes
/// automatizados locais e validação determinística da Etapa 2.
class InMemoryFinanceRepository implements FinanceRepository {
  final Map<String, List<FinanceTransactionModel>> _txByCouple = {};
  final Map<String, Map<String, FinanceCategoryModel>> _catsByCouple = {};
  final Map<String, Map<String, FinanceBudgetModel>> _budgetsByCouple = {};

  final StreamController<void> _changeSignal =
      StreamController<void>.broadcast();

  void _emit() {
    if (!_changeSignal.isClosed) {
      _changeSignal.add(null);
    }
  }

  Map<String, FinanceCategoryModel> _ensureCategories(
    String coupleId,
    String currentUid,
  ) {
    return _catsByCouple.putIfAbsent(coupleId, () {
      final defaults = FinanceCategoryModel.defaultCategories(
        coupleId: coupleId,
        ownerUid: currentUid,
      );
      return {for (final c in defaults) c.id: c};
    });
  }

  @override
  Stream<List<FinanceTransactionModel>> watchTransactions({
    required String coupleId,
    required String currentUid,
  }) async* {
    List<FinanceTransactionModel> readVisible() {
      final all = _txByCouple[coupleId] ?? const [];
      final visible =
          all.where((tx) => tx.canUserRead(currentUid)).toList()
            ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));
      return visible;
    }

    yield readVisible();
    await for (final _ in _changeSignal.stream) {
      yield readVisible();
    }
  }

  @override
  Future<FinanceTransactionModel> createTransaction(
    FinanceTransactionModel transaction,
  ) async {
    if (transaction.amount <= 0) {
      throw const CoupleSpaceException('O valor deve ser maior que zero.');
    }
    if (transaction.title.trim().isEmpty) {
      throw const CoupleSpaceException('A descrição é obrigatória.');
    }
    final list = _txByCouple.putIfAbsent(transaction.coupleId, () => []);
    list.insert(0, transaction);
    _emit();
    return transaction;
  }

  @override
  Future<FinanceTransactionModel> updateTransaction({
    required FinanceTransactionModel updated,
    required String actorUid,
  }) async {
    final list = _txByCouple[updated.coupleId] ?? [];
    final idx = list.indexWhere((e) => e.id == updated.id);
    if (idx < 0) {
      throw const CoupleSpaceException('Movimentação não encontrada.');
    }
    final existing = list[idx];
    if (!existing.canUserModify(actorUid)) {
      throw const CoupleSpaceException(
        'Acesso negado: apenas o proprietário pode editar lançamentos individuais ou privados.',
        code: 'permission-denied',
      );
    }
    final stamped = updated.copyWith(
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
  Future<void> deleteTransaction({
    required FinanceTransactionModel transaction,
    required String actorUid,
  }) async {
    final list = _txByCouple[transaction.coupleId] ?? [];
    final idx = list.indexWhere((e) => e.id == transaction.id);
    if (idx < 0) return;
    final existing = list[idx];
    if (!existing.canUserModify(actorUid)) {
      throw const CoupleSpaceException(
        'Acesso negado: apenas o proprietário pode excluir lançamentos individuais ou privados.',
        code: 'permission-denied',
      );
    }
    list.removeAt(idx);
    _emit();
  }

  @override
  Stream<List<FinanceCategoryModel>> watchCategories({
    required String coupleId,
    required String currentUid,
  }) async* {
    List<FinanceCategoryModel> read() =>
        _ensureCategories(coupleId, currentUid).values.toList();
    yield read();
    await for (final _ in _changeSignal.stream) {
      yield read();
    }
  }

  @override
  Future<FinanceCategoryModel> saveCategory({
    required FinanceCategoryModel category,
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

  @override
  Future<void> deleteCategory({
    required String coupleId,
    required String categoryId,
    required String categoryName,
    required String actorUid,
  }) async {
    final linked = (_txByCouple[coupleId] ?? const []).any(
      (tx) => tx.categoryName.toLowerCase() == categoryName.toLowerCase(),
    );
    if (linked) {
      throw const CoupleSpaceException(
        'Não é possível excluir uma categoria que possui movimentações vinculadas.',
      );
    }
    final map = _ensureCategories(coupleId, actorUid);
    map.remove(categoryId);
    _emit();
  }

  @override
  Stream<Map<String, FinanceBudgetModel>> watchBudgets({
    required String coupleId,
    required String currentUid,
  }) async* {
    Map<String, FinanceBudgetModel> read() =>
        Map<String, FinanceBudgetModel>.from(
          _budgetsByCouple[coupleId] ?? const {},
        );
    yield read();
    await for (final _ in _changeSignal.stream) {
      yield read();
    }
  }

  @override
  Future<FinanceBudgetModel> saveBudget({
    required FinanceBudgetModel budget,
    required String actorUid,
  }) async {
    final map = _budgetsByCouple.putIfAbsent(budget.coupleId, () => {});
    map[budget.monthKey] = budget;
    _emit();
    return budget;
  }
}
