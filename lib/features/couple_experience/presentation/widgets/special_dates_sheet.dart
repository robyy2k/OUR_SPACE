import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../data/models/special_date_model.dart';
import '../screens/memories_and_timeline_screen.dart';

/// Cartão modular de Datas Especiais & Marcos para a Home (suporta meia ou largura inteira).
class SpecialDatesHomeCard extends StatelessWidget {
  const SpecialDatesHomeCard({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;
    return ListenableBuilder(
      listenable: exp,
      builder: (context, _) {
        final viewerUid = controller.activeViewer.uid;
        final next = exp.nextUpcomingSpecialDateFor(viewerUid);
        final totalCount = exp.visibleSpecialDatesFor(viewerUid).length;

        return OurSpaceGlassCard(
          key: const ValueKey('home_card_special_dates'),
          padding: const EdgeInsets.all(14),
          onTap: () => showSpecialDatesSheet(
            context: context,
            controller: controller,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.softPinkOf(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.cake_rounded,
                      color: AppColors.primaryPink,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Datas Especiais',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (next == null) ...[
                Text(
                  'Nenhum marco salvo',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Registre aniversários e datas marcantes',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11.5,
                  ),
                ),
              ] else ...[
                Text(
                  next.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  next.countdownLabel(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.primaryPink,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  totalCount == 1
                      ? '1 data registrada'
                      : '$totalCount datas registradas',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Modal completo de gestão de Marcos e Datas Especiais.
Future<void> showSpecialDatesSheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
}) async {
  final exp = controller.coupleExperienceController;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (ctx, scrollController) {
          return ListenableBuilder(
            listenable: exp,
            builder: (ctx, _) {
              final viewerUid = controller.activeViewer.uid;
              final dates = exp.visibleSpecialDatesFor(viewerUid);

              return SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 14, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Marcos & Datas Especiais',
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(ctx),
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Aniversários, primeiro encontro e datas do casal',
                                  style: TextStyle(
                                    color: AppColors.textSecondaryOf(ctx),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.icon(
                            key: const ValueKey('add_special_date_btn'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primaryPink,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            onPressed: () => _showSpecialDateFormDialog(
                              context: ctx,
                              controller: controller,
                            ),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('Novo'),
                          ),
                        ],
                      ),
                    ),
                    Divider(color: AppColors.borderOf(ctx), height: 1),
                    Expanded(
                      child: dates.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.cake_outlined,
                                      size: 40,
                                      color: AppColors.primaryPink
                                          .withValues(alpha: 0.7),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Nenhuma data especial cadastrada',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: AppColors.textPrimaryOf(ctx),
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Adicione aniversários, primeiro encontro ou datas comemorativas para acompanhar a contagem regressiva.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: AppColors.textSecondaryOf(ctx),
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              controller: scrollController,
                              padding: const EdgeInsets.all(16),
                              itemCount: dates.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (ctx, index) {
                                final item = dates[index];
                                final civil = item.civilDate;
                                final isPrivate = item.audit.visibility ==
                                    VisibilityScope.privateScope;

                                return OurSpaceGlassCard(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: isPrivate
                                              ? AppColors.softBlueOf(ctx)
                                              : AppColors.softPinkOf(ctx),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Icon(
                                          _categoryIcon(item.category),
                                          color: isPrivate
                                              ? AppColors.primaryBlue
                                              : AppColors.primaryPink,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: AppColors.textPrimaryOf(
                                                    ctx),
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 2,
                                              children: [
                                                Text(
                                                  item.countdownLabel(),
                                                  style: const TextStyle(
                                                    color:
                                                        AppColors.primaryPink,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                if (civil != null)
                                                  Text(
                                                    '• ${CivilDateUtils.formatBr(civil)}',
                                                    style: TextStyle(
                                                      color: AppColors
                                                          .textSecondaryOf(ctx),
                                                      fontSize: 11.5,
                                                    ),
                                                  ),
                                                if (item.isRecurringYearly)
                                                  Text(
                                                    '• Anual',
                                                    style: TextStyle(
                                                      color: AppColors
                                                          .primaryBlue,
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                if (isPrivate)
                                                  const Text(
                                                    '• Privado',
                                                    style: TextStyle(
                                                      color: AppColors
                                                          .warningAmber,
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            if (item.description.isNotEmpty) ...[
                                              const SizedBox(height: 3),
                                              Text(
                                                item.description,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color:
                                                      AppColors.textSecondaryOf(
                                                          ctx),
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Registrar memória desta data',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => showMemoryFormDialog(
                                          context: ctx,
                                          controller: controller,
                                          fromSpecialDate: item,
                                        ),
                                        icon: const Icon(
                                          Icons.auto_stories_outlined,
                                          size: 18,
                                          color: AppColors.primaryPink,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Editar',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () =>
                                            _showSpecialDateFormDialog(
                                          context: ctx,
                                          controller: controller,
                                          existing: item,
                                        ),
                                        icon: Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                          color: AppColors.textSecondaryOf(ctx),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Excluir',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => exp.deleteSpecialDate(
                                          dateId: item.id,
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
                              },
                            ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
    },
  );
}

IconData _categoryIcon(SpecialDateCategory category) {
  switch (category) {
    case SpecialDateCategory.relationshipStart:
      return Icons.favorite_rounded;
    case SpecialDateCategory.birthday:
      return Icons.cake_rounded;
    case SpecialDateCategory.anniversary:
      return Icons.celebration_rounded;
    case SpecialDateCategory.firstDate:
      return Icons.auto_awesome_rounded;
    case SpecialDateCategory.custom:
      return Icons.event_rounded;
  }
}

Future<void> _showSpecialDateFormDialog({
  required BuildContext context,
  required CoupleWorkspaceController controller,
  SpecialDateModel? existing,
}) async {
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final descCtrl = TextEditingController(text: existing?.description ?? '');
  DateTime selectedDate = existing?.civilDate ?? DateTime.now();
  SpecialDateCategory selectedCategory =
      existing?.category ?? SpecialDateCategory.anniversary;
  bool isRecurringYearly = existing?.isRecurringYearly ?? true;
  VisibilityScope visibility =
      existing?.audit.visibility ?? VisibilityScope.shared;
  bool isSaving = false;
  String? errorMessage;

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(
              existing == null ? 'Nova data especial' : 'Editar data especial',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (errorMessage != null) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.alertCoral.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.alertCoral.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        errorMessage!,
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(ctx),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  TextField(
                    key: const ValueKey('special_date_title_field'),
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Título',
                      hintText: 'Ex.: Aniversário da Ana',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<SpecialDateCategory>(
                    initialValue: selectedCategory,
                    decoration: const InputDecoration(labelText: 'Categoria'),
                    items: SpecialDateCategory.values
                        .map(
                          (cat) => DropdownMenuItem(
                            value: cat,
                            child: Text(cat.label),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedCategory = val);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.calendar_today_rounded,
                      color: AppColors.primaryBlue,
                    ),
                    title: Text(CivilDateUtils.formatBr(selectedDate)),
                    subtitle: const Text('Data do marco'),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: selectedDate,
                        firstDate: DateTime(1950, 1, 1),
                        lastDate: DateTime(2100, 12, 31),
                      );
                      if (picked != null) {
                        setDialogState(() {
                          selectedDate =
                              DateTime(picked.year, picked.month, picked.day);
                        });
                      }
                    },
                  ),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Descrição (opcional)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Repetir todo ano'),
                    value: isRecurringYearly,
                    onChanged: (v) =>
                        setDialogState(() => isRecurringYearly = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Compartilhar com meu par'),
                    subtitle: Text(
                      visibility == VisibilityScope.shared
                          ? 'Visível para os dois'
                          : 'Privado (só você vê)',
                    ),
                    value: visibility == VisibilityScope.shared,
                    onChanged: (v) => setDialogState(
                      () => visibility = v
                          ? VisibilityScope.shared
                          : VisibilityScope.privateScope,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const ValueKey('save_special_date_dialog_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                ),
                onPressed: isSaving
                    ? null
                    : () async {
                        if (titleCtrl.text.trim().isEmpty) return;
                        setDialogState(() {
                          isSaving = true;
                          errorMessage = null;
                        });
                        try {
                          await controller.coupleExperienceController
                              .saveSpecialDate(
                            existingId: existing?.id,
                            title: titleCtrl.text.trim(),
                            date: selectedDate,
                            category: selectedCategory,
                            description: descCtrl.text.trim(),
                            isRecurringYearly: isRecurringYearly,
                            visibility: visibility,
                            actorUid: controller.activeViewer.uid,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } catch (e) {
                          if (ctx.mounted) {
                            setDialogState(() {
                              isSaving = false;
                              errorMessage =
                                  e.toString().replaceFirst('Bad state: ', '');
                            });
                          }
                        }
                      },
                child: isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Salvar'),
              ),
            ],
          );
        },
      );
    },
  );

  titleCtrl.dispose();
  descCtrl.dispose();
}
