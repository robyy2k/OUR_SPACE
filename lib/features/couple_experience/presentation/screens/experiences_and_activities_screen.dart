import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../data/models/couple_activity_model.dart';
import '../../data/models/daily_question_model.dart';
import '../../data/models/special_date_model.dart';
import '../widgets/daily_question_card.dart';
import '../widgets/letters_and_capsules_tab.dart';

/// Cartão modular da Home para Experiências, Atividades, Roleta e Sugestões (Etapa 5).
class ExperiencesHomeCard extends StatelessWidget {
  const ExperiencesHomeCard({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;
    final uid = controller.activeViewer.uid;
    final allActivities = exp.visibleActivitiesFor(uid);
    final completedCount = allActivities
        .where((a) => a.status == CoupleActivityStatus.completed)
        .length;
    final nextPlanned = exp.nextPlannedActivityFor(uid);
    final progress =
        allActivities.isEmpty ? 0.0 : completedCount / allActivities.length;
    final dailyView = exp.currentDailyQuestionView(
      viewerUid: uid,
      partnerUid: controller.companionViewer.uid,
      viewerName: controller.activeViewer.displayName,
      partnerName: controller.companionViewer.displayName,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkTextSecondary : AppColors.textSecondaryOf(context);

    void openTab(int tabIndex) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ExperiencesAndActivitiesScreen(
            controller: controller,
            initialTabIndex: tabIndex,
          ),
        ),
      );
    }

    return OurSpaceGlassCard(
      padding: const EdgeInsets.all(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openTab(0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.primaryBlue, AppColors.primaryPink],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.explore_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Experiências & Atividades',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        '$completedCount/${allActivities.length} concluídas',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: muted),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: muted, size: 20),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : AppColors.primaryBlue.withValues(alpha: 0.12),
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.primaryPink,
                ),
              ),
            ),
            if (nextPlanned != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.event_available_rounded,
                      size: 16,
                      color: AppColors.primaryBlue,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        nextPlanned.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _QuickExperienceIconBtn(
                  key: const ValueKey('exp_card_roulette_shortcut'),
                  icon: Icons.casino_outlined,
                  tooltip: 'Roleta de Decisões',
                  color: AppColors.primaryBlue,
                  onTap: () => openTab(1),
                ),
                _QuickExperienceIconBtn(
                  key: const ValueKey('exp_card_suggestions_shortcut'),
                  icon: Icons.lightbulb_outline_rounded,
                  tooltip: 'Sugestões de Dates',
                  color: AppColors.primaryPink,
                  onTap: () => openTab(2),
                ),
                _QuickExperienceIconBtn(
                  key: const ValueKey('exp_card_daily_question_shortcut'),
                  icon: dailyView.isRevealed
                      ? Icons.mark_chat_read_rounded
                      : Icons.forum_outlined,
                  tooltip: dailyView.isRevealed
                      ? 'Pergunta Diária (revelada!)'
                      : 'Pergunta Diária do Casal',
                  color: dailyView.partnerHasAnswered &&
                          !dailyView.viewerHasAnswered
                      ? AppColors.primaryPink
                      : AppColors.primaryBlue,
                  showDot: dailyView.partnerHasAnswered &&
                      !dailyView.viewerHasAnswered,
                  onTap: () => openTab(3),
                ),
                _QuickExperienceIconBtn(
                  key: const ValueKey('exp_card_letters_capsule_shortcut'),
                  icon: Icons.mail_outline_rounded,
                  tooltip: 'Cartinhas & Cápsula do Tempo',
                  color: AppColors.primaryPink,
                  showDot: exp.receivedUnopenedLettersFor(uid).isNotEmpty,
                  onTap: () => openTab(4),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickExperienceIconBtn extends StatelessWidget {
  const _QuickExperienceIconBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
    this.showDot = false,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.elevatedSurfaceOf(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.borderOf(context)),
          ),
          child: Badge(
            isLabelVisible: showDot,
            backgroundColor: AppColors.primaryPink,
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }
}

/// Tela principal da Etapa 5: Atividades, Roleta de Decisões e Sugestões de Encontros.
class ExperiencesAndActivitiesScreen extends StatefulWidget {
  const ExperiencesAndActivitiesScreen({
    super.key,
    required this.controller,
    this.initialTabIndex = 0,
  });

  final CoupleWorkspaceController controller;
  final int initialTabIndex;

  @override
  State<ExperiencesAndActivitiesScreen> createState() =>
      _ExperiencesAndActivitiesScreenState();
}

class _ExperiencesAndActivitiesScreenState
    extends State<ExperiencesAndActivitiesScreen> {
  // Filtros de Atividades
  String _searchQuery = '';
  CoupleActivityCategory? _selectedCategory;
  CoupleActivityStatus? _selectedStatus;

  // Estado da Roleta (100% local)
  CoupleActivityCategory? _rouletteCategory;
  final TextEditingController _rouletteBudgetController =
      TextEditingController();
  final TextEditingController _customOptionController = TextEditingController();
  bool _rouletteIncludeCompleted = false;
  final List<String> _customRouletteOptions = <String>[];
  double _wheelTurns = 0.0;
  RouletteOption? _lastWinner;
  String? _rouletteMessage;
  final Random _localRandom = Random();

  // Filtros de Sugestões
  bool _onlyFavoriteSuggestions = false;
  DateSuggestionEnvironment? _selectedEnvironment;

  @override
  void dispose() {
    _rouletteBudgetController.dispose();
    _customOptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    return AnimatedBuilder(
      animation: Listenable.merge([widget.controller, exp]),
      builder: (context, _) {
        return DefaultTabController(
          length: 5,
          initialIndex: widget.initialTabIndex.clamp(0, 4),
          child: Builder(
            builder: (tabContext) {
              return Scaffold(
                appBar: AppBar(
                  title: const Text(
                    'Experiências & Atividades',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  bottom: const TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    labelPadding: EdgeInsets.symmetric(horizontal: 12),
                    labelStyle: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                    unselectedLabelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                    tabs: [
                      Tab(
                        icon: Icon(Icons.checklist_rounded, size: 19),
                        text: 'Atividades',
                      ),
                      Tab(
                        icon: Icon(Icons.casino_rounded, size: 19),
                        text: 'Roleta',
                      ),
                      Tab(
                        icon: Icon(Icons.lightbulb_outline_rounded, size: 19),
                        text: 'Sugestões',
                      ),
                      Tab(
                        icon: Icon(Icons.forum_outlined, size: 19),
                        text: 'Pergunta',
                      ),
                      Tab(
                        icon: Icon(Icons.mail_outline_rounded, size: 19),
                        text: 'Cartas',
                      ),
                    ],
                  ),
                ),
                body: TabBarView(
                  children: [
                    _buildActivitiesTab(tabContext),
                    _buildRouletteTab(tabContext),
                    _buildSuggestionsTab(tabContext),
                    _buildDailyQuestionTab(tabContext),
                    LettersAndCapsulesTab(controller: widget.controller),
                  ],
                ),
                floatingActionButton: FloatingActionButton.extended(
                  onPressed: () => _openActivityDialog(tabContext),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Nova atividade'),
                ),
              );
            },
          ),
        );
      },
    );
  }

  // ===========================================================================
  // TAB 1 — ATIVIDADES DO CASAL
  // ===========================================================================

  Widget _buildActivitiesTab(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    final uid = widget.controller.activeViewer.uid;
    final items = exp.visibleActivitiesFor(
      uid,
      category: _selectedCategory,
      status: _selectedStatus,
      query: _searchQuery,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkTextSecondary : AppColors.textSecondaryOf(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: 'Buscar atividades, locais ou categorias...',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: const Text('Todos status'),
                  selected: _selectedStatus == null,
                  onSelected: (_) => setState(() => _selectedStatus = null),
                ),
              ),
              for (final st in CoupleActivityStatus.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(st.label),
                    selected: _selectedStatus == st,
                    onSelected: (_) => setState(() => _selectedStatus = st),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: const Text('Todas categorias'),
                  selected: _selectedCategory == null,
                  onSelected: (_) => setState(() => _selectedCategory = null),
                ),
              ),
              for (final cat in CoupleActivityCategory.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: Text(cat.label),
                    selected: _selectedCategory == cat,
                    onSelected: (_) => setState(
                      () => _selectedCategory =
                          _selectedCategory == cat ? null : cat,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          OurSpaceGlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(Icons.explore_off_rounded, size: 40, color: muted),
                const SizedBox(height: 8),
                const Text(
                  'Nenhuma atividade encontrada',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  'Crie uma atividade personalizada ou adicione uma ideia pronta na aba Sugestões.',
                  style: TextStyle(fontSize: 12.5, color: muted),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          for (final activity in items) ...[
            _buildActivityCard(context, activity),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _buildActivityCard(
    BuildContext context,
    CoupleActivityModel activity,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkTextSecondary : AppColors.textSecondaryOf(context);
    final statusColor = _statusColor(activity.status);

    return OurSpaceGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  activity.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  activity.status.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          if (activity.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              activity.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: muted),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _miniChip(Icons.category_outlined, activity.category.label),
              _miniChip(
                Icons.schedule_rounded,
                '${activity.estimatedDurationMinutes} min',
              ),
              _miniChip(Icons.flag_outlined, activity.priority.label),
              if (activity.estimatedCost != null)
                _miniChip(
                  Icons.payments_outlined,
                  'R\$ ${activity.estimatedCost!.toStringAsFixed(2)}',
                ),
              if (activity.location.isNotEmpty)
                _miniChip(Icons.place_outlined, activity.location),
              if (activity.plannedDateIso != null)
                _miniChip(
                  Icons.event_available_rounded,
                  activity.linkedCalendarEventId != null
                      ? '${activity.plannedDateIso} (Agenda)'
                      : activity.plannedDateIso!,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  activity.completedAt != null
                      ? 'Concluída em ${CivilDateUtils.formatBr(activity.completedAt!)} • Sugerida por ${activity.suggestedByName}'
                      : 'Sugerida por ${activity.suggestedByName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: muted),
                ),
              ),
              IconButton(
                tooltip: 'Planejar no calendário',
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(Icons.calendar_month_rounded, size: 19),
                onPressed: () => _pickDateAndPlanActivity(context, activity),
              ),
              if (activity.status != CoupleActivityStatus.completed)
                IconButton(
                  tooltip: 'Marcar como concluída',
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 19,
                    color: Color(0xFF10B981),
                  ),
                  onPressed: () => widget.controller.coupleExperienceController
                      .updateActivityStatus(
                    activityId: activity.id,
                    status: CoupleActivityStatus.completed,
                    actorUid: widget.controller.activeViewer.uid,
                  ),
                ),
              IconButton(
                tooltip: 'Editar',
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(Icons.edit_outlined, size: 19),
                onPressed: () => _openActivityDialog(context, existing: activity),
              ),
              IconButton(
                tooltip: 'Excluir',
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: Colors.redAccent,
                ),
                onPressed: () => _confirmDeleteActivity(context, activity),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.primaryBlue),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(CoupleActivityStatus status) {
    switch (status) {
      case CoupleActivityStatus.idea:
        return AppColors.primaryBlue;
      case CoupleActivityStatus.planned:
        return AppColors.primaryPink;
      case CoupleActivityStatus.inProgress:
        return Colors.orange;
      case CoupleActivityStatus.completed:
        return Color(0xFF10B981);
    }
  }

  // ===========================================================================
  // TAB 2 — ROLETA DE DECISÕES (100% LOCAL, SEM CHAMADAS À IA)
  // ===========================================================================

  Widget _buildRouletteTab(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    final uid = widget.controller.activeViewer.uid;
    final activities = exp.visibleActivitiesFor(uid);
    final parsedBudget = double.tryParse(
      _rouletteBudgetController.text.trim().replaceAll(',', '.'),
    );
    final candidates = DecisionRouletteEngine.buildPool(
      activities: activities,
      customOptions: _customRouletteOptions,
      categoryFilter: _rouletteCategory,
      maxBudget: parsedBudget,
      includeCompleted: _rouletteIncludeCompleted,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkTextSecondary : AppColors.textSecondaryOf(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        OurSpaceGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Roleta de Decisões do Casal',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
              const SizedBox(height: 4),
              Text(
                'Sorteio 100% local e instantâneo (zero custo de IA).',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<CoupleActivityCategory?>(
                initialValue: _rouletteCategory,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Filtrar por categoria',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem<CoupleActivityCategory?>(
                    value: null,
                    child: Text('Todas as categorias'),
                  ),
                  for (final cat in CoupleActivityCategory.values)
                    DropdownMenuItem<CoupleActivityCategory?>(
                      value: cat,
                      child: Text(cat.label),
                    ),
                ],
                onChanged: (v) => setState(() => _rouletteCategory = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _rouletteBudgetController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Orçamento máximo opcional (R\$)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Incluir atividades já concluídas',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                  Switch(
                    value: _rouletteIncludeCompleted,
                    onChanged: (v) =>
                        setState(() => _rouletteIncludeCompleted = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customOptionController,
                      decoration: const InputDecoration(
                        hintText: 'Adicionar opção personalizada...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      final text = _customOptionController.text.trim();
                      if (text.isEmpty) return;
                      setState(() {
                        _customRouletteOptions.add(text);
                        _customOptionController.clear();
                      });
                    },
                    child: const Text('Incluir'),
                  ),
                ],
              ),
              if (_customRouletteOptions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (int i = 0; i < _customRouletteOptions.length; i++)
                      InputChip(
                        label: Text(_customRouletteOptions[i]),
                        onDeleted: () => setState(
                          () => _customRouletteOptions.removeAt(i),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        OurSpaceGlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              AnimatedRotation(
                turns: _wheelTurns,
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                child: Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const SweepGradient(
                      colors: [
                        AppColors.primaryBlue,
                        AppColors.primaryPink,
                        Color(0xFF10B981),
                        AppColors.primaryBlue,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryBlue.withValues(alpha: 0.25),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.casino_rounded,
                      color: Colors.white,
                      size: 44,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${candidates.length} opção(ões) elegível(is) na roleta',
                style: TextStyle(fontSize: 12.5, color: muted),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: candidates.isEmpty
                    ? null
                    : () {
                        final winner = DecisionRouletteEngine.spin(
                          pool: candidates,
                          random: _localRandom,
                        );
                        setState(() {
                          _wheelTurns += 2.0 + _localRandom.nextDouble();
                          _lastWinner = winner;
                          _rouletteMessage = winner == null
                              ? 'Nenhuma opção disponível para sortear.'
                              : null;
                        });
                      },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Girar roleta'),
              ),
              if (_rouletteMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _rouletteMessage!,
                  style: TextStyle(fontSize: 12.5, color: muted),
                ),
              ],
              if (_lastWinner != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primaryPink.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primaryPink.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Resultado sorteado',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryPink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _lastWinner!.label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        onPressed: () =>
                            _promoteWinnerToPlannedActivity(context, _lastWinner!),
                        icon: const Icon(Icons.event_available_rounded),
                        label: const Text('Transformar em atividade planejada'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _promoteWinnerToPlannedActivity(
    BuildContext context,
    RouletteOption winner,
  ) async {
    final exp = widget.controller.coupleExperienceController;
    final actor = widget.controller.activeViewer;
    CoupleActivityModel activity;
    if (winner.activity != null) {
      activity = exp.findActivityById(winner.activity!.id) ?? winner.activity!;
    } else {
      activity = await exp.saveActivity(
        title: winner.label,
        description: 'Criada a partir da Roleta de Decisões.',
        category: CoupleActivityCategory.others,
        status: CoupleActivityStatus.planned,
        actorUid: actor.uid,
        actorName: actor.displayName,
      );
    }

    if (!context.mounted) return;
    await _pickDateAndPlanActivity(context, activity);
  }

  // ===========================================================================
  // TAB 3 — SUGESTÕES GENÉRICAS DE ENCONTROS
  // ===========================================================================

  Widget _buildSuggestionsTab(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    final uid = widget.controller.activeViewer.uid;
    final favs = exp.favoriteSuggestionIdsFor(uid);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkTextSecondary : AppColors.textSecondaryOf(context);

    final filtered = DateSuggestionsCatalog.all.where((s) {
      if (_onlyFavoriteSuggestions && !favs.contains(s.id)) return false;
      if (_selectedEnvironment != null && s.environment != _selectedEnvironment) {
        return false;
      }
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        OurSpaceGlassCard(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: AppColors.primaryBlue,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Ideias genéricas de encontros — sem locais ou preços reais fixos. Personalize ao adicionar.',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: const Text('Favoritas'),
                  selected: _onlyFavoriteSuggestions,
                  onSelected: (v) =>
                      setState(() => _onlyFavoriteSuggestions = v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: const Text('Todos ambientes'),
                  selected: _selectedEnvironment == null,
                  onSelected: (_) =>
                      setState(() => _selectedEnvironment = null),
                ),
              ),
              for (final env in DateSuggestionEnvironment.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(env.label),
                    selected: _selectedEnvironment == env,
                    onSelected: (_) =>
                        setState(() => _selectedEnvironment = env),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final suggestion in filtered) ...[
          OurSpaceGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        suggestion.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: favs.contains(suggestion.id)
                          ? 'Remover dos favoritos'
                          : 'Favoritar sugestão',
                      padding: const EdgeInsets.all(4),
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      icon: Icon(
                        favs.contains(suggestion.id)
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: favs.contains(suggestion.id)
                            ? AppColors.primaryPink
                            : muted,
                        size: 20,
                      ),
                      onPressed: () => exp.toggleFavoriteSuggestion(
                        userUid: uid,
                        suggestionId: suggestion.id,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  suggestion.description,
                  style: TextStyle(fontSize: 12.5, color: muted),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _miniChip(Icons.auto_awesome_outlined, 'Ideia genérica'),
                    _miniChip(
                      Icons.schedule_rounded,
                      '${suggestion.estimatedDurationMinutes} min',
                    ),
                    _miniChip(Icons.payments_outlined, suggestion.costTier.label),
                    _miniChip(Icons.home_outlined, suggestion.environment.label),
                    _miniChip(
                      Icons.tune_rounded,
                      'Planej. ${suggestion.planningLevel.label}',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      await exp.addActivityFromSuggestion(
                        suggestion: suggestion,
                        actorUid: uid,
                        actorName: widget.controller.activeViewer.displayName,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '"${suggestion.name}" adicionada às atividades do casal.',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_task_rounded, size: 18),
                    label: const Text('Adicionar às atividades'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  // ===========================================================================
  // TAB 4 — PERGUNTA DIÁRIA DO CASAL (SIGILO MÚTUO + CATEGORIAS + HISTÓRICO)
  // ===========================================================================

  Widget _buildDailyQuestionTab(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    final viewer = widget.controller.activeViewer;
    final partner = widget.controller.companionViewer;
    final view = exp.currentDailyQuestionView(
      viewerUid: viewer.uid,
      partnerUid: partner.uid,
      viewerName: viewer.displayName,
      partnerName: partner.displayName,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        DailyQuestionHomeCard(controller: widget.controller),
        if (!view.isRevealed && view.remainingSkips > 0) ...[
          const SizedBox(height: 12),
          OurSpaceGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Trocar pergunta por categoria (${view.remainingSkips} restante${view.remainingSkips == 1 ? '' : 's'} hoje)',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final cat in DailyQuestionCategory.values)
                      if (!cat.isIntimate || view.isIntimateUnlockedForCouple)
                        ActionChip(
                          key: ValueKey('skip_to_cat_${cat.firestoreValue}'),
                          avatar: const Icon(Icons.shuffle_rounded, size: 15),
                          label: Text(
                            cat.label,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onPressed: () async {
                            try {
                              await exp.skipDailyQuestion(
                                actorUid: viewer.uid,
                                partnerUid: partner.uid,
                                preferredCategory: cat,
                              );
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      e.toString().replaceFirst(
                                            'Bad state: ',
                                            '',
                                          ),
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                        ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const ValueKey('open_daily_question_history_full_btn'),
          onPressed: () => showDailyQuestionHistorySheet(
            context: context,
            controller: widget.controller,
          ),
          icon: const Icon(Icons.history_rounded, size: 18),
          label: const Text('Ver histórico de perguntas anteriores'),
        ),
      ],
    );
  }

  // ===========================================================================
  // DIÁLOGOS: CRIAR / EDITAR / PLANEJAR NO CALENDÁRIO / EXCLUIR
  // ===========================================================================

  Future<void> _pickDateAndPlanActivity(
    BuildContext context,
    CoupleActivityModel activity,
  ) async {
    final now = DateTime.now();
    final initial = activity.plannedCivilDate ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null || !context.mounted) return;

    final availabilityHint =
        widget.controller.availabilitySummaryForActivityDate(picked);

    await widget.controller.planCoupleActivityWithCalendar(
      activityId: activity.id,
      date: picked,
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Planejada para ${CivilDateUtils.formatBr(picked)} no Calendário. $availabilityHint',
        ),
      ),
    );
  }

  Future<void> _confirmDeleteActivity(
    BuildContext context,
    CoupleActivityModel activity,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir atividade'),
        content: Text('Deseja excluir "${activity.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.controller.coupleExperienceController.deleteActivity(
      activityId: activity.id,
      actorUid: widget.controller.activeViewer.uid,
    );
  }

  Future<void> _openActivityDialog(
    BuildContext context, {
    CoupleActivityModel? existing,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final locCtrl = TextEditingController(text: existing?.location ?? '');
    final imgCtrl = TextEditingController(text: existing?.imageUrl ?? '');
    final durationCtrl = TextEditingController(
      text: (existing?.estimatedDurationMinutes ?? 120).toString(),
    );
    final costCtrl = TextEditingController(
      text: existing?.estimatedCost != null
          ? existing!.estimatedCost!.toStringAsFixed(2)
          : '',
    );

    var category = existing?.category ?? CoupleActivityCategory.romanticDates;
    var priority = existing?.priority ?? CoupleActivityPriority.medium;
    var status = existing?.status ?? CoupleActivityStatus.idea;
    DateTime? plannedDate = existing?.plannedCivilDate;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: Text(
                existing == null ? 'Nova atividade' : 'Editar atividade',
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Título *',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Descrição',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<CoupleActivityCategory>(
                      initialValue: category,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Categoria',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final c in CoupleActivityCategory.values)
                          DropdownMenuItem(value: c, child: Text(c.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => category = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<CoupleActivityPriority>(
                            initialValue: priority,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Prioridade',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final p in CoupleActivityPriority.values)
                                DropdownMenuItem(value: p, child: Text(p.label)),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => priority = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<CoupleActivityStatus>(
                            initialValue: status,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Status',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final s in CoupleActivityStatus.values)
                                DropdownMenuItem(value: s, child: Text(s.label)),
                            ],
                            onChanged: (v) {
                              if (v != null) setLocal(() => status = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: durationCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Duração (min)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: costCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Custo est. (R\$)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: locCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Local opcional',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: imgCtrl,
                      decoration: const InputDecoration(
                        labelText: 'URL de imagem ilustrativa (opcional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: plannedDate ?? now,
                          firstDate: DateTime(now.year - 1),
                          lastDate: DateTime(now.year + 5),
                        );
                        if (picked != null) {
                          setLocal(() => plannedDate = picked);
                        }
                      },
                      icon: const Icon(Icons.event_rounded),
                      label: Text(
                        plannedDate == null
                            ? 'Definir data planejada (opcional)'
                            : 'Data: ${CivilDateUtils.formatBr(plannedDate!)}',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () async {
                    final title = titleCtrl.text.trim();
                    if (title.isEmpty) return;
                    final dur = int.tryParse(durationCtrl.text.trim()) ?? 120;
                    final cost = double.tryParse(
                      costCtrl.text.trim().replaceAll(',', '.'),
                    );
                    final saved = await widget
                        .controller.coupleExperienceController
                        .saveActivity(
                      existingId: existing?.id,
                      title: title,
                      description: descCtrl.text.trim(),
                      category: category,
                      imageUrl: imgCtrl.text.trim(),
                      estimatedDurationMinutes: dur,
                      estimatedCost: cost,
                      location: locCtrl.text.trim(),
                      plannedDate: plannedDate,
                      priority: priority,
                      status: status,
                      actorUid: widget.controller.activeViewer.uid,
                      actorName: widget.controller.activeViewer.displayName,
                    );
                    if (plannedDate != null) {
                      await widget.controller.planCoupleActivityWithCalendar(
                        activityId: saved.id,
                        date: plannedDate!,
                      );
                    }
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Salvar'),
                ),
              ],
            );
          },
        );
      },
    );

    titleCtrl.dispose();
    descCtrl.dispose();
    locCtrl.dispose();
    imgCtrl.dispose();
    durationCtrl.dispose();
    costCtrl.dispose();
  }
}
