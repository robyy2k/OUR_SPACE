import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme_controller.dart';
import 'our_space_logo.dart';

/// Modal polido de Nota de Atualização ("Novidades do OUR SPACE v2.0.0").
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
                            'Versão 2.1.0',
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
                          emoji: '💌',
                          title: 'Pergunta do Dia Sem Repetir por Anos',
                          description:
                              'O banco saltou de 24 para mais de 2.500 perguntas (leves, românticas, profundas e íntimas/picantes para quem ativou a opção). A rotação agora percorre o banco inteiro antes de repetir qualquer pergunta.',
                          accent: AppColors.christmasEmerald,
                        ),
                        const _ReleaseItemRow(
                          emoji: '🛏️',
                          title: 'Bonequinhos Aconchegados na Cama & Sofá',
                          description:
                              'Agora os bonequinhos sentam exatamente sobre o colchão/assento, cada um no seu espaço, sem sobrepor o parceiro e sem travar no caminho!',
                          accent: AppColors.christmasEmerald,
                        ),
                        const _ReleaseItemRow(
                          emoji: '🏡',
                          title: 'Nova Casa 2D em Pixel Art',
                          description:
                              'Casa Top-Down em pixel art nítido com bonequinhos vivos personalizáveis, quadros com fotos reais do casal na parede e animação de entrega ao comprar móveis novos!',
                          accent: AppColors.christmasEmerald,
                        ),
                        _ReleaseItemRow(
                          emoji: '💬',
                          title: '+25 Pontos na Pergunta do Dia & Desafios (máx. 3/dia)',
                          description:
                              'Respondam juntos a Pergunta do Dia (+25 pts) e completem até 3 Desafios Relâmpago por dia (+10 pts cada) para decorar o cantinho.',
                          accent: accentPink,
                        ),
                        _ReleaseItemRow(
                          emoji: '📸',
                          title: 'Foto de Perfil do Casal Sincronizada & Trilha Sonora com Prévia de 30s + IA',
                          description:
                              'Foto dele e dela sincronizadas na Home, Chat e no quadro do cantinho, além de prévia de 30s do Spotify com significado pela OUR AI.',
                          accent: accentBlue,
                        ),
                        _ReleaseItemRow(
                          emoji: '📸',
                          title: 'Foto de Perfil do Casal em Tudo',
                          description:
                              'Foto dele e dela sincronizadas na Home, nos cards de turno, na aba Conta e no Chat.',
                          accent: accentBlue,
                        ),
                        _ReleaseItemRow(
                          emoji: '⚡',
                          title: 'Desafios Relâmpago Equilibrados',
                          description:
                              'Limite de até 3 desafios concluídos por dia (+10 pts cada), +25 pts na Pergunta do Dia e saldo inicial equilibrado em 40 pontos.',
                          accent: accentPink,
                        ),
                        const _ReleaseItemRow(
                          emoji: '🎧',
                          title: 'Trilha Sonora no Spotify com Prévia de 30s & Significado por IA',
                          description:
                              'Ouça um trecho da música direto no app antes de abrir no Spotify e veja a interpretação da OUR AI.',
                          accent: AppColors.christmasGold,
                        ),
                        _ReleaseItemRow(
                          emoji: '✨',
                          title: 'Níveis de Sintonia & Desbloqueios',
                          description:
                              'Molduras de Avatar, Novos Toques Fantasma (SOS Saudade e Beijo Triplo), Selos nas Memórias/Cartinhas e Tema Secreto Aurora Boreal.',
                          accent: accentPink,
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
