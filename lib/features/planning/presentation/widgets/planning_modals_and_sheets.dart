import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth_and_profile/data/repositories/couple_auth_repository.dart';
import '../../data/models/encounter_evaluation_model.dart';
import '../../data/models/planning_event_model.dart';
import '../../data/models/planning_task_model.dart';
import '../../data/models/trip_plan_model.dart';
import '../../data/models/work_shift_model.dart';
import '../../data/services/planning_notification_service.dart';
import '../../data/services/schedule_interpretation_service.dart';
import '../../data/services/schedule_ocr_service.dart';

/// Utilitários e modais interativos da Etapa 4 (Planejamento Completo do Casal).
class PlanningModalsAndSheets {
  const PlanningModalsAndSheets._();

  static String formatShortDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d/$m/${date.year}';
  }

  static String friendlyErrorMessage(Object e) {
    if (e is CoupleSpaceException) return e.message;
    if (e is ArgumentError) return e.message?.toString() ?? 'Dados inválidos.';
    if (e is StateError) return e.message;
    final raw = e.toString().replaceFirst(RegExp(r'^Bad state:\s*'), '');
    if (raw.contains('permission-denied')) {
      return 'Sem permissão no espaço do casal. Confirme se ambos os integrantes estão vinculados.';
    }
    if (raw.contains('unavailable') || raw.contains('network')) {
      return 'Sem conexão com a internet no momento. Tente novamente quando estiver online.';
    }
    return raw;
  }

  static void showToast(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.dangerCoral : AppColors.textPrimaryOf(context),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static Color parseHexColor(String hex, {Color fallback = AppColors.primaryPink}) {
    final clean = hex.replaceAll('#', '').trim();
    if (clean.length == 6) {
      final val = int.tryParse('FF$clean', radix: 16);
      if (val != null) return Color(val);
    }
    return fallback;
  }

  // ===========================================================================
  // 1. MODAL DE CRIAÇÃO / EDIÇÃO DE COMPROMISSO (SEÇÃO 3)
  // ===========================================================================

  static Future<void> showEventFormSheet(
    BuildContext context, {
    required CoupleWorkspaceController controller,
    DetailedPlanningEventModel? existingEvent,
    DateTime? initialDate,
  }) async {
    final titleCtrl = TextEditingController(text: existingEvent?.title ?? '');
    final descCtrl =
        TextEditingController(text: existingEvent?.description ?? '');
    final locationCtrl =
        TextEditingController(text: existingEvent?.location ?? '');
    final customDaysCtrl = TextEditingController(
      text: (existingEvent?.customIntervalDays ?? 7).toString(),
    );

    DateTime selectedDate = existingEvent?.eventDate ??
        initialDate ??
        controller.selectedPlanningDate;
    int startMinutes = existingEvent?.startTimeMinutes ?? 19 * 60;
    int endMinutes = existingEvent?.endTimeMinutes ?? 21 * 60;
    String selectedCategory =
        existingEvent?.category ?? PlanningEventCategory.defaultCategories.first.name;
    String responsibleUid =
        existingEvent?.responsibleUid ?? controller.activeViewer.uid;
    int reminderMinutes = existingEvent?.reminderMinutesBefore ??
        controller.notificationPreferences.defaultReminderMinutesBefore;
    EventRecurrenceType recurrence =
        existingEvent?.recurrence ?? EventRecurrenceType.none;
    VisibilityScope visibility =
        existingEvent?.scope ?? VisibilityScope.shared;
    RecurringEditScope editScope = RecurringEditScope.entireSeries;
    bool participateBoth = existingEvent != null
        ? existingEvent.participantUids.length >= 2
        : true;
    String? errorMsg;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final blue = controller.bluePartnerProfile;
            final pink = controller.pinkPartnerProfile;

            Future<void> pickTime(bool isStart) async {
              final current = isStart ? startMinutes : endMinutes;
              final picked = await showTimePicker(
                context: ctx,
                initialTime: TimeOfDay(
                  hour: (current ~/ 60) % 24,
                  minute: current % 60,
                ),
              );
              if (picked != null) {
                setModalState(() {
                  final mins = picked.hour * 60 + picked.minute;
                  if (isStart) {
                    startMinutes = mins;
                    if (endMinutes <= startMinutes) {
                      endMinutes = (startMinutes + 60).clamp(0, 1439);
                    }
                  } else {
                    endMinutes = mins;
                  }
                });
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.borderOf(context),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      existingEvent == null
                          ? 'Novo Compromisso ou Evento'
                          : 'Editar Compromisso',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Título do compromisso *',
                        hintText: 'Ex.: Jantar romântico, Consulta médica...',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Descrição / Observações',
                        hintText: 'Detalhes importantes para o casal',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: locationCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Local ou endereço (opcional)',
                        prefixIcon: Icon(Icons.place_outlined, size: 18),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Data e Horários
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: selectedDate,
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2032),
                              );
                              if (picked != null) {
                                setModalState(() => selectedDate = picked);
                              }
                            },
                            icon: const Icon(Icons.calendar_today_rounded, size: 16),
                            label: Text(formatShortDate(selectedDate)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => pickTime(true),
                            icon: const Icon(Icons.schedule_rounded, size: 16),
                            label: Text(
                              'Início ${DetailedPlanningEventModel.formatMinutes(startMinutes)}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => pickTime(false),
                            icon: const Icon(Icons.schedule_outlined, size: 16),
                            label: Text(
                              'Fim ${DetailedPlanningEventModel.formatMinutes(endMinutes)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    Text(
                      'Categoria',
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
                      children: PlanningEventCategory.defaultCategories.map((cat) {
                        final isSelected = selectedCategory == cat.name;
                        final color = parseHexColor(cat.colorHex);
                        return ChoiceChip(
                          selected: isSelected,
                          avatar: Icon(cat.icon, size: 15, color: color),
                          label: Text(cat.name),
                          selectedColor: color.withValues(alpha: 0.18),
                          onSelected: (_) =>
                              setModalState(() => selectedCategory = cat.name),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),

                    // Responsável e Participantes
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: responsibleUid == blue.uid ||
                                    responsibleUid == pink.uid
                                ? responsibleUid
                                : blue.uid,
                            decoration: const InputDecoration(
                              labelText: 'Responsável',
                            ),
                            items: [
                              DropdownMenuItem(
                                value: blue.uid,
                                child: Text(blue.displayName),
                              ),
                              DropdownMenuItem(
                                value: pink.uid,
                                child: Text(pink.displayName),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => responsibleUid = val);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: reminderMinutes,
                            decoration: const InputDecoration(
                              labelText: 'Lembrete',
                            ),
                            items: const [
                              DropdownMenuItem(value: 15, child: Text('15 min antes')),
                              DropdownMenuItem(value: 30, child: Text('30 min antes')),
                              DropdownMenuItem(value: 60, child: Text('1 hora antes')),
                              DropdownMenuItem(value: 120, child: Text('2 horas antes')),
                              DropdownMenuItem(value: 1440, child: Text('1 dia antes')),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => reminderMinutes = val);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: participateBoth,
                      activeTrackColor: AppColors.primaryPink,
                      title: const Text(
                        'Ambos os integrantes participam deste compromisso',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      onChanged: (val) =>
                          setModalState(() => participateBoth = val),
                    ),

                    // Recorrência
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<EventRecurrenceType>(
                            initialValue: recurrence,
                            decoration: const InputDecoration(
                              labelText: 'Recorrência',
                            ),
                            items: EventRecurrenceType.values
                                .map(
                                  (r) => DropdownMenuItem(
                                    value: r,
                                    child: Text(r.label),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => recurrence = val);
                              }
                            },
                          ),
                        ),
                        if (recurrence == EventRecurrenceType.custom) ...[
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 120,
                            child: TextField(
                              controller: customDaysCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Intervalo (dias)',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Nível de Privacidade
                    DropdownButtonFormField<VisibilityScope>(
                      initialValue: visibility,
                      decoration: const InputDecoration(
                        labelText: 'Nível de privacidade',
                      ),
                      items: VisibilityScope.values
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.label),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => visibility = val);
                        }
                      },
                    ),

                    if (existingEvent != null && existingEvent.isRecurring) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.badgeBlueOf(context),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Evento recorrente: aplicar alterações em:',
                              style: TextStyle(
                                color: AppColors.textPrimaryOf(context),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                ChoiceChip(
                                  selected: editScope ==
                                      RecurringEditScope.singleOccurrence,
                                  label: const Text('Apenas esta ocorrência'),
                                  onSelected: (_) => setModalState(
                                    () => editScope =
                                        RecurringEditScope.singleOccurrence,
                                  ),
                                ),
                                ChoiceChip(
                                  selected: editScope ==
                                      RecurringEditScope.entireSeries,
                                  label: const Text('Toda a série recorrente'),
                                  onSelected: (_) => setModalState(
                                    () => editScope =
                                        RecurringEditScope.entireSeries,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (errorMsg != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorMsg!,
                        style: const TextStyle(
                          color: AppColors.dangerCoral,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],

                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryPink,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () async {
                          try {
                            final participants = participateBoth
                                ? [blue.uid, pink.uid]
                                : [responsibleUid];
                            final customDays =
                                int.tryParse(customDaysCtrl.text.trim()) ?? 7;

                            if (existingEvent == null) {
                              await controller.createDetailedPlanningEvent(
                                title: titleCtrl.text,
                                description: descCtrl.text,
                                eventDate: selectedDate,
                                startTimeMinutes: startMinutes,
                                endTimeMinutes: endMinutes,
                                location: locationCtrl.text,
                                category: selectedCategory,
                                responsibleUid: responsibleUid,
                                participantUids: participants,
                                reminderMinutesBefore: reminderMinutes,
                                recurrence: recurrence,
                                customIntervalDays: customDays,
                                visibility: visibility,
                              );
                            } else {
                              final updated = existingEvent.copyWith(
                                title: titleCtrl.text.trim(),
                                description: descCtrl.text.trim(),
                                eventDate: selectedDate,
                                startTimeMinutes: startMinutes,
                                endTimeMinutes: endMinutes,
                                location: locationCtrl.text.trim(),
                                category: selectedCategory,
                                responsibleUid: responsibleUid,
                                responsibleName: controller
                                    .resolvePartnerDisplayName(responsibleUid),
                                participantUids: participants,
                                reminderMinutesBefore: reminderMinutes,
                                recurrence: recurrence,
                                customIntervalDays: customDays,
                                scope: visibility,
                              );
                              await controller.updateDetailedPlanningEvent(
                                updatedEvent: updated,
                                editScope: editScope,
                                occurrenceDateKey: existingEvent.dateKey,
                              );
                            }
                            if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                          } catch (e) {
                            setModalState(() => errorMsg = e.toString());
                          }
                        },
                        icon: const Icon(Icons.check_rounded),
                        label: Text(
                          existingEvent == null
                              ? 'Salvar Compromisso'
                              : 'Atualizar Compromisso',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // 2. MODAL DE CRIAÇÃO / EDIÇÃO DE TAREFA COMPARTILHADA (SEÇÃO 4)
  // ===========================================================================

  static Future<void> showTaskFormSheet(
    BuildContext context, {
    required CoupleWorkspaceController controller,
    DetailedTaskModel? existingTask,
  }) async {
    final titleCtrl = TextEditingController(text: existingTask?.title ?? '');
    final descCtrl =
        TextEditingController(text: existingTask?.description ?? '');

    final blue = controller.bluePartnerProfile;
    final pink = controller.pinkPartnerProfile;

    String assignedToUid =
        existingTask?.assignedToUid ?? controller.activeViewer.uid;
    DateTime? dueDate =
        existingTask?.dueDate ?? DateTime.now().add(const Duration(days: 2));
    TaskPriority priority = existingTask?.priority ?? TaskPriority.medium;
    String category =
        existingTask?.category ?? DetailedTaskModel.defaultTaskCategories.first;
    String? selectedListId =
        existingTask?.listId ?? controller.selectedTaskListIdFilter;
    TaskWorkflowStatus status =
        existingTask?.status ?? TaskWorkflowStatus.pending;
    VisibilityScope visibility = existingTask?.scope ?? VisibilityScope.shared;
    String? errorMsg;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final lists = controller.visibleTaskLists;

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.borderOf(context),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      existingTask == null
                          ? 'Nova Tarefa do Casal'
                          : 'Detalhes & Edição da Tarefa',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Título da tarefa *',
                        hintText: 'Ex.: Comprar itens do jantar, Pagar condomínio...',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Descrição',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: assignedToUid == blue.uid ||
                                    assignedToUid == pink.uid
                                ? assignedToUid
                                : blue.uid,
                            decoration: const InputDecoration(
                              labelText: 'Atribuir a',
                            ),
                            items: [
                              DropdownMenuItem(
                                value: blue.uid,
                                child: Text(blue.displayName),
                              ),
                              DropdownMenuItem(
                                value: pink.uid,
                                child: Text(pink.displayName),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => assignedToUid = val);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<TaskPriority>(
                            initialValue: priority,
                            decoration: const InputDecoration(
                              labelText: 'Prioridade',
                            ),
                            items: TaskPriority.values
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p,
                                    child: Text(p.label),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => priority = val);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: DetailedTaskModel.defaultTaskCategories
                                    .contains(category)
                                ? category
                                : DetailedTaskModel.defaultTaskCategories.first,
                            decoration: const InputDecoration(
                              labelText: 'Categoria',
                            ),
                            items: DetailedTaskModel.defaultTaskCategories
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => category = val);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: dueDate ?? DateTime.now(),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2032),
                              );
                              if (picked != null) {
                                setModalState(() => dueDate = picked);
                              }
                            },
                            icon: const Icon(Icons.event_rounded, size: 16),
                            label: Text(
                              dueDate == null
                                  ? 'Sem prazo'
                                  : 'Prazo: ${formatShortDate(dueDate!)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            initialValue: lists.any((l) => l.id == selectedListId)
                                ? selectedListId
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'Lista personalizada',
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('Geral (Sem lista)'),
                              ),
                              ...lists.map(
                                (l) => DropdownMenuItem<String?>(
                                  value: l.id,
                                  child: Text(l.name),
                                ),
                              ),
                            ],
                            onChanged: (val) =>
                                setModalState(() => selectedListId = val),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<TaskWorkflowStatus>(
                            initialValue: status,
                            decoration: const InputDecoration(
                              labelText: 'Status',
                            ),
                            items: TaskWorkflowStatus.values
                                .map(
                                  (s) => DropdownMenuItem(
                                    value: s,
                                    child: Text(s.label),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => status = val);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<VisibilityScope>(
                      initialValue: visibility,
                      decoration: const InputDecoration(
                        labelText: 'Nível de privacidade',
                      ),
                      items: VisibilityScope.values
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.label),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => visibility = val);
                        }
                      },
                    ),

                    if (existingTask != null &&
                        existingTask.changeLog.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Histórico de alterações da tarefa',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.softPinkCardOf(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: existingTask.changeLog.reversed
                              .take(4)
                              .map(
                                (entry) => Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 2),
                                  child: Text(
                                    '• ${entry.actorName}: ${entry.actionLabel} (${formatShortDate(entry.timestamp)})',
                                    style: TextStyle(
                                      color: AppColors.textSecondaryOf(context),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],

                    if (errorMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorMsg!,
                        style: const TextStyle(
                          color: AppColors.dangerCoral,
                          fontSize: 12.5,
                        ),
                      ),
                    ],

                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryPink,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () async {
                          try {
                            final matchedList = lists
                                .where((l) => l.id == selectedListId)
                                .firstOrNull;
                            if (existingTask == null) {
                              final created = await controller.createDetailedTask(
                                title: titleCtrl.text,
                                description: descCtrl.text,
                                assignedToUid: assignedToUid,
                                dueDate: dueDate,
                                priority: priority,
                                category: category,
                                listId: selectedListId,
                                listName: matchedList?.name,
                                visibility: visibility,
                              );
                              if (status != TaskWorkflowStatus.pending) {
                                await controller.updateTaskStatus(
                                  task: created,
                                  newStatus: status,
                                );
                              }
                            } else {
                              final isCompleted =
                                  status == TaskWorkflowStatus.completed;
                              final updated = existingTask.copyWith(
                                title: titleCtrl.text.trim(),
                                description: descCtrl.text.trim(),
                                assignedToUid: assignedToUid,
                                assignedToName: controller
                                    .resolvePartnerDisplayName(assignedToUid),
                                dueDate: dueDate,
                                priority: priority,
                                category: category,
                                listId: selectedListId,
                                listName: matchedList?.name,
                                clearList: selectedListId == null,
                                status: status,
                                completedAt: isCompleted
                                    ? (existingTask.completedAt ??
                                        DateTime.now())
                                    : null,
                                clearCompletedAt: !isCompleted,
                                scope: visibility,
                              );
                              await controller.updateDetailedTask(
                                updatedTask: updated,
                              );
                            }
                            if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                          } catch (e) {
                            setModalState(() => errorMsg = e.toString());
                          }
                        },
                        icon: const Icon(Icons.check_rounded),
                        label: Text(
                          existingTask == null
                              ? 'Criar Tarefa'
                              : 'Salvar Alterações',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // 3. MODAL DE CRIAÇÃO DE LISTA PERSONALIZADA DE TAREFAS (SEÇÃO 4)
  // ===========================================================================

  static Future<void> showTaskListFormSheet(
    BuildContext context, {
    required CoupleWorkspaceController controller,
  }) async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String selectedColor = '#F078B5';
    bool isSaving = false;
    String? errorMsg;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nova Lista Compartilhada',
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nome da lista *',
                      hintText: 'Ex.: Compras do Mês, Enxoval, Casa, Pendências',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Descrição breve',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    children: [
                      '#F078B5',
                      '#397BFA',
                      '#4DB6AC',
                      '#F4A261',
                      '#8E7CC3',
                    ].map((hex) {
                      final color = parseHexColor(hex);
                      final selected = selectedColor == hex;
                      return GestureDetector(
                        onTap: () => setModalState(() => selectedColor = hex),
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: color,
                          child: selected
                              ? const Icon(Icons.check, color: Colors.white, size: 16)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.dangerCoral.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        errorMsg!,
                        style: const TextStyle(
                          color: AppColors.dangerCoral,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryPink,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (nameCtrl.text.trim().isEmpty) {
                                setModalState(() {
                                  errorMsg = 'Informe um nome para a lista.';
                                });
                                return;
                              }
                              setModalState(() {
                                isSaving = true;
                                errorMsg = null;
                              });
                              try {
                                await controller.upsertSharedTaskList(
                                  name: nameCtrl.text,
                                  description: descCtrl.text,
                                  colorHex: selectedColor,
                                );
                                if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                                if (context.mounted) {
                                  showToast(
                                    context,
                                    'Lista compartilhada salva com sucesso!',
                                  );
                                }
                              } catch (e) {
                                if (ctx.mounted) {
                                  setModalState(() {
                                    isSaving = false;
                                    errorMsg = friendlyErrorMessage(e);
                                  });
                                }
                              }
                            },
                      icon: isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.playlist_add_check_rounded),
                      label: Text(isSaving ? 'Salvando...' : 'Salvar Lista'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // 4. MODAL DE CADASTRO MANUAL DE ESCALA DE TRABALHO (SEÇÃO 5.1)
  // ===========================================================================

  static Future<void> showManualWorkShiftSheet(
    BuildContext context, {
    required CoupleWorkspaceController controller,
    WorkShiftModel? existingShift,
    DateTime? initialDate,
  }) async {
    final blue = controller.bluePartnerProfile;
    final pink = controller.pinkPartnerProfile;

    String memberUid = existingShift?.memberUid ?? controller.activeViewer.uid;
    if (memberUid != blue.uid && memberUid != pink.uid) {
      memberUid = blue.uid;
    }
    DateTime selectedDate =
        existingShift?.date ?? initialDate ?? controller.selectedPlanningDate;
    WorkShiftType shiftType = existingShift?.shiftType ?? WorkShiftType.work;
    int startMinutes = existingShift?.startTimeMinutes ?? 8 * 60;
    int endMinutes = existingShift?.endTimeMinutes ?? 17 * 60;
    final breakCtrl = TextEditingController(
      text: (existingShift?.breakDurationMinutes ?? 60).toString(),
    );
    final notesCtrl = TextEditingController(text: existingShift?.notes ?? '');
    VisibilityScope visibility = existingShift?.scope ?? VisibilityScope.shared;
    bool isSaving = false;
    String? errorMsg;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final bool crossesMidnight =
                shiftType.isWorking && endMinutes <= startMinutes;

            Future<void> pickShiftTime(bool isStart) async {
              final current = isStart ? startMinutes : endMinutes;
              final picked = await showTimePicker(
                context: ctx,
                initialTime: TimeOfDay(
                  hour: (current ~/ 60) % 24,
                  minute: current % 60,
                ),
              );
              if (picked != null) {
                setModalState(() {
                  final mins = picked.hour * 60 + picked.minute;
                  if (isStart) {
                    startMinutes = mins;
                  } else {
                    endMinutes = mins;
                  }
                });
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.borderOf(context),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      existingShift == null
                          ? 'Cadastrar Escala de Trabalho'
                          : 'Editar Escala de Trabalho',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: memberUid == blue.uid || memberUid == pink.uid
                                ? memberUid
                                : blue.uid,
                            decoration: const InputDecoration(
                              labelText: 'Integrante da escala',
                            ),
                            items: [
                              DropdownMenuItem(
                                value: blue.uid,
                                child: Text(blue.displayName),
                              ),
                              DropdownMenuItem(
                                value: pink.uid,
                                child: Text(pink.displayName),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => memberUid = val);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: selectedDate,
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2032),
                              );
                              if (picked != null) {
                                setModalState(() => selectedDate = picked);
                              }
                            },
                            icon: const Icon(Icons.calendar_month_rounded, size: 16),
                            label: Text(formatShortDate(selectedDate)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Tipo de turno / dia',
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
                      children: WorkShiftType.values.map((t) {
                        final isSelected = shiftType == t;
                        return ChoiceChip(
                          selected: isSelected,
                          label: Text(t.label),
                          selectedColor: t.isOff
                              ? AppColors.successMint.withValues(alpha: 0.22)
                              : AppColors.primaryBlue.withValues(alpha: 0.18),
                          onSelected: (_) => setModalState(() => shiftType = t),
                        );
                      }).toList(),
                    ),

                    if (shiftType.isWorking) ...[
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => pickShiftTime(true),
                              icon: const Icon(Icons.login_rounded, size: 16),
                              label: Text(
                                'Entrada ${WorkShiftModel.formatMinutes(startMinutes)}',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => pickShiftTime(false),
                              icon: const Icon(Icons.logout_rounded, size: 16),
                              label: Text(
                                'Saída ${WorkShiftModel.formatMinutes(endMinutes)}',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 96,
                            child: TextField(
                              controller: breakCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Pausa (min)',
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (crossesMidnight) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.badgeBlueOf(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.nights_stay_rounded,
                                color: AppColors.primaryBlue,
                                size: 18,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Turno noturno detectado: atravessa a meia-noite e ocupa também a madrugada/manhã do dia seguinte.',
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(context),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],

                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Observações do turno',
                        hintText: 'Ex.: Plantão 12x36, Folga compensatória, Home office...',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<VisibilityScope>(
                      initialValue: visibility,
                      decoration: const InputDecoration(
                        labelText: 'Nível de privacidade',
                      ),
                      items: VisibilityScope.values
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.label),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => visibility = val);
                        }
                      },
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.dangerCoral.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          errorMsg!,
                          style: const TextStyle(
                            color: AppColors.dangerCoral,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryPink,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: isSaving
                            ? null
                            : () async {
                                if (memberUid.startsWith('pending_')) {
                                  setModalState(() {
                                    errorMsg =
                                        'Este perfil ainda não foi vinculado ao espaço do casal.';
                                  });
                                  return;
                                }
                                final parsedBreak =
                                    int.tryParse(breakCtrl.text.trim());
                                if (shiftType.isWorking &&
                                    (parsedBreak == null ||
                                        parsedBreak < 0 ||
                                        parsedBreak > 480)) {
                                  setModalState(() {
                                    errorMsg =
                                        'Informe uma pausa válida em minutos (0 a 480).';
                                  });
                                  return;
                                }
                                setModalState(() {
                                  isSaving = true;
                                  errorMsg = null;
                                });
                                try {
                                  await controller.upsertManualWorkShift(
                                    id: existingShift?.id,
                                    memberUid: memberUid,
                                    date: selectedDate,
                                    startTimeMinutes:
                                        shiftType.isOff ? 0 : startMinutes,
                                    endTimeMinutes:
                                        shiftType.isOff ? 0 : endMinutes,
                                    breakDurationMinutes: shiftType.isOff
                                        ? 0
                                        : (parsedBreak ?? 60),
                                    shiftType: shiftType,
                                    notes: notesCtrl.text,
                                    visibility: visibility,
                                  );
                                  if (sheetCtx.mounted) {
                                    Navigator.of(sheetCtx).pop();
                                  }
                                  if (context.mounted) {
                                    showToast(
                                      context,
                                      'Escala salva e sincronizada com sucesso!',
                                    );
                                  }
                                } catch (e) {
                                  if (ctx.mounted) {
                                    setModalState(() {
                                      isSaving = false;
                                      errorMsg = friendlyErrorMessage(e);
                                    });
                                  }
                                }
                              },
                        icon: isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.save_rounded),
                        label: Text(isSaving ? 'Salvando...' : 'Salvar Escala'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // 5. MODAL DE IMPORTAÇÃO OCR DE ESCALA + TELA DE REVISÃO MANUAL (SEÇÃO 5.2)
  // ===========================================================================

  static Future<void> showOcrImportAndManualReviewSheet(
    BuildContext context, {
    required CoupleWorkspaceController controller,
    OcrExtractionResult? initialResult,
  }) async {
    final blue = controller.bluePartnerProfile;
    final pink = controller.pinkPartnerProfile;

    String selectedMemberUid = controller.activeViewer.uid;
    final rawTextCtrl = TextEditingController(
      text: initialResult?.rawText ?? '',
    );
    List<OcrDraftShiftRow> draftRows =
        List<OcrDraftShiftRow>.from(initialResult?.draftRows ?? const []);
    bool isProcessingOcr = false;
    String? errorMsg;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            Future<void> triggerNativeOcr(bool fromCamera) async {
              setModalState(() {
                isProcessingOcr = true;
                errorMsg = null;
              });
              try {
                final res = await controller.pickAndParseOcrSchedule(
                  fromCamera: fromCamera,
                );
                if (res != null) {
                  setModalState(() {
                    rawTextCtrl.text = res.rawText;
                    draftRows = List<OcrDraftShiftRow>.from(res.draftRows);
                  });
                }
              } catch (e) {
                setModalState(() => errorMsg = e.toString());
              } finally {
                setModalState(() => isProcessingOcr = false);
              }
            }

            void parseFromRawTextBox() {
              final parsed =
                  controller.parseScheduleTextWithOcr(rawTextCtrl.text);
              setModalState(() {
                draftRows = List<OcrDraftShiftRow>.from(parsed.draftRows);
                errorMsg = null;
              });
            }

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.88,
              minChildSize: 0.55,
              maxChildSize: 0.95,
              builder: (_, scrollController) {
                return ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.borderOf(context),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Importar Escala por Foto (OCR) & Revisão Manual',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Selecione uma foto da galeria ou capture pela câmera. O Google ML Kit reconhece o texto localmente e exibe abaixo para sua revisão obrigatória antes de salvar.',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 14),

                    DropdownButtonFormField<String>(
                      initialValue: selectedMemberUid == blue.uid ||
                              selectedMemberUid == pink.uid
                          ? selectedMemberUid
                          : blue.uid,
                      decoration: const InputDecoration(
                        labelText: 'A qual integrante pertence esta escala?',
                      ),
                      items: [
                        DropdownMenuItem(
                          value: blue.uid,
                          child: Text(blue.displayName),
                        ),
                        DropdownMenuItem(
                          value: pink.uid,
                          child: Text(pink.displayName),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => selectedMemberUid = val);
                        }
                      },
                    ),
                    const SizedBox(height: 12),

                    // Botões Câmera / Galeria (Google ML Kit nativo)
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: isProcessingOcr
                                ? null
                                : () => triggerNativeOcr(false),
                            icon: const Icon(Icons.photo_library_outlined, size: 18),
                            label: const Text('Da Galeria (ML Kit)'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: isProcessingOcr
                                ? null
                                : () => triggerNativeOcr(true),
                            icon: const Icon(Icons.camera_alt_outlined, size: 18),
                            label: const Text('Câmera (ML Kit)'),
                          ),
                        ),
                      ],
                    ),

                    if (isProcessingOcr) ...[
                      const SizedBox(height: 14),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 6),
                      Text(
                        'Processando imagem com Google ML Kit Text Recognition...',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                      ),
                    ],

                    const SizedBox(height: 14),
                    TextField(
                      controller: rawTextCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Texto extraído da imagem (editável antes de reprocessar)',
                        hintText:
                            'Ex.:\n15/11/2026 08:00 às 17:00 Trabalho\n16/11/2026 Folga\n17/11/2026 22:00 às 06:00 Plantão',
                        suffixIcon: IconButton(
                          tooltip: 'Extrair turnos do texto',
                          onPressed: parseFromRawTextBox,
                          icon: const Icon(Icons.auto_fix_high_rounded),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: parseFromRawTextBox,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Analisar texto e gerar tabela de revisão'),
                      ),
                    ),

                    const Divider(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Revisão Manual (${draftRows.where((r) => r.isIncluded).length} turnos selecionados)',
                          style: TextStyle(
                            color: AppColors.textPrimaryOf(context),
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            setModalState(() {
                              draftRows.add(
                                OcrDraftShiftRow(
                                  id: 'manual_ocr_${draftRows.length + 1}',
                                  date: controller.selectedPlanningDate,
                                  startTimeMinutes: 8 * 60,
                                  endTimeMinutes: 17 * 60,
                                  shiftType: WorkShiftType.work,
                                  rawLineText: 'Linha adicionada manualmente na revisão',
                                  needsManualCorrection: false,
                                ),
                              );
                            });
                          },
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Adicionar linha'),
                        ),
                      ],
                    ),

                    if (draftRows.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.softPinkCardOf(context),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          'Nenhum turno extraído ainda. Selecione uma foto da escala (Galeria ou Câmera) ou cole o texto da escala acima para revisar antes de salvar.',
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 12.5,
                          ),
                        ),
                      )
                    else
                      ...List.generate(draftRows.length, (index) {
                        final row = draftRows[index];
                        final hasWarning =
                            row.isIncluded && (!row.isReadyToSave || row.needsManualCorrection);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: hasWarning
                                ? AppColors.warningAmber.withValues(alpha: 0.14)
                                : AppColors.softPinkCardOf(context),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: hasWarning
                                  ? AppColors.dangerCoral
                                  : AppColors.borderOf(context),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Checkbox(
                                    value: row.isIncluded,
                                    onChanged: (val) {
                                      setModalState(() {
                                        draftRows[index] = row.copyWith(
                                          isIncluded: val ?? true,
                                        );
                                      });
                                    },
                                  ),
                                  Expanded(
                                    child: Text(
                                      'OCR: "${row.rawLineText}"',
                                      style: TextStyle(
                                        color: AppColors.textSecondaryOf(context),
                                        fontSize: 11.5,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                                  if (hasWarning)
                                    const Icon(
                                      Icons.warning_amber_rounded,
                                      color: AppColors.dangerCoral,
                                      size: 18,
                                    ),
                                ],
                              ),
                              if (row.validationWarning != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    'Atenção: ${row.validationWarning} — corrija manualmente abaixo:',
                                    style: const TextStyle(
                                      color: AppColors.dangerCoral,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      final picked = await showDatePicker(
                                        context: ctx,
                                        initialDate: row.date ??
                                            controller.selectedPlanningDate,
                                        firstDate: DateTime(2024),
                                        lastDate: DateTime(2032),
                                      );
                                      if (picked != null) {
                                        setModalState(() {
                                          draftRows[index] = row.copyWith(
                                            date: picked,
                                            needsManualCorrection: false,
                                            clearWarning: true,
                                          );
                                        });
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.calendar_today_rounded,
                                      size: 14,
                                    ),
                                    label: Text(
                                      row.date == null
                                          ? 'Definir Data *'
                                          : formatShortDate(row.date!),
                                    ),
                                  ),
                                  DropdownButton<WorkShiftType>(
                                    value: row.shiftType,
                                    underline: const SizedBox.shrink(),
                                    items: WorkShiftType.values
                                        .map(
                                          (t) => DropdownMenuItem(
                                            value: t,
                                            child: Text(
                                              t.label,
                                              style: const TextStyle(fontSize: 12.5),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (val) {
                                      if (val != null) {
                                        setModalState(() {
                                          draftRows[index] = row.copyWith(
                                            shiftType: val,
                                            startTimeMinutes: val.isOff
                                                ? 0
                                                : (row.startTimeMinutes ?? 8 * 60),
                                            endTimeMinutes: val.isOff
                                                ? 0
                                                : (row.endTimeMinutes ?? 17 * 60),
                                            needsManualCorrection: false,
                                            clearWarning: true,
                                          );
                                        });
                                      }
                                    },
                                  ),
                                  if (row.shiftType.isWorking) ...[
                                    OutlinedButton(
                                      onPressed: () async {
                                        final cur =
                                            row.startTimeMinutes ?? 8 * 60;
                                        final picked = await showTimePicker(
                                          context: ctx,
                                          initialTime: TimeOfDay(
                                            hour: (cur ~/ 60) % 24,
                                            minute: cur % 60,
                                          ),
                                        );
                                        if (picked != null) {
                                          setModalState(() {
                                            draftRows[index] = row.copyWith(
                                              startTimeMinutes:
                                                  picked.hour * 60 + picked.minute,
                                              needsManualCorrection: false,
                                              clearWarning: true,
                                            );
                                          });
                                        }
                                      },
                                      child: Text(
                                        row.startTimeMinutes == null
                                            ? 'Entrada *'
                                            : WorkShiftModel.formatMinutes(
                                                row.startTimeMinutes!,
                                              ),
                                      ),
                                    ),
                                    OutlinedButton(
                                      onPressed: () async {
                                        final cur =
                                            row.endTimeMinutes ?? 17 * 60;
                                        final picked = await showTimePicker(
                                          context: ctx,
                                          initialTime: TimeOfDay(
                                            hour: (cur ~/ 60) % 24,
                                            minute: cur % 60,
                                          ),
                                        );
                                        if (picked != null) {
                                          setModalState(() {
                                            draftRows[index] = row.copyWith(
                                              endTimeMinutes:
                                                  picked.hour * 60 + picked.minute,
                                              needsManualCorrection: false,
                                              clearWarning: true,
                                            );
                                          });
                                        }
                                      },
                                      child: Text(
                                        row.endTimeMinutes == null
                                            ? 'Saída *'
                                            : WorkShiftModel.formatMinutes(
                                                row.endTimeMinutes!,
                                              ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        );
                      }),

                    if (errorMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorMsg!,
                        style: const TextStyle(
                          color: AppColors.dangerCoral,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryPink,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: draftRows.isEmpty
                            ? null
                            : () async {
                                try {
                                  await controller.confirmAndSaveOcrDraftShifts(
                                    memberUid: selectedMemberUid,
                                    draftRows: draftRows,
                                  );
                                  if (sheetCtx.mounted) {
                                    Navigator.of(sheetCtx).pop();
                                  }
                                } catch (e) {
                                  setModalState(() => errorMsg = e.toString());
                                }
                              },
                        icon: const Icon(Icons.verified_rounded),
                        label: const Text(
                          'Confirmar Revisão e Salvar Escala no Firestore',
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // 6. MODAL DE PLANEJAMENTO DE VIAGENS E PASSEIOS (SEÇÃO 7)
  // ===========================================================================

  static Future<void> showTripPlanFormSheet(
    BuildContext context, {
    required CoupleWorkspaceController controller,
    TripPlanModel? existingTrip,
  }) async {
    final nameCtrl = TextEditingController(text: existingTrip?.name ?? '');
    final destCtrl =
        TextEditingController(text: existingTrip?.destination ?? '');
    final budgetCtrl = TextEditingController(
      text: existingTrip != null
          ? existingTrip.plannedBudget.toStringAsFixed(2)
          : '',
    );
    final notesCtrl = TextEditingController(text: existingTrip?.notes ?? '');
    final newChecklistCtrl = TextEditingController();

    DateTime departureDate =
        existingTrip?.departureDate ?? DateTime.now().add(const Duration(days: 7));
    DateTime returnDate =
        existingTrip?.returnDate ?? DateTime.now().add(const Duration(days: 9));
    List<TripChecklistItem> checklist =
        List<TripChecklistItem>.from(existingTrip?.checklist ?? const []);
    List<String> linkedTaskIds =
        List<String>.from(existingTrip?.linkedTaskIds ?? const []);
    List<String> linkedEventIds =
        List<String>.from(existingTrip?.linkedEventIds ?? const []);
    String? errorMsg;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final sharedFinanceBalance = controller.sharedBalance;
            final tasks = controller.visibleDetailedTasks;
            final events = controller.visibleDetailedPlanningEvents;

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Planejar Viagem ou Passeio do Casal',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nome do roteiro / viagem *',
                        hintText: 'Ex.: Fim de semana em Gramado, Piquenique...',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: destCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Destino / Local *',
                        prefixIcon: Icon(Icons.flight_takeoff_rounded, size: 18),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: departureDate,
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2032),
                              );
                              if (picked != null) {
                                setModalState(() {
                                  departureDate = picked;
                                  if (returnDate.isBefore(departureDate)) {
                                    returnDate = departureDate;
                                  }
                                });
                              }
                            },
                            icon: const Icon(Icons.calendar_today_rounded, size: 15),
                            label: Text('Ida: ${formatShortDate(departureDate)}'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: returnDate,
                                firstDate: departureDate,
                                lastDate: DateTime(2032),
                              );
                              if (picked != null) {
                                setModalState(() => returnDate = picked);
                              }
                            },
                            icon: const Icon(Icons.event_available_rounded, size: 15),
                            label: Text('Volta: ${formatShortDate(returnDate)}'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: budgetCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Orçamento previsto (R\$)',
                        helperText:
                            'Integração consultiva Finanças: Saldo compartilhado atual R\$ ${sharedFinanceBalance.toStringAsFixed(2)} (não gera despesa automática)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Observações do roteiro',
                      ),
                    ),
                    const SizedBox(height: 14),

                    Text(
                      'Checklist de Bagagem & Preparativos',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: newChecklistCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Novo item de bagagem...',
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            final text = newChecklistCtrl.text.trim();
                            if (text.isEmpty) return;
                            setModalState(() {
                              checklist.add(
                                TripChecklistItem(
                                  id: 'chk_${DateTime.now().microsecondsSinceEpoch}',
                                  label: text,
                                  isChecked: false,
                                ),
                              );
                              newChecklistCtrl.clear();
                            });
                          },
                          icon: const Icon(
                            Icons.add_circle_rounded,
                            color: AppColors.primaryPink,
                          ),
                        ),
                      ],
                    ),
                    ...checklist.map(
                      (item) => CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: item.isChecked,
                        title: Text(item.label),
                        secondary: IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () => setModalState(
                            () => checklist.removeWhere((c) => c.id == item.id),
                          ),
                        ),
                        onChanged: (v) {
                          setModalState(() {
                            final idx =
                                checklist.indexWhere((c) => c.id == item.id);
                            if (idx >= 0) {
                              checklist[idx] =
                                  item.copyWith(isChecked: v ?? false);
                            }
                          });
                        },
                      ),
                    ),

                    if (tasks.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Tarefas vinculadas',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        children: tasks.take(6).map((t) {
                          final selected = linkedTaskIds.contains(t.id);
                          return FilterChip(
                            selected: selected,
                            label: Text(
                              t.title,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            onSelected: (v) {
                              setModalState(() {
                                if (v) {
                                  linkedTaskIds.add(t.id);
                                } else {
                                  linkedTaskIds.remove(t.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],

                    if (events.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Compromissos vinculados',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        children: events.take(6).map((ev) {
                          final selected = linkedEventIds.contains(ev.id);
                          return FilterChip(
                            selected: selected,
                            label: Text(
                              ev.title,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            onSelected: (v) {
                              setModalState(() {
                                if (v) {
                                  linkedEventIds.add(ev.id);
                                } else {
                                  linkedEventIds.remove(ev.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],

                    if (errorMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorMsg!,
                        style: const TextStyle(
                          color: AppColors.dangerCoral,
                          fontSize: 12.5,
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryPink,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () async {
                          try {
                            final parsedBudget = double.tryParse(
                                  budgetCtrl.text.replaceAll(',', '.').trim(),
                                ) ??
                                0.0;
                            await controller.upsertTripPlan(
                              id: existingTrip?.id,
                              name: nameCtrl.text,
                              destination: destCtrl.text,
                              departureDate: departureDate,
                              returnDate: returnDate,
                              plannedBudget: parsedBudget,
                              notes: notesCtrl.text,
                              checklist: checklist,
                              linkedTaskIds: linkedTaskIds,
                              linkedEventIds: linkedEventIds,
                            );
                            if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                          } catch (e) {
                            setModalState(() => errorMsg = e.toString());
                          }
                        },
                        icon: const Icon(Icons.luggage_rounded),
                        label: const Text('Salvar Planejamento de Viagem/Passeio'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // 7. MODAL DE CONFIGURAÇÃO DE LEMBRETES E NOTIFICAÇÕES (SEÇÃO 6)
  // ===========================================================================

  static Future<void> showNotificationSettingsSheet(
    BuildContext context, {
    required CoupleWorkspaceController controller,
  }) async {
    PlanningNotificationPreferences prefs = controller.notificationPreferences;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lembretes & Notificações do Casal',
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: prefs.notificationsEnabled,
                    activeTrackColor: AppColors.primaryPink,
                    title: const Text(
                      'Ativar notificações e lembretes de Planejamento',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onChanged: (v) => setModalState(
                      () => prefs = prefs.copyWith(notificationsEnabled: v),
                    ),
                  ),
                  DropdownButtonFormField<int>(
                    initialValue: prefs.defaultReminderMinutesBefore,
                    decoration: const InputDecoration(
                      labelText: 'Antecedência padrão dos lembretes',
                    ),
                    items: const [
                      DropdownMenuItem(value: 15, child: Text('15 minutos antes')),
                      DropdownMenuItem(value: 30, child: Text('30 minutos antes')),
                      DropdownMenuItem(value: 60, child: Text('1 hora antes')),
                      DropdownMenuItem(value: 120, child: Text('2 horas antes')),
                      DropdownMenuItem(value: 1440, child: Text('1 dia antes')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setModalState(
                          () => prefs =
                              prefs.copyWith(defaultReminderMinutesBefore: v),
                        );
                      }
                    },
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: prefs.notifyOnSharedEventChanges,
                    title: const Text('Alterações em eventos compartilhados'),
                    onChanged: (v) => setModalState(
                      () => prefs = prefs.copyWith(notifyOnSharedEventChanges: v),
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: prefs.notifyOnTaskAssigned,
                    title: const Text('Novas tarefas atribuídas e prazos próximos'),
                    onChanged: (v) => setModalState(
                      () => prefs = prefs.copyWith(
                        notifyOnTaskAssigned: v,
                        notifyOnTaskDueSoon: v,
                      ),
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: prefs.notifyOnScheduleChanges,
                    title: const Text('Mudanças na escala de trabalho e aniversários'),
                    onChanged: (v) => setModalState(
                      () => prefs = prefs.copyWith(
                        notifyOnScheduleChanges: v,
                        notifyOnSpecialDates: v,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryPink,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        controller.updateNotificationPreferences(prefs);
                        Navigator.of(sheetCtx).pop();
                      },
                      child: const Text('Salvar Preferências de Notificação'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // 8. MODAL "ADICIONAR POR TEXTO" DE FOLGAS NO CALENDÁRIO (SEÇÃO 2)
  // ===========================================================================

  static Future<void> showDayOffTextImportSheet(
    BuildContext context, {
    required CoupleWorkspaceController controller,
    required String initialMemberUid,
    required DateTime initialMonth,
  }) async {
    final blue = controller.bluePartnerProfile;
    final pink = controller.pinkPartnerProfile;
    final textCtrl = TextEditingController();

    String memberUid =
        (initialMemberUid == blue.uid || initialMemberUid == pink.uid)
            ? initialMemberUid
            : blue.uid;
    int selectedMonth = initialMonth.month;
    int selectedYear = initialMonth.year;
    bool monthYearConfirmed = false;
    ScheduleInterpretationResult? parsedResult;
    bool isSaving = false;
    String? errorMsg;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            void runInterpretation({required bool confirmed}) {
              final res = controller.interpretDayOffText(
                text: textCtrl.text,
                memberUid: memberUid,
                referenceMonth: confirmed ? selectedMonth : null,
                referenceYear: confirmed ? selectedYear : null,
                explicitlyConfirmedMonthYear: confirmed,
              );
              setModalState(() {
                parsedResult = res;
                if (res.resolvedMonth != null) {
                  selectedMonth = res.resolvedMonth!;
                }
                if (res.resolvedYear != null) {
                  selectedYear = res.resolvedYear!;
                }
                monthYearConfirmed = confirmed || !res.needsClarification;
                errorMsg = null;
              });
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.borderOf(context),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Adicionar Folgas por Texto',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Digite suas folgas naturalmente. Vamos interpretar, mostrar a prévia e pedir sua confirmação antes de salvar.',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue:
                          memberUid == blue.uid || memberUid == pink.uid
                              ? memberUid
                              : blue.uid,
                      decoration: const InputDecoration(
                        labelText: 'Integrante proprietário das folgas',
                      ),
                      items: [
                        DropdownMenuItem(
                          value: blue.uid,
                          child: Text(blue.displayName),
                        ),
                        DropdownMenuItem(
                          value: pink.uid,
                          child: Text(pink.displayName),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => memberUid = val);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('dayoff_text_input'),
                      controller: textCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Descreva suas folgas *',
                        hintText:
                            'Ex.: Estou de folga nos dias 12, 15, 18, 22 e 25 de novembro.',
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const ValueKey('interpret_dayoff_text_button'),
                        onPressed: () => runInterpretation(confirmed: false),
                        icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                        label: const Text('Interpretar Datas e Ver Prévia'),
                      ),
                    ),

                    if (parsedResult != null) ...[
                      const SizedBox(height: 14),
                      // Solicitação explícita de esclarecimento quando mês ou ano está ambíguo
                      if (parsedResult!.needsClarification)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color:
                                AppColors.warningAmber.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.warningAmber
                                  .withValues(alpha: 0.45),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.help_outline_rounded,
                                    color: AppColors.warningAmber,
                                    size: 18,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Esclarecimento necessário antes de salvar',
                                      style: TextStyle(
                                        color: AppColors.textPrimaryOf(context),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                parsedResult!.clarificationPrompt ??
                                    'Confirme o mês e o ano corretos.',
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: DropdownButtonFormField<int>(
                                      initialValue: selectedMonth,
                                      decoration: const InputDecoration(
                                        labelText: 'Mês',
                                      ),
                                      items: List.generate(
                                        12,
                                        (idx) => DropdownMenuItem(
                                          value: idx + 1,
                                          child: Text(
                                            ScheduleInterpretationService
                                                .monthNamesPt[idx],
                                          ),
                                        ),
                                      ),
                                      onChanged: (m) {
                                        if (m != null) {
                                          setModalState(() => selectedMonth = m);
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: DropdownButtonFormField<int>(
                                      initialValue: selectedYear,
                                      decoration: const InputDecoration(
                                        labelText: 'Ano',
                                      ),
                                      items: List.generate(
                                        5,
                                        (i) => initialMonth.year - 1 + i,
                                      )
                                          .map(
                                            (y) => DropdownMenuItem(
                                              value: y,
                                              child: Text('$y'),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: (y) {
                                        if (y != null) {
                                          setModalState(() => selectedYear = y);
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.tonal(
                                  onPressed: () =>
                                      runInterpretation(confirmed: true),
                                  child: const Text(
                                    'Confirmar Mês/Ano e Atualizar Prévia',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      if (parsedResult!.warnings.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ...parsedResult!.warnings.map(
                          (w) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• $w',
                              style: const TextStyle(
                                color: AppColors.warningAmber,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Prévia (${parsedResult!.includedEntries.length} data(s))',
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: DateTime(
                                  selectedYear,
                                  selectedMonth,
                                  1,
                                ),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2032),
                              );
                              if (picked != null && parsedResult != null) {
                                final normalized = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                );
                                final updatedEntries = List<
                                    InterpretedScheduleDay>.from(
                                  parsedResult!.entries,
                                )..add(
                                    InterpretedScheduleDay(
                                      id: 'manual_${DateTime.now().microsecondsSinceEpoch}',
                                      date: normalized,
                                      kind: InterpretedDayKind.dayOff,
                                      rawFragment: 'Adicionado manualmente',
                                      isIncluded: true,
                                    ),
                                  );
                                setModalState(() {
                                  parsedResult = ScheduleInterpretationResult(
                                    memberUid: parsedResult!.memberUid,
                                    memberName: parsedResult!.memberName,
                                    sourceKind: parsedResult!.sourceKind,
                                    rawText: parsedResult!.rawText,
                                    entries: updatedEntries,
                                    resolvedMonth: normalized.month,
                                    resolvedYear: normalized.year,
                                    isMonthAmbiguous: false,
                                    isYearAmbiguous: false,
                                  );
                                  monthYearConfirmed = true;
                                });
                              }
                            },
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Corrigir / + Data'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (parsedResult!.entries.isEmpty)
                        Text(
                          'Nenhuma data encontrada ainda.',
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 12,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children:
                              parsedResult!.entries.asMap().entries.map((entry) {
                            final i = entry.key;
                            final item = entry.value;
                            final label = item.date != null
                                ? '${formatShortDate(item.date!)} (${item.kind.label})'
                                : item.rawFragment;
                            return FilterChip(
                              selected: item.isIncluded,
                              selectedColor: item.kind ==
                                      InterpretedDayKind.dayOff
                                  ? AppColors.successMint.withValues(alpha: 0.2)
                                  : AppColors.badgeBlueOf(context),
                              label: Text(
                                label,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onSelected: (selected) {
                                setModalState(() {
                                  final copy = List<InterpretedScheduleDay>.from(
                                    parsedResult!.entries,
                                  );
                                  copy[i] = item.copyWith(isIncluded: selected);
                                  parsedResult = ScheduleInterpretationResult(
                                    memberUid: parsedResult!.memberUid,
                                    memberName: parsedResult!.memberName,
                                    sourceKind: parsedResult!.sourceKind,
                                    rawText: parsedResult!.rawText,
                                    entries: copy,
                                    resolvedMonth: parsedResult!.resolvedMonth,
                                    resolvedYear: parsedResult!.resolvedYear,
                                    isMonthAmbiguous:
                                        parsedResult!.isMonthAmbiguous,
                                    isYearAmbiguous:
                                        parsedResult!.isYearAmbiguous,
                                    clarificationPrompt:
                                        parsedResult!.clarificationPrompt,
                                    warnings: parsedResult!.warnings,
                                  );
                                });
                              },
                            );
                          }).toList(),
                        ),
                    ],

                    if (errorMsg != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.dangerCoral.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          errorMsg!,
                          style: const TextStyle(
                            color: AppColors.dangerCoral,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const ValueKey('confirm_dayoff_text_save_button'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryPink,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: (isSaving ||
                                parsedResult == null ||
                                parsedResult!.needsClarification ||
                                !monthYearConfirmed ||
                                parsedResult!.includedEntries.isEmpty)
                            ? null
                            : () async {
                                setModalState(() {
                                  isSaving = true;
                                  errorMsg = null;
                                });
                                try {
                                  final saved = await controller
                                      .applyInterpretedScheduleResult(
                                    result: parsedResult!,
                                    sourceType: 'text_dayoff',
                                  );
                                  if (sheetCtx.mounted) {
                                    Navigator.of(sheetCtx).pop();
                                  }
                                  if (context.mounted) {
                                    showToast(
                                      context,
                                      '${saved.length} registro(s) confirmado(s) e salvo(s) no calendário!',
                                    );
                                  }
                                } catch (e) {
                                  if (ctx.mounted) {
                                    setModalState(() {
                                      isSaving = false;
                                      errorMsg = friendlyErrorMessage(e);
                                    });
                                  }
                                }
                              },
                        icon: isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_rounded),
                        label: Text(
                          isSaving
                              ? 'Salvando no calendário...'
                              : 'Confirmar e Salvar no Calendário',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // 9. MODAL DE AVALIAÇÃO PÓS-ENCONTRO "COMO FOI NOSSO ENCONTRO?" (SEÇÃO 5)
  // ===========================================================================

  static Future<void> showEncounterEvaluationSheet(
    BuildContext context, {
    required CoupleWorkspaceController controller,
    required EncounterEvaluationSummary summary,
  }) async {
    final existingMine = summary.myEvaluation;
    int selectedRating = existingMine?.rating ?? 5;
    final likedCtrl = TextEditingController(
      text: existingMine?.whatLikedMost ?? '',
    );
    final feltCtrl = TextEditingController(
      text: existingMine?.howFelt ?? '',
    );
    final betterCtrl = TextEditingController(
      text: existingMine?.whatCouldBeBetter ?? '',
    );
    final msgCtrl = TextEditingController(
      text: existingMine?.messageToPartner ?? '',
    );
    final Set<String> likedTags =
        Set<String>.from(existingMine?.likedTags ?? const []);
    final Set<String> feelingTags =
        Set<String>.from(existingMine?.feelingTags ?? const []);
    final Set<String> improvementTags =
        Set<String>.from(existingMine?.improvementTags ?? const []);

    bool reminderEnabled = summary.request.isReminderEnabledFor(
      controller.activeViewer.uid,
    );
    int reminderIntervalHours = summary.request.reminderIntervalHours;
    bool isSaving = false;
    String? errorMsg;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return ListenableBuilder(
              listenable: controller,
              builder: (liveCtx, _) {
                final liveSummary = controller.encounterEvaluations
                        .where(
                          (e) =>
                              e.request.id == summary.request.id ||
                              e.request.encounterKey ==
                                  summary.request.encounterKey,
                        )
                        .firstOrNull ??
                    summary;
                final currentReq = liveSummary.request;
                final partnerName = controller.otherPartnerProfile.displayName;
                final partnerHasAnswered = currentReq.normalizedSubmittedUids
                    .any((u) => u != controller.activeViewer.uid);

                return Padding(
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 18,
                    bottom: MediaQuery.of(ctx).viewInsets.bottom + 26,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 42,
                            height: 4,
                            decoration: BoxDecoration(
                              color: AppColors.borderOf(context),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.badgePinkOf(context),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.favorite_rounded,
                                color: AppColors.primaryPink,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Como foi nosso encontro?',
                                    style: TextStyle(
                                      color: AppColors.textPrimaryOf(context),
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '${currentReq.eventTitle} • ${formatShortDate(currentReq.eventStartAt)}',
                                    style: TextStyle(
                                      color: AppColors.textSecondaryOf(context),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // CASO 1: AMBOS RESPONDERAM E OS DETALHES ESTÃO LIBERADOS
                        if (liveSummary.hasUnlockedPartnerDetails) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.softPinkCardOf(context),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: AppColors.primaryPink.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'MÉDIA DE SATISFAÇÃO DO CASAL',
                                      style: TextStyle(
                                        color: AppColors.primaryPink,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.star_rounded,
                                          color: AppColors.warningAmber,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${liveSummary.averageRating!.toStringAsFixed(1)} / 5.0',
                                          style: TextStyle(
                                            color: AppColors.textPrimaryOf(context),
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                if (liveSummary.sharedHighlights.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    'Destaques que ambos amaram:',
                                    style: TextStyle(
                                      color: AppColors.textPrimaryOf(context),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: liveSummary.sharedHighlights
                                        .map(
                                          (tag) => Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.elevatedSurfaceOf(context),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              '♥ $tag',
                                              style: const TextStyle(
                                                color: AppColors.primaryPink,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          _buildSinglePartnerEvaluationCard(context, 
                            liveSummary.myEvaluation!,
                            accentColor: controller.activeViewer.isBlueTheme
                                ? AppColors.primaryBlue
                                : AppColors.primaryPink,
                          ),
                          const SizedBox(height: 10),
                          _buildSinglePartnerEvaluationCard(context, 
                            liveSummary.partnerEvaluation!,
                            accentColor: controller.otherPartnerProfile.isBlueTheme
                                ? AppColors.primaryBlue
                                : AppColors.primaryPink,
                          ),
                        ]
                        // CASO 1B: AMBOS JÁ RESPONDERAM, AGUARDANDO DESBLOQUEIO DO OUTRO APARELHO
                        else if (liveSummary.isAwaitingPartnerUnlock) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.successMint.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.successMint.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.check_circle_rounded,
                                      color: Color(0xFF1F7A5A),
                                      size: 18,
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Avaliação concluída por ambos!',
                                        style: TextStyle(
                                          color: AppColors.textPrimaryOf(context),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Você e $partnerName já enviaram as avaliações deste encontro. Assim que o aparelho de $partnerName sincronizar a liberação do sigilo, as respostas completas e a média aparecerão aqui.',
                                  style: TextStyle(
                                    color: AppColors.textSecondaryOf(context),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildSinglePartnerEvaluationCard(context, 
                            liveSummary.myEvaluation!,
                            accentColor: controller.activeViewer.isBlueTheme
                                ? AppColors.primaryBlue
                                : AppColors.primaryPink,
                          ),
                        ]
                        // CASO 2: SÓ O USUÁRIO ATUAL RESPONDEU -> AGUARDANDO PARCEIRO
                        else if (liveSummary.isWaitingPartner) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.badgeBlueOf(context),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.hourglass_top_rounded,
                                      color: AppColors.primaryBlue,
                                      size: 18,
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Aguardando avaliação do parceiro',
                                        style: TextStyle(
                                          color: AppColors.textPrimaryOf(context),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Sua resposta está salva e protegida. Assim que $partnerName enviar a avaliação, a média do casal e as mensagens serão reveladas para ambos.',
                                  style: TextStyle(
                                    color: AppColors.textSecondaryOf(context),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildSinglePartnerEvaluationCard(context, 
                            liveSummary.myEvaluation!,
                            accentColor: controller.activeViewer.isBlueTheme
                                ? AppColors.primaryBlue
                                : AppColors.primaryPink,
                          ),
                      const SizedBox(height: 14),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: reminderEnabled,
                        activeTrackColor: AppColors.primaryPink,
                        title: const Text(
                          'Lembrar parceiro caso ainda não tenha respondido',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onChanged: (v) async {
                          setModalState(() => reminderEnabled = v);
                          await controller.updateEncounterReminder(
                            request: currentReq,
                            enabled: v,
                            intervalHours: reminderIntervalHours,
                          );
                        },
                      ),
                      if (reminderEnabled) ...[
                        DropdownButtonFormField<int>(
                          initialValue: reminderIntervalHours,
                          decoration: const InputDecoration(
                            labelText: 'Intervalo do lembrete automático',
                          ),
                          items: const [
                            DropdownMenuItem(value: 2, child: Text('A cada 2 horas')),
                            DropdownMenuItem(value: 6, child: Text('A cada 6 horas')),
                            DropdownMenuItem(value: 12, child: Text('A cada 12 horas')),
                            DropdownMenuItem(value: 24, child: Text('A cada 24 horas')),
                          ],
                          onChanged: (v) async {
                            if (v == null) return;
                            setModalState(() => reminderIntervalHours = v);
                            await controller.updateEncounterReminder(
                              request: currentReq,
                              enabled: reminderEnabled,
                              intervalHours: v,
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                      ],
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await controller.updateEncounterReminder(
                              request: currentReq,
                              enabled: reminderEnabled,
                              intervalHours: reminderIntervalHours,
                              sendReminderNow: true,
                            );
                            if (context.mounted) {
                              showToast(
                                context,
                                'Lembrete enviado para $partnerName!',
                              );
                            }
                          },
                          icon: const Icon(Icons.notifications_active_outlined),
                          label: Text('Enviar lembrete agora para $partnerName'),
                        ),
                      ),
                    ]
                    // CASO 3: USUÁRIO ATUAL AINDA NÃO RESPONDEU -> FORMULÁRIO PRIVADO
                    else ...[
                      if (partnerHasAnswered)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.softPinkCardOf(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$partnerName já enviou a avaliação! Responda a sua para revelar o resultado completo juntos.',
                            style: const TextStyle(
                              color: AppColors.primaryPink,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      Text(
                        'Como foi o encontro? (1 a 5 estrelas)',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: List.generate(5, (i) {
                          final starVal = i + 1;
                          return IconButton(
                            onPressed: () =>
                                setModalState(() => selectedRating = starVal),
                            icon: Icon(
                              starVal <= selectedRating
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              color: AppColors.warningAmber,
                              size: 34,
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'O que você mais gostou?',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: EncounterPartnerEvaluationModel.defaultLikedTags
                            .map(
                              (tag) => FilterChip(
                                selected: likedTags.contains(tag),
                                selectedColor: AppColors.badgePinkOf(context),
                                label: Text(tag, style: const TextStyle(fontSize: 11.5)),
                                onSelected: (sel) => setModalState(() {
                                  if (sel) {
                                    likedTags.add(tag);
                                  } else {
                                    likedTags.remove(tag);
                                  }
                                }),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: likedCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Conte com suas palavras o que mais gostou',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Como você se sentiu?',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children:
                            EncounterPartnerEvaluationModel.defaultFeelingTags
                                .map(
                                  (tag) => FilterChip(
                                    selected: feelingTags.contains(tag),
                                    selectedColor: AppColors.badgeBlueOf(context),
                                    label: Text(
                                      tag,
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    onSelected: (sel) => setModalState(() {
                                      if (sel) {
                                        feelingTags.add(tag);
                                      } else {
                                        feelingTags.remove(tag);
                                      }
                                    }),
                                  ),
                                )
                                .toList(),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: feltCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Mais detalhes sobre como se sentiu',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'O que poderia ter sido melhor?',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: EncounterPartnerEvaluationModel
                            .defaultImprovementTags
                            .map(
                              (tag) => FilterChip(
                                selected: improvementTags.contains(tag),
                                selectedColor: AppColors.badgePinkOf(context),
                                label: Text(
                                  tag,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                onSelected: (sel) => setModalState(() {
                                  if (sel) {
                                    improvementTags.add(tag);
                                  } else {
                                    improvementTags.remove(tag);
                                  }
                                }),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: betterCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Sugestões para os próximos encontros',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: msgCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Quer deixar uma mensagem para o parceiro?',
                          hintText: 'Escreva um bilhetinho carinhoso...',
                        ),
                      ),
                      if (errorMsg != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          errorMsg!,
                          style: const TextStyle(
                            color: AppColors.dangerCoral,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          key: const ValueKey('submit_encounter_eval_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primaryPink,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: isSaving
                              ? null
                              : () async {
                                  setModalState(() {
                                    isSaving = true;
                                    errorMsg = null;
                                  });
                                  try {
                                    await controller.submitMyEncounterEvaluation(
                                      request: currentReq,
                                      rating: selectedRating,
                                      whatLikedMost: likedCtrl.text,
                                      likedTags: likedTags.toList(),
                                      howFelt: feltCtrl.text,
                                      feelingTags: feelingTags.toList(),
                                      whatCouldBeBetter: betterCtrl.text,
                                      improvementTags: improvementTags.toList(),
                                      messageToPartner: msgCtrl.text,
                                    );
                                    if (sheetCtx.mounted) {
                                      Navigator.of(sheetCtx).pop();
                                    }
                                    if (context.mounted) {
                                      showToast(
                                        context,
                                        'Avaliação enviada com carinho!',
                                      );
                                    }
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      setModalState(() {
                                        isSaving = false;
                                        errorMsg = friendlyErrorMessage(e);
                                      });
                                    }
                                  }
                                },
                          icon: isSaving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.favorite_rounded),
                          label: Text(
                            isSaving
                                ? 'Enviando avaliação...'
                                : 'Enviar Minha Avaliação',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
              },
            );
          },
        );
      },
    );
    likedCtrl.dispose();
    feltCtrl.dispose();
    betterCtrl.dispose();
    msgCtrl.dispose();
  }

  static Widget _buildSinglePartnerEvaluationCard(BuildContext context, 
    EncounterPartnerEvaluationModel eval, {
    required Color accentColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                eval.authorName,
                style: TextStyle(
                  color: accentColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Row(
                children: List.generate(
                  5,
                  (i) => Icon(
                    i < eval.rating
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: AppColors.warningAmber,
                    size: 17,
                  ),
                ),
              ),
            ],
          ),
          if (eval.likedTags.isNotEmpty || eval.whatLikedMost.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'O que mais gostou: ${[
                ...eval.likedTags,
                if (eval.whatLikedMost.isNotEmpty) eval.whatLikedMost,
              ].join(" • ")}',
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 12,
              ),
            ),
          ],
          if (eval.feelingTags.isNotEmpty || eval.howFelt.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Como se sentiu: ${[
                ...eval.feelingTags,
                if (eval.howFelt.isNotEmpty) eval.howFelt,
              ].join(" • ")}',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12,
              ),
            ),
          ],
          if (eval.improvementTags.isNotEmpty ||
              eval.whatCouldBeBetter.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Pode melhorar: ${[
                ...eval.improvementTags,
                if (eval.whatCouldBeBetter.isNotEmpty) eval.whatCouldBeBetter,
              ].join(" • ")}',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12,
              ),
            ),
          ],
          if (eval.messageToPartner.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.softPinkCardOf(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '💌 "${eval.messageToPartner}"',
                style: const TextStyle(
                  color: AppColors.primaryPink,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
