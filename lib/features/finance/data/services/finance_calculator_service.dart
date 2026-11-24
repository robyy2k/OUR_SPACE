import '../../../../core/models/visibility_scope.dart';
import '../models/finance_budget_model.dart';
import '../models/finance_summary_model.dart';
import '../models/finance_transaction_model.dart';

/// Serviço de domínio responsável por todos os cálculos financeiros do casal:
/// - Saldos individuais (usuário e parceiro) e saldo compartilhado
/// - Receitas, despesas e resultado mensal + comparação com o mês anterior
/// - Divisão de despesas (50/50, Personalizada e Responsável Único)
/// - Distribuição por categoria e alertas de orçamento (≥ 80% e > 100%)
/// - Evolução mensal nos últimos 6 meses
class FinanceCalculatorService {
  const FinanceCalculatorService._();

  static const List<String> _monthShortNames = [
    'Jan',
    'Fev',
    'Mar',
    'Abr',
    'Mai',
    'Jun',
    'Jul',
    'Ago',
    'Set',
    'Out',
    'Nov',
    'Dez',
  ];

  static String formatMonthKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';

  static String previousMonthKey(String currentMonthKey) {
    final parts = currentMonthKey.split('-');
    if (parts.length != 2) return currentMonthKey;
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final prevDate = DateTime(year, month - 1, 1);
    return formatMonthKey(prevDate);
  }

  static MonthlyFinanceReport buildMonthlyReport({
    required List<FinanceTransactionModel> visibleTransactions,
    required String targetMonthKey,
    required String currentViewerUid,
    required String partnerUid,
    required String partnerAUid,
    required String partnerBUid,
    FinanceBudgetModel? monthlyBudget,
  }) {
    // 1. Cálculo dos saldos globais (a partir de todas as movimentações visíveis)
    double sharedBalance = 0.0;
    double userBalance = 0.0;
    double partnerBalance = 0.0;

    for (final tx in visibleTransactions) {
      final signed = tx.isIncome ? tx.amount : -tx.amount;
      if (tx.audit.visibility == VisibilityScope.shared) {
        sharedBalance += signed;
      } else if (tx.audit.ownerUid == currentViewerUid) {
        userBalance += signed;
      } else if (tx.audit.ownerUid == partnerUid) {
        partnerBalance += signed;
      }
    }

    // 2. Filtro do mês selecionado e do mês imediatamente anterior
    final prevKey = previousMonthKey(targetMonthKey);
    final monthTransactions = visibleTransactions
        .where((tx) => tx.monthKey == targetMonthKey)
        .toList();
    final prevMonthTransactions = visibleTransactions
        .where((tx) => tx.monthKey == prevKey)
        .toList();

    double monthlyIncome = 0.0;
    double monthlyExpense = 0.0;
    final expensesByCategory = <String, double>{};

    double partnerAShareTotal = 0.0;
    double partnerBShareTotal = 0.0;
    double partnerAPaidTotal = 0.0;
    double partnerBPaidTotal = 0.0;

    double partnerAIndividualExp = 0.0;
    double partnerBIndividualExp = 0.0;
    double sharedExpTotal = 0.0;

    for (final tx in monthTransactions) {
      if (tx.isIncome) {
        monthlyIncome += tx.amount;
      } else {
        monthlyExpense += tx.amount;
        expensesByCategory[tx.categoryName] =
            (expensesByCategory[tx.categoryName] ?? 0.0) + tx.amount;

        if (tx.audit.visibility == VisibilityScope.shared) {
          sharedExpTotal += tx.amount;
        } else if (tx.audit.ownerUid == partnerAUid) {
          partnerAIndividualExp += tx.amount;
        } else if (tx.audit.ownerUid == partnerBUid) {
          partnerBIndividualExp += tx.amount;
        }

        final split = tx.split;
        if (split != null) {
          partnerAShareTotal += split.partnerAShareAmount;
          partnerBShareTotal += split.partnerBShareAmount;
          partnerAPaidTotal += split.partnerAPaidAmount;
          partnerBPaidTotal += split.partnerBPaidAmount;
        } else {
          if (tx.responsibleUid == partnerAUid) {
            partnerAShareTotal += tx.amount;
            partnerAPaidTotal += tx.amount;
          } else {
            partnerBShareTotal += tx.amount;
            partnerBPaidTotal += tx.amount;
          }
        }
      }
    }

    final prevIncome = prevMonthTransactions
        .where((tx) => tx.isIncome)
        .fold(0.0, (s, tx) => s + tx.amount);
    final prevExpense = prevMonthTransactions
        .where((tx) => !tx.isIncome)
        .fold(0.0, (s, tx) => s + tx.amount);

    // 3. Orçamentos por categoria e geral
    final overallLimit = monthlyBudget?.overallMonthlyLimit ?? 0.0;
    final categoryLimits =
        monthlyBudget?.categoryLimits ?? const <String, double>{};
    final allCategoryKeys = <String>{
      ...categoryLimits.keys,
      ...expensesByCategory.keys,
    };

    final categoryBudgetStatuses = <CategoryBudgetStatus>[];
    for (final catName in allCategoryKeys) {
      final limit = categoryLimits[catName] ?? 0.0;
      if (limit <= 0) continue;
      final spent = expensesByCategory[catName] ?? 0.0;
      categoryBudgetStatuses.add(
        CategoryBudgetStatus(
          categoryName: catName,
          limitAmount: limit,
          spentAmount: spent,
        ),
      );
    }
    categoryBudgetStatuses.sort(
      (a, b) => b.usageRatio.compareTo(a.usageRatio),
    );

    // 4. Série de evolução dos últimos 6 meses até targetMonthKey
    final parts = targetMonthKey.split('-');
    final refYear = int.tryParse(parts.first) ?? DateTime.now().year;
    final refMonth =
        parts.length > 1 ? (int.tryParse(parts[1]) ?? DateTime.now().month) : 11;

    final sixMonths = <MonthlyEvolutionPoint>[];
    for (int i = 5; i >= 0; i--) {
      final dt = DateTime(refYear, refMonth - i, 1);
      final mKey = formatMonthKey(dt);
      final mLabel = _monthShortNames[(dt.month - 1).clamp(0, 11)];

      double mInc = 0.0;
      double mExp = 0.0;
      for (final tx in visibleTransactions) {
        if (tx.monthKey == mKey) {
          if (tx.isIncome) {
            mInc += tx.amount;
          } else {
            mExp += tx.amount;
          }
        }
      }
      sixMonths.add(
        MonthlyEvolutionPoint(
          monthKey: mKey,
          monthShortLabel: mLabel,
          incomeTotal: mInc,
          expenseTotal: mExp,
        ),
      );
    }

    return MonthlyFinanceReport(
      monthKey: targetMonthKey,
      userIndividualBalance: userBalance,
      partnerIndividualBalance: partnerBalance,
      sharedCoupleBalance: sharedBalance,
      monthlyIncomeTotal: monthlyIncome,
      monthlyExpenseTotal: monthlyExpense,
      previousMonthIncomeTotal: prevIncome,
      previousMonthExpenseTotal: prevExpense,
      expensesByCategory: expensesByCategory,
      partnerAShareTotal: partnerAShareTotal,
      partnerBShareTotal: partnerBShareTotal,
      partnerAPaidTotal: partnerAPaidTotal,
      partnerBPaidTotal: partnerBPaidTotal,
      overallBudgetLimit: overallLimit,
      categoryBudgetStatuses: categoryBudgetStatuses,
      sixMonthsEvolution: sixMonths,
      partnerAIndividualExpenses: partnerAIndividualExp,
      partnerBIndividualExpenses: partnerBIndividualExp,
      sharedExpensesTotal: sharedExpTotal,
    );
  }
}
