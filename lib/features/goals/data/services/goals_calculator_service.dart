import '../../../../core/models/visibility_scope.dart';
import '../../../auth_and_profile/data/repositories/couple_auth_repository.dart';
import '../models/detailed_goal_model.dart';
import '../models/goal_contribution_model.dart';

/// Filtros oficiais de organização das Metas (Seção 5).
enum GoalFilterType {
  all(label: 'Todas'),
  shared(label: 'Compartilhadas'),
  mine(label: 'Minhas metas'),
  partner(label: 'Metas do parceiro'),
  inProgress(label: 'Em andamento'),
  completed(label: 'Concluídas'),
  archived(label: 'Arquivadas');

  const GoalFilterType({required this.label});
  final String label;
}

/// Critérios de ordenação de Metas (Seção 5).
enum GoalSortOrder {
  byProgress(label: 'Progresso'),
  byDeadline(label: 'Prazo'),
  byAmount(label: 'Valor');

  const GoalSortOrder({required this.label});
  final String label;
}

/// Resumo de Metas integrado ao Dashboard Principal (Seção 6).
class GoalsDashboardSummary {
  const GoalsDashboardSummary({
    required this.sharedInProgressGoals,
    required this.topProgressGoals,
    required this.nextGoalToReach,
    required this.totalAccumulatedInSharedGoals,
    required this.recentlyUpdatedGoals,
  });

  final List<DetailedGoalModel> sharedInProgressGoals;
  final List<DetailedGoalModel> topProgressGoals;
  final DetailedGoalModel? nextGoalToReach;
  final double totalAccumulatedInSharedGoals;
  final List<DetailedGoalModel> recentlyUpdatedGoals;
}

/// Serviço de cálculo, validação de saldo e organização de Metas (Etapa 3).
class GoalsCalculatorService {
  const GoalsCalculatorService._();

  /// Calcula e valida o novo saldo acumulado a partir do valor inicial e da
  /// lista de contribuições/retiradas, impedindo saldo negativo.
  static double computeValidatedBalance({
    required double initialSavedAmount,
    required List<GoalContributionModel> contributions,
  }) {
    if (initialSavedAmount < 0) {
      throw const CoupleSpaceException(
        'O valor inicial guardado não pode ser negativo.',
      );
    }
    double balance = initialSavedAmount;
    final chronological = List<GoalContributionModel>.from(contributions)
      ..sort((a, b) => a.operationDate.compareTo(b.operationDate));

    for (final c in chronological) {
      if (c.amount <= 0) {
        throw const CoupleSpaceException(
          'O valor da operação deve ser maior que zero.',
        );
      }
      balance += c.signedAmount;
    }

    if (balance < -0.0001) {
      throw const CoupleSpaceException(
        'Operação rejeitada: a retirada deixaria o saldo da meta negativo.',
      );
    }
    return double.parse(balance.clamp(0.0, double.infinity).toStringAsFixed(2));
  }

  /// Constrói o resumo integrado para o Dashboard Principal (Seção 6).
  static GoalsDashboardSummary buildDashboardSummary(
    List<DetailedGoalModel> visibleGoals,
  ) {
    final activeGoals = visibleGoals.where((g) => !g.isArchived).toList();

    final sharedGoals = activeGoals
        .where(
          (g) => g.isSharedType || g.audit.visibility == VisibilityScope.shared,
        )
        .toList();

    final sharedInProgress =
        sharedGoals.where((g) => !g.isCompleted).toList();

    final totalSharedAccumulated =
        sharedGoals.fold(0.0, (sum, g) => sum + g.currentAmount);

    final topProgress = List<DetailedGoalModel>.from(activeGoals)
      ..sort((a, b) => b.exactProgressRatio.compareTo(a.exactProgressRatio));

    final inProgressCandidates =
        activeGoals.where((g) => !g.isCompleted).toList()
          ..sort((a, b) {
            final cmpRatio =
                b.exactProgressRatio.compareTo(a.exactProgressRatio);
            if (cmpRatio != 0) return cmpRatio;
            return a.remainingAmount.compareTo(b.remainingAmount);
          });

    final recentlyUpdated = List<DetailedGoalModel>.from(activeGoals)
      ..sort((a, b) => b.audit.updatedAt.compareTo(a.audit.updatedAt));

    return GoalsDashboardSummary(
      sharedInProgressGoals: sharedInProgress,
      topProgressGoals: topProgress.take(3).toList(),
      nextGoalToReach:
          inProgressCandidates.isNotEmpty ? inProgressCandidates.first : null,
      totalAccumulatedInSharedGoals: totalSharedAccumulated,
      recentlyUpdatedGoals: recentlyUpdated.take(3).toList(),
    );
  }

  /// Aplica filtros, pesquisa textual e ordenação (Seção 5).
  static List<DetailedGoalModel> filterAndSortGoals({
    required List<DetailedGoalModel> visibleGoals,
    required GoalFilterType filter,
    required GoalSortOrder sortOrder,
    required String currentViewerUid,
    required String partnerUid,
    String searchQuery = '',
  }) {
    final cleanQuery = searchQuery.trim().toLowerCase();

    final filtered = visibleGoals.where((g) {
      if (filter == GoalFilterType.archived) {
        if (!g.isArchived) return false;
      } else {
        if (g.isArchived) return false;
      }

      switch (filter) {
        case GoalFilterType.all:
        case GoalFilterType.archived:
          break;
        case GoalFilterType.shared:
          if (!g.isSharedType &&
              g.audit.visibility != VisibilityScope.shared) {
            return false;
          }
        case GoalFilterType.mine:
          if (g.audit.ownerUid != currentViewerUid &&
              g.responsibleUid != currentViewerUid) {
            return false;
          }
        case GoalFilterType.partner:
          if (g.audit.ownerUid != partnerUid &&
              g.responsibleUid != partnerUid) {
            return false;
          }
        case GoalFilterType.inProgress:
          if (g.isCompleted) return false;
        case GoalFilterType.completed:
          if (!g.isCompleted) return false;
      }

      if (cleanQuery.isNotEmpty) {
        final matchTitle = g.title.toLowerCase().contains(cleanQuery);
        final matchDesc = g.description.toLowerCase().contains(cleanQuery);
        final matchCat = g.categoryName.toLowerCase().contains(cleanQuery);
        if (!matchTitle && !matchDesc && !matchCat) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      return switch (sortOrder) {
        GoalSortOrder.byProgress =>
          b.exactProgressRatio.compareTo(a.exactProgressRatio),
        GoalSortOrder.byDeadline => a.endDate.compareTo(b.endDate),
        GoalSortOrder.byAmount => b.targetAmount.compareTo(a.targetAmount),
      };
    });

    return filtered;
  }
}
