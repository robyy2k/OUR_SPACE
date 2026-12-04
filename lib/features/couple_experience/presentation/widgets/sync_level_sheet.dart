import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme_controller.dart';
import '../../data/models/sync_level_model.dart';
import '../screens/sync_levels_screen.dart';

/// Envia Toque Fantasma diretamente (Nível 1) ou abre seletor com
/// SOS Saudade e Beijo Triplo (Nível 2+).
Future<void> triggerPulseTouchAction(
  BuildContext context,
  CoupleWorkspaceController controller,
) async {
  final exp = controller.coupleExperienceController;
  if (!exp.syncLevel.hasAdvancedPulseTouches) {
    await HapticFeedback.heavyImpact();
    await exp.sendPulseTouch(
      fromUid: controller.activeViewer.uid,
      fromName: controller.activeViewer.displayName,
      toUid: controller.companionViewer.uid,
      type: 'heartbeat',
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('💓 Toque enviado: Pensando em você!')),
      );
    }
    return;
  }

  final selectedType = await showModalBottomSheet<String>(
    context: context,
    builder: (sheetCtx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(
            title: Text(
              'Enviar Toque Fantasma',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text('Escolha o padrão de vibração no celular do seu par'),
          ),
          ListTile(
            leading: const Text('💓', style: TextStyle(fontSize: 22)),
            title: const Text('Batida de Coração'),
            subtitle: const Text('Pensando em você agora'),
            onTap: () => Navigator.of(sheetCtx).pop('heartbeat'),
          ),
          ListTile(
            leading: const Text('🆘', style: TextStyle(fontSize: 22)),
            title: const Text('SOS Saudade'),
            subtitle: const Text('Vibração Morse (... --- ...)'),
            onTap: () => Navigator.of(sheetCtx).pop('sos'),
          ),
          ListTile(
            leading: const Text('💋', style: TextStyle(fontSize: 22)),
            title: const Text('Beijo Triplo'),
            subtitle: const Text('3 pulsos suaves seguidos'),
            onTap: () => Navigator.of(sheetCtx).pop('triple_kiss'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );

  if (selectedType == null) return;
  await HapticFeedback.heavyImpact();
  await exp.sendPulseTouch(
    fromUid: controller.activeViewer.uid,
    fromName: controller.activeViewer.displayName,
    toUid: controller.companionViewer.uid,
    type: selectedType,
  );
  if (context.mounted) {
    final msg = switch (selectedType) {
      'sos' => '🆘 SOS Saudade enviado!',
      'triple_kiss' => '💋 Beijo Triplo enviado!',
      _ => '💓 Toque enviado: Pensando em você!',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// Abre o menu completo de Níveis de Sintonia, Árvore Evolutiva e Loja Progressiva.
Future<void> showSyncLevelMapDialog(
  BuildContext context,
  CoupleWorkspaceController controller,
) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SyncLevelsScreen(controller: controller),
    ),
  );
}

/// Modal legado de Mapa de Níveis (mantido para referência direta caso necessário).
Future<void> showSyncLevelMapModalLegacy(
  BuildContext context,
  CoupleWorkspaceController controller,
) async {
  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      return ListenableBuilder(
        listenable: Listenable.merge([
          controller.coupleExperienceController,
          AppThemeController.instance,
        ]),
        builder: (ctx, _) {
          final level = controller.coupleExperienceController.syncLevel;
          final themeCtrl = AppThemeController.instance;
          final accentBlue = AppColors.accentBlueOf(ctx);
          final accentPink = AppColors.accentPinkOf(ctx);

          return Dialog(
            backgroundColor: AppColors.surfaceOf(ctx),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: AppColors.borderOf(ctx)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460, maxHeight: 640),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(level.emoji, style: const TextStyle(fontSize: 26)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Mapa de Níveis & Desbloqueios',
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(ctx),
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Nível ${level.level} — ${level.title} (${level.syncPoints} pts)',
                                style: TextStyle(
                                  color: accentPink,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: level.progressToNextLevel,
                        minHeight: 8,
                        backgroundColor: AppColors.elevatedSurfaceOf(ctx),
                        color: accentBlue,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      level.nextLevelPoints == null
                          ? 'Todos os desbloqueios da versão foram alcançados!'
                          : 'Faltam ${level.pointsToNextLevel} pts para o Nível ${level.level + 1} (+10 pts por Desafio Relâmpago).',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(ctx),
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _LevelRow(
                              levelNumber: 1,
                              emoji: '🌱',
                              title: 'Nível 1 — Faísca (0–49 pts)',
                              detail:
                                  'Visual base, moldura simples e Toque Fantasma Batida de Coração.',
                              unlocked: level.level >= 1,
                            ),
                            _LevelRow(
                              levelNumber: 2,
                              emoji: '✨',
                              title: 'Nível 2 — Conexão (50–99 pts)',
                              detail:
                                  'Molduras luminosas no avatar + Toques Fantasma SOS Saudade e Beijo Triplo.',
                              unlocked: level.hasAvatarFrames,
                            ),
                            if (level.hasAvatarFrames) ...[
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: kAvatarFrameOptions.map((frame) {
                                    final selected =
                                        themeCtrl.avatarFrameId == frame.id;
                                    return ChoiceChip(
                                      label: Text(
                                        frame.label,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      selected: selected,
                                      onSelected: (_) =>
                                          themeCtrl.setAvatarFrameId(frame.id),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                            _LevelRow(
                              levelNumber: 3,
                              emoji: '🏅',
                              title: 'Nível 3 — Cumplicidade (100–199 pts)',
                              detail:
                                  'Selos exclusivos (Nosso Momento, 100% Sintonia, Inseparáveis, Amor em Alta, Memória de Ouro) nas Memórias e Cartinhas.',
                              unlocked: level.hasStamps,
                            ),
                            _LevelRow(
                              levelNumber: 4,
                              emoji: '🌌',
                              title: 'Nível 4 — Sintonia Máxima (200+ pts)',
                              detail:
                                  'Tema Visual Secreto Aurora Boreal (#050B14 + Verde Aurora & Violeta Cósmico).',
                              unlocked: level.hasAuroraTheme,
                            ),
                            if (level.hasAuroraTheme)
                              OutlinedButton.icon(
                                onPressed: () => themeCtrl.setVisualTheme(
                                  AppVisualTheme.aurora,
                                  markPromptSeen: true,
                                ),
                                icon: const Icon(Icons.auto_awesome_rounded,
                                    size: 16),
                                label: Text(
                                  themeCtrl.isAurora
                                      ? 'Tema Aurora Boreal ativo'
                                      : 'Ativar Tema Aurora Boreal',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                      child: const Text('Fechar'),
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

class _LevelRow extends StatelessWidget {
  const _LevelRow({
    required this.levelNumber,
    required this.emoji,
    required this.title,
    required this.detail,
    required this.unlocked,
  });

  final int levelNumber;
  final String emoji;
  final String title;
  final String detail;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: unlocked
              ? AppColors.accentBlueOf(context).withValues(alpha: 0.45)
              : AppColors.borderOf(context),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(
                      unlocked
                          ? Icons.lock_open_rounded
                          : Icons.lock_outline_rounded,
                      size: 15,
                      color: unlocked
                          ? AppColors.accentBlueOf(context)
                          : AppColors.textSecondaryOf(context),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
