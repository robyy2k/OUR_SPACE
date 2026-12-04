import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme_controller.dart';
import 'our_space_logo.dart';

/// Modal polido de Nota de Atualização ("Novidades do OUR SPACE v1.2.0").
Future<void> showReleaseNotesDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogCtx) {
      final textPrimary = AppColors.textPrimaryOf(dialogCtx);
      final accentBlue = AppColors.accentBlueOf(dialogCtx);
      final accentPink = AppColors.accentPinkOf(dialogCtx);

      return Dialog(
        backgroundColor: AppColors.surfaceOf(dialogCtx),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: AppColors.borderOf(dialogCtx)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 640),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const OurSpaceLogo(size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Novidades do OUR SPACE',
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 17.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Versão 1.2.0',
                            style: TextStyle(
                              color: accentPink,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        const _ReleaseItemRow(
                          emoji: '🎵',
                          title: 'Trilha Sonora de Vocês (Spotify)',
                          description:
                              'Fixe a música do momento com dedicatória e abra direto no Spotify com 1 toque.',
                          accent: AppColors.christmasEmerald,
                        ),
                        _ReleaseItemRow(
                          emoji: '💓',
                          title: 'Toque Fantasma ("Pensando em Você")',
                          description:
                              'Envie um toque em 1 toque com vibração dupla de batida de coração no celular do parceiro.',
                          accent: accentPink,
                        ),
                        _ReleaseItemRow(
                          emoji: '⚡',
                          title: 'Desafios Relâmpago (24h)',
                          description:
                              'Missões diárias e secretas para movimentar a rotina do casal e somar pontos de sintonia.',
                          accent: accentBlue,
                        ),
                        _ReleaseItemRow(
                          emoji: '🟢',
                          title: 'Status Rápido de Rotina',
                          description:
                              'Avise em 1 toque se está livre, no trabalho, em deslocamento ou em modo descanso.',
                          accent: AppColors.christmasEmerald,
                        ),
                        _ReleaseItemRow(
                          emoji: '✨',
                          title: 'OUR AI Concierge & Modo Noite Leve',
                          description:
                              'Roteiros prontos dentro do orçamento salvos no Planejamento e apoio quando os dois estiverem cansados.',
                          accent: accentPink,
                        ),
                        _ReleaseItemRow(
                          emoji: '🎁',
                          title: 'Cofre Privado de Presentes',
                          description:
                              'Espaço 100% secreto só seu na aba Conta para anotar tamanhos, gostos e ideias de presente.',
                          accent: accentBlue,
                        ),
                        _ReleaseItemRow(
                          emoji: '🔔',
                          title: 'Notificações Aprimoradas',
                          description:
                              'Alertas nativos de mensagens, toques e lembretes com diagnóstico na aba Conta.',
                          accent: AppColors.christmasGold,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: accentBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () {
                    AppThemeController.instance.markReleaseNotesSeen();
                    Navigator.of(dialogCtx).pop();
                  },
                  child: const Text(
                    'Entendi, vamos lá!',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  AppThemeController.instance.markReleaseNotesSeen();
}

class _ReleaseItemRow extends StatelessWidget {
  const _ReleaseItemRow({
    required this.emoji,
    required this.title,
    required this.description,
    required this.accent,
  });

  final String emoji;
  final String title;
  final String description;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: AppColors.elevatedSurfaceOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(emoji, style: const TextStyle(fontSize: 16)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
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
      ),
    );
  }
}
