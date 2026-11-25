import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/couple_profiles_bar.dart';
import '../../../../core/widgets/floral_decorations.dart';
import '../../../../core/widgets/gradient_progress_bar.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../../../core/widgets/scope_badge.dart';
import '../../../../core/widgets/section_header.dart';
import '../../data/models/detailed_goal_model.dart';
import '../../data/services/goals_calculator_service.dart';
import '../widgets/goal_detail_and_contributions_sheet.dart';
import '../widgets/goal_form_sheet.dart';

/// Sistema Completo de Metas do OUR SPACE (Etapa 3):
/// - Criação e edição de metas com capa, categoria, prazos e privacidade.
/// - Aportes e retiradas com cálculo atômico e histórico auditável.
/// - Estados visuais estritos (Sem conclusão por arredondamento).
/// - Filtros, busca por nome, ordenação por progresso/prazo/valor e arquivamento.
class GoalsOverviewScreen extends StatefulWidget {
  const GoalsOverviewScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<GoalsOverviewScreen> createState() => _GoalsOverviewScreenState();
}

class _GoalsOverviewScreenState extends State<GoalsOverviewScreen> {
  GoalFilterType _selectedFilter = GoalFilterType.all;
  GoalSortOrder _selectedSort = GoalSortOrder.byProgress;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatCurrency(double value) {
    final absVal = value.abs().toStringAsFixed(2).replaceAll('.', ',');
    return 'R\$ $absVal';
  }

  Color _statusBadgeColor(GoalVisualStatus status) {
    switch (status) {
      case GoalVisualStatus.completed:
        return AppColors.successMint;
      case GoalVisualStatus.nearTarget:
        return AppColors.primaryPink;
      case GoalVisualStatus.inProgress:
        return AppColors.primaryBlue;
      case GoalVisualStatus.overdue:
        return AppColors.alertCoral;
      case GoalVisualStatus.notStarted:
        return AppColors.textMutedOf(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final allVisible = controller.visibleDetailedGoals;
    final activeGoals = allVisible.where((g) => !g.isArchived).toList();
    final summary = controller.goalsDashboardSummary;

    final filteredGoals = GoalsCalculatorService.filterAndSortGoals(
      visibleGoals: allVisible,
      filter: _selectedFilter,
      sortOrder: _selectedSort,
      currentViewerUid: controller.activeViewer.uid,
      partnerUid: controller.otherPartnerProfile.uid,
      searchQuery: _searchQuery,
    );

    final avgProgress = activeGoals.isEmpty
        ? 0.0
        : activeGoals.fold(0.0, (s, g) => s + g.clampedProgress) /
            activeGoals.length;

    final partnerA = controller.bluePartnerProfile;
    final partnerB = controller.pinkPartnerProfile;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('goals_open_create_sheet_fab'),
        onPressed: () {
          GoalFormSheet.show(context, controller: controller);
        },
        backgroundColor: AppColors.primaryPink,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Nova Meta',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned(
              top: 0,
              right: -8,
              child: TopRightFloralHeader(width: 175, height: 74),
            ),
            ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 96),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Metas do Casal & Individuais',
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Planejamento de sonhos, aportes e conquistas reais',
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      key: const Key('goals_header_new_goal_button'),
                      onPressed: () =>
                          GoalFormSheet.show(context, controller: controller),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.badgePinkOf(context),
                        foregroundColor: AppColors.primaryPink,
                      ),
                      icon: const Icon(Icons.flag_rounded, size: 17),
                      label: const Text(
                        'Criar',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                CoupleProfilesBar(controller: controller),
                const SizedBox(height: 16),

                // Card de Visão Geral & Acumulado Compartilhado
                OurSpaceGlassCard(
                  backgroundColor: AppColors.surfaceOf(context),
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          SoftCircularRingIndicator(
                            progress: avgProgress,
                            size: 76,
                            strokeWidth: 8,
                            activeColor: AppColors.primaryPink,
                            trackColor: AppColors.badgePinkOf(context),
                            centerChild: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${(avgProgress * 100).floor()}%',
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(context),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Média',
                                  style: TextStyle(
                                    color: AppColors.textSecondaryOf(context),
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Acumulado em Metas Compartilhadas',
                                  style: TextStyle(
                                    color: AppColors.textSecondaryOf(context),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _formatCurrency(
                                    summary.totalAccumulatedInSharedGoals,
                                  ),
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(context),
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  summary.nextGoalToReach != null
                                      ? 'Próxima conquista: ${summary.nextGoalToReach!.title} (${summary.nextGoalToReach!.displayPercentage}%)'
                                      : '${activeGoals.length} meta(s) ativa(s) no espaço',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.primaryBlue,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Busca por nome e Ordenação
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('goals_search_input'),
                        controller: _searchController,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        decoration: InputDecoration(
                          hintText: 'Buscar meta por nome ou categoria...',
                          prefixIcon:
                              const Icon(Icons.search_rounded, size: 20),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                  icon: const Icon(
                                    Icons.clear_rounded,
                                    size: 18,
                                  ),
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    PopupMenuButton<GoalSortOrder>(
                      key: const Key('goals_sort_menu_button'),
                      initialValue: _selectedSort,
                      tooltip: 'Ordenar metas',
                      onSelected: (order) =>
                          setState(() => _selectedSort = order),
                      itemBuilder: (context) => GoalSortOrder.values
                          .map(
                            (order) => PopupMenuItem<GoalSortOrder>(
                              value: order,
                              child: Text('Ordenar: ${order.label}'),
                            ),
                          )
                          .toList(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderOf(context)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.sort_rounded,
                              size: 18,
                              color: AppColors.primaryPink,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _selectedSort.label,
                              style: TextStyle(
                                color: AppColors.textPrimaryOf(context),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Chips de Filtro (Seção 5)
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: GoalFilterType.values.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final filter = GoalFilterType.values[index];
                      final selected = _selectedFilter == filter;
                      return ChoiceChip(
                        key: Key('goals_filter_chip_${filter.name}'),
                        label: Text(filter.label),
                        selected: selected,
                        selectedColor: AppColors.primaryPink,
                        backgroundColor: AppColors.surfaceOf(context),
                        labelStyle: TextStyle(
                          color:
                              selected ? Colors.white : AppColors.textPrimaryOf(context),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedFilter = filter),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 18),

                SectionHeader(
                  title: _selectedFilter == GoalFilterType.archived
                      ? 'Metas Arquivadas'
                      : 'Objetivos (${filteredGoals.length})',
                  subtitle:
                      'Toque em uma meta para registrar aportes, retiradas ou editar',
                  icon: Icons.flag_rounded,
                ),
                const SizedBox(height: 12),

                if (filteredGoals.isEmpty)
                  OurSpaceGlassCard(
                    child: Column(
                      children: [
                        const Icon(
                          Icons.flag_circle_outlined,
                          size: 38,
                          color: AppColors.primaryPink,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          allVisible.isEmpty
                              ? 'Nenhuma meta cadastrada ainda no espaço. Crie a primeira meta do casal!'
                              : 'Nenhuma meta encontrada para o filtro "${_selectedFilter.label}".',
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
                  ...filteredGoals.map((goal) {
                    final status = goal.visualStatus();
                    final statusColor = _statusBadgeColor(status);
                    final preset = goal.coverPreset;
                    final contribA = goal.contributedByUid(partnerA.uid);
                    final contribB = goal.contributedByUid(partnerB.uid);
                    final estimatedDate = goal.estimatedCompletionLabel();

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: InkWell(
                        key: Key('goal_card_${goal.id}'),
                        borderRadius: BorderRadius.circular(22),
                        onTap: () => GoalDetailAndContributionsSheet.show(
                          context,
                          controller: controller,
                          goalId: goal.id,
                        ),
                        child: OurSpaceGlassCard(
                          useGradientBorder: true,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Cabeçalho com capa, categoria e estado visual
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: goal.accentColor
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Icon(
                                      preset.icon,
                                      color: goal.accentColor,
                                      size: 24,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: statusColor
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(99),
                                              ),
                                              child: Text(
                                                status.label,
                                                style: TextStyle(
                                                  color: statusColor,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppColors.badgePinkOf(context),
                                                borderRadius:
                                                    BorderRadius.circular(99),
                                              ),
                                              child: Text(
                                                goal.categoryName,
                                                style: TextStyle(
                                                  color: AppColors.textPrimaryOf(context),
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            if (goal.isArchived)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 2.5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AppColors.badgeBlueOf(context),
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                ),
                                                child: const Text(
                                                  'Arquivada',
                                                  style: TextStyle(
                                                    color:
                                                        AppColors.primaryBlue,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          goal.title,
                                          style: TextStyle(
                                            color: AppColors.textPrimaryOf(context),
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        if (goal.description.trim().isNotEmpty)
                                          Text(
                                            goal.description,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: AppColors.textSecondaryOf(context),
                                              fontSize: 12,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SoftCircularRingIndicator(
                                    progress: goal.clampedProgress,
                                    size: 52,
                                    strokeWidth: 5.5,
                                    activeColor: goal.accentColor,
                                    trackColor: AppColors.badgePinkOf(context),
                                    centerChild: Text(
                                      '${goal.displayPercentage}%',
                                      style: TextStyle(
                                        color: AppColors.textPrimaryOf(context),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              GradientProgressBar(
                                progress: goal.clampedProgress,
                                height: 8,
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${_formatCurrency(goal.currentAmount)} / ${_formatCurrency(goal.targetAmount)}',
                                        style: TextStyle(
                                          color: AppColors.textPrimaryOf(context),
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        goal.isCompleted
                                            ? 'Meta concluída com sucesso!'
                                            : 'Faltam ${_formatCurrency(goal.remainingAmount)}',
                                        style: TextStyle(
                                          color: AppColors.textSecondaryOf(context),
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                  ScopeBadge(scope: goal.audit.visibility),
                                ],
                              ),
                              const SizedBox(height: 10),
                              // Contribuição resumida de cada integrante
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.backgroundOf(context),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${partnerA.displayName}: ${_formatCurrency(contribA)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: AppColors.primaryBlue,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        '${partnerB.displayName}: ${_formatCurrency(contribB)}',
                                        textAlign: TextAlign.end,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: AppColors.primaryPink,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Divider(height: 20),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      estimatedDate != null && !goal.isCompleted
                                          ? '${goal.deadlineLabel} • Est.: $estimatedDate'
                                          : goal.deadlineLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.primaryBlue,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Aportes (${goal.contributions.length}) >',
                                    style: const TextStyle(
                                      color: AppColors.primaryPink,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
