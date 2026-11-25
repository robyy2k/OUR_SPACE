import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../data/models/special_date_model.dart';
import '../../data/models/wishlist_model.dart';
import '../screens/wishlist_screen.dart';

/// Cartão elegante do Contador de Dias Juntos na Home.
/// Nunca inventa uma data inicial: solicita que o casal configure quando ausente.
class DaysTogetherCard extends StatelessWidget {
  const DaysTogetherCard({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;
    final isDark = AppColors.isDark(context);

    return ListenableBuilder(
      listenable: exp,
      builder: (context, _) {
        final summary = exp.milestoneSummary();

        if (summary == null) {
          return OurSpaceGlassCard(
            key: const ValueKey('days_together_empty_card'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            useGradientBorder: true,
            onTap: () => showRelationshipStartDateSheet(
              context: context,
              controller: controller,
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.softPinkOf(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.favorite_outline_rounded,
                    color: AppColors.primaryPink,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Quando vocês começaram?',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Defina a data de início do casal',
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
                Tooltip(
                  message: 'Definir data de início',
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.primaryBlue
                          : AppColors.softBlueOf(context),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      Icons.edit_calendar_rounded,
                      size: 17,
                      color: isDark ? Colors.white : AppColors.primaryBlue,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        final dayLabel = summary.daysTogether == 1
            ? '1 dia juntos'
            : '${summary.daysTogether} dias juntos';
        final autoMilestones = exp.upcomingAutomaticMilestones(
          viewerUid: controller.activeViewer.uid,
          partnerUid: controller.companionViewer.uid,
          viewerName: controller.activeViewer.displayName,
          partnerName: controller.companionViewer.displayName,
          now: controller.currentLocalTime,
        );
        final nextCountdown = autoMilestones.isNotEmpty
            ? autoMilestones.first.countdownLabel
            : (summary.daysUntilNextMilestone == 0
                ? 'Hoje: ${summary.nextMilestoneLabel}!'
                : 'Em ${summary.daysUntilNextMilestone} dias: ${summary.nextMilestoneLabel}');
        final giftIdeasCount = exp
            .unreservedPartnerWishlistSuggestions(
              viewerUid: controller.activeViewer.uid,
              partnerUid: controller.companionViewer.uid,
            )
            .length;

        return OurSpaceGlassCard(
          key: const ValueKey('days_together_active_card'),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          useGradientBorder: true,
          onTap: () => showRelationshipStartDateSheet(
            context: context,
            controller: controller,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: AppColors.coupleGradient,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            Text(
                              dayLabel,
                              style: TextStyle(
                                color: AppColors.textPrimaryOf(context),
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Desde ${CivilDateUtils.formatBr(summary.startDate)}',
                              style: TextStyle(
                                color: AppColors.textSecondaryOf(context),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          nextCountdown,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.primaryPink,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('days_together_edit_btn'),
                    tooltip: 'Editar data de início',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showRelationshipStartDateSheet(
                      context: context,
                      controller: controller,
                    ),
                    icon: Icon(
                      Icons.edit_calendar_rounded,
                      size: 19,
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  InkWell(
                    key: const ValueKey('days_together_wishlist_ideas_btn'),
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => showMilestoneWishlistIdeasSheet(
                      context: context,
                      controller: controller,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.badgePinkOf(context),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.primaryPink.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.card_giftcard_rounded,
                            size: 13.5,
                            color: AppColors.primaryPink,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              giftIdeasCount > 0
                                  ? 'Ver ideias da Wishlist ($giftIdeasCount)'
                                  : 'Ver ideias da Wishlist',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.primaryPink,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Modal para configurar ou editar a data de início do relacionamento.
Future<void> showRelationshipStartDateSheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
}) async {
  final exp = controller.coupleExperienceController;
  DateTime? selectedDate =
      CivilDateUtils.parseIso(exp.relationshipStartDateIso);
  bool isSaving = false;
  String? errorMessage;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final preview = selectedDate == null
              ? null
              : RelationshipMilestoneSummary.compute(
                  CivilDateUtils.formatIso(selectedDate!),
                );

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                6,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Início do relacionamento',
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(ctx),
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'A data é salva em formato civil (sem variação de fuso horário) e sincronizada para os dois parceiros.',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(ctx),
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  InkWell(
                    key: const ValueKey('pick_relationship_date_tile'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () async {
                      final now = DateTime.now();
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: selectedDate ??
                            DateTime(now.year, now.month, now.day),
                        firstDate: DateTime(1950, 1, 1),
                        lastDate: DateTime(now.year, now.month, now.day),
                      );
                      if (picked != null) {
                        setModalState(() {
                          selectedDate =
                              DateTime(picked.year, picked.month, picked.day);
                        });
                      }
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.elevatedSurfaceOf(ctx),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.borderOf(ctx)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.calendar_today_rounded,
                            color: AppColors.primaryBlue,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              selectedDate == null
                                  ? 'Toque para escolher a data'
                                  : CivilDateUtils.formatBr(selectedDate!),
                              style: TextStyle(
                                color: AppColors.textPrimaryOf(ctx),
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            'Alterar',
                            style: TextStyle(
                              color: AppColors.primaryBlue,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (preview != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.softPinkOf(ctx),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${preview.daysTogether} dias juntos • Próximo marco: ${preview.nextMilestoneLabel} (em ${preview.daysUntilNextMilestone} dias)',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(ctx),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  if (errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      key: const ValueKey('relationship_date_error_banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.alertCoral.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.alertCoral.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.alertCoral,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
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
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (exp.relationshipStartDateIso != null)
                        TextButton(
                          onPressed: isSaving
                              ? null
                              : () async {
                                  setModalState(() {
                                    isSaving = true;
                                    errorMessage = null;
                                  });
                                  try {
                                    await exp.setRelationshipStartDate(
                                      date: null,
                                      actorUid: controller.activeViewer.uid,
                                    );
                                    if (ctx.mounted) Navigator.of(ctx).pop();
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      setModalState(() {
                                        isSaving = false;
                                        errorMessage = e
                                            .toString()
                                            .replaceFirst('Bad state: ', '');
                                      });
                                    }
                                  }
                                },
                          child: const Text(
                            'Limpar',
                            style: TextStyle(color: AppColors.alertCoral),
                          ),
                        ),
                      const Spacer(),
                      TextButton(
                        onPressed:
                            isSaving ? null : () => Navigator.of(ctx).pop(),
                        child: const Text('Cancelar'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const ValueKey('save_relationship_date_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: (selectedDate == null || isSaving)
                            ? null
                            : () async {
                                setModalState(() {
                                  isSaving = true;
                                  errorMessage = null;
                                });
                                try {
                                  await exp.setRelationshipStartDate(
                                    date: selectedDate,
                                    actorUid: controller.activeViewer.uid,
                                  );
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                } catch (e) {
                                  if (ctx.mounted) {
                                    setModalState(() {
                                      isSaving = false;
                                      errorMessage = e
                                          .toString()
                                          .replaceFirst('Bad state: ', '');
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

/// Modal com os próximos marcos automáticos do casal (múltiplos de 100 dias,
/// aniversário de namoro e aniversários individuais) + sugestões seguras de presente
/// puxadas estritamente dos itens ainda não reservados (`!item.isReserved`) da Wishlist do parceiro.
Future<void> showMilestoneWishlistIdeasSheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
}) async {
  final exp = controller.coupleExperienceController;
  final viewer = controller.activeViewer;
  final partner = controller.companionViewer;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) {
      return ListenableBuilder(
        listenable: exp,
        builder: (ctx, _) {
          final milestones = exp.upcomingAutomaticMilestones(
            viewerUid: viewer.uid,
            partnerUid: partner.uid,
            viewerName: viewer.displayName,
            partnerName: partner.displayName,
            now: controller.currentLocalTime,
          );
          final suggestions = exp.unreservedPartnerWishlistSuggestions(
            viewerUid: viewer.uid,
            partnerUid: partner.uid,
          );

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Próximos Marcos & Ideias da Wishlist',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(ctx),
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Sugestões disponíveis na Wishlist de ${partner.displayName} (itens já reservados ficam ocultos para manter o sigilo).',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(ctx),
                        fontSize: 12,
                      ),
                    ),
                    if (milestones.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      for (final m in milestones.take(3)) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.elevatedSurfaceOf(ctx),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.borderOf(ctx),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.celebration_rounded,
                                color: AppColors.primaryPink,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${m.title} • ${CivilDateUtils.formatBr(m.targetDate)}',
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(ctx),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                m.daysUntil <= 0
                                    ? 'Hoje!'
                                    : 'Em ${m.daysUntil}d',
                                style: const TextStyle(
                                  color: AppColors.primaryPink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 8),
                    if (suggestions.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.elevatedSurfaceOf(ctx),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.borderOf(ctx)),
                        ),
                        child: Text(
                          'Nenhum desejo disponível (não reservado) de ${partner.displayName} no momento.',
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(ctx),
                            fontSize: 12.5,
                          ),
                        ),
                      )
                    else
                      for (final wish in suggestions.take(4)) ...[
                        _WishlistSuggestionTile(wish: wish),
                        const SizedBox(height: 8),
                      ],
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      key: const ValueKey('open_full_wishlist_from_ideas_btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryPink,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                WishlistScreen(controller: controller),
                          ),
                        );
                      },
                      icon: const Icon(Icons.card_giftcard_rounded, size: 17),
                      label: const Text('Abrir Wishlist Completa'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

class _WishlistSuggestionTile extends StatelessWidget {
  const _WishlistSuggestionTile({required this.wish});

  final WishlistItemModel wish;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('milestone_wish_idea_${wish.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.redeem_rounded,
            color: AppColors.primaryBlue,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  wish.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${wish.category.label} • Prioridade ${wish.priority.label}',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          if (wish.estimatedPrice != null)
            Text(
              'R\$ ${wish.estimatedPrice!.toStringAsFixed(2).replaceAll('.', ',')}',
              style: const TextStyle(
                color: AppColors.primaryBlue,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }
}
