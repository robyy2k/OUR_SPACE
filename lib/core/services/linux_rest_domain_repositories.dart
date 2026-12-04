import '../../features/finance/data/models/finance_transaction_model.dart';
import '../../features/finance/data/repositories/finance_repository.dart';
import '../../features/goals/data/models/detailed_goal_model.dart';
import '../../features/goals/data/models/goal_contribution_model.dart';
import '../../features/goals/data/repositories/goals_repository.dart';
import '../../features/planning/data/models/planning_event_model.dart';
import '../../features/planning/data/models/planning_task_model.dart';
import '../../features/planning/data/repositories/planning_repository.dart';
import '../models/visibility_scope.dart';
import 'linux_firestore_rest_client.dart';

bool _isVisible(VisibilityScope scope, String ownerUid, String viewerUid) =>
    scope != VisibilityScope.privateScope || ownerUid == viewerUid;

/// Implementação REST de [FinanceRepository] para Linux Desktop (plano Spark).
class LinuxRestFinanceRepository extends InMemoryFinanceRepository {
  LinuxRestFinanceRepository({LinuxFirestoreRestClient? client})
      : _db = client ?? LinuxFirestoreRestClient.instance;

  final LinuxFirestoreRestClient _db;

  @override
  Stream<List<FinanceTransactionModel>> watchTransactions({
    required String coupleId,
    required String currentUid,
  }) {
    return _db
        .watchCollection('couples/$coupleId/transactions')
        .map((docs) {
      final list = docs
          .map((d) => FinanceTransactionModel.fromFirestore(d))
          .where((t) =>
              _isVisible(t.audit.visibility, t.audit.ownerUid, currentUid))
          .toList()
        ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));
      return list;
    });
  }

  @override
  Future<FinanceTransactionModel> createTransaction(
    FinanceTransactionModel transaction,
  ) async {
    await _db.setDocument(
      'couples/${transaction.coupleId}/transactions/${transaction.id}',
      transaction.toFirestoreStage2Map(),
    );
    return transaction;
  }

  @override
  Future<FinanceTransactionModel> updateTransaction({
    required FinanceTransactionModel updated,
    required String actorUid,
  }) async {
    await _db.setDocument(
      'couples/${updated.coupleId}/transactions/${updated.id}',
      updated.toFirestoreUpdateMap(),
    );
    return updated;
  }

  @override
  Future<void> deleteTransaction({
    required FinanceTransactionModel transaction,
    required String actorUid,
  }) async {
    await _db.deleteDocument(
      'couples/${transaction.coupleId}/transactions/${transaction.id}',
    );
  }
}

/// Implementação REST de [GoalsRepository] para Linux Desktop (plano Spark).
class LinuxRestGoalsRepository extends InMemoryGoalsRepository {
  LinuxRestGoalsRepository({LinuxFirestoreRestClient? client})
      : _db = client ?? LinuxFirestoreRestClient.instance;

  final LinuxFirestoreRestClient _db;

  @override
  Stream<List<DetailedGoalModel>> watchGoals({
    required String coupleId,
    required String currentUid,
  }) {
    return _db.watchCollection('couples/$coupleId/goals').map((docs) {
      return docs
          .map((d) => DetailedGoalModel.fromFirestore(d))
          .where((g) =>
              _isVisible(g.audit.visibility, g.audit.ownerUid, currentUid))
          .toList();
    });
  }

  @override
  Future<DetailedGoalModel> createGoal(DetailedGoalModel goal) async {
    await _db.setDocument(
      'couples/${goal.coupleId}/goals/${goal.id}',
      goal.toFirestoreCreateMap(),
    );
    return goal;
  }

  @override
  Future<DetailedGoalModel> updateGoal({
    required DetailedGoalModel updated,
    required String actorUid,
  }) async {
    await _db.setDocument(
      'couples/${updated.coupleId}/goals/${updated.id}',
      updated.toFirestoreUpdateMap(),
    );
    return updated;
  }

  @override
  Future<void> deleteGoal({
    required DetailedGoalModel goal,
    required String actorUid,
  }) async {
    await _db.deleteDocument('couples/${goal.coupleId}/goals/${goal.id}');
  }

  @override
  Future<DetailedGoalModel> addContribution({
    required String coupleId,
    required String goalId,
    required GoalContributionModel contribution,
    required String actorUid,
  }) async {
    await _db.setDocument(
      'couples/$coupleId/goals/$goalId/contributions/${contribution.id}',
      contribution.toFirestoreSubcollectionMap(),
    );
    final goalDoc = await _db.getDocument('couples/$coupleId/goals/$goalId');
    final goal = DetailedGoalModel.fromFirestore(goalDoc ?? {'id': goalId});
    final nextSaved = goal.currentAmount + contribution.amount;
    final updated = goal.copyWith(
      currentAmount: nextSaved < 0 ? 0 : nextSaved,
      audit: goal.audit.copyWithUpdate(updatedBy: actorUid),
    );
    await _db.setDocument(
      'couples/$coupleId/goals/$goalId',
      updated.toFirestoreUpdateMap(),
    );
    return updated;
  }
}

/// Implementação REST de [PlanningRepository] para Linux Desktop (plano Spark).
class LinuxRestPlanningRepository extends InMemoryPlanningRepository {
  LinuxRestPlanningRepository({LinuxFirestoreRestClient? client})
      : _db = client ?? LinuxFirestoreRestClient.instance;

  final LinuxFirestoreRestClient _db;

  @override
  Stream<List<DetailedPlanningEventModel>> watchEvents({
    required String coupleId,
    required String viewerUid,
  }) {
    return _db.watchCollection('couples/$coupleId/events').map((docs) {
      return docs
          .map((d) => DetailedPlanningEventModel.fromFirestoreMap(d))
          .where((e) => _isVisible(e.scope, e.ownerUid, viewerUid))
          .toList();
    });
  }

  @override
  Future<DetailedPlanningEventModel> createEvent({
    required DetailedPlanningEventModel event,
  }) async {
    await _db.setDocument(
      'couples/${event.coupleId}/events/${event.id}',
      event.toFirestoreCreateMap(),
    );
    return event;
  }

  @override
  Future<void> deleteEvent({
    required DetailedPlanningEventModel event,
    required String actorUid,
    RecurringEditScope deleteScope = RecurringEditScope.entireSeries,
    String? occurrenceDateKey,
  }) async {
    await _db.deleteDocument('couples/${event.coupleId}/events/${event.id}');
  }

  @override
  Stream<List<DetailedTaskModel>> watchTasks({
    required String coupleId,
    required String viewerUid,
  }) {
    return _db.watchCollection('couples/$coupleId/tasks').map((docs) {
      return docs
          .map((d) => DetailedTaskModel.fromFirestoreMap(d))
          .where((t) => _isVisible(t.scope, t.ownerUid, viewerUid))
          .toList();
    });
  }

  @override
  Future<DetailedTaskModel> createTask({
    required DetailedTaskModel task,
  }) async {
    await _db.setDocument(
      'couples/${task.coupleId}/tasks/${task.id}',
      task.toFirestoreTaskCreateMap(),
    );
    return task;
  }

  @override
  Future<DetailedTaskModel> updateTask({
    required DetailedTaskModel task,
  }) async {
    await _db.setDocument(
      'couples/${task.coupleId}/tasks/${task.id}',
      task.toFirestoreTaskUpdateMap(),
    );
    return task;
  }

  @override
  Future<void> deleteTask({
    required String coupleId,
    required String taskId,
    required String actorUid,
    required String taskTitle,
    required VisibilityScope scope,
  }) async {
    await _db.deleteDocument('couples/$coupleId/tasks/$taskId');
  }
}
