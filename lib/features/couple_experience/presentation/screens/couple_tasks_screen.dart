import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../data/models/couple_task_model.dart';
import '../../data/models/special_date_model.dart';

/// Filtros rápidos da tela de Tarefas do Casal.
enum CoupleTaskFilter {
  pending('Pendentes'),
  mine('Minhas'),
  partner('Do parceiro'),
  completed('Concluídas');

  const CoupleTaskFilter(this.label);

  final String label;
}

/// Tela completa de Tarefas do Casal (To-Do compartilhado com responsável e prazo).
///
/// Sincronizada em tempo real via `/couples/{coupleId}/couple_tasks/{taskId}`.
class CoupleTasksScreen extends StatefulWidget {
  const CoupleTasksScreen({
    super.key,
    required this.controller,
    this.initialFilter = CoupleTaskFilter.pending,
  });

  final CoupleWorkspaceController controller;
  final CoupleTaskFilter initialFilter;

  @override
  State<CoupleTasksScreen> createState() => _CoupleTasksScreenState();
}

class _CoupleTasksScreenState extends State<CoupleTasksScreen> {
  late CoupleTaskFilter _activeFilter = widget.initialFilter;

  @override
  Widget build(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    final viewer = widget.controller.activeViewer;
    final blue = widget.controller.bluePartnerProfile;
    final pink = widget.controller.pinkPartnerProfile;
    final myType = viewer.isBlueTheme
        ? CoupleTaskAssigneeType.blue
        : CoupleTaskAssigneeType.pink;
    final partnerType = viewer.isBlueTheme
        ? CoupleTaskAssigneeType.pink
        : CoupleTaskAssigneeType.blue;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tarefas do Casal'),
        actions: [
          IconButton(
            key: const ValueKey('add_couple_task_btn'),
            tooltip: 'Nova tarefa',
            onPressed: () => showCoupleTaskFormDialog(
              context: context,
              controller: widget.controller,
            ),
            icon: const Icon(Icons.add_task_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: exp,
        builder: (context, _) {
          final allTasks = exp.coupleTasks;
          final pendingCount = exp.pendingCoupleTasksCount;
          final completedCount = exp.completedCoupleTasksCount;
          final overdueCount = exp.overdueCoupleTasksCount(
            now: widget.controller.currentLocalTime,
          );

          final filtered = allTasks.where((task) {
            switch (_activeFilter) {
              case CoupleTaskFilter.pending:
                return !task.isCompleted;
              case CoupleTaskFilter.mine:
                return !task.isCompleted &&
                    (task.assigneeType == myType ||
                        task.assigneeType == CoupleTaskAssigneeType.both ||
                        task.assigneeUid == viewer.uid);
              case CoupleTaskFilter.partner:
                return !task.isCompleted &&
                    (task.assigneeType == partnerType ||
                        task.assigneeType == CoupleTaskAssigneeType.both);
              case CoupleTaskFilter.completed:
                return task.isCompleted;
            }
          }).toList(growable: false);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: OurSpaceGlassCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          gradient: AppColors.coupleGradient,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.task_alt_rounded,
                          color: Colors.white,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pendingCount == 0
                                  ? 'Tudo em dia por aqui!'
                                  : '$pendingCount ${pendingCount == 1 ? 'tarefa pendente' : 'tarefas pendentes'}',
                              style: TextStyle(
                                color: AppColors.textPrimaryOf(context),
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              overdueCount > 0
                                  ? '$overdueCount atrasada(s) • $completedCount concluída(s)'
                                  : '$completedCount concluída(s) • ${blue.displayName} & ${pink.displayName}',
                              style: TextStyle(
                                color: overdueCount > 0
                                    ? AppColors.alertCoral
                                    : AppColors.textSecondaryOf(context),
                                fontSize: 12,
                                fontWeight: overdueCount > 0
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                child: Row(
                  children: [
                    for (final filter in CoupleTaskFilter.values) ...[
                      ChoiceChip(
                        key: ValueKey('couple_task_filter_${filter.name}'),
                        label: Text(filter.label),
                        selected: _activeFilter == filter,
                        onSelected: (_) =>
                            setState(() => _activeFilter = filter),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: OurSpaceGlassCard(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.task_alt_rounded,
                                  size: 40,
                                  color: AppColors.primaryBlue,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _activeFilter == CoupleTaskFilter.completed
                                      ? 'Nenhuma tarefa concluída ainda'
                                      : 'Nenhuma tarefa neste filtro',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(context),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Cadastrem o que precisa ser feito, quem é o responsável (${blue.displayName}, ${pink.displayName} ou Ambos) e até quando.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.textSecondaryOf(context),
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (ctx, index) => _buildTaskTile(
                          ctx,
                          filtered[index],
                          blueName: blue.displayName,
                          pinkName: pink.displayName,
                          viewerUid: viewer.uid,
                        ),
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('fab_new_couple_task'),
        backgroundColor: AppColors.primaryBlue,
        foregroundColor: Colors.white,
        onPressed: () => showCoupleTaskFormDialog(
          context: context,
          controller: widget.controller,
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nova tarefa'),
      ),
    );
  }

  Widget _buildTaskTile(
    BuildContext context,
    CoupleTaskModel task, {
    required String blueName,
    required String pinkName,
    required String viewerUid,
  }) {
    final exp = widget.controller.coupleExperienceController;
    final now = widget.controller.currentLocalTime;
    final overdue = task.isOverdue(now: now);
    final dueToday = !task.isCompleted && task.isDueToday(now: now);
    final dueLabel = task.dueBadgeLabel(now: now);
    final assigneeName = task.assigneeDisplayName(
      bluePartnerName: blueName,
      pinkPartnerName: pinkName,
    );

    return OurSpaceGlassCard(
      key: ValueKey('couple_task_card_${task.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      onTap: () => showCoupleTaskFormDialog(
        context: context,
        controller: widget.controller,
        existing: task,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            key: ValueKey('couple_task_checkbox_${task.id}'),
            value: task.isCompleted,
            activeColor: AppColors.primaryBlue,
            onChanged: (_) => exp.toggleCoupleTaskCompleted(
              taskId: task.id,
              actorUid: viewerUid,
            ),
          ),
          const SizedBox(width: 4),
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
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    decoration:
                        task.isCompleted ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (task.notes.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    task.notes,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _AssigneeBadge(
                      taskId: task.id,
                      assigneeType: task.assigneeType,
                      label: assigneeName,
                    ),
                    if (dueLabel != null)
                      _DueDateBadge(
                        taskId: task.id,
                        label: dueLabel,
                        isOverdue: overdue,
                        isDueToday: dueToday,
                        isCompleted: task.isCompleted,
                      ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('delete_couple_task_${task.id}'),
            tooltip: 'Excluir tarefa',
            visualDensity: VisualDensity.compact,
            onPressed: () => exp.deleteCoupleTask(
              taskId: task.id,
              actorUid: viewerUid,
            ),
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: AppColors.alertCoral,
            ),
          ),
        ],
      ),
    );
  }
}

class _AssigneeBadge extends StatelessWidget {
  const _AssigneeBadge({
    required this.taskId,
    required this.assigneeType,
    required this.label,
  });

  final String taskId;
  final CoupleTaskAssigneeType assigneeType;
  final String label;

  @override
  Widget build(BuildContext context) {
    final bool isBoth = assigneeType == CoupleTaskAssigneeType.both;
    final Color fg = switch (assigneeType) {
      CoupleTaskAssigneeType.blue => AppColors.primaryBlue,
      CoupleTaskAssigneeType.pink => AppColors.primaryPink,
      CoupleTaskAssigneeType.both => Colors.white,
    };

    return Container(
      key: ValueKey('couple_task_assignee_badge_$taskId'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isBoth
            ? null
            : (assigneeType == CoupleTaskAssigneeType.blue
                ? AppColors.badgeBlueOf(context)
                : AppColors.badgePinkOf(context)),
        gradient: isBoth ? AppColors.coupleGradient : null,
        borderRadius: BorderRadius.circular(999),
        border: isBoth
            ? null
            : Border.all(
                color: fg.withValues(alpha: 0.35),
              ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isBoth ? Icons.people_alt_rounded : Icons.person_rounded,
            size: 12.5,
            color: fg,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DueDateBadge extends StatelessWidget {
  const _DueDateBadge({
    required this.taskId,
    required this.label,
    required this.isOverdue,
    required this.isDueToday,
    required this.isCompleted,
  });

  final String taskId;
  final String label;
  final bool isOverdue;
  final bool isDueToday;
  final bool isCompleted;

  @override
  Widget build(BuildContext context) {
    final Color fg;
    final Color bg;
    if (isCompleted) {
      fg = AppColors.textMutedOf(context);
      bg = AppColors.elevatedSurfaceOf(context);
    } else if (isOverdue) {
      fg = AppColors.alertCoral;
      bg = AppColors.alertCoral.withValues(alpha: 0.14);
    } else if (isDueToday) {
      fg = AppColors.warningAmber;
      bg = AppColors.warningAmber.withValues(alpha: 0.16);
    } else {
      fg = AppColors.textSecondaryOf(context);
      bg = AppColors.elevatedSurfaceOf(context);
    }

    return Container(
      key: ValueKey('couple_task_due_badge_$taskId'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: (isOverdue || isDueToday)
              ? fg.withValues(alpha: 0.45)
              : AppColors.borderOf(context),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isOverdue
                ? Icons.warning_amber_rounded
                : Icons.event_available_rounded,
            size: 12.5,
            color: fg,
          ),
          const SizedBox(width: 4),
          Text(
            isOverdue ? 'Atrasada • $label' : label,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight:
                  (isOverdue || isDueToday) ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showCoupleTaskFormDialog({
  required BuildContext context,
  required CoupleWorkspaceController controller,
  CoupleTaskModel? existing,
}) async {
  final blue = controller.bluePartnerProfile;
  final pink = controller.pinkPartnerProfile;
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final notesCtrl = TextEditingController(text: existing?.notes ?? '');
  CoupleTaskAssigneeType assigneeType =
      existing?.assigneeType ?? CoupleTaskAssigneeType.both;
  DateTime? dueDate = existing?.dueCivilDate;

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(existing == null ? 'Nova tarefa' : 'Editar tarefa'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('couple_task_title_field'),
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'O que precisa ser feito?',
                      hintText: 'Ex.: Pagar condomínio',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('couple_task_notes_field'),
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Observações (opcional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Quem faz?',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(ctx),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        key: const ValueKey('assignee_chip_blue'),
                        label: Text(blue.displayName),
                        selected: assigneeType == CoupleTaskAssigneeType.blue,
                        onSelected: (_) => setDialogState(
                          () => assigneeType = CoupleTaskAssigneeType.blue,
                        ),
                      ),
                      ChoiceChip(
                        key: const ValueKey('assignee_chip_pink'),
                        label: Text(pink.displayName),
                        selected: assigneeType == CoupleTaskAssigneeType.pink,
                        onSelected: (_) => setDialogState(
                          () => assigneeType = CoupleTaskAssigneeType.pink,
                        ),
                      ),
                      ChoiceChip(
                        key: const ValueKey('assignee_chip_both'),
                        label: const Text('Ambos'),
                        selected: assigneeType == CoupleTaskAssigneeType.both,
                        onSelected: (_) => setDialogState(
                          () => assigneeType = CoupleTaskAssigneeType.both,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.event_rounded,
                      color: AppColors.primaryBlue,
                    ),
                    title: Text(
                      dueDate != null
                          ? 'Até ${CivilDateUtils.formatBr(dueDate!)}'
                          : 'Definir prazo (opcional)',
                    ),
                    subtitle: const Text('Até quando deve ser concluída'),
                    trailing: dueDate != null
                        ? IconButton(
                            tooltip: 'Limpar prazo',
                            onPressed: () =>
                                setDialogState(() => dueDate = null),
                            icon: const Icon(Icons.clear_rounded, size: 18),
                          )
                        : null,
                    onTap: () async {
                      final now = controller.currentLocalTime;
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: dueDate ?? now,
                        firstDate: DateTime(2020, 1, 1),
                        lastDate: DateTime(2100, 12, 31),
                      );
                      if (picked != null) {
                        setDialogState(() {
                          dueDate =
                              DateTime(picked.year, picked.month, picked.day);
                        });
                      }
                    },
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
                key: const ValueKey('save_couple_task_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  if (titleCtrl.text.trim().isEmpty) return;
                  final assigneeUid = switch (assigneeType) {
                    CoupleTaskAssigneeType.blue => blue.uid,
                    CoupleTaskAssigneeType.pink => pink.uid,
                    CoupleTaskAssigneeType.both => null,
                  };
                  await controller.coupleExperienceController.saveCoupleTask(
                    existingId: existing?.id,
                    title: titleCtrl.text.trim(),
                    notes: notesCtrl.text.trim(),
                    assigneeType: assigneeType,
                    assigneeUid: assigneeUid,
                    dueDate: dueDate,
                    clearDueDate: dueDate == null,
                    actorUid: controller.activeViewer.uid,
                  );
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
  notesCtrl.dispose();
}
