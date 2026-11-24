import 'finance_budget_model.dart';

/// Ponto de evolução mensal de receitas, despesas e saldo líquido.
class MonthlyEvolutionPoint {
  const MonthlyEvolutionPoint({
    required this.monthKey,
    required this.monthShortLabel,
    required this.incomeTotal,
    required this.expenseTotal,
  });

  final String monthKey;
  final String monthShortLabel;
  final double incomeTotal;
  final double expenseTotal;

  double get netResult => incomeTotal - expenseTotal;
}

/// Relatório e Resumo Consolidado do Módulo Financeiro (Etapa 2).
class MonthlyFinanceReport {
  const MonthlyFinanceReport({
    required this.monthKey,
    required this.userIndividualBalance,
    required this.partnerIndividualBalance,
    required this.sharedCoupleBalance,
    required this.monthlyIncomeTotal,
    required this.monthlyExpenseTotal,
    required this.previousMonthIncomeTotal,
    required this.previousMonthExpenseTotal,
    required this.expensesByCategory,
    required this.partnerAShareTotal,
    required this.partnerBShareTotal,
    required this.partnerAPaidTotal,
    required this.partnerBPaidTotal,
    required this.overallBudgetLimit,
    required this.categoryBudgetStatuses,
    required this.sixMonthsEvolution,
    required this.partnerAIndividualExpenses,
    required this.partnerBIndividualExpenses,
    required this.sharedExpensesTotal,
  });

  final String monthKey;
  final double userIndividualBalance;
  final double partnerIndividualBalance;
  final double sharedCoupleBalance;

  final double monthlyIncomeTotal;
  final double monthlyExpenseTotal;
  double get monthlyNetResult => monthlyIncomeTotal - monthlyExpenseTotal;

  final double previousMonthIncomeTotal;
  final double previousMonthExpenseTotal;
  double get previousMonthNetResult =>
      previousMonthIncomeTotal - previousMonthExpenseTotal;

  /// Variação percentual das despesas em relação ao mês anterior.
  double get expenseComparisonPercentVsPreviousMonth {
    if (previousMonthExpenseTotal <= 0) {
      return monthlyExpenseTotal > 0 ? 100.0 : 0.0;
    }
    return ((monthlyExpenseTotal - previousMonthExpenseTotal) /
            previousMonthExpenseTotal) *
        100.0;
  }

  final Map<String, double> expensesByCategory;

  /// Valores devidos e já pagos na divisão de despesas (50/50, Personalizada, Único).
  final double partnerAShareTotal;
  final double partnerBShareTotal;
  final double partnerAPaidTotal;
  final double partnerBPaidTotal;

  double get partnerARemainingToPay =>
      (partnerAShareTotal - partnerAPaidTotal).clamp(0.0, double.infinity);

  double get partnerBRemainingToPay =>
      (partnerBShareTotal - partnerBPaidTotal).clamp(0.0, double.infinity);

  /// Orçamento Mensal Geral vs. Gasto Real.
  final double overallBudgetLimit;

  double get overallBudgetUsageRatio => overallBudgetLimit <= 0
      ? 0.0
      : (monthlyExpenseTotal / overallBudgetLimit);

  int get overallBudgetPercentageUsed =>
      (overallBudgetUsageRatio * 100).round();

  BudgetAlertLevel get overallBudgetAlertLevel =>
      BudgetAlertLevel.fromRatio(overallBudgetUsageRatio);

  final List<CategoryBudgetStatus> categoryBudgetStatuses;
  final List<MonthlyEvolutionPoint> sixMonthsEvolution;

  /// Comparativo entre integrantes e despesas compartilhadas.
  final double partnerAIndividualExpenses;
  final double partnerBIndividualExpenses;
  final double sharedExpensesTotal;
}
