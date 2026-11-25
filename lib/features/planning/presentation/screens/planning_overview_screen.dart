import 'package:flutter/material.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/audit_detail_sheet.dart';
import '../../../../core/widgets/floral_decorations.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../../../core/widgets/scope_badge.dart';
import '../../../../core/widgets/section_header.dart';
import '../../data/models/day_off_history_model.dart';
import '../../data/models/planning_event_model.dart';
import '../../data/models/planning_task_model.dart';
import '../../data/models/trip_plan_model.dart';
import '../../data/models/work_shift_model.dart';
import '../../data/services/schedule_comparison_service.dart';
import '../../../couple_experience/data/models/special_date_model.dart';
import '../../../couple_experience/presentation/screens/couple_tasks_screen.dart';
import '../../../couple_experience/presentation/widgets/days_together_card.dart';
import '../widgets/planning_modals_and_sheets.dart';

/// Aba completa de Planejamento do Casal (Etapa 4):
/// - Seção 2 & 3: Calendário Compartilhado (Mensal, Semanal, Diária, Lista) e Compromissos
/// - Seção 4: Tarefas e Listas Compartilhadas
/// - Seção 5: Escalas de Trabalho (Manual + OCR ML Kit com Revisão Manual) e Painel de Disponibilidade
/// - Seção 6 & 7: Lembretes, Notificações e Planejamento de Viagens e Passeios
class PlanningOverviewScreen extends StatelessWidget {
  const PlanningOverviewScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  static const List<String> _monthNamesPt = [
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

  static const List<String> _weekdayShortPt = [
    'DOM',
    'SEG',
    'TER',
    'QUA',
    'QUI',
    'SEX',
    'SÁB',
  ];

  String _formatMonthTitle(DateTime month) {
    final name = _monthNamesPt[(month.month - 1).clamp(0, 11)];
    return '$name de ${month.year}';
  }

  String _formatDatePt(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final wd = _weekdayShortPt[date.weekday % 7];
    return '$wd • $d/$m/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final subTab = controller.planningSubTabIndex;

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
                // Cabeçalho + Atalho de Notificações
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Planejamento & Rotina',
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Calendário compartilhado, escalas, folgas conjuntas, tarefas e viagens',
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Configurar lembretes e notificações',
                      onPressed: () =>
                          PlanningModalsAndSheets.showNotificationSettingsSheet(
                        context,
                        controller: controller,
                      ),
                      icon: Badge(
                        isLabelVisible:
                            controller.activePlanningReminders.isNotEmpty,
                        label: Text(
                          '${controller.activePlanningReminders.length}',
                        ),
                        child: Icon(
                          controller.notificationPreferences.notificationsEnabled
                              ? Icons.notifications_active_outlined
                              : Icons.notifications_off_outlined,
                          color: AppColors.primaryPink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Sub-navegação da Aba Planejamento
                _buildSubTabSelector(context),
                const SizedBox(height: 12),

                // Acesso discreto e sincronizado à Data de Início do Relacionamento
                _buildRelationshipStartDateBanner(context),
                const SizedBox(height: 14),

                if (subTab == 0) _buildCalendarAndEventsSection(context),
                if (subTab == 1) _buildWorkSchedulesAndAvailabilitySection(context),
                if (subTab == 2) _buildTasksAndListsSection(context),
                if (subTab == 3) _buildTripsAndRemindersSection(context),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRelationshipStartDateBanner(BuildContext context) {
    final exp = controller.coupleExperienceController;
    return ListenableBuilder(
      listenable: exp,
      builder: (context, _) {
        final summary = exp.milestoneSummary();
        final startDate = summary?.startDate;
        final hasDate = startDate != null;

        return InkWell(
          key: const ValueKey('planning_relationship_start_date_banner'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => showRelationshipStartDateSheet(
            context: context,
            controller: controller,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderOf(context)),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.softPinkOf(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    color: AppColors.primaryPink,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasDate
                            ? 'Início do relacionamento: ${CivilDateUtils.formatBr(startDate)}'
                            : 'Data de início do relacionamento',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        hasDate
                            ? '${summary!.daysTogether} dias juntos • Próximo marco: ${summary.nextMilestoneLabel}'
                            : 'Toque para definir a data e sincronizar marcos do casal',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  key: const ValueKey('planning_edit_relationship_date_btn'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.softBlueOf(context),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    hasDate ? 'Editar' : 'Definir',
                    style: const TextStyle(
                      color: AppColors.primaryBlue,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSubTabSelector(BuildContext context) {
    final items = const [
      (0, Icons.calendar_month_rounded, 'Calendário'),
      (1, Icons.work_history_rounded, 'Escalas & Folgas'),
      (2, Icons.checklist_rounded, 'Tarefas & Listas'),
      (3, Icons.flight_takeoff_rounded, 'Viagens & Alertas'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items.map((item) {
          final isSelected = controller.planningSubTabIndex == item.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => controller.setPlanningSubTabIndex(item.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primaryPink
                      : AppColors.surfaceOf(context),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.primaryPink
                        : AppColors.borderOf(context),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.$2,
                      size: 16,
                      color: isSelected ? Colors.white : AppColors.textSecondaryOf(context),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      item.$3,
                      style: TextStyle(
                        color:
                            isSelected ? Colors.white : AppColors.textPrimaryOf(context),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ===========================================================================
  // ABA 0: CALENDÁRIO COMPARTILHADO E COMPROMISSOS (SEÇÕES 2 E 3)
  // ===========================================================================

  Widget _buildCalendarAndEventsSection(BuildContext context) {
    final viewMode = controller.calendarViewMode;
    final selectedMonth = controller.selectedPlanningMonth;
    final selectedDate = controller.selectedPlanningDate;
    final blue = controller.bluePartnerProfile;
    final pink = controller.pinkPartnerProfile;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Seletor de visualização (Mensal, Semanal, Diária, Lista) + Botão Novo Evento
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: CalendarViewMode.values.map((mode) {
                    final selected = viewMode == mode;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        selected: selected,
                        label: Text(
                          mode.label,
                          style: const TextStyle(fontSize: 12),
                        ),
                        selectedColor:
                            AppColors.primaryPink.withValues(alpha: 0.18),
                        onSelected: (_) => controller.setCalendarViewMode(mode),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryPink,
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => PlanningModalsAndSheets.showEventFormSheet(
                context,
                controller: controller,
                initialDate: selectedDate,
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Novo'),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Filtros por integrante, categoria e tipo (Compartilhado vs Individual)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                selected: controller.eventPartnerFilterUid == null,
                label: const Text('Casal (Todos)', style: TextStyle(fontSize: 11.5)),
                onSelected: (_) => controller.setEventPartnerFilter(null),
              ),
              const SizedBox(width: 6),
              FilterChip(
                selected: controller.eventPartnerFilterUid == blue.uid,
                label: Text(blue.displayName, style: const TextStyle(fontSize: 11.5)),
                onSelected: (_) => controller.setEventPartnerFilter(
                  controller.eventPartnerFilterUid == blue.uid ? null : blue.uid,
                ),
              ),
              const SizedBox(width: 6),
              FilterChip(
                selected: controller.eventPartnerFilterUid == pink.uid,
                label: Text(pink.displayName, style: const TextStyle(fontSize: 11.5)),
                onSelected: (_) => controller.setEventPartnerFilter(
                  controller.eventPartnerFilterUid == pink.uid ? null : pink.uid,
                ),
              ),
              const SizedBox(width: 6),
              FilterChip(
                selected: controller.eventScopeFilter == 'shared',
                label: const Text('Compartilhados', style: TextStyle(fontSize: 11.5)),
                onSelected: (_) => controller.setEventScopeFilter(
                  controller.eventScopeFilter == 'shared' ? 'all' : 'shared',
                ),
              ),
              const SizedBox(width: 6),
              FilterChip(
                selected: controller.eventScopeFilter == 'individual',
                label: const Text('Individuais', style: TextStyle(fontSize: 11.5)),
                onSelected: (_) => controller.setEventScopeFilter(
                  controller.eventScopeFilter == 'individual'
                      ? 'all'
                      : 'individual',
                ),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<String?>(
                tooltip: 'Filtrar por categoria',
                onSelected: (cat) =>
                    controller.setEventCategoryFilter(cat == '__all__' ? null : cat),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: '__all__',
                    child: Text('Todas as categorias'),
                  ),
                  ...PlanningEventCategory.defaultCategories.map(
                    (c) => PopupMenuItem(
                      value: c.name,
                      child: Text(c.name),
                    ),
                  ),
                ],
                child: Chip(
                  avatar: const Icon(Icons.filter_list_rounded, size: 15),
                  label: Text(
                    controller.eventCategoryFilter ?? 'Categoria',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Card Principal do Calendário
        OurSpaceGlassCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            children: [
              // Navegação entre meses
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Mês anterior',
                    onPressed: () => controller.navigatePlanningMonth(-1),
                    icon: Icon(
                      Icons.chevron_left_rounded,
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          controller.setSelectedPlanningDate(DateTime.now()),
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _formatMonthTitle(selectedMonth),
                              maxLines: 1,
                              style: const TextStyle(
                                color: AppColors.primaryPink,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            'Toque para ir para hoje',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textMutedOf(context),
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Próximo mês',
                    onPressed: () => controller.navigatePlanningMonth(1),
                    icon: Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (viewMode == CalendarViewMode.monthly)
                _buildMonthlyCalendarGrid(context, selectedMonth, selectedDate),
              if (viewMode == CalendarViewMode.weekly)
                _buildWeeklyCalendarStrip(context, selectedDate),
              if (viewMode == CalendarViewMode.daily)
                _buildDailySummaryBanner(context, selectedDate),
              if (viewMode == CalendarViewMode.upcomingList)
                _buildUpcomingEventsListPreview(context),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Detalhes da Data Selecionada (Eventos + Escala do Dia)
        SectionHeader(
          title: 'Agenda de ${_formatDatePt(selectedDate)}',
          actionLabel: '+ Compromisso',
          onActionTap: () => PlanningModalsAndSheets.showEventFormSheet(
            context,
            controller: controller,
            initialDate: selectedDate,
          ),
        ),
        const SizedBox(height: 10),
        _buildSelectedDateDetails(context, selectedDate),
      ],
    );
  }

  Widget _buildMonthlyCalendarGrid(BuildContext context, DateTime month, DateTime selectedDate) {
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final firstWeekdayOffset =
        DateTime(month.year, month.month, 1).weekday % 7; // Dom = 0
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final monthEvents = controller.expandedMonthPlanningEvents;
    final availability = controller.availabilityReport;
    final Map<int, DayComparisonSlot> slotByDay = {
      for (final slot in availability.monthDaysComparison) slot.date.day: slot,
    };

    final totalCells = ((firstWeekdayOffset + daysInMonth + 6) ~/ 7) * 7;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: _weekdayShortPt
              .map(
                (label) => Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: AppColors.textMutedOf(context),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: totalCells,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 6,
            crossAxisSpacing: 4,
            childAspectRatio: 0.92,
          ),
          itemBuilder: (context, index) {
            final dayNum = index - firstWeekdayOffset + 1;
            if (dayNum < 1 || dayNum > daysInMonth) {
              return const SizedBox.shrink();
            }

            final cellDate = DateTime(month.year, month.month, dayNum);
            final isToday = cellDate == today;
            final isSelected = cellDate.year == selectedDate.year &&
                cellDate.month == selectedDate.month &&
                cellDate.day == selectedDate.day;

            final dayEvents = monthEvents
                .where((e) => !e.isCancelled && e.eventDate.day == dayNum)
                .toList();
            final slot = slotByDay[dayNum];
            final isCommonOff =
                slot?.comparisonType == DayWorkComparisonType.bothDayOff;

            Color bg = Colors.transparent;
            if (isSelected) {
              bg = AppColors.primaryPink;
            } else if (isCommonOff) {
              bg = AppColors.badgePinkOf(context);
            } else if (isToday) {
              bg = AppColors.badgeBlueOf(context);
            }

            return GestureDetector(
              onTap: () => controller.setSelectedPlanningDate(cellDate),
              child: Container(
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(12),
                  border: isToday && !isSelected
                      ? Border.all(color: AppColors.primaryBlue, width: 1.4)
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$dayNum',
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : AppColors.textPrimaryOf(context),
                        fontSize: 12.5,
                        fontWeight: isSelected || isToday || isCommonOff
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (isCommonOff)
                          Container(
                            width: 5,
                            height: 5,
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.successMint,
                            ),
                          ),
                        ...dayEvents.take(2).map((ev) {
                          final cat =
                              PlanningEventCategory.fromName(ev.category);
                          final dotColor = isSelected
                              ? Colors.white
                              : PlanningModalsAndSheets.parseHexColor(
                                  cat.colorHex,
                                );
                          return Container(
                            width: 5,
                            height: 5,
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: dotColor,
                            ),
                          );
                        }),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            _CalendarLegendDot(
              color: AppColors.badgePinkOf(context),
              label: 'Folga conjunta',
            ),
            _CalendarLegendDot(
              color: AppColors.badgeBlueOf(context),
              label: 'Hoje',
            ),
            _CalendarLegendDot(
              color: AppColors.primaryPink,
              label: 'Dia selecionado',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWeeklyCalendarStrip(BuildContext context, DateTime anchorDate) {
    final weekdayOffset = anchorDate.weekday % 7;
    final weekStart = anchorDate.subtract(Duration(days: weekdayOffset));
    final weekEvents = controller.eventsForWeekOf(anchorDate);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(7, (i) {
            final d = weekStart.add(Duration(days: i));
            final isSelected = d.day == anchorDate.day &&
                d.month == anchorDate.month &&
                d.year == anchorDate.year;
            return Expanded(
              child: GestureDetector(
                onTap: () => controller.setSelectedPlanningDate(d),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primaryPink
                        : AppColors.softPinkCardOf(context),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _weekdayShortPt[i],
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white70
                              : AppColors.textMutedOf(context),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${d.day}',
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : AppColors.textPrimaryOf(context),
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 12),
        Text(
          'Compromissos na semana (${weekEvents.length})',
          style: TextStyle(
            color: AppColors.textSecondaryOf(context),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buildDailySummaryBanner(BuildContext context, DateTime date) {
    final events = controller.eventsForDate(date);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.softPinkCardOf(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.today_rounded, color: AppColors.primaryPink),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Visão Diária • ${_formatDatePt(date)} (${events.length} compromisso(s))',
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUpcomingEventsListPreview(BuildContext context) {
    final upcoming = controller.upcomingPlanningEvents;
    if (upcoming.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(12),
        child: Text(
          'Nenhum compromisso futuro agendado nos próximos 45 dias.',
          style: TextStyle(color: AppColors.textSecondaryOf(context), fontSize: 12.5),
        ),
      );
    }
    return Column(
      children: upcoming
          .take(6)
          .map((ev) => _buildEventCard(context, ev))
          .toList(),
    );
  }

  Widget _buildSelectedDateDetails(BuildContext context, DateTime date) {
    final dayEvents = controller.eventsForDate(date);
    final slot = controller.scheduleComparisonService.compareDay(
      targetDate: date,
      partnerAUid: controller.bluePartnerProfile.uid,
      partnerBUid: controller.pinkPartnerProfile.uid,
      allShifts: controller.visibleWorkShifts,
      expandedEvents: dayEvents,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Resumo de disponibilidade daquele dia
        OurSpaceGlassCard(
          padding: const EdgeInsets.all(14),
          backgroundColor: slot.isCommonDayOff
              ? AppColors.softPinkCardOf(context)
              : AppColors.surfaceOf(context),
          child: Row(
            children: [
              Icon(
                slot.isCommonDayOff
                    ? Icons.favorite_rounded
                    : Icons.schedule_rounded,
                color: slot.isCommonDayOff
                    ? AppColors.primaryPink
                    : AppColors.primaryBlue,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rotina do dia: ${slot.comparisonType.label}',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (slot.commonFreeWindows.isNotEmpty)
                      Text(
                        'Janelas livres em comum: ${slot.commonFreeWindows.map((w) => w.formattedRange).join(' • ')}',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 11.5,
                        ),
                      )
                    else
                      Text(
                        'Toque em "Escalas" para cadastrar ou ajustar o turno deste dia.',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => controller.setPlanningSubTabIndex(1),
                child: const Text('Folgas'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        if (dayEvents.isEmpty)
          OurSpaceGlassCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.event_available_rounded,
                  color: AppColors.textMutedOf(context),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Nenhum compromisso registrado para esta data.',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 12.5,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => PlanningModalsAndSheets.showEventFormSheet(
                    context,
                    controller: controller,
                    initialDate: date,
                  ),
                  child: const Text('Agendar'),
                ),
              ],
            ),
          )
        else
          ...dayEvents.map((ev) => _buildEventCard(context, ev)),

        if (controller.encounterEvaluations.isNotEmpty) ...[
          const SizedBox(height: 20),
          const SectionHeader(title: 'Como foi nosso encontro? • Histórico'),
          const SizedBox(height: 8),
          ...controller.encounterEvaluations.map((summary) {
            final badgeText = summary.hasUnlockedPartnerDetails
                ? '${summary.averageRating!.toStringAsFixed(1)} ★ • Ambos avaliaram'
                : (summary.isCompletedByBoth
                    ? 'Concluída • Ambos avaliaram'
                    : (summary.isWaitingPartner
                        ? 'Aguardando parceiro'
                        : 'Pendente sua avaliação'));
            final badgeColor = summary.isCompletedByBoth
                ? AppColors.successMint
                : (summary.isWaitingPartner
                    ? AppColors.primaryBlue
                    : AppColors.primaryPink);

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OurSpaceGlassCard(
                onTap: () => PlanningModalsAndSheets.showEncounterEvaluationSheet(
                  context,
                  controller: controller,
                  summary: summary,
                ),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.badgePinkOf(context),
                      child: const Icon(
                        Icons.favorite_rounded,
                        color: AppColors.primaryPink,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            summary.request.eventTitle,
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${PlanningModalsAndSheets.formatShortDate(summary.request.eventStartAt)} • $badgeText',
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textMutedOf(context),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildEventCard(
    BuildContext context,
    DetailedPlanningEventModel event,
  ) {
    final cat = PlanningEventCategory.fromName(event.category);
    final catColor = PlanningModalsAndSheets.parseHexColor(cat.colorHex);
    final isShared = event.scope == VisibilityScope.shared;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: OurSpaceGlassCard(
        onTap: () => _showEventActionsDialog(context, event),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: catColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(cat.icon, color: catColor, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.isCancelled
                            ? '[CANCELADO] ${event.title}'
                            : event.title,
                        style: TextStyle(
                          color: event.isCancelled
                              ? AppColors.textMutedOf(context)
                              : AppColors.textPrimaryOf(context),
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          decoration: event.isCancelled
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${PlanningModalsAndSheets.formatShortDate(event.eventDate)} • ${event.timeRangeLabel} • ${event.category}',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isShared
                        ? AppColors.badgePinkOf(context)
                        : AppColors.badgeBlueOf(context),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    isShared ? 'Casal' : 'Individual',
                    style: TextStyle(
                      color: isShared
                          ? AppColors.primaryPink
                          : AppColors.primaryBlue,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (event.location.isNotEmpty || event.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              if (event.location.isNotEmpty)
                Row(
                  children: [
                    Icon(
                      Icons.place_outlined,
                      size: 14,
                      color: AppColors.textMutedOf(context),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        event.location,
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              if (event.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    event.description,
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ScopeBadge(scope: event.scope, compact: true),
                Row(
                  children: [
                    if (event.isRecurring)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          '↻ ${event.recurrence.label}',
                          style: const TextStyle(
                            color: AppColors.primaryBlue,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    Text(
                      'Resp.: ${event.responsibleName}',
                      style: TextStyle(
                        color: AppColors.textMutedOf(context),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showEventActionsDialog(
    BuildContext context,
    DetailedPlanningEventModel event,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${PlanningModalsAndSheets.formatShortDate(event.eventDate)} • ${event.timeRangeLabel} • ${event.category}',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.edit_outlined, color: AppColors.primaryBlue),
                  title: const Text('Editar compromisso'),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    PlanningModalsAndSheets.showEventFormSheet(
                      context,
                      controller: controller,
                      existingEvent: event,
                    );
                  },
                ),
                if (!event.isCancelled)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.event_busy_rounded,
                      color: AppColors.warningAmber,
                    ),
                    title: Text(
                      event.isRecurring
                          ? 'Cancelar apenas esta ocorrência (${event.dateKey})'
                          : 'Cancelar compromisso',
                    ),
                    onTap: () async {
                      Navigator.of(sheetCtx).pop();
                      await controller.cancelDetailedPlanningEvent(
                        event: event,
                        scope: event.isRecurring
                            ? RecurringEditScope.singleOccurrence
                            : RecurringEditScope.entireSeries,
                        occurrenceDateKey: event.dateKey,
                      );
                    },
                  ),
                if (event.isRecurring)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.delete_sweep_outlined,
                      color: AppColors.dangerCoral,
                    ),
                    title: Text(
                      'Excluir apenas a ocorrência de ${PlanningModalsAndSheets.formatShortDate(event.eventDate)}',
                    ),
                    onTap: () async {
                      Navigator.of(sheetCtx).pop();
                      await controller.deleteDetailedPlanningEvent(
                        event: event,
                        deleteScope: RecurringEditScope.singleOccurrence,
                        occurrenceDateKey: event.dateKey,
                      );
                    },
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.dangerCoral,
                  ),
                  title: Text(
                    event.isRecurring
                        ? 'Excluir toda a série recorrente'
                        : 'Excluir compromisso',
                  ),
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await controller.deleteDetailedPlanningEvent(
                      event: event,
                      deleteScope: RecurringEditScope.entireSeries,
                      occurrenceDateKey: event.dateKey,
                    );
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.verified_user_outlined,
                    color: AppColors.textMutedOf(context),
                  ),
                  title: const Text('Inspecionar auditoria e privacidade'),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    showAuditDetailSheet(
                      context: context,
                      title: event.title,
                      subtitle: '${event.category} • ${event.timeRangeLabel}',
                      audit: AuditMetadata(
                        ownerUid: event.ownerUid,
                        createdBy: event.ownerUid,
                        updatedBy: event.updatedByUid,
                        createdAt: event.createdAt,
                        updatedAt: event.updatedAt,
                        visibility: event.scope,
                      ),
                      controller: controller,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ===========================================================================
  // ABA 1: CALENDÁRIO DE FOLGAS & PAINEL DE DISPONIBILIDADE (SEÇÕES 2 E 6)
  // ===========================================================================

  Widget _buildWorkSchedulesAndAvailabilitySection(BuildContext context) {
    return _DayOffCalendarSection(
      controller: controller,
      formatMonthTitle: _formatMonthTitle,
      formatDatePt: _formatDatePt,
    );
  }

  // ===========================================================================
  // ABA 2: TAREFAS E LISTAS COMPARTILHADAS (SEÇÃO 4)
  // ===========================================================================

  Widget _buildTasksAndListsSection(BuildContext context) {
    final taskLists = controller.visibleTaskLists;
    final tasks = controller.filteredPlanningTasks;
    final overdue = controller.overdueTasks;
    final blue = controller.bluePartnerProfile;
    final pink = controller.pinkPartnerProfile;
    final now = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OurSpaceGlassCard(
          key: const ValueKey('planning_open_couple_tasks_card'),
          padding: const EdgeInsets.all(14),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CoupleTasksScreen(controller: controller),
              ),
            );
          },
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: AppColors.coupleGradient,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.task_alt_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tarefas do Casal (Quem faz o quê e até quando)',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'To-Do rápido sincronizado entre ${blue.displayName} e ${pink.displayName}',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondaryOf(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Ações rápidas: Nova Tarefa e Nova Lista
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryPink,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => PlanningModalsAndSheets.showTaskFormSheet(
                  context,
                  controller: controller,
                ),
                icon: const Icon(Icons.add_task_rounded, size: 18),
                label: const Text('Nova Tarefa'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => PlanningModalsAndSheets.showTaskListFormSheet(
                  context,
                  controller: controller,
                ),
                icon: const Icon(Icons.playlist_add_rounded, size: 18),
                label: const Text('Nova Lista'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Listas Personalizadas com Progresso (Compras, Enxoval, Casa, etc.)
        if (taskLists.isNotEmpty) ...[
          const SectionHeader(title: 'Listas Compartilhadas do Casal'),
          const SizedBox(height: 10),
          SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: taskLists.length + 1,
              separatorBuilder: (context, index) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                if (index == 0) {
                  final isAll = controller.selectedTaskListIdFilter == null;
                  return GestureDetector(
                    onTap: () => controller.setSelectedTaskListIdFilter(null),
                    child: Container(
                      width: 150,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isAll
                            ? AppColors.softPinkCardOf(context)
                            : AppColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isAll
                              ? AppColors.primaryPink
                              : AppColors.borderOf(context),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.format_list_bulleted_rounded,
                            color: AppColors.primaryPink,
                            size: 20,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Todas as Tarefas',
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${controller.visibleDetailedTasks.length} item(ns)',
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final list = taskLists[index - 1];
                final isSelected =
                    controller.selectedTaskListIdFilter == list.id;
                final progress = controller.taskListProgress(list.id);
                final listColor =
                    PlanningModalsAndSheets.parseHexColor(list.colorHex);

                return GestureDetector(
                  onTap: () => controller.setSelectedTaskListIdFilter(
                    isSelected ? null : list.id,
                  ),
                  child: Container(
                    width: 185,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? listColor.withValues(alpha: 0.14)
                          : AppColors.surfaceOf(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isSelected ? listColor : AppColors.borderOf(context),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                list.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              '${(progress * 100).round()}%',
                              style: TextStyle(
                                color: listColor,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          list.description.isEmpty
                              ? 'Lista personalizada'
                              : list.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 11,
                          ),
                        ),
                        const Spacer(),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                            backgroundColor: AppColors.borderOf(context),
                            valueColor: AlwaysStoppedAnimation<Color>(listColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Destaque de tarefas atrasadas
        if (overdue.isNotEmpty) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.dangerCoral.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.dangerCoral),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.dangerCoral,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Atenção: você possui ${overdue.length} tarefa(s) com prazo vencido.',
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => controller.setTaskDeadlineFilter(
                    controller.taskDeadlineFilter == 'overdue'
                        ? 'all'
                        : 'overdue',
                  ),
                  child: Text(
                    controller.taskDeadlineFilter == 'overdue'
                        ? 'Ver todas'
                        : 'Filtrar atrasadas',
                  ),
                ),
              ],
            ),
          ),
        ],

        // Filtros por responsável, status e prazo
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                selected: controller.taskResponsibleFilterUid == null,
                label: const Text('Todos', style: TextStyle(fontSize: 11.5)),
                onSelected: (_) => controller.setTaskResponsibleFilter(null),
              ),
              const SizedBox(width: 6),
              FilterChip(
                selected: controller.taskResponsibleFilterUid == blue.uid,
                label: Text(blue.displayName, style: const TextStyle(fontSize: 11.5)),
                onSelected: (_) => controller.setTaskResponsibleFilter(
                  controller.taskResponsibleFilterUid == blue.uid
                      ? null
                      : blue.uid,
                ),
              ),
              const SizedBox(width: 6),
              FilterChip(
                selected: controller.taskResponsibleFilterUid == pink.uid,
                label: Text(pink.displayName, style: const TextStyle(fontSize: 11.5)),
                onSelected: (_) => controller.setTaskResponsibleFilter(
                  controller.taskResponsibleFilterUid == pink.uid
                      ? null
                      : pink.uid,
                ),
              ),
              const SizedBox(width: 6),
              ...TaskWorkflowStatus.values.map(
                (st) => Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    selected: controller.taskStatusFilter == st,
                    label: Text(st.label, style: const TextStyle(fontSize: 11.5)),
                    onSelected: (_) => controller.setTaskStatusFilter(
                      controller.taskStatusFilter == st ? null : st,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (tasks.isEmpty)
          OurSpaceGlassCard(
            child: Text(
              'Nenhuma tarefa encontrada para os filtros selecionados.',
              style: TextStyle(color: AppColors.textSecondaryOf(context), fontSize: 12.5),
            ),
          )
        else
          ...tasks.map((task) {
            final isTaskOverdue = task.isOverdue(now);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OurSpaceGlassCard(
                onTap: () => PlanningModalsAndSheets.showTaskFormSheet(
                  context,
                  controller: controller,
                  existingTask: task,
                ),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Checkbox(
                          value: task.isCompleted,
                          activeColor: AppColors.primaryPink,
                          onChanged: (checked) {
                            controller.updateTaskStatus(
                              task: task,
                              newStatus: checked == true
                                  ? TaskWorkflowStatus.completed
                                  : TaskWorkflowStatus.pending,
                            );
                          },
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                task.title,
                                style: TextStyle(
                                  color: task.isCompleted
                                      ? AppColors.textMutedOf(context)
                                      : AppColors.textPrimaryOf(context),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  decoration: task.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              Text(
                                'Atribuída a: ${task.assignedToName} • Prioridade ${task.priority.label} • ${task.status.label}',
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Excluir tarefa',
                          onPressed: () => controller.deleteDetailedTask(task),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: AppColors.textMutedOf(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ScopeBadge(scope: task.scope, compact: true),
                        if (task.dueDate != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isTaskOverdue
                                  ? AppColors.dangerCoral.withValues(alpha: 0.16)
                                  : AppColors.badgeBlueOf(context),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              isTaskOverdue
                                  ? 'ATRASADA • ${PlanningModalsAndSheets.formatShortDate(task.dueDate!)}'
                                  : 'Prazo: ${PlanningModalsAndSheets.formatShortDate(task.dueDate!)}',
                              style: TextStyle(
                                color: isTaskOverdue
                                    ? AppColors.dangerCoral
                                    : AppColors.primaryBlue,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        if (task.listName != null && task.listName!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.badgePinkOf(context),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'Lista: ${task.listName}',
                              style: const TextStyle(
                                color: AppColors.primaryPink,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  // ===========================================================================
  // ABA 3: VIAGENS, PASSEIOS E LEMBRETES (SEÇÕES 6 E 7)
  // ===========================================================================

  Widget _buildTripsAndRemindersSection(BuildContext context) {
    final trips = controller.visibleTripPlans;
    final reminders = controller.activePlanningReminders;
    final sharedFinanceBalance = controller.sharedBalance;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Seção 7: Planejamento de Viagens e Passeios
        SectionHeader(
          title: 'Viagens & Passeios do Casal',
          actionLabel: '+ Novo Roteiro',
          onActionTap: () => PlanningModalsAndSheets.showTripPlanFormSheet(
            context,
            controller: controller,
          ),
        ),
        const SizedBox(height: 10),

        if (trips.isEmpty)
          OurSpaceGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nenhuma viagem ou passeio planejado ainda.',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Planeje roteiros para as folgas conjuntas, com checklist de bagagem e orçamento consultivo integrado às Finanças.',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.tonalIcon(
                  onPressed: () =>
                      PlanningModalsAndSheets.showTripPlanFormSheet(
                    context,
                    controller: controller,
                  ),
                  icon: const Icon(Icons.flight_takeoff_rounded, size: 16),
                  label: const Text('Criar Primeiro Roteiro'),
                ),
              ],
            ),
          )
        else
          ...trips.map((trip) => _buildTripCard(
                context,
                trip: trip,
                sharedFinanceBalance: sharedFinanceBalance,
              )),

        const SizedBox(height: 20),

        // Seção 6: Lembretes e Notificações
        SectionHeader(
          title: 'Lembretes Ativos (${reminders.length})',
          actionLabel: 'Preferências',
          onActionTap: () =>
              PlanningModalsAndSheets.showNotificationSettingsSheet(
            context,
            controller: controller,
          ),
        ),
        const SizedBox(height: 10),
        if (!controller.notificationPreferences.notificationsEnabled)
          OurSpaceGlassCard(
            child: Text(
              'As notificações de Planejamento estão desativadas. Toque em "Preferências" para reativar.',
              style: TextStyle(color: AppColors.textSecondaryOf(context), fontSize: 12.5),
            ),
          )
        else if (reminders.isEmpty)
          OurSpaceGlassCard(
            child: Text(
              'Nenhum lembrete pendente para os próximos dias.',
              style: TextStyle(color: AppColors.textSecondaryOf(context), fontSize: 12.5),
            ),
          )
        else
          ...reminders.take(8).map(
                (alert) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OurSpaceGlassCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.notifications_active_outlined,
                          color: AppColors.primaryPink,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                alert.title,
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                alert.message,
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.badgePinkOf(context),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            alert.typeLabel,
                            style: const TextStyle(
                              color: AppColors.primaryPink,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ],
    );
  }

  Widget _buildTripCard(
    BuildContext context, {
    required TripPlanModel trip,
    required double sharedFinanceBalance,
  }) {
    final progress = trip.checklistProgress;
    final budgetFits = sharedFinanceBalance >= trip.plannedBudget;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OurSpaceGlassCard(
        onTap: () => PlanningModalsAndSheets.showTripPlanFormSheet(
          context,
          controller: controller,
          existingTrip: trip,
        ),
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
                    color: AppColors.badgeBlueOf(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.flight_takeoff_rounded,
                    color: AppColors.primaryBlue,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trip.name,
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${trip.destination} • ${PlanningModalsAndSheets.formatShortDate(trip.departureDate)} a ${PlanningModalsAndSheets.formatShortDate(trip.returnDate)} (${trip.totalDays}d)',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Excluir roteiro',
                  onPressed: () => controller.deleteTripPlan(trip.id),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: AppColors.textMutedOf(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.softPinkCardOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Orçamento previsto: R\$ ${trip.plannedBudget.toStringAsFixed(2)}',
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    budgetFits
                        ? 'Coberto pelo saldo do casal'
                        : 'Saldo atual: R\$ ${sharedFinanceBalance.toStringAsFixed(2)}',
                    style: TextStyle(
                      color: budgetFits
                          ? AppColors.successMint
                          : AppColors.warningAmber,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (trip.checklist.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Checklist de bagagem',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${(progress * 100).round()}% concluído',
                    style: const TextStyle(
                      color: AppColors.primaryPink,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ...trip.checklist.take(4).map(
                    (chk) => Material(
                      color: Colors.transparent,
                      child: CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: chk.isChecked,
                        activeColor: AppColors.primaryPink,
                        title: Text(
                          chk.label,
                          style: TextStyle(
                            fontSize: 12,
                            decoration:
                                chk.isChecked ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        onChanged: (_) => controller.toggleTripChecklistItem(
                          trip: trip,
                          checklistItemId: chk.id,
                        ),
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CalendarLegendDot extends StatelessWidget {
  const _CalendarLegendDot({
    required this.color,
    required this.label,
  });

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: AppColors.textSecondaryOf(context),
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _MetricMiniCard extends StatelessWidget {
  const _MetricMiniCard({
    required this.label,
    required this.value,
    required this.accentColor,
  });

  final String label;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.textMutedOf(context),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: accentColor,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _DayOffCalendarSection extends StatefulWidget {
  const _DayOffCalendarSection({
    required this.controller,
    required this.formatMonthTitle,
    required this.formatDatePt,
  });

  final CoupleWorkspaceController controller;
  final String Function(DateTime) formatMonthTitle;
  final String Function(DateTime) formatDatePt;

  @override
  State<_DayOffCalendarSection> createState() => _DayOffCalendarSectionState();
}

class _DayOffCalendarSectionState extends State<_DayOffCalendarSection> {
  late String _editingMemberUid;
  bool _rangeMode = false;
  DateTime? _rangeAnchorDate;
  bool _isSaving = false;
  String? _errorMsg;

  /// Cache de seleções ainda não salvas por chave `<memberUid>|<YYYY-MM>`.
  final Map<String, Set<String>> _draftOverridesByScope = {};

  @override
  void initState() {
    super.initState();
    _editingMemberUid = widget.controller.activeViewer.uid;
  }

  String _scopeKey(String memberUid, DateTime month) =>
      '$memberUid|${DayOffChangeHistoryEntry.formatMonthKey(month)}';

  Set<String> _effectiveSelectedKeys(String memberUid, DateTime month) {
    final key = _scopeKey(memberUid, month);
    if (_draftOverridesByScope.containsKey(key)) {
      return _draftOverridesByScope[key]!;
    }
    return widget.controller.dayOffDateKeysForMemberInMonth(memberUid, month);
  }

  void _toggleSingleDate(DateTime date, DateTime month) {
    final dateKey = WorkShiftModel.formatDateKey(date);
    final key = _scopeKey(_editingMemberUid, month);
    final current = Set<String>.from(
      _effectiveSelectedKeys(_editingMemberUid, month),
    );
    if (current.contains(dateKey)) {
      current.remove(dateKey);
    } else {
      current.add(dateKey);
    }
    setState(() {
      _draftOverridesByScope[key] = current;
      _errorMsg = null;
    });
  }

  void _handleRangeTap(DateTime date, DateTime month) {
    if (_rangeAnchorDate == null) {
      setState(() {
        _rangeAnchorDate = date;
        _errorMsg = null;
      });
      return;
    }

    final start = _rangeAnchorDate!.isBefore(date) ? _rangeAnchorDate! : date;
    final end = _rangeAnchorDate!.isBefore(date) ? date : _rangeAnchorDate!;
    final key = _scopeKey(_editingMemberUid, month);
    final current = Set<String>.from(
      _effectiveSelectedKeys(_editingMemberUid, month),
    );

    final List<String> rangeKeys = [];
    DateTime cursor = DateTime(start.year, start.month, start.day);
    final endDay = DateTime(end.year, end.month, end.day);
    while (!cursor.isAfter(endDay)) {
      if (cursor.year == month.year && cursor.month == month.month) {
        rangeKeys.add(WorkShiftModel.formatDateKey(cursor));
      }
      cursor = cursor.add(const Duration(days: 1));
    }

    final allAlreadySelected = rangeKeys.every(current.contains);
    if (allAlreadySelected) {
      current.removeAll(rangeKeys);
    } else {
      current.addAll(rangeKeys);
    }

    setState(() {
      _draftOverridesByScope[key] = current;
      _rangeAnchorDate = null;
      _errorMsg = null;
    });
  }

  Future<void> _saveMonthChanges(DateTime month) async {
    final key = _scopeKey(_editingMemberUid, month);
    final selected = Set<String>.from(
      _effectiveSelectedKeys(_editingMemberUid, month),
    );

    setState(() {
      _isSaving = true;
      _errorMsg = null;
    });

    try {
      await widget.controller.saveMemberDayOffsForMonth(
        memberUid: _editingMemberUid,
        month: month,
        selectedDateKeys: selected,
      );
      if (!mounted) return;
      setState(() {
        _draftOverridesByScope.remove(key);
        _isSaving = false;
      });
      PlanningModalsAndSheets.showToast(
        context,
        'Folgas de ${widget.formatMonthTitle(month)} salvas e sincronizadas!',
      );
    } catch (e) {
      if (!mounted) return;
      final readable = PlanningModalsAndSheets.friendlyErrorMessage(e);
      setState(() {
        _isSaving = false;
        _errorMsg = readable;
      });
      PlanningModalsAndSheets.showToast(
        context,
        readable,
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final blue = controller.bluePartnerProfile;
    final pink = controller.pinkPartnerProfile;
    final month = controller.selectedPlanningMonth;
    final report = controller.availabilityReport;
    final shifts = controller.visibleWorkShifts;
    final history = controller.visibleDayOffHistory;

    if (_editingMemberUid != blue.uid && _editingMemberUid != pink.uid) {
      _editingMemberUid = blue.uid;
    }

    final otherUid = _editingMemberUid == blue.uid ? pink.uid : blue.uid;
    final isEditingBlue = _editingMemberUid == blue.uid;
    final Color activeColor =
        isEditingBlue ? AppColors.primaryBlue : AppColors.primaryPink;

    final persistedKeys = controller.dayOffDateKeysForMemberInMonth(
      _editingMemberUid,
      month,
    );
    final selectedKeys = _effectiveSelectedKeys(_editingMemberUid, month);
    final partnerMonthKeys = otherUid.startsWith('pending_')
        ? const <String>{}
        : controller.dayOffDateKeysForMemberInMonth(otherUid, month);

    final int addedPending =
        selectedKeys.where((k) => !persistedKeys.contains(k)).length;
    final int removedPending =
        persistedKeys.where((k) => !selectedKeys.contains(k)).length;
    final bool hasPendingChanges = addedPending > 0 || removedPending > 0;

    final firstDay = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday % 7;

    final String monthPrefix =
        '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}-';
    final legacyTimedInCouple =
        shifts.where((s) => s.isLegacyTimedShift).toList();
    final Set<String> memberLegacyWorkKeys = shifts
        .where((s) =>
            s.memberUid == _editingMemberUid &&
            s.isLegacyTimedShift &&
            s.dateKey.startsWith(monthPrefix))
        .map((s) => s.dateKey)
        .toSet();

    // Calcula quantidade de folgas considerando o rascunho atual do integrante editado
    final int blueCount = _editingMemberUid == blue.uid
        ? selectedKeys.length
        : controller.monthlyDayOffCountForMember(blue.uid, month);
    final int pinkCount = _editingMemberUid == pink.uid
        ? selectedKeys.length
        : (pink.uid.startsWith('pending_')
            ? 0
            : controller.monthlyDayOffCountForMember(pink.uid, month));

    final int commonDayOffCount = _editingMemberUid == blue.uid
        ? selectedKeys.where(partnerMonthKeys.contains).length
        : selectedKeys.where(partnerMonthKeys.contains).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Cabeçalho de seleção de proprietário + botão "Adicionar por texto"
        OurSpaceGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Calendário Mensal de Folgas',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('open_dayoff_text_import_button'),
                    onPressed: () =>
                        PlanningModalsAndSheets.showDayOffTextImportSheet(
                      context,
                      controller: controller,
                      initialMemberUid: _editingMemberUid,
                      initialMonth: month,
                    ),
                    icon: const Icon(Icons.notes_rounded, size: 17),
                    label: const Text('Adicionar por texto'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Toque nos dias de folga ou selecione um intervalo inteiro sem precisar preencher horários.',
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      selected: _editingMemberUid == blue.uid,
                      selectedColor: AppColors.badgeBlueOf(context),
                      avatar: CircleAvatar(
                        backgroundColor: AppColors.primaryBlue,
                        radius: 10,
                        child: Text(
                          blue.initials,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      label: Text(
                        '${blue.displayName} ($blueCount)',
                        overflow: TextOverflow.ellipsis,
                      ),
                      onSelected: (_) => setState(() {
                        _editingMemberUid = blue.uid;
                        _rangeAnchorDate = null;
                        _errorMsg = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      selected: _editingMemberUid == pink.uid,
                      selectedColor: AppColors.badgePinkOf(context),
                      avatar: CircleAvatar(
                        backgroundColor: AppColors.primaryPink,
                        radius: 10,
                        child: Text(
                          pink.initials,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      label: Text(
                        '${pink.displayName} ($pinkCount)',
                        overflow: TextOverflow.ellipsis,
                      ),
                      onSelected: pink.uid.startsWith('pending_')
                          ? null
                          : (_) => setState(() {
                                _editingMemberUid = pink.uid;
                                _rangeAnchorDate = null;
                                _errorMsg = null;
                              }),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Grade Mensal Interativa
        OurSpaceGlassCard(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          child: Column(
            children: [
              // Navegação entre meses
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Mês anterior',
                    onPressed: () {
                      setState(() => _rangeAnchorDate = null);
                      controller.navigatePlanningMonth(-1);
                    },
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Column(
                    children: [
                      Text(
                        widget.formatMonthTitle(month),
                        style: TextStyle(
                          color: activeColor,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Editando folgas de ${controller.resolvePartnerDisplayName(_editingMemberUid)}',
                        style: TextStyle(
                          color: AppColors.textMutedOf(context),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    tooltip: 'Próximo mês',
                    onPressed: () {
                      setState(() => _rangeAnchorDate = null);
                      controller.navigatePlanningMonth(1);
                    },
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Alternador Seleção Individual vs Intervalo de Datas
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          selected: !_rangeMode,
                          label: const Text(
                            'Individual',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          onSelected: (_) => setState(() {
                            _rangeMode = false;
                            _rangeAnchorDate = null;
                          }),
                        ),
                        ChoiceChip(
                          selected: _rangeMode,
                          label: const Text(
                            'Intervalo',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          onSelected: (_) => setState(() {
                            _rangeMode = true;
                            _rangeAnchorDate = null;
                          }),
                        ),
                      ],
                    ),
                  ),
                  if (hasPendingChanges)
                    TextButton(
                      onPressed: _isSaving
                          ? null
                          : () => setState(() {
                                _draftOverridesByScope
                                    .remove(_scopeKey(_editingMemberUid, month));
                                _rangeAnchorDate = null;
                                _errorMsg = null;
                              }),
                      child: const Text('Desfazer'),
                    ),
                ],
              ),
              if (_rangeMode)
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Text(
                    _rangeAnchorDate == null
                        ? 'Passo 1: toque no primeiro dia do intervalo.'
                        : 'Passo 2: toque no último dia a partir de ${_rangeAnchorDate!.day}/${_rangeAnchorDate!.month}.',
                    style: const TextStyle(
                      color: AppColors.primaryBlue,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),

              const SizedBox(height: 8),
              // Cabeçalho dias da semana
              Row(
                children: [
                  Expanded(child: Center(child: Text('DOM', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMutedOf(context))))),
                  Expanded(child: Center(child: Text('SEG', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMutedOf(context))))),
                  Expanded(child: Center(child: Text('TER', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMutedOf(context))))),
                  Expanded(child: Center(child: Text('QUA', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMutedOf(context))))),
                  Expanded(child: Center(child: Text('QUI', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMutedOf(context))))),
                  Expanded(child: Center(child: Text('SEX', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMutedOf(context))))),
                  Expanded(child: Center(child: Text('SÁB', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMutedOf(context))))),
                ],
              ),
              const SizedBox(height: 6),

              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: leadingBlanks + daysInMonth,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  childAspectRatio: 0.95,
                ),
                itemBuilder: (context, index) {
                  if (index < leadingBlanks) return const SizedBox.shrink();
                  final dayNum = index - leadingBlanks + 1;
                  final cellDate = DateTime(month.year, month.month, dayNum);
                  final cellKey = WorkShiftModel.formatDateKey(cellDate);
                  final isSelected = selectedKeys.contains(cellKey);
                  final partnerIsOff = partnerMonthKeys.contains(cellKey);
                  final isBothOff = isSelected && partnerIsOff;
                  final isRangeStart = _rangeAnchorDate != null &&
                      _rangeAnchorDate!.year == cellDate.year &&
                      _rangeAnchorDate!.month == cellDate.month &&
                      _rangeAnchorDate!.day == cellDate.day;
                  final hasLegacyWork = memberLegacyWorkKeys.contains(cellKey);

                  Color bgColor;
                  Color textColor = AppColors.textPrimaryOf(context);
                  if (isBothOff) {
                    bgColor = AppColors.successMint;
                    textColor = Colors.white;
                  } else if (isSelected) {
                    bgColor = activeColor;
                    textColor = Colors.white;
                  } else if (isRangeStart) {
                    bgColor = activeColor.withValues(alpha: 0.28);
                  } else if (partnerIsOff) {
                    bgColor = isEditingBlue
                        ? AppColors.softPinkCardOf(context)
                        : AppColors.badgeBlueOf(context);
                  } else {
                    bgColor = AppColors.surfaceOf(context);
                  }

                  return GestureDetector(
                    key: ValueKey('dayoff_cell_$cellKey'),
                    onTap: () {
                      if (_rangeMode) {
                        _handleRangeTap(cellDate, month);
                      } else {
                        _toggleSingleDate(cellDate, month);
                      }
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isRangeStart
                              ? activeColor
                              : (isSelected
                                  ? Colors.transparent
                                  : AppColors.borderOf(context)),
                          width: isRangeStart ? 1.8 : 1.0,
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Text(
                            '$dayNum',
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                          if (partnerIsOff && !isSelected)
                            Positioned(
                              bottom: 4,
                              child: Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: isEditingBlue
                                      ? AppColors.primaryPink
                                      : AppColors.primaryBlue,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          if (hasLegacyWork && !isSelected)
                            const Positioned(
                              top: 3,
                              right: 3,
                              child: Icon(
                                Icons.schedule,
                                size: 9,
                                color: AppColors.warningAmber,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  _CalendarLegendDot(
                    color: activeColor,
                    label: 'Sua folga',
                  ),
                  _CalendarLegendDot(
                    color: isEditingBlue
                        ? AppColors.primaryPink
                        : AppColors.primaryBlue,
                    label: 'Folga do parceiro',
                  ),
                  const _CalendarLegendDot(
                    color: AppColors.successMint,
                    label: 'Folga em comum',
                  ),
                ],
              ),

              if (_errorMsg != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.dangerCoral.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _errorMsg!,
                    style: const TextStyle(
                      color: AppColors.dangerCoral,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('save_month_dayoffs_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        hasPendingChanges ? activeColor : AppColors.textMutedOf(context),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: (_isSaving || !hasPendingChanges)
                      ? null
                      : () => _saveMonthChanges(month),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(
                    _isSaving
                        ? 'Salvando alterações...'
                        : (hasPendingChanges
                            ? 'Salvar Folgas do Mês (+$addedPending / -$removedPending)'
                            : 'Todas as folgas do mês estão salvas'),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 3. Resumo de folgas no mês & Painel de Disponibilidade
        const SectionHeader(title: 'Painel de Disponibilidade do Casal'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _MetricMiniCard(
                label: 'Folgas conjuntas/mês',
                value: '$commonDayOffCount dia(s)',
                accentColor: AppColors.successMint,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MetricMiniCard(
                label: blue.displayName,
                value: '$blueCount folga(s)',
                accentColor: AppColors.primaryBlue,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MetricMiniCard(
                label: pink.displayName,
                value: '$pinkCount folga(s)',
                accentColor: AppColors.primaryPink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (!report.hasSufficientData)
          OurSpaceGlassCard(
            padding: const EdgeInsets.all(16),
            backgroundColor: AppColors.softPinkCardOf(context),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.primaryPink,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    report.missingScheduleMessage ??
                        'Marque as folgas dos dois integrantes no calendário para identificar automaticamente as folgas em comum.',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          OurSpaceGlassCard(
            padding: const EdgeInsets.all(16),
            backgroundColor: AppColors.softPinkCardOf(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'PRÓXIMA FOLGA EM COMUM',
                      style: TextStyle(
                        color: AppColors.primaryPink,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                    if (report.daysUntilNextCommonDayOff != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryPink,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          report.daysUntilNextCommonDayOff == 0
                              ? 'É HOJE!'
                              : 'Faltam ${report.daysUntilNextCommonDayOff} dia(s)',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  report.nextCommonDayOff != null
                      ? widget.formatDatePt(report.nextCommonDayOff!)
                      : 'Nenhuma folga em comum nos próximos 30 dias',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (report.nextAvailableDateSlot != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Janela livre: ${PlanningModalsAndSheets.formatShortDate(report.nextAvailableDateSlot!.date)} (${report.nextAvailableDateSlot!.window.formattedRange})',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),

        const SizedBox(height: 18),
        // 4. Histórico das Alterações das Folgas
        SectionHeader(
          title: 'Histórico de Alterações (${history.length})',
        ),
        const SizedBox(height: 8),
        if (history.isEmpty)
          OurSpaceGlassCard(
            child: Text(
              'Nenhuma alteração salva no calendário de folgas ainda.',
              style: TextStyle(color: AppColors.textSecondaryOf(context), fontSize: 12.5),
            ),
          )
        else
          ...history.take(8).map((entry) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OurSpaceGlassCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: entry.memberUid == blue.uid
                          ? AppColors.badgeBlueOf(context)
                          : AppColors.badgePinkOf(context),
                      child: Icon(
                        entry.sourceType.contains('text')
                            ? Icons.notes_rounded
                            : Icons.event_available_rounded,
                        size: 16,
                        color: entry.memberUid == blue.uid
                            ? AppColors.primaryBlue
                            : AppColors.primaryPink,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.summary,
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Por ${entry.actorName} • ${PlanningModalsAndSheets.formatShortDate(entry.createdAt)}',
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),

        // 5. Compatibilidade: Turnos legados com horário (preservados sem apagamento!)
        if (legacyTimedInCouple.isNotEmpty) ...[
          const SizedBox(height: 18),
          SectionHeader(
            title: 'Turnos Legados com Horário (${legacyTimedInCouple.length})',
          ),
          const SizedBox(height: 8),
          ...legacyTimedInCouple.take(6).map((s) {
            final isBlue = s.memberUid == blue.uid;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OurSpaceGlassCard(
                onTap: () => PlanningModalsAndSheets.showManualWorkShiftSheet(
                  context,
                  controller: controller,
                  existingShift: s,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.work_history_outlined,
                      size: 18,
                      color: isBlue
                          ? AppColors.primaryBlue
                          : AppColors.primaryPink,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${s.memberName} • ${widget.formatDatePt(s.date)}',
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${s.shiftType.label}: ${s.timeRangeLabel}',
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remover registro legado',
                      onPressed: () async {
                        try {
                          await controller.deleteWorkShift(s.id);
                        } catch (e) {
                          if (context.mounted) {
                            PlanningModalsAndSheets.showToast(
                              context,
                              PlanningModalsAndSheets.friendlyErrorMessage(e),
                              isError: true,
                            );
                          }
                        }
                      },
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: AppColors.textMutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}
