import '../../../../core/models/visibility_scope.dart';
import '../../../couple_experience/data/models/couple_activity_model.dart';
import '../../../couple_experience/data/models/couple_memory_model.dart';
import '../../../couple_experience/data/models/special_date_model.dart';
import '../../../couple_experience/data/models/wishlist_model.dart';
import '../../../finance/data/models/finance_budget_model.dart';
import '../../../finance/data/models/finance_transaction_model.dart';
import '../../../finance/data/services/finance_calculator_service.dart';
import '../../../goals/data/models/detailed_goal_model.dart';
import '../../../planning/data/models/planning_event_model.dart';
import '../../../planning/data/models/planning_task_model.dart';
import '../../../planning/data/models/work_shift_model.dart';
import '../../../planning/data/services/schedule_comparison_service.dart';
import '../models/our_ai_message_model.dart';
import 'our_ai_tool_validators.dart';
import 'our_ai_workspace_bridge.dart';

/// Resultado estruturado de uma ferramenta de consulta (`read tool`) da OUR AI.
class OurAiReadToolOutput {
  const OurAiReadToolOutput({
    required this.toolName,
    required this.replyText,
    required this.structuredData,
  });

  final String toolName;
  final String replyText;
  final Map<String, dynamic> structuredData;
}

/// Ferramentas estruturadas de consulta (somente leitura) integradas aos
/// módulos reais do OUR SPACE: Início, Finanças, Metas e Planejamento.
///
/// Todas as consultas filtram estritamente pelo `VisibilityScope` do registro e
/// pelo modo da conversa (`individual` vs `shared`), impedindo vazamento de
/// dados privados.
class OurAiReadTools {
  const OurAiReadTools();

  static String formatBrl(double value) {
    final abs = value.abs().toStringAsFixed(2);
    final parts = abs.split('.');
    final intPart = parts[0];
    final buf = StringBuffer();
    for (int i = 0; i < intPart.length; i++) {
      final reverseIndex = intPart.length - i;
      buf.write(intPart[i]);
      if (reverseIndex > 1 && reverseIndex % 3 == 1) {
        buf.write('.');
      }
    }
    final sign = value < 0 ? '-' : '';
    return '${sign}R\$ ${buf.toString()},${parts[1]}';
  }

  static String formatDateBr(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d/$m/${date.year}';
  }

  static String formatWeekdayPt(DateTime date) {
    const names = [
      'segunda-feira',
      'terça-feira',
      'quarta-feira',
      'quinta-feira',
      'sexta-feira',
      'sábado',
      'domingo',
    ];
    return names[(date.weekday - 1).clamp(0, 6)];
  }

  static String formatMonthLabelPt(String monthKey) {
    const months = [
      'janeiro',
      'fevereiro',
      'março',
      'abril',
      'maio',
      'junho',
      'julho',
      'agosto',
      'setembro',
      'outubro',
      'novembro',
      'dezembro',
    ];
    final parts = monthKey.split('-');
    if (parts.length != 2) return monthKey;
    final y = int.tryParse(parts[0]) ?? 2026;
    final m = int.tryParse(parts[1]) ?? 1;
    return '${months[(m - 1).clamp(0, 11)]} de $y';
  }

  List<FinanceTransactionModel> _authorizedTransactions(
    OurAiWorkspaceBridge bridge,
    OurAiThreadKind threadKind, {
    String? scopeFilter,
  }) {
    return bridge.visibleTransactions.where((tx) {
      if (!OurAiAuthorizationGuard.canReadRecordInThread(
        visibility: tx.audit.visibility,
        ownerUid: tx.audit.ownerUid,
        viewerUid: bridge.viewerUid,
        threadKind: threadKind,
      )) {
        return false;
      }
      if (scopeFilter == 'shared') {
        return tx.audit.visibility == VisibilityScope.shared;
      }
      if (scopeFilter == 'individual') {
        return tx.audit.visibility != VisibilityScope.shared &&
            tx.audit.ownerUid == bridge.viewerUid;
      }
      return true;
    }).toList();
  }

  List<DetailedGoalModel> _authorizedGoals(
    OurAiWorkspaceBridge bridge,
    OurAiThreadKind threadKind, {
    String? scopeFilter,
    bool includeArchived = false,
  }) {
    return bridge.visibleGoals.where((g) {
      if (!includeArchived && g.isArchived) return false;
      if (!OurAiAuthorizationGuard.canReadRecordInThread(
        visibility: g.audit.visibility,
        ownerUid: g.audit.ownerUid,
        viewerUid: bridge.viewerUid,
        threadKind: threadKind,
      )) {
        return false;
      }
      if (scopeFilter == 'shared') {
        return g.isSharedType || g.audit.visibility == VisibilityScope.shared;
      }
      if (scopeFilter == 'individual') {
        return !g.isSharedType && g.audit.visibility != VisibilityScope.shared;
      }
      return true;
    }).toList();
  }

  List<DetailedPlanningEventModel> _authorizedEvents(
    OurAiWorkspaceBridge bridge,
    OurAiThreadKind threadKind,
  ) {
    return bridge.visibleEvents
        .where(
          (ev) =>
              !ev.isCancelled &&
              OurAiAuthorizationGuard.canReadRecordInThread(
                visibility: ev.scope,
                ownerUid: ev.ownerUid,
                viewerUid: bridge.viewerUid,
                threadKind: threadKind,
              ),
        )
        .toList();
  }

  List<DetailedTaskModel> _authorizedTasks(
    OurAiWorkspaceBridge bridge,
    OurAiThreadKind threadKind,
  ) {
    return bridge.visibleTasks
        .where(
          (t) => OurAiAuthorizationGuard.canReadRecordInThread(
            visibility: t.scope,
            ownerUid: t.ownerUid,
            viewerUid: bridge.viewerUid,
            threadKind: threadKind,
          ),
        )
        .toList();
  }

  // ===========================================================================
  // INÍCIO
  // ===========================================================================

  OurAiReadToolOutput readHomeRoutineSummary({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final routine = bridge.routineStatusSnapshot;
    final blue = routine.blueStatus;
    final pink = routine.pinkStatus;
    final nextEnc = routine.nextEncounter;
    final authorizedEvents = _authorizedEvents(bridge, threadKind);
    final authorizedTasks = _authorizedTasks(bridge, threadKind);

    final today = DateTime(bridge.now.year, bridge.now.month, bridge.now.day);
    final next7Days = today.add(const Duration(days: 7));
    final upcomingOccurrences = <DetailedPlanningEventModel>[];
    for (final ev in authorizedEvents) {
      upcomingOccurrences.addAll(ev.expandOccurrencesInRange(today, next7Days));
    }
    upcomingOccurrences
        .sort((a, b) => a.startDateTime.compareTo(b.startDateTime));

    final pendingTasks = authorizedTasks.where((t) => !t.isCompleted).toList();
    final overdueTasks =
        pendingTasks.where((t) => t.isOverdue(bridge.now)).toList();

    final buf = StringBuffer()
      ..writeln('Resumo da rotina de ${bridge.coupleName} neste momento:')
      ..writeln('• ${blue.memberName}: ${blue.state.label} (${blue.statusDetail})')
      ..writeln('• ${pink.memberName}: ${pink.state.label} (${pink.statusDetail})');

    if (nextEnc != null) {
      buf.writeln(
        '• Próximo encontro: "${nextEnc.event.title}" em ${formatDateBr(nextEnc.event.eventDate)} (${nextEnc.event.timeRangeLabel}) — ${nextEnc.countdownHeadline}',
      );
    } else {
      buf.writeln(
        '• Próximo encontro: nenhum encontro compartilhado agendado no momento.',
      );
    }

    buf.writeln(
      '• Compromissos nos próximos 7 dias: ${upcomingOccurrences.length} | Tarefas pendentes: ${pendingTasks.length} (${overdueTasks.length} em atraso).',
    );

    if (upcomingOccurrences.isNotEmpty) {
      final first = upcomingOccurrences.first;
      buf.write(
        '• Próximo compromisso visível: "${first.title}" (${formatDateBr(first.eventDate)} às ${first.timeRangeLabel}).',
      );
    }

    return OurAiReadToolOutput(
      toolName: 'read_home_routine_summary',
      replyText: buf.toString().trim(),
      structuredData: {
        'blueStatus': blue.state.label,
        'pinkStatus': pink.state.label,
        'nextEncounterTitle': nextEnc?.event.title,
        'nextEncounterCountdown': nextEnc?.countdownHeadline,
        'upcomingEventsCount': upcomingOccurrences.length,
        'pendingTasksCount': pendingTasks.length,
        'overdueTasksCount': overdueTasks.length,
      },
    );
  }

  // ===========================================================================
  // FINANÇAS
  // ===========================================================================

  OurAiReadToolOutput readFinanceBalances({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final scopedTxs = _authorizedTransactions(bridge, threadKind);
    final monthKey = FinanceCalculatorService.formatMonthKey(bridge.now);
    final report = FinanceCalculatorService.buildMonthlyReport(
      visibleTransactions: scopedTxs,
      targetMonthKey: monthKey,
      currentViewerUid: bridge.viewerUid,
      partnerUid: bridge.partnerUid,
      partnerAUid: bridge.bluePartnerUid,
      partnerBUid: bridge.pinkPartnerUid,
      monthlyBudget: bridge.budgetForMonth(monthKey),
    );

    final buf = StringBuffer()
      ..writeln('Saldos autorizados (${threadKind == OurAiThreadKind.shared ? 'visão compartilhada' : 'sua visão autorizada'}):')
      ..writeln('• Saldo compartilhado do casal: ${formatBrl(report.sharedCoupleBalance)}');

    if (threadKind == OurAiThreadKind.individual) {
      buf.writeln(
        '• Seu saldo individual (${bridge.viewerName}): ${formatBrl(report.userIndividualBalance)}',
      );
    } else {
      final transparentTxs = scopedTxs.where(
        (tx) => tx.audit.visibility == VisibilityScope.individualTransparent,
      );
      if (transparentTxs.isNotEmpty) {
        final blueTransparent = transparentTxs
            .where((tx) => tx.audit.ownerUid == bridge.bluePartnerUid)
            .fold<double>(
              0.0,
              (s, tx) => s + (tx.isIncome ? tx.amount : -tx.amount),
            );
        final pinkTransparent = transparentTxs
            .where((tx) => tx.audit.ownerUid == bridge.pinkPartnerUid)
            .fold<double>(
              0.0,
              (s, tx) => s + (tx.isIncome ? tx.amount : -tx.amount),
            );
        if (transparentTxs
            .any((tx) => tx.audit.ownerUid == bridge.bluePartnerUid)) {
          buf.writeln(
            '• Saldo individual transparente de ${bridge.bluePartnerName}: ${formatBrl(blueTransparent)}',
          );
        }
        if (transparentTxs
            .any((tx) => tx.audit.ownerUid == bridge.pinkPartnerUid)) {
          buf.writeln(
            '• Saldo individual transparente de ${bridge.pinkPartnerName}: ${formatBrl(pinkTransparent)}',
          );
        }
      }
      buf.writeln(
        '• Lançamentos estritamente privados ficam ocultos neste Chat Compartilhado por segurança.',
      );
    }

    return OurAiReadToolOutput(
      toolName: 'read_finance_balances',
      replyText: buf.toString().trim(),
      structuredData: {
        'sharedBalance': report.sharedCoupleBalance,
        'viewerIndividualBalance': threadKind == OurAiThreadKind.individual
            ? report.userIndividualBalance
            : null,
        'monthKey': monthKey,
      },
    );
  }

  OurAiReadToolOutput readFinanceMonthlyReport({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? monthKey,
    String? scopeFilter,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final targetMonth =
        monthKey ?? FinanceCalculatorService.formatMonthKey(bridge.now);
    final scopedTxs = _authorizedTransactions(
      bridge,
      threadKind,
      scopeFilter: scopeFilter,
    );
    final budget = bridge.budgetForMonth(targetMonth);
    final report = FinanceCalculatorService.buildMonthlyReport(
      visibleTransactions: scopedTxs,
      targetMonthKey: targetMonth,
      currentViewerUid: bridge.viewerUid,
      partnerUid: bridge.partnerUid,
      partnerAUid: bridge.bluePartnerUid,
      partnerBUid: bridge.pinkPartnerUid,
      monthlyBudget: budget,
    );

    final monthTxCount =
        scopedTxs.where((tx) => tx.monthKey == targetMonth).length;
    if (monthTxCount == 0) {
      return OurAiReadToolOutput(
        toolName: 'read_finance_monthly_report',
        replyText:
            'Não há movimentações financeiras autorizadas registradas em ${formatMonthLabelPt(targetMonth)}.',
        structuredData: {
          'monthKey': targetMonth,
          'transactionCount': 0,
        },
      );
    }

    final diffVsPrev = report.expenseComparisonPercentVsPreviousMonth;
    final compLabel = report.previousMonthExpenseTotal <= 0
        ? 'sem histórico de despesas no mês anterior para comparar'
        : (diffVsPrev >= 0
            ? '${diffVsPrev.toStringAsFixed(1)}% acima do mês anterior'
            : '${diffVsPrev.abs().toStringAsFixed(1)}% abaixo do mês anterior');

    final buf = StringBuffer()
      ..writeln('Relatório financeiro de ${formatMonthLabelPt(targetMonth)}:')
      ..writeln('• Receitas: ${formatBrl(report.monthlyIncomeTotal)}')
      ..writeln('• Despesas: ${formatBrl(report.monthlyExpenseTotal)} ($compLabel)')
      ..writeln('• Resultado do mês: ${formatBrl(report.monthlyNetResult)}')
      ..writeln('• Saldo compartilhado atual: ${formatBrl(report.sharedCoupleBalance)}');

    if (threadKind == OurAiThreadKind.individual) {
      buf.writeln(
        '• Seu saldo individual: ${formatBrl(report.userIndividualBalance)}',
      );
    }
    if (report.overallBudgetLimit > 0) {
      buf.writeln(
        '• Orçamento mensal: ${formatBrl(report.monthlyExpenseTotal)} de ${formatBrl(report.overallBudgetLimit)} (${report.overallBudgetPercentageUsed}% — ${report.overallBudgetAlertLevel.label}).',
      );
    }

    return OurAiReadToolOutput(
      toolName: 'read_finance_monthly_report',
      replyText: buf.toString().trim(),
      structuredData: {
        'monthKey': targetMonth,
        'incomeTotal': report.monthlyIncomeTotal,
        'expenseTotal': report.monthlyExpenseTotal,
        'netResult': report.monthlyNetResult,
        'sharedBalance': report.sharedCoupleBalance,
        'budgetLimit': report.overallBudgetLimit,
      },
    );
  }

  OurAiReadToolOutput readFinanceExpensesByCategory({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? monthKey,
    String? category,
    String? scopeFilter,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final targetMonth =
        monthKey ?? FinanceCalculatorService.formatMonthKey(bridge.now);
    final scopedTxs = _authorizedTransactions(
      bridge,
      threadKind,
      scopeFilter: scopeFilter,
    );
    final report = FinanceCalculatorService.buildMonthlyReport(
      visibleTransactions: scopedTxs,
      targetMonthKey: targetMonth,
      currentViewerUid: bridge.viewerUid,
      partnerUid: bridge.partnerUid,
      partnerAUid: bridge.bluePartnerUid,
      partnerBUid: bridge.pinkPartnerUid,
      monthlyBudget: bridge.budgetForMonth(targetMonth),
    );

    if (category != null && category.trim().isNotEmpty) {
      final needle = category.trim().toLowerCase();
      final matchingTxs = scopedTxs
          .where(
            (tx) =>
                !tx.isIncome &&
                tx.monthKey == targetMonth &&
                tx.categoryName.toLowerCase().contains(needle),
          )
          .toList()
        ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));

      final total = matchingTxs.fold<double>(0.0, (s, tx) => s + tx.amount);
      if (matchingTxs.isEmpty) {
        return OurAiReadToolOutput(
          toolName: 'read_finance_expenses_by_category',
          replyText:
              'Não encontrei despesas na categoria "$category" em ${formatMonthLabelPt(targetMonth)} dentro dos registros autorizados desta conversa.',
          structuredData: {
            'monthKey': targetMonth,
            'category': category,
            'total': 0.0,
            'count': 0,
          },
        );
      }

      final canonicalCat = matchingTxs.first.categoryName;
      final limit =
          bridge.budgetForMonth(targetMonth)?.categoryLimits[canonicalCat];
      final itemsPreview = matchingTxs
          .take(5)
          .map(
            (tx) =>
                '  - ${tx.title}: ${formatBrl(tx.amount)} (${formatDateBr(tx.transactionDate)})',
          )
          .join('\n');

      final limitLine = limit != null && limit > 0
          ? '\n• Limite definido na categoria: ${formatBrl(limit)} (${((total / limit) * 100).round()}% utilizado).'
          : '';

      return OurAiReadToolOutput(
        toolName: 'read_finance_expenses_by_category',
        replyText:
            'Em ${formatMonthLabelPt(targetMonth)}, os gastos com $canonicalCat somam ${formatBrl(total)} (${matchingTxs.length} lançamento(s)):$limitLine\n$itemsPreview',
        structuredData: {
          'monthKey': targetMonth,
          'category': canonicalCat,
          'total': total,
          'count': matchingTxs.length,
        },
      );
    }

    if (report.expensesByCategory.isEmpty) {
      return OurAiReadToolOutput(
        toolName: 'read_finance_expenses_by_category',
        replyText:
            'Ainda não há despesas autorizadas registradas em ${formatMonthLabelPt(targetMonth)}.',
        structuredData: {
          'monthKey': targetMonth,
          'expensesByCategory': const <String, double>{},
        },
      );
    }

    final sorted = report.expensesByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final lines = sorted
        .map((e) => '• ${e.key}: ${formatBrl(e.value)}')
        .join('\n');

    return OurAiReadToolOutput(
      toolName: 'read_finance_expenses_by_category',
      replyText:
          'Gastos por categoria em ${formatMonthLabelPt(targetMonth)} (total ${formatBrl(report.monthlyExpenseTotal)}):\n$lines',
      structuredData: {
        'monthKey': targetMonth,
        'expensesByCategory': report.expensesByCategory,
        'total': report.monthlyExpenseTotal,
      },
    );
  }

  OurAiReadToolOutput readFinanceBudgets({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? monthKey,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final targetMonth =
        monthKey ?? FinanceCalculatorService.formatMonthKey(bridge.now);
    final budget = bridge.budgetForMonth(targetMonth);
    if (budget == null) {
      return OurAiReadToolOutput(
        toolName: 'read_finance_budgets',
        replyText:
            'Nenhum orçamento mensal configurado para ${formatMonthLabelPt(targetMonth)}.',
        structuredData: {'monthKey': targetMonth, 'hasBudget': false},
      );
    }

    final scopedTxs = _authorizedTransactions(bridge, threadKind);
    final report = FinanceCalculatorService.buildMonthlyReport(
      visibleTransactions: scopedTxs,
      targetMonthKey: targetMonth,
      currentViewerUid: bridge.viewerUid,
      partnerUid: bridge.partnerUid,
      partnerAUid: bridge.bluePartnerUid,
      partnerBUid: bridge.pinkPartnerUid,
      monthlyBudget: budget,
    );

    final buf = StringBuffer()
      ..writeln('Orçamento de ${formatMonthLabelPt(targetMonth)}:')
      ..writeln(
        '• Limite geral: ${formatBrl(report.monthlyExpenseTotal)} de ${formatBrl(report.overallBudgetLimit)} (${report.overallBudgetPercentageUsed}% — ${report.overallBudgetAlertLevel.label})',
      );

    for (final cat in report.categoryBudgetStatuses) {
      final alertTag = cat.alertLevel != BudgetAlertLevel.normal
          ? ' • ${cat.alertLevel.label}'
          : '';
      buf.writeln(
        '• ${cat.categoryName}: ${formatBrl(cat.spentAmount)} / ${formatBrl(cat.limitAmount)} (${cat.percentageUsed}%$alertTag)',
      );
    }

    return OurAiReadToolOutput(
      toolName: 'read_finance_budgets',
      replyText: buf.toString().trim(),
      structuredData: {
        'monthKey': targetMonth,
        'overallLimit': report.overallBudgetLimit,
        'monthlyExpenseTotal': report.monthlyExpenseTotal,
        'overallPercent': report.overallBudgetPercentageUsed,
      },
    );
  }

  OurAiReadToolOutput readFinanceTransactions({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    bool? onlyIncome,
    bool? onlyExpense,
    String? category,
    String? monthKey,
    String? scopeFilter,
    int limit = 8,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final items = _authorizedTransactions(
      bridge,
      threadKind,
      scopeFilter: scopeFilter,
    ).where((tx) {
      if (onlyIncome == true && !tx.isIncome) return false;
      if (onlyExpense == true && tx.isIncome) return false;
      if (monthKey != null && tx.monthKey != monthKey) return false;
      if (category != null &&
          category.trim().isNotEmpty &&
          !tx.categoryName
              .toLowerCase()
              .contains(category.trim().toLowerCase())) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));

    if (items.isEmpty) {
      return const OurAiReadToolOutput(
        toolName: 'read_finance_transactions',
        replyText:
            'Não encontrei movimentações financeiras autorizadas para esse filtro.',
        structuredData: {'count': 0},
      );
    }

    final total = items.fold<double>(0.0, (s, tx) => s + tx.amount);
    final label = onlyIncome == true
        ? 'Receitas'
        : (onlyExpense == true ? 'Despesas' : 'Histórico de movimentações');
    final buf = StringBuffer()
      ..writeln('$label (${items.length} registro(s), total ${formatBrl(total)}):');
    for (final tx in items.take(limit)) {
      final sign = tx.isIncome ? '+' : '-';
      buf.writeln(
        '• ${tx.title}: $sign${formatBrl(tx.amount)} • ${tx.categoryName} • ${formatDateBr(tx.transactionDate)} (${tx.audit.visibility.label})',
      );
    }

    return OurAiReadToolOutput(
      toolName: 'read_finance_transactions',
      replyText: buf.toString().trim(),
      structuredData: {
        'count': items.length,
        'total': total,
      },
    );
  }

  // ===========================================================================
  // METAS
  // ===========================================================================

  OurAiReadToolOutput readGoalsList({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? scopeFilter,
    bool includeArchived = false,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final goals = _authorizedGoals(
      bridge,
      threadKind,
      scopeFilter: scopeFilter,
      includeArchived: includeArchived,
    );

    if (goals.isEmpty) {
      return const OurAiReadToolOutput(
        toolName: 'read_goals_list',
        replyText:
            'Não há metas autorizadas cadastradas para exibir neste modo.',
        structuredData: {'count': 0},
      );
    }

    final buf = StringBuffer()
      ..writeln('Metas encontradas (${goals.length}):');
    for (final g in goals) {
      final pct = g.displayPercentage;
      final scopeTag = g.isSharedType || g.audit.visibility == VisibilityScope.shared
          ? 'Casal'
          : g.audit.visibility.label;
      final visual = g.visualStatus(bridge.now);
      buf.writeln(
        '• ${g.title} ($scopeTag • ${visual.label}): ${formatBrl(g.currentAmount)} de ${formatBrl(g.targetAmount)} ($pct%) — faltam ${formatBrl(g.remainingAmount)} | Prazo: ${formatDateBr(g.endDate)}',
      );
    }

    return OurAiReadToolOutput(
      toolName: 'read_goals_list',
      replyText: buf.toString().trim(),
      structuredData: {
        'count': goals.length,
        'goals': goals
            .map(
              (g) => {
                'id': g.id,
                'title': g.title,
                'currentAmount': g.currentAmount,
                'targetAmount': g.targetAmount,
                'remainingAmount': g.remainingAmount,
              },
            )
            .toList(),
      },
    );
  }

  OurAiReadToolOutput readGoalProgress({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? goalId,
    String? goalQuery,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final goal = OurAiGoalsValidator.resolveGoal(
      bridge: bridge,
      threadKind: threadKind,
      goalId: goalId,
      query: goalQuery,
    );

    final remaining = goal.remainingAmount;
    final daysLeft = goal.remainingDays(bridge.now);
    final deposits = goal.contributions.where((c) => !c.isWithdrawal).toList();
    final totalDeposited = deposits.fold<double>(0.0, (s, c) => s + c.amount);

    final String estimateText;
    if (goal.isCompleted) {
      estimateText = 'Meta já alcançada (100% concluída)!';
    } else if (daysLeft > 0) {
      final monthsLeft = (daysLeft / 30.0).clamp(1.0, 240.0);
      final neededMonthly = remaining / monthsLeft;
      if (deposits.isNotEmpty) {
        final elapsedDays =
            bridge.now.difference(goal.startDate).inDays.clamp(1, 3650);
        final avgPerMonth = (totalDeposited / elapsedDays) * 30.0;
        final estMonthsAtCurrentPace = avgPerMonth > 0
            ? (remaining / avgPerMonth).ceil()
            : null;
        final paceNote = estMonthsAtCurrentPace != null
            ? ' No ritmo atual (~${formatBrl(avgPerMonth)}/mês), conclusão estimada em cerca de $estMonthsAtCurrentPace mês(es).'
            : '';
        estimateText =
            'Restam $daysLeft dia(s) até o prazo (${formatDateBr(goal.endDate)}); seria necessário guardar ~${formatBrl(neededMonthly)}/mês.$paceNote';
      } else {
        estimateText =
            'Sem aportes registrados ainda; para cumprir o prazo (${formatDateBr(goal.endDate)}), será necessário guardar ~${formatBrl(neededMonthly)}/mês.';
      }
    } else {
      estimateText =
          'O prazo (${formatDateBr(goal.endDate)}) já venceu e ainda faltam ${formatBrl(remaining)}.';
    }

    final recentContribs = List.of(goal.contributions)
      ..sort((a, b) => b.operationDate.compareTo(a.operationDate));
    final contribLines = recentContribs.isEmpty
        ? '• Nenhuma movimentação registrada ainda.'
        : recentContribs.take(4).map((c) {
            final op = c.isWithdrawal ? 'Retirada' : 'Aporte';
            return '• $op de ${formatBrl(c.amount)} por ${c.authorName} em ${formatDateBr(c.operationDate)}';
          }).join('\n');

    return OurAiReadToolOutput(
      toolName: 'read_goal_progress',
      replyText:
          'Meta "${goal.title}" (${goal.displayPercentage}%):\n'
          '• Acumulado: ${formatBrl(goal.currentAmount)} de ${formatBrl(goal.targetAmount)} (faltam ${formatBrl(remaining)})\n'
          '• Estimativa: $estimateText\n'
          'Últimas movimentações:\n$contribLines',
      structuredData: {
        'goalId': goal.id,
        'title': goal.title,
        'currentAmount': goal.currentAmount,
        'targetAmount': goal.targetAmount,
        'remainingAmount': remaining,
        'contributionsCount': goal.contributions.length,
      },
    );
  }

  // ===========================================================================
  // PLANEJAMENTO
  // ===========================================================================

  OurAiReadToolOutput readPlanningCalendar({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required DateTime startDate,
    required DateTime endDate,
    String? rangeLabel,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    final events = _authorizedEvents(bridge, threadKind);

    final occurrences = <DetailedPlanningEventModel>[];
    for (final ev in events) {
      occurrences.addAll(ev.expandOccurrencesInRange(start, end));
    }
    occurrences.sort((a, b) => a.startDateTime.compareTo(b.startDateTime));

    final label = rangeLabel ??
        '${formatDateBr(start)}${start == end ? '' : ' a ${formatDateBr(end)}'}';
    if (occurrences.isEmpty) {
      return OurAiReadToolOutput(
        toolName: 'read_planning_calendar',
        replyText:
            'Não encontrei compromissos ou eventos autorizados no calendário para $label.',
        structuredData: {'count': 0},
      );
    }

    final buf = StringBuffer()
      ..writeln('Compromissos para $label (${occurrences.length}):');
    for (final ev in occurrences.take(10)) {
      final loc = ev.location.isNotEmpty ? ' • ${ev.location}' : '';
      buf.writeln(
        '• ${formatDateBr(ev.eventDate)} (${ev.timeRangeLabel}): ${ev.title} [${ev.category}$loc]',
      );
    }

    return OurAiReadToolOutput(
      toolName: 'read_planning_calendar',
      replyText: buf.toString().trim(),
      structuredData: {
        'count': occurrences.length,
      },
    );
  }

  OurAiReadToolOutput readPlanningTasks({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    bool includeCompleted = false,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final all = _authorizedTasks(bridge, threadKind);
    final tasks = includeCompleted
        ? all
        : all.where((t) => !t.isCompleted).toList();
    final lists = bridge.visibleTaskLists
        .where(
          (l) => OurAiAuthorizationGuard.canReadRecordInThread(
            visibility: l.scope,
            ownerUid: l.ownerUid,
            viewerUid: bridge.viewerUid,
            threadKind: threadKind,
          ),
        )
        .toList();

    if (tasks.isEmpty && lists.isEmpty) {
      return const OurAiReadToolOutput(
        toolName: 'read_planning_tasks',
        replyText: 'Nenhuma tarefa pendente encontrada no momento.',
        structuredData: {'count': 0, 'listsCount': 0},
      );
    }

    final buf = StringBuffer()
      ..writeln('Tarefas autorizadas (${tasks.length} ${includeCompleted ? 'no total' : 'pendentes'}):');
    for (final t in tasks.take(10)) {
      final due = t.dueDate != null ? ' • prazo ${formatDateBr(t.dueDate!)}' : '';
      final lateTag = t.isOverdue(bridge.now) ? ' [ATRASADA]' : '';
      buf.writeln(
        '• ${t.title} — ${t.assignedToName} (${t.priority.label}$due)$lateTag',
      );
    }
    if (lists.isNotEmpty) {
      buf.writeln(
        'Listas ativas: ${lists.map((l) => l.name).join(', ')}.',
      );
    }

    return OurAiReadToolOutput(
      toolName: 'read_planning_tasks',
      replyText: buf.toString().trim(),
      structuredData: {
        'count': tasks.length,
        'listsCount': lists.length,
      },
    );
  }

  OurAiReadToolOutput readCoupleAvailability({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required DateTime startDate,
    required DateTime endDate,
    String? rangeLabel,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);

    final scopedShifts = bridge.visibleWorkShifts
        .where(
          (s) => OurAiAuthorizationGuard.canReadRecordInThread(
            visibility: s.scope,
            ownerUid: s.memberUid,
            viewerUid: bridge.viewerUid,
            threadKind: threadKind,
          ),
        )
        .toList();
    final scopedEvents = _authorizedEvents(bridge, threadKind);

    const comparisonService = ScheduleComparisonService();
    final expandedEvents = <DetailedPlanningEventModel>[];
    for (final ev in scopedEvents) {
      expandedEvents.addAll(ev.expandOccurrencesInRange(start, end));
    }

    final freeDays = <DayComparisonSlot>[];
    final partialCommonDays = <DayComparisonSlot>[];
    int daysWithData = 0;

    final totalDays = end.difference(start).inDays.clamp(0, 62) + 1;
    for (int i = 0; i < totalDays; i++) {
      final day = start.add(Duration(days: i));
      final slot = comparisonService.compareDay(
        targetDate: day,
        partnerAUid: bridge.bluePartnerUid,
        partnerBUid: bridge.pinkPartnerUid,
        allShifts: scopedShifts,
        expandedEvents: expandedEvents,
      );
      if (slot.comparisonType != DayWorkComparisonType.insufficientData) {
        daysWithData++;
      }
      if (slot.isCommonDayOff) {
        freeDays.add(slot);
      } else if (slot.commonFreeWindows.isNotEmpty &&
          slot.comparisonType != DayWorkComparisonType.insufficientData) {
        partialCommonDays.add(slot);
      }
    }

    final label = rangeLabel ??
        '${formatDateBr(start)} a ${formatDateBr(end)}';

    if (daysWithData == 0) {
      return OurAiReadToolOutput(
        toolName: 'read_couple_availability',
        replyText:
            'Ainda não há escalas ou folgas suficientes cadastradas para ambos os integrantes em $label. Cadastrem suas folgas no Calendário de Planejamento para eu comparar os dias livres reais.',
        structuredData: {
          'hasSufficientData': false,
          'commonDaysOffCount': 0,
        },
      );
    }

    final buf = StringBuffer()
      ..writeln('Disponibilidade real do casal para $label:');

    if (freeDays.isNotEmpty) {
      buf.writeln('• Folgas em comum (dia inteiro livre para os dois):');
      for (final d in freeDays) {
        final windows = d.commonFreeWindows.isEmpty
            ? 'o dia todo'
            : d.commonFreeWindows.map((w) => w.formattedRange).join(', ');
        buf.writeln(
          '  - ${formatDateBr(d.date)} (${formatWeekdayPt(d.date)}) — livre $windows',
        );
      }
    } else {
      buf.writeln('• Nenhuma folga em comum o dia inteiro nesse período.');
    }

    if (partialCommonDays.isNotEmpty) {
      buf.writeln('• Janelas parciais livres juntos:');
      for (final d in partialCommonDays.take(5)) {
        final windows = d.commonFreeWindows.map((w) => w.formattedRange).join(', ');
        buf.writeln(
          '  - ${formatDateBr(d.date)} (${formatWeekdayPt(d.date)}): $windows',
        );
      }
    }

    return OurAiReadToolOutput(
      toolName: 'read_couple_availability',
      replyText: buf.toString().trim(),
      structuredData: {
        'hasSufficientData': true,
        'commonDaysOffCount': freeDays.length,
        'commonDayKeys': freeDays.map((d) => d.dateKey).toList(),
        'partialDaysCount': partialCommonDays.length,
      },
    );
  }

  OurAiReadToolOutput readDayOffsAndShifts({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required DateTime month,
    String? targetMemberUid,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final monthKey =
        '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}';
    final prefix = '$monthKey-';

    final shifts = bridge.visibleWorkShifts.where((s) {
      if (!s.dateKey.startsWith(prefix)) return false;
      if (targetMemberUid != null &&
          targetMemberUid.isNotEmpty &&
          s.memberUid != targetMemberUid) {
        return false;
      }
      return OurAiAuthorizationGuard.canReadRecordInThread(
        visibility: s.scope,
        ownerUid: s.memberUid,
        viewerUid: bridge.viewerUid,
        threadKind: threadKind,
      );
    }).toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    if (shifts.isEmpty) {
      return OurAiReadToolOutput(
        toolName: 'read_day_offs_and_shifts',
        replyText:
            'Não há folgas ou escalas cadastradas para ${formatMonthLabelPt(monthKey)}.',
        structuredData: {'monthKey': monthKey, 'count': 0},
      );
    }

    final byMember = <String, List<WorkShiftModel>>{};
    for (final s in shifts) {
      byMember.putIfAbsent(s.memberUid, () => []).add(s);
    }

    final buf = StringBuffer()
      ..writeln('Folgas e escalas de ${formatMonthLabelPt(monthKey)}:');
    for (final entry in byMember.entries) {
      final name = bridge.resolveMemberName(entry.key);
      final dayOffs = entry.value.where((s) => s.isDayOffOrVacation).toList();
      final workDays = entry.value.where((s) => !s.isDayOffOrVacation).toList();
      final dayOffLabels = dayOffs.isEmpty
          ? 'nenhuma marcada'
          : dayOffs.map((s) => formatDateBr(s.date)).join(', ');
      buf.writeln(
        '• $name: ${dayOffs.length} folga(s) ($dayOffLabels) | ${workDays.length} turno(s) de trabalho.',
      );
    }

    return OurAiReadToolOutput(
      toolName: 'read_day_offs_and_shifts',
      replyText: buf.toString().trim(),
      structuredData: {
        'monthKey': monthKey,
        'count': shifts.length,
      },
    );
  }

  OurAiReadToolOutput readEncounterHistoryAndEvaluations({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final evals = bridge.encounterEvaluations;
    if (evals.isEmpty) {
      return const OurAiReadToolOutput(
        toolName: 'read_encounter_history_and_evaluations',
        replyText:
            'Ainda não há encontros encerrados no histórico de avaliações.',
        structuredData: {'count': 0},
      );
    }

    final buf = StringBuffer()
      ..writeln('Histórico e avaliações de encontros (${evals.length}):');
    for (final e in evals.take(6)) {
      final req = e.request;
      if (e.hasUnlockedPartnerDetails) {
        buf.writeln(
          '• ${req.eventTitle} (${formatDateBr(req.eventEndAt)}): Concluída por ambos • Notas: ${bridge.viewerName} ${e.myEvaluation!.rating}/5 | ${bridge.partnerName} ${e.partnerEvaluation!.rating}/5.',
        );
      } else if (e.isAwaitingPartnerUnlock) {
        buf.writeln(
          '• ${req.eventTitle} (${formatDateBr(req.eventEndAt)}): Concluída por ambos (aguardando sincronização final para exibir os detalhes de ${bridge.partnerName}). Sua nota: ${e.myEvaluation!.rating}/5.',
        );
      } else if (!e.isWaitingMyResponse) {
        if (threadKind == OurAiThreadKind.individual && e.myEvaluation != null) {
          buf.writeln(
            '• ${req.eventTitle} (${formatDateBr(req.eventEndAt)}): Você já avaliou (${e.myEvaluation!.rating}/5). Resposta de ${bridge.partnerName} aguardada em sigilo até ambos responderem.',
          );
        } else {
          buf.writeln(
            '• ${req.eventTitle} (${formatDateBr(req.eventEndAt)}): Uma avaliação já foi registrada; notas individuais permanecem em sigilo até os dois responderem.',
          );
        }
      } else {
        buf.writeln(
          '• ${req.eventTitle} (${formatDateBr(req.eventEndAt)}): Avaliação pós-encontro pendente.',
        );
      }
    }

    return OurAiReadToolOutput(
      toolName: 'read_encounter_history_and_evaluations',
      replyText: buf.toString().trim(),
      structuredData: {'count': evals.length},
    );
  }

  /// Etapa 3 — Consulta Listas Compartilhadas do casal.
  OurAiReadToolOutput readCoupleLists({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? listTitle,
    bool onlyPending = false,
  }) {
    final query = (listTitle ?? '').trim().toLowerCase();
    final matched = bridge.coupleSharedLists.where((list) {
      if (query.isEmpty) return true;
      return list.title.toLowerCase().contains(query) ||
          list.category.label.toLowerCase().contains(query);
    }).toList(growable: false);

    if (matched.isEmpty) {
      return OurAiReadToolOutput(
        toolName: 'read_couple_lists',
        replyText: query.isEmpty
            ? 'Nenhuma lista compartilhada cadastrada ainda.'
            : 'Não encontrei nenhuma lista compartilhada para "$listTitle".',
        structuredData: const {'count': 0, 'lists': []},
      );
    }

    final buf = StringBuffer()
      ..writeln('Listas compartilhadas do casal (${matched.length}):');
    final structuredLists = <Map<String, dynamic>>[];

    for (final list in matched.take(8)) {
      final items = onlyPending
          ? list.items.where((i) => !i.isCompleted).toList(growable: false)
          : list.items;
      buf.writeln(
        '• ${list.title} (${list.category.label}): ${list.completedCount}/${list.totalCount} concluído(s), ${list.pendingCount} pendente(s).',
      );
      for (final item in items.take(8)) {
        final mark = item.isCompleted ? '[x]' : '[ ]';
        final qty = item.quantity.isNotEmpty ? ' (${item.quantity})' : '';
        buf.writeln('  $mark ${item.title}$qty');
      }
      structuredLists.add({
        'id': list.id,
        'title': list.title,
        'category': list.category.firestoreValue,
        'totalCount': list.totalCount,
        'completedCount': list.completedCount,
        'pendingCount': list.pendingCount,
        'items': items
            .map(
              (i) => {
                'id': i.id,
                'title': i.title,
                'quantity': i.quantity,
                'isCompleted': i.isCompleted,
              },
            )
            .toList(growable: false),
      });
    }

    return OurAiReadToolOutput(
      toolName: 'read_couple_lists',
      replyText: buf.toString().trim(),
      structuredData: {
        'count': matched.length,
        'lists': structuredLists,
      },
    );
  }

  /// Etapa 3 — Consulta Wishlist do casal com PROTEÇÃO ESTRITA DE SIGILO.
  ///
  /// NUNCA inclui `reservedByUid` nem revela quem reservou um desejo.
  /// No Chat Compartilhado (`OurAiThreadKind.shared`), retorna exclusivamente
  /// `Disponível` ou `Reservado em segredo` (nunca `Minha reserva`).
  OurAiReadToolOutput readWishlist({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String ownerFilter = 'all',
    String? category,
  }) {
    final isSharedThread = threadKind == OurAiThreadKind.shared;
    final catQuery = (category ?? '').trim().toLowerCase();

    final filtered = bridge.coupleWishlistItems.where((wish) {
      if (catQuery.isNotEmpty &&
          wish.category.firestoreValue != catQuery &&
          !wish.category.label.toLowerCase().contains(catQuery)) {
        return false;
      }
      switch (ownerFilter) {
        case 'mine':
          return wish.ownerUid == bridge.viewerUid && !wish.isSharedWish;
        case 'partner':
          return wish.ownerUid != bridge.viewerUid && !wish.isSharedWish;
        case 'shared':
          return wish.isSharedWish;
        default:
          return true;
      }
    }).toList(growable: false);

    if (filtered.isEmpty) {
      return const OurAiReadToolOutput(
        toolName: 'read_wishlist',
        replyText: 'Nenhum desejo encontrado na wishlist para este filtro.',
        structuredData: {'count': 0, 'items': []},
      );
    }

    final buf = StringBuffer()
      ..writeln('Wishlist do casal (${filtered.length} desejo(s)):');
    final sanitizedItems = <Map<String, dynamic>>[];

    for (final wish in filtered.take(12)) {
      final state = bridge.wishlistReservationStateFn != null
          ? bridge.wishlistReservationStateFn!(
              wish: wish,
              forSharedContext: isSharedThread,
            )
          : (wish.isReserved
              ? WishlistReservationDisplayState.reservedInSecret
              : WishlistReservationDisplayState.available);

      // Dupla garantia: dono do desejo e chat compartilhado NUNCA recebem 'Minha reserva'
      final safeState = (isSharedThread || wish.ownerUid == bridge.viewerUid) &&
              state == WishlistReservationDisplayState.myReservation
          ? WishlistReservationDisplayState.reservedInSecret
          : state;

      final pricePart = wish.estimatedPrice != null
          ? ' • ${formatBrl(wish.estimatedPrice!)}'
          : '';
      final ownerLabel = wish.isSharedWish
          ? 'Casal'
          : (wish.ownerUid == bridge.viewerUid ? 'Você' : wish.ownerName);

      buf.writeln(
        '• ${wish.title} ($ownerLabel • ${wish.category.label}$pricePart) — Status: ${safeState.label}',
      );

      sanitizedItems.add({
        'id': wish.id,
        'title': wish.title,
        'category': wish.category.firestoreValue,
        'priority': wish.priority.firestoreValue,
        'estimatedPrice': wish.estimatedPrice,
        'isSharedWish': wish.isSharedWish,
        'reservationStatus': safeState.label,
      });
    }

    return OurAiReadToolOutput(
      toolName: 'read_wishlist',
      replyText: buf.toString().trim(),
      structuredData: {
        'count': filtered.length,
        'items': sanitizedItems,
      },
    );
  }

  /// Etapa 4 — Consulta e pesquisa Memórias do Casal respeitando permissões.
  /// Nunca envia arquivos locais/imagens nem expõe memórias privadas no chat compartilhado.
  OurAiReadToolOutput readCoupleMemories({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String query = '',
    String? category,
    String? yearMonthKey,
    bool onlyFavorites = false,
  }) {
    final isShared = threadKind == OurAiThreadKind.shared;
    final parsedCat = (category != null && category.trim().isNotEmpty)
        ? CoupleMemoryCategory.fromString(category.trim())
        : null;
    final items = bridge.coupleMemoriesFn != null
        ? bridge.coupleMemoriesFn!(
            category: parsedCat,
            onlyFavorites: onlyFavorites,
            query: query,
            yearMonthKey: yearMonthKey,
            forSharedContext: isShared,
          )
        : const <CoupleMemoryModel>[];

    if (items.isEmpty) {
      return const OurAiReadToolOutput(
        toolName: 'read_couple_memories',
        replyText:
            'Nenhuma memória registrada corresponde a esta consulta. Não inventarei lembranças que não estejam salvas.',
        structuredData: {'count': 0, 'items': []},
      );
    }

    final buf = StringBuffer()
      ..writeln('Memórias registradas (${items.length}):');
    final structured = <Map<String, dynamic>>[];

    for (final m in items.take(10)) {
      final civil = m.eventCivilDate;
      final dateLabel = civil != null ? CivilDateUtils.formatBr(civil) : m.eventDateIso;
      final favMark = m.isFavorite ? ' ★' : '';
      final loc = m.location.isNotEmpty ? ' • ${m.location}' : '';
      buf.writeln('• ${m.title}$favMark ($dateLabel • ${m.category.label}$loc)');
      structured.add({
        'id': m.id,
        'title': m.title,
        'eventDateIso': m.eventDateIso,
        'category': m.category.firestoreValue,
        'location': m.location,
        'isFavorite': m.isFavorite,
        'hasLocalPhoto': m.hasLocalPhoto,
      });
    }

    return OurAiReadToolOutput(
      toolName: 'read_couple_memories',
      replyText: buf.toString().trim(),
      structuredData: {'count': items.length, 'items': structured},
    );
  }

  /// Etapa 4 — Consulta a Linha do Tempo cronológica autorizada do casal.
  OurAiReadToolOutput readRelationshipTimeline({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    bool newestFirst = true,
    int limit = 12,
  }) {
    final isShared = threadKind == OurAiThreadKind.shared;
    final entries = bridge.relationshipTimelineFn != null
        ? bridge.relationshipTimelineFn!(
            newestFirst: newestFirst,
            forSharedContext: isShared,
          )
        : const <RelationshipTimelineEntry>[];

    if (entries.isEmpty) {
      return const OurAiReadToolOutput(
        toolName: 'read_relationship_timeline',
        replyText:
            'A linha do tempo ainda não possui marcos, datas especiais ou memórias registradas.',
        structuredData: {'count': 0, 'entries': []},
      );
    }

    final buf = StringBuffer()
      ..writeln('Linha do tempo do casal (${entries.length} acontecimento(s)):');
    final structured = <Map<String, dynamic>>[];

    for (final e in entries.take(limit.clamp(1, 30))) {
      final civil = CivilDateUtils.parseIso(e.dateIso);
      final dateLabel = civil != null ? CivilDateUtils.formatBr(civil) : e.dateIso;
      buf.writeln('• $dateLabel — [${e.kind.label}] ${e.title}');
      structured.add({
        'id': e.id,
        'kind': e.kind.name,
        'title': e.title,
        'dateIso': e.dateIso,
        'isFuture': e.isFuture,
      });
    }

    return OurAiReadToolOutput(
      toolName: 'read_relationship_timeline',
      replyText: buf.toString().trim(),
      structuredData: {'count': entries.length, 'entries': structured},
    );
  }

  /// Etapa 5 — Consulta atividades do casal (nunca inventa compromissos ou realizações).
  OurAiReadToolOutput readCoupleActivities({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? category,
    String? status,
    String query = '',
    bool onlyCompleted = false,
  }) {
    final isShared = threadKind == OurAiThreadKind.shared;
    final parsedCategory = (category != null && category.trim().isNotEmpty)
        ? CoupleActivityCategory.fromString(category)
        : null;
    final parsedStatus = onlyCompleted
        ? CoupleActivityStatus.completed
        : ((status != null && status.trim().isNotEmpty)
            ? CoupleActivityStatus.fromString(status)
            : null);

    final items = bridge.coupleActivitiesFn != null
        ? bridge.coupleActivitiesFn!(
            category: parsedCategory,
            status: parsedStatus,
            query: query,
            forSharedContext: isShared,
          )
        : const <CoupleActivityModel>[];

    if (items.isEmpty) {
      return const OurAiReadToolOutput(
        toolName: 'read_couple_activities',
        replyText:
            'Nenhuma atividade cadastrada corresponde a este filtro. Não inventarei compromissos ou realizações que não estejam registrados.',
        structuredData: {'count': 0, 'items': []},
      );
    }

    final buf = StringBuffer()
      ..writeln('Atividades do casal (${items.length}):');
    final structured = <Map<String, dynamic>>[];

    for (final a in items.take(12)) {
      final datePart = a.plannedDateIso != null
          ? ' • planejada para ${a.plannedDateIso}'
          : '';
      final costPart = a.estimatedCost != null
          ? ' • est. ${formatBrl(a.estimatedCost!)}'
          : '';
      buf.writeln(
        '• ${a.title} [${a.status.label} • ${a.category.label}$datePart$costPart] (id: ${a.id})',
      );
      structured.add({
        'id': a.id,
        'title': a.title,
        'category': a.category.firestoreValue,
        'status': a.status.firestoreValue,
        'priority': a.priority.firestoreValue,
        'plannedDateIso': a.plannedDateIso,
        'linkedCalendarEventId': a.linkedCalendarEventId,
        'estimatedDurationMinutes': a.estimatedDurationMinutes,
        'estimatedCost': a.estimatedCost,
        'location': a.location,
        'suggestedByName': a.suggestedByName,
      });
    }

    return OurAiReadToolOutput(
      toolName: 'read_couple_activities',
      replyText: buf.toString().trim(),
      structuredData: {'count': items.length, 'items': structured},
    );
  }

  /// Etapa 5 — Consulta sugestões genéricas de encontros do OUR SPACE.
  OurAiReadToolOutput readDateSuggestions({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? category,
    String? environment,
    String? costTier,
    bool onlyFavorites = false,
  }) {
    final favorites = bridge.favoriteSuggestionIdsFn != null
        ? bridge.favoriteSuggestionIdsFn!()
        : const <String>{};

    final parsedCategory = (category != null && category.trim().isNotEmpty)
        ? CoupleActivityCategory.fromString(category)
        : null;
    final normEnv = environment?.trim().toLowerCase() ?? '';
    final normCost = costTier?.trim().toLowerCase() ?? '';

    final filtered = DateSuggestionsCatalog.all.where((s) {
      if (onlyFavorites && !favorites.contains(s.id)) return false;
      if (parsedCategory != null && s.category != parsedCategory) return false;
      if (normEnv.isNotEmpty &&
          s.environment.name.toLowerCase() != normEnv &&
          !s.environment.label.toLowerCase().contains(normEnv)) {
        return false;
      }
      if (normCost.isNotEmpty &&
          s.costTier.name.toLowerCase() != normCost &&
          !s.costTier.label.toLowerCase().contains(normCost)) {
        return false;
      }
      return true;
    }).toList();

    if (filtered.isEmpty) {
      return const OurAiReadToolOutput(
        toolName: 'read_date_suggestions',
        replyText:
            'Nenhuma sugestão de encontro corresponde aos filtros informados.',
        structuredData: {'count': 0, 'items': []},
      );
    }

    final buf = StringBuffer()
      ..writeln(
        'Ideias genéricas de encontros (${filtered.length} — sem locais ou preços reais fixos):',
      );
    final structured = <Map<String, dynamic>>[];

    for (final s in filtered.take(10)) {
      final isFav = favorites.contains(s.id);
      buf.writeln(
        '• ${s.name}${isFav ? ' ★' : ''} — ${s.category.label} | ${s.environment.label} | ${s.costTier.label} | ${s.estimatedDurationMinutes} min (id: ${s.id})',
      );
      structured.add({
        'id': s.id,
        'title': s.name,
        'category': s.category.firestoreValue,
        'environment': s.environment.name,
        'costTier': s.costTier.name,
        'planningLevel': s.planningLevel.name,
        'estimatedDurationMinutes': s.estimatedDurationMinutes,
        'isFavorite': isFav,
        'isGenericIdea': true,
      });
    }

    return OurAiReadToolOutput(
      toolName: 'read_date_suggestions',
      replyText: buf.toString().trim(),
      structuredData: {'count': filtered.length, 'items': structured},
    );
  }

  /// Consulta a Pergunta Diária do Casal (Daily Question) com proteção estrita de sigilo mútuo.
  ///
  /// NUNCA revela o texto de nenhuma resposta antes que AMBOS os parceiros tenham respondido
  /// (`isRevealed == true`), tanto no chat individual quanto no chat compartilhado.
  OurAiReadToolOutput readDailyQuestionStatus({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    String? dateKey,
  }) {
    OurAiAuthorizationGuard.assertCoupleAccess(bridge: bridge);
    final fn = bridge.dailyQuestionStatusFn;
    if (fn == null) {
      return const OurAiReadToolOutput(
        toolName: 'read_daily_question_status',
        replyText:
            'O módulo de Pergunta Diária do Casal ainda não está disponível neste contexto.',
        structuredData: {'available': false},
      );
    }

    final view = fn(dateKey: dateKey);
    final buf = StringBuffer()
      ..writeln(
        'Pergunta Diária do Casal (${view.dateKey} • ${view.category.label}):',
      )
      ..writeln('"${view.questionText}"');

    if (view.isRevealed) {
      buf
        ..writeln('• Status: Respondida e revelada pelos dois!')
        ..writeln('• ${view.viewerName}: "${view.viewerAnswerText ?? ''}"')
        ..writeln('• ${view.partnerName}: "${view.partnerAnswerText ?? ''}"');
    } else if (view.partnerHasAnswered && !view.viewerHasAnswered) {
      buf.writeln(
        '• Status: ${view.partnerName} já respondeu — responda para revelar! (A resposta permanece em sigilo absoluto até os dois responderem.)',
      );
    } else if (view.viewerHasAnswered && !view.partnerHasAnswered) {
      buf.writeln(
        '• Status: ${view.viewerName} já respondeu. Aguardando ${view.partnerName} responder para revelar as duas respostas simultaneamente.',
      );
    } else {
      buf.writeln(
        '• Status: Nenhum dos dois respondeu ainda hoje. Restam ${view.remainingSkips} troca(s) de pergunta disponível(is).',
      );
    }

    return OurAiReadToolOutput(
      toolName: 'read_daily_question_status',
      replyText: buf.toString().trim(),
      structuredData: {
        'available': true,
        'dateKey': view.dateKey,
        'questionId': view.questionId,
        'category': view.category.firestoreValue,
        'questionText': view.questionText,
        'viewerHasAnswered': view.viewerHasAnswered,
        'partnerHasAnswered': view.partnerHasAnswered,
        'isRevealed': view.isRevealed,
        // Sigilo absoluto: textos das respostas só são expostos quando AMBOS responderam
        'viewerAnswerText': view.isRevealed ? view.viewerAnswerText : null,
        'partnerAnswerText': view.isRevealed ? view.partnerAnswerText : null,
        'remainingSkips': view.remainingSkips,
        'isIntimateUnlockedForCouple': view.isIntimateUnlockedForCouple,
      },
    );
  }
}
