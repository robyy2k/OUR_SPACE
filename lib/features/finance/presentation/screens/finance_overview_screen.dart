import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/couple_profiles_bar.dart';
import '../../../../core/widgets/floral_decorations.dart';
import '../../../../core/widgets/gradient_progress_bar.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../../../core/widgets/scope_badge.dart';
import '../../../../core/widgets/section_header.dart';
import '../../data/models/finance_budget_model.dart';
import '../../data/models/finance_category_model.dart';
import '../../data/models/finance_summary_model.dart';
import '../../data/models/finance_transaction_model.dart';
import '../../data/services/finance_calculator_service.dart';
import '../widgets/finance_budget_and_category_sheets.dart';
import '../widgets/finance_transaction_detail_sheet.dart';
import '../widgets/finance_transaction_form_sheet.dart';

/// Aba Finanças Completa (Etapa 2 do OUR SPACE):
/// - Visão geral com saldos individuais (usuário e parceiro) e saldo compartilhado
/// - Receitas do mês, despesas do mês, resultado mensal e comparação com mês anterior
/// - Gráfico de receitas vs. despesas e distribuição de gastos por categoria
/// - Cadastro/edição/exclusão de receitas e despesas com divisão (50/50, Personalizada, Único)
/// - Categorias editáveis com ícones e cores suaves (respeitando vínculos)
/// - Orçamento mensal geral e limites por categoria com alertas visuais (≥80% e >100%)
/// - Histórico completo com pesquisa, filtros combináveis e relatórios de evolução
class FinanceOverviewScreen extends StatefulWidget {
  const FinanceOverviewScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<FinanceOverviewScreen> createState() => _FinanceOverviewScreenState();
}

class _FinanceOverviewScreenState extends State<FinanceOverviewScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  VisibilityScope? _selectedScopeFilter;
  bool? _selectedTypeIsIncome; // null = Todos, true = Receitas, false = Despesas
  String? _selectedCategoryFilter;
  String? _selectedMemberUidFilter;
  int _periodFilterMode = 0; // 0 = Todos, 1 = Mês Selecionado, 2 = Mês Anterior
  String? _categoryBannerFeedback;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatCurrency(double value) {
    final absVal = value.abs().toStringAsFixed(2).replaceAll('.', ',');
    return '${value < 0 ? '- ' : ''}R\$ $absVal';
  }

  void _shiftMonth(int deltaMonths) {
    final currentKey = widget.controller.selectedFinanceMonthKey;
    final parts = currentKey.split('-');
    final year = int.tryParse(parts.first) ?? DateTime.now().year;
    final month =
        parts.length > 1 ? (int.tryParse(parts[1]) ?? DateTime.now().month) : 11;
    final nextDate = DateTime(year, month + deltaMonths, 1);
    widget.controller.setSelectedFinanceMonthKey(
      FinanceCalculatorService.formatMonthKey(nextDate),
    );
  }

  List<FinanceTransactionModel> _applyFilters(
    List<FinanceTransactionModel> allVisible,
  ) {
    final query = _searchCtrl.text.trim().toLowerCase();
    final targetMonth = widget.controller.selectedFinanceMonthKey;
    final prevMonth = FinanceCalculatorService.previousMonthKey(targetMonth);

    return allVisible.where((tx) {
      if (_selectedScopeFilter != null &&
          tx.audit.visibility != _selectedScopeFilter) {
        return false;
      }
      if (_selectedTypeIsIncome != null &&
          tx.isIncome != _selectedTypeIsIncome) {
        return false;
      }
      if (_selectedCategoryFilter != null &&
          tx.categoryName.toLowerCase() !=
              _selectedCategoryFilter!.toLowerCase()) {
        return false;
      }
      if (_selectedMemberUidFilter != null &&
          tx.responsibleUid != _selectedMemberUidFilter &&
          tx.audit.ownerUid != _selectedMemberUidFilter) {
        return false;
      }
      if (_periodFilterMode == 1 && tx.monthKey != targetMonth) {
        return false;
      }
      if (_periodFilterMode == 2 && tx.monthKey != prevMonth) {
        return false;
      }
      if (query.isNotEmpty) {
        final matchTitle = tx.title.toLowerCase().contains(query);
        final matchCat = tx.categoryName.toLowerCase().contains(query);
        final matchNotes = tx.notes.toLowerCase().contains(query);
        if (!matchTitle && !matchCat && !matchNotes) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final allVisible = controller.visibleDetailedTransactions;
    final filtered = _applyFilters(allVisible);
    final report = controller.currentMonthlyFinanceReport;
    final bluePartner = controller.bluePartnerProfile;
    final pinkPartner = controller.pinkPartnerProfile;
    final categories = controller.financeCategories;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned(
              top: 0,
              right: -8,
              child: TopRightFloralHeader(width: 175, height: 74),
            ),
            ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
              children: [
                // Cabeçalho + Seletor de Mês
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Finanças do Casal',
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Controle individual e compartilhado com transparência',
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: AppColors.softCardShadow,
                        border: Border.all(color: AppColors.borderOf(context)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            onPressed: () => _shiftMonth(-1),
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                          Text(
                            controller.selectedFinanceMonthKey,
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            onPressed: () => _shiftMonth(1),
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                CoupleProfilesBar(controller: controller),
                const SizedBox(height: 14),

                // Botões de Ação Rápida: + Nova Receita / + Nova Despesa
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('add_income_button'),
                        onPressed: () => showFinanceTransactionFormSheet(
                          context: context,
                          controller: controller,
                          initialIsIncome: true,
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: AppColors.surfaceOf(context),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                        label: const Text(
                          'Nova Receita',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('add_expense_button'),
                        onPressed: () => showFinanceTransactionFormSheet(
                          context: context,
                          controller: controller,
                          initialIsIncome: false,
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryPink,
                          foregroundColor: AppColors.surfaceOf(context),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
                        label: const Text(
                          'Nova Despesa',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // 1. VISÃO GERAL: Saldos (Compartilhado, Usuário, Parceiro),
                //    Receitas do Mês, Despesas do Mês, Resultado Mensal e Comparação
                OurSpaceGlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Text(
                              'Saldo Conjunto Disponível',
                              style: TextStyle(
                                color: AppColors.textSecondaryOf(context),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: report.monthlyNetResult >= 0
                                    ? AppColors.badgeBlueOf(context)
                                    : AppColors.badgePinkOf(context),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Resultado Mensal: ${_formatCurrency(report.monthlyNetResult)}',
                                style: TextStyle(
                                  color: report.monthlyNetResult >= 0
                                      ? AppColors.primaryBlue
                                      : AppColors.primaryPink,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatCurrency(controller.sharedBalance),
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _buildPreviousMonthComparisonText(report),
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _SummaryMetricBox(
                              title: 'Receitas do Mês',
                              value: _formatCurrency(report.monthlyIncomeTotal),
                              icon: Icons.arrow_upward_rounded,
                              bgColor: AppColors.badgeBlueOf(context),
                              accentColor: AppColors.primaryBlue,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _SummaryMetricBox(
                              title: 'Despesas do Mês',
                              value: _formatCurrency(report.monthlyExpenseTotal),
                              icon: Icons.arrow_downward_rounded,
                              bgColor: AppColors.badgePinkOf(context),
                              accentColor: AppColors.primaryPink,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _SummaryMetricBox(
                              title: 'Individual (Azul)',
                              value: _formatCurrency(controller.partnerABalance),
                              icon: Icons.person_outline_rounded,
                              bgColor: AppColors.backgroundOf(context),
                              accentColor: AppColors.primaryBlue,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _SummaryMetricBox(
                              title: 'Individual (Rosa)',
                              value: _formatCurrency(controller.partnerBBalance),
                              icon: Icons.person_outline_rounded,
                              bgColor: AppColors.backgroundOf(context),
                              accentColor: AppColors.primaryPink,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _SummaryMetricBox(
                              title:
                                  'Meu Saldo (${controller.activeViewer.displayName})',
                              value: _formatCurrency(
                                report.userIndividualBalance,
                              ),
                              icon: Icons.account_balance_wallet_outlined,
                              bgColor: AppColors.badgeBlueOf(context),
                              accentColor: AppColors.primaryBlue,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _SummaryMetricBox(
                              title:
                                  'Saldo Parceiro(a) (${controller.otherPartnerProfile.displayName})',
                              value: _formatCurrency(
                                report.partnerIndividualBalance,
                              ),
                              icon: Icons.favorite_border_rounded,
                              bgColor: AppColors.badgePinkOf(context),
                              accentColor: AppColors.primaryPink,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 2. DIVISÃO DE DESPESAS DO CASAL (Quanto cada um deve pagar e quanto já foi pago)
                OurSpaceGlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Divisão de Despesas no Mês',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Consolidado das modalidades 50/50, Personalizada e Responsável Único',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _PartnerSplitStatusBox(
                              name: bluePartner.displayName,
                              shareAmount:
                                  _formatCurrency(report.partnerAShareTotal),
                              paidAmount:
                                  _formatCurrency(report.partnerAPaidTotal),
                              remainingAmount: _formatCurrency(
                                report.partnerARemainingToPay,
                              ),
                              bgColor: AppColors.badgeBlueOf(context),
                              accentColor: AppColors.primaryBlue,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _PartnerSplitStatusBox(
                              name: pinkPartner.displayName,
                              shareAmount:
                                  _formatCurrency(report.partnerBShareTotal),
                              paidAmount:
                                  _formatCurrency(report.partnerBPaidTotal),
                              remainingAmount: _formatCurrency(
                                report.partnerBRemainingToPay,
                              ),
                              bgColor: AppColors.badgePinkOf(context),
                              accentColor: AppColors.primaryPink,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 3. GRÁFICO DE RECEITAS VS DESPESAS E DISTRIBUIÇÃO POR CATEGORIA
                _DistributionAndIncomeVsExpenseCard(
                  report: report,
                  categories: categories,
                  formatCurrency: _formatCurrency,
                ),

                const SizedBox(height: 16),

                // 4. ORÇAMENTOS MENSAIS E LIMITES POR CATEGORIA COM ALERTAS VISUAIS
                _BudgetsAndAlertsCard(
                  controller: controller,
                  report: report,
                  formatCurrency: _formatCurrency,
                ),

                const SizedBox(height: 16),

                // 5. EVOLUÇÃO MENSAL DOS GASTOS & COMPARAÇÃO ENTRE INTEGRANTES E COMPARTILHADAS
                OurSpaceGlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Evolução Mensal do Casal',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Receitas vs. Despesas nos últimos 6 meses e comparativo entre integrantes',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _SoftMonthlyBarsChart(
                        points: report.sixMonthsEvolution,
                      ),
                      const Divider(height: 24),
                      Text(
                        'Comparação entre Integrantes e Despesas Compartilhadas',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _MiniCompareStat(
                              label: 'Compartilhadas',
                              value: _formatCurrency(report.sharedExpensesTotal),
                              color: AppColors.primaryPink,
                            ),
                          ),
                          Expanded(
                            child: _MiniCompareStat(
                              label: bluePartner.displayName,
                              value: _formatCurrency(
                                report.partnerAIndividualExpenses,
                              ),
                              color: AppColors.primaryBlue,
                            ),
                          ),
                          Expanded(
                            child: _MiniCompareStat(
                              label: pinkPartner.displayName,
                              value: _formatCurrency(
                                report.partnerBIndividualExpenses,
                              ),
                              color: AppColors.primaryPink,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 6. CATEGORIAS EDITÁVEIS (10 Iniciais + Personalizadas)
                OurSpaceGlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Categorias Financeiras',
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(context),
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Toque para filtrar, segure para editar ou excluir',
                                  style: TextStyle(
                                    color: AppColors.textSecondaryOf(context),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            key: const ValueKey('open_category_sheet_button'),
                            onPressed: () => showFinanceCategoryFormSheet(
                              context: context,
                              controller: controller,
                            ),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('Nova'),
                          ),
                        ],
                      ),
                      if (_categoryBannerFeedback != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 6),
                          child: Text(
                            _categoryBannerFeedback!,
                            style: const TextStyle(
                              color: AppColors.primaryPink,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _FilterChipButton(
                                label: 'Todas Categorias',
                                isSelected: _selectedCategoryFilter == null,
                                onTap: () => setState(
                                  () => _selectedCategoryFilter = null,
                                ),
                              ),
                            ),
                            ...categories.map((cat) {
                              final isSelected = _selectedCategoryFilter ==
                                  cat.name;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: GestureDetector(
                                  onLongPress: () =>
                                      _showCategoryOptionsDialog(cat),
                                  child: ChoiceChip(
                                    avatar: Icon(
                                      cat.iconData,
                                      size: 15,
                                      color: cat.color,
                                    ),
                                    label: Text(cat.name),
                                    selected: isSelected,
                                    onSelected: (_) {
                                      setState(() {
                                        _selectedCategoryFilter =
                                            isSelected ? null : cat.name;
                                      });
                                    },
                                    selectedColor: AppColors.badgePinkOf(context),
                                    backgroundColor: AppColors.surfaceOf(context),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // 7. HISTÓRICO COMPLETO: Pesquisa por Descrição + Filtros Combináveis
                TextField(
                  key: const ValueKey('finance_search_field'),
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Pesquisar por descrição, categoria ou nota...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.clear_rounded, size: 18),
                          ),
                  ),
                ),
                const SizedBox(height: 10),

                // Filtros por Período, Tipo, Integrante e Privacidade
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChipButton(
                        label: 'Todos Visíveis',
                        isSelected: _selectedScopeFilter == null &&
                            _selectedTypeIsIncome == null &&
                            _selectedMemberUidFilter == null &&
                            _periodFilterMode == 0,
                        onTap: () => setState(() {
                          _selectedScopeFilter = null;
                          _selectedTypeIsIncome = null;
                          _selectedMemberUidFilter = null;
                          _periodFilterMode = 0;
                        }),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipButton(
                        label: 'Só Receitas',
                        isSelected: _selectedTypeIsIncome == true,
                        onTap: () => setState(() {
                          _selectedTypeIsIncome =
                              _selectedTypeIsIncome == true ? null : true;
                        }),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipButton(
                        label: 'Só Despesas',
                        isSelected: _selectedTypeIsIncome == false,
                        onTap: () => setState(() {
                          _selectedTypeIsIncome =
                              _selectedTypeIsIncome == false ? null : false;
                        }),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipButton(
                        label: 'Mês Selecionado',
                        isSelected: _periodFilterMode == 1,
                        onTap: () => setState(() {
                          _periodFilterMode = _periodFilterMode == 1 ? 0 : 1;
                        }),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipButton(
                        label: bluePartner.displayName,
                        isSelected:
                            _selectedMemberUidFilter == bluePartner.uid,
                        onTap: () => setState(() {
                          _selectedMemberUidFilter =
                              _selectedMemberUidFilter == bluePartner.uid
                                  ? null
                                  : bluePartner.uid;
                        }),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipButton(
                        label: pinkPartner.displayName,
                        isSelected:
                            _selectedMemberUidFilter == pinkPartner.uid,
                        onTap: () => setState(() {
                          _selectedMemberUidFilter =
                              _selectedMemberUidFilter == pinkPartner.uid
                                  ? null
                                  : pinkPartner.uid;
                        }),
                      ),
                      const SizedBox(width: 8),
                      ...VisibilityScope.values.map(
                        (scope) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _FilterChipButton(
                            label: scope.label,
                            isSelected: _selectedScopeFilter == scope,
                            onTap: () => setState(
                              () => _selectedScopeFilter =
                                  _selectedScopeFilter == scope ? null : scope,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                const SectionHeader(
                  title: 'Receitas & Despesas',
                  subtitle:
                      'Toque em um lançamento para ver divisão, auditoria, editar ou excluir',
                  icon: Icons.receipt_long_rounded,
                ),
                const SizedBox(height: 12),

                if (filtered.isEmpty)
                  OurSpaceGlassCard(
                    child: Column(
                      children: [
                        Icon(
                          Icons.receipt_long_outlined,
                          color: AppColors.textSecondaryOf(context),
                          size: 28,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          controller.showDemoData
                              ? 'Nenhum lançamento visível para ${controller.activeViewer.displayName} neste filtro.'
                              : 'Nenhuma movimentação cadastrada neste filtro. Toque em "Nova Receita" ou "Nova Despesa".',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...filtered.map(
                    (tx) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _TransactionRichCard(
                        transaction: tx,
                        controller: controller,
                        formatCurrency: _formatCurrency,
                        onTap: () => showFinanceTransactionDetailSheet(
                          context: context,
                          transaction: tx,
                          controller: controller,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _buildPreviousMonthComparisonText(MonthlyFinanceReport report) {
    if (report.previousMonthExpenseTotal <= 0 &&
        report.monthlyExpenseTotal <= 0) {
      return 'Comparativo mensal: sem despesas registradas no mês atual e anterior.';
    }
    final pct = report.expenseComparisonPercentVsPreviousMonth;
    final sign = pct >= 0 ? '+' : '';
    return 'Comparação com mês anterior: $sign${pct.toStringAsFixed(1)}% nas despesas '
        '(anterior: ${_formatCurrency(report.previousMonthExpenseTotal)}).';
  }

  Future<void> _showCategoryOptionsDialog(FinanceCategoryModel category) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(category.iconData, color: category.color),
              title: Text(category.name),
              subtitle: const Text('Opções da categoria'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Editar Categoria'),
              onTap: () {
                Navigator.of(ctx).pop();
                showFinanceCategoryFormSheet(
                  context: context,
                  controller: widget.controller,
                  existingCategory: category,
                );
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: AppColors.primaryPink,
              ),
              title: const Text('Excluir Categoria'),
              onTap: () async {
                Navigator.of(ctx).pop();
                try {
                  await widget.controller.deleteFinanceCategory(category);
                  setState(() {
                    _categoryBannerFeedback =
                        'Categoria "${category.name}" removida.';
                  });
                } catch (e) {
                  setState(() {
                    _categoryBannerFeedback = e.toString();
                  });
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DistributionAndIncomeVsExpenseCard extends StatelessWidget {
  const _DistributionAndIncomeVsExpenseCard({
    required this.report,
    required this.categories,
    required this.formatCurrency,
  });

  final MonthlyFinanceReport report;
  final List<FinanceCategoryModel> categories;
  final String Function(double) formatCurrency;

  @override
  Widget build(BuildContext context) {
    final totalExp = report.monthlyExpenseTotal;
    final entries = report.expensesByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final palette = const [
      AppColors.primaryPink,
      AppColors.primaryBlue,
      Color(0xFF9BB8FF),
      Color(0xFFF7B2D4),
      Color(0xFF8E7CC3),
      Color(0xFF4DB6AC),
    ];

    final segments = <DonutSegmentData>[];
    final legendRows = <Widget>[];

    if (entries.isEmpty || totalExp <= 0) {
      segments.add(
        DonutSegmentData(
          label: 'Sem gastos',
          fraction: 1.0,
          color: AppColors.badgePinkOf(context),
          percentageText: '0%',
        ),
      );
      legendRows.add(
        _DonutLegendRow(
          color: AppColors.badgePinkOf(context),
          label: 'Sem despesas no período',
          pct: 'R\$ 0,00 (0%)',
        ),
      );
    } else {
      for (int i = 0; i < entries.length && i < 5; i++) {
        final e = entries[i];
        final frac = (e.value / totalExp).clamp(0.0, 1.0);
        final pctStr = '${(frac * 100).round()}%';
        final color = palette[i % palette.length];
        segments.add(
          DonutSegmentData(
            label: e.key,
            fraction: frac,
            color: color,
            percentageText: pctStr,
          ),
        );
        legendRows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: _DonutLegendRow(
              color: color,
              label: e.key,
              pct: '${formatCurrency(e.value)} ($pctStr)',
            ),
          ),
        );
      }
    }

    final incPlusExp = report.monthlyIncomeTotal + report.monthlyExpenseTotal;
    final incRatio = incPlusExp <= 0
        ? 0.5
        : (report.monthlyIncomeTotal / incPlusExp).clamp(0.05, 0.95);

    return OurSpaceGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Distribuição Financeira',
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Gráfico de Receitas vs. Despesas e Gastos por Categoria',
            style: TextStyle(
              color: AppColors.textSecondaryOf(context),
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 12),

          // Barra comparativa Receitas versus Despesas
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Receitas: ${formatCurrency(report.monthlyIncomeTotal)}',
                style: const TextStyle(
                  color: AppColors.primaryBlue,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Despesas: ${formatCurrency(report.monthlyExpenseTotal)}',
                style: const TextStyle(
                  color: AppColors.primaryPink,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  Expanded(
                    flex: (incRatio * 100).round().clamp(1, 99),
                    child: Container(color: AppColors.primaryBlue),
                  ),
                  Expanded(
                    flex: ((1.0 - incRatio) * 100).round().clamp(1, 99),
                    child: Container(color: AppColors.primaryPink),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),
          Row(
            children: [
              SoftMultiSegmentDonut(
                size: 106,
                strokeWidth: 16,
                centerLabel: totalExp > 0 ? 'Gastos\npor Cat.' : '0%',
                segments: segments,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  children: legendRows,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetsAndAlertsCard extends StatelessWidget {
  const _BudgetsAndAlertsCard({
    required this.controller,
    required this.report,
    required this.formatCurrency,
  });

  final CoupleWorkspaceController controller;
  final MonthlyFinanceReport report;
  final String Function(double) formatCurrency;

  @override
  Widget build(BuildContext context) {
    final limit = report.overallBudgetLimit;
    final spent = report.monthlyExpenseTotal;
    final alert = report.overallBudgetAlertLevel;

    return OurSpaceGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Orçamento Mensal & Limites',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Planejado vs. Gasto Real com alertas automáticos',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                key: const ValueKey('open_budget_sheet_button'),
                onPressed: () => showFinanceBudgetFormSheet(
                  context: context,
                  controller: controller,
                ),
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text('Definir'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (limit <= 0)
            Text(
              'Nenhum orçamento mensal geral definido para este mês. Toque em "Definir" para configurar.',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12,
              ),
            )
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Gasto Real: ${formatCurrency(spent)} de ${formatCurrency(limit)}',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${report.overallBudgetPercentageUsed}% utilizado',
                  style: TextStyle(
                    color: alert == BudgetAlertLevel.normal
                        ? AppColors.primaryBlue
                        : AppColors.primaryPink,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            GradientProgressBar(
              progress: report.overallBudgetUsageRatio.clamp(0.0, 1.0),
              height: 9,
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: alert == BudgetAlertLevel.normal
                    ? AppColors.badgeBlueOf(context)
                    : AppColors.badgePinkOf(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    alert == BudgetAlertLevel.normal
                        ? Icons.check_circle_outline_rounded
                        : Icons.warning_amber_rounded,
                    size: 15,
                    color: alert == BudgetAlertLevel.normal
                        ? AppColors.primaryBlue
                        : AppColors.primaryPink,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      alert.label,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (report.categoryBudgetStatuses.isNotEmpty) ...[
            const Divider(height: 22),
            Text(
              'Limites por Categoria:',
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ...report.categoryBudgetStatuses.map(
              (catStatus) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${catStatus.categoryName} (${catStatus.percentageUsed}%)',
                          style: TextStyle(
                            color: AppColors.textPrimaryOf(context),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${formatCurrency(catStatus.spentAmount)} / ${formatCurrency(catStatus.limitAmount)}',
                          style: TextStyle(
                            color: catStatus.alertLevel ==
                                    BudgetAlertLevel.normal
                                ? AppColors.textSecondaryOf(context)
                                : AppColors.primaryPink,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    GradientProgressBar(
                      progress: catStatus.clampedProgress,
                      height: 6,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TransactionRichCard extends StatelessWidget {
  const _TransactionRichCard({
    required this.transaction,
    required this.controller,
    required this.formatCurrency,
    required this.onTap,
  });

  final FinanceTransactionModel transaction;
  final CoupleWorkspaceController controller;
  final String Function(double) formatCurrency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final split = transaction.split;

    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: OurSpaceGlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: transaction.isIncome
                        ? AppColors.badgeBlueOf(context)
                        : AppColors.badgePinkOf(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    transaction.isIncome
                        ? Icons.trending_up_rounded
                        : Icons.trending_down_rounded,
                    color: transaction.isIncome
                        ? AppColors.primaryBlue
                        : AppColors.primaryPink,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        transaction.title,
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${transaction.categoryName} • ${transaction.formattedDate}'
                        '${transaction.isIncome ? " • ${transaction.incomeSource}" : " • ${transaction.paymentMethod}"}',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${transaction.isIncome ? '+' : '-'} ${formatCurrency(transaction.amount)}',
                  style: TextStyle(
                    color: transaction.isIncome
                        ? AppColors.primaryBlue
                        : AppColors.primaryPink,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                ScopeBadge(scope: transaction.audit.visibility),
                if (!transaction.isIncome && split != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundOf(context),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: Text(
                      split.mode.shortLabel,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Resp.: ${controller.resolveUserName(transaction.responsibleUid)} • '
                    'Ed.: ${controller.resolveUserName(transaction.audit.updatedBy)}',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PartnerSplitStatusBox extends StatelessWidget {
  const _PartnerSplitStatusBox({
    required this.name,
    required this.shareAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.bgColor,
    required this.accentColor,
  });

  final String name;
  final String shareAmount;
  final String paidAmount;
  final String remainingAmount;
  final Color bgColor;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accentColor,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Deve pagar: $shareAmount',
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            'Já pago: $paidAmount',
            style: TextStyle(
              color: AppColors.textSecondaryOf(context),
              fontSize: 11,
            ),
          ),
          Text(
            'Pendente: $remainingAmount',
            style: TextStyle(
              color: AppColors.textSecondaryOf(context),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniCompareStat extends StatelessWidget {
  const _MiniCompareStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.textSecondaryOf(context),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _SummaryMetricBox extends StatelessWidget {
  const _SummaryMetricBox({
    required this.title,
    required this.value,
    required this.icon,
    required this.bgColor,
    required this.accentColor,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color bgColor;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: accentColor),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutLegendRow extends StatelessWidget {
  const _DonutLegendRow({
    required this.color,
    required this.label,
    required this.pct,
  });

  final Color color;
  final String label;
  final String pct;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          pct,
          style: TextStyle(
            color: AppColors.textPrimaryOf(context),
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _SoftMonthlyBarsChart extends StatelessWidget {
  const _SoftMonthlyBarsChart({required this.points});

  final List<MonthlyEvolutionPoint> points;

  @override
  Widget build(BuildContext context) {
    double maxVal = 1.0;
    for (final p in points) {
      if (p.incomeTotal > maxVal) maxVal = p.incomeTotal;
      if (p.expenseTotal > maxVal) maxVal = p.expenseTotal;
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: points.map((p) {
        final incFactor = (p.incomeTotal / maxVal).clamp(0.10, 1.0);
        final expFactor = (p.expenseTotal / maxVal).clamp(0.10, 1.0);
        return Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  width: 8,
                  height: 64 * incFactor,
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(width: 3),
                Container(
                  width: 8,
                  height: 64 * expFactor,
                  decoration: BoxDecoration(
                    color: AppColors.primaryPink.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              p.monthShortLabel,
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
      }).toList(),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.badgePinkOf(context),
      backgroundColor: AppColors.surfaceOf(context),
      side: BorderSide(
        color: isSelected ? AppColors.primaryPink : AppColors.borderOf(context),
      ),
      labelStyle: TextStyle(
        color: isSelected ? AppColors.textPrimaryOf(context) : AppColors.textSecondaryOf(context),
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
        fontSize: 12.5,
      ),
    );
  }
}
