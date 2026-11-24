import '../../../../core/models/audited_record.dart';

/// Nível de alerta visual do orçamento (geral ou por categoria).
enum BudgetAlertLevel {
  normal(label: 'Dentro do planejado'),
  warningNearLimit(label: 'Próximo do limite (≥ 80%)'),
  exceeded(label: 'Limite ultrapassado (> 100%)');

  const BudgetAlertLevel({required this.label});
  final String label;

  static BudgetAlertLevel fromRatio(double ratio) {
    if (ratio > 1.0) return BudgetAlertLevel.exceeded;
    if (ratio >= 0.80) return BudgetAlertLevel.warningNearLimit;
    return BudgetAlertLevel.normal;
  }
}

/// Estado calculado do orçamento de uma categoria específica no mês.
class CategoryBudgetStatus {
  const CategoryBudgetStatus({
    required this.categoryName,
    required this.limitAmount,
    required this.spentAmount,
  });

  final String categoryName;
  final double limitAmount;
  final double spentAmount;

  double get usageRatio =>
      limitAmount <= 0 ? 0.0 : (spentAmount / limitAmount);

  double get clampedProgress => usageRatio.clamp(0.0, 1.0);

  int get percentageUsed => (usageRatio * 100).round();

  double get differenceAmount => limitAmount - spentAmount;

  BudgetAlertLevel get alertLevel => BudgetAlertLevel.fromRatio(usageRatio);
}

/// Modelo de Orçamento Mensal Geral e Limites por Categoria do Casal.
class FinanceBudgetModel {
  const FinanceBudgetModel({
    required this.id,
    required this.coupleId,
    required this.monthKey,
    required this.overallMonthlyLimit,
    required this.categoryLimits,
    required this.audit,
  });

  final String id;
  final String coupleId;
  final String monthKey; // Formato YYYY-MM
  final double overallMonthlyLimit;
  final Map<String, double> categoryLimits;
  final AuditMetadata audit;

  FinanceBudgetModel copyWith({
    double? overallMonthlyLimit,
    Map<String, double>? categoryLimits,
    AuditMetadata? audit,
  }) {
    return FinanceBudgetModel(
      id: id,
      coupleId: coupleId,
      monthKey: monthKey,
      overallMonthlyLimit: overallMonthlyLimit ?? this.overallMonthlyLimit,
      categoryLimits: categoryLimits ?? this.categoryLimits,
      audit: audit ?? this.audit,
    );
  }
}
