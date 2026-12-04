import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/christmas_accents.dart';
import 'sync_level_sheet.dart';

/// Card interativo de Desafios Relâmpago (24h) do casal.
class FlashChallengeCard extends StatelessWidget {
  const FlashChallengeCard({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller.coupleExperienceController,
      builder: (context, _) {
        final exp = controller.coupleExperienceController;
        final now = DateTime.now();
        final active = exp.flashChallenges
            .where((c) => !c.isCompleted && !c.isExpiredAt(now))
            .toList();
        final current = active.isNotEmpty ? active.first : null;
        final level = exp.syncLevel;

        return Container(
          key: const ValueKey('flash_challenge_card'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.borderOf(context)),
            boxShadow: AppColors.cardShadowOf(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.bolt_rounded,
                    size: 18,
                    color: AppColors.accentPinkOf(context),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Desafio Relâmpago (24h)',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  InkWell(
                    key: const ValueKey('flash_sync_level_badge'),
                    borderRadius: BorderRadius.circular(99),
                    onTap: () => showSyncLevelMapDialog(context, controller),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.badgeBlueOf(context),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${level.emoji} Nv.${level.level} • ${level.syncPoints} pts',
                        style: TextStyle(
                          color: AppColors.accentBlueOf(context),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => showSyncLevelMapDialog(context, controller),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: level.progressToNextLevel,
                        minHeight: 5,
                        backgroundColor: AppColors.elevatedSurfaceOf(context),
                        color: AppColors.accentBlueOf(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${level.title} • Toque para ver o Mapa de Níveis',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (current == null)
                Text(
                  'Nenhum desafio ativo no momento. Sorteie ou crie uma missão rápida de 24h!',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12,
                  ),
                )
              else ...[
                Text(
                  current.title,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Restam ${current.remainingAt(now).inHours}h ${current.remainingAt(now).inMinutes % 60}min',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (current != null)
                    ChristmasButtonAccent(
                      cornerEmoji: '✨',
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('complete_flash_challenge_btn'),
                        onPressed: () async {
                          await exp.completeFlashChallenge(
                            challengeId: current.id,
                            actorUid: controller.activeViewer.uid,
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content:
                                    Text('Desafio concluído! +10 pts de sintonia ✨'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.check_circle_outline_rounded,
                            size: 16),
                        label: const Text('Concluir Desafio'),
                      ),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('draw_flash_challenge_btn'),
                    onPressed: () => exp.createFlashChallenge(
                      actorUid: controller.activeViewer.uid,
                    ),
                    icon: const Icon(Icons.casino_outlined, size: 16),
                    label: Text(
                      current == null ? 'Sortear Missão' : 'Nova Missão',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _showCustomChallengeDialog(
                      context,
                      exp,
                      controller.activeViewer.uid,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('Personalizar'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showCustomChallengeDialog(
    BuildContext context,
    dynamic exp,
    String actorUid,
  ) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Criar Desafio Relâmpago'),
        content: TextField(
          controller: ctrl,
          maxLength: 140,
          decoration: const InputDecoration(
            labelText: 'Missão de 24h para o casal',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Lançar'),
          ),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await exp.createFlashChallenge(
        actorUid: actorUid,
        customTitle: ctrl.text.trim(),
      );
    }
  }
}
