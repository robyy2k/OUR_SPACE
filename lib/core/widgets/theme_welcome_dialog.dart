import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme_controller.dart';
import 'our_space_logo.dart';

/// Modal elegante de boas-vindas pós-atualização para escolha da aparência:
/// Preta (AMOLED), Branca (Clara) ou Tematizada (Natal).
Future<void> showThemeWelcomeDialog(BuildContext context) async {
  var selected = AppThemeController.instance.visualTheme;

  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          final isDark = AppColors.isDark(ctx);
          final cardBg = AppColors.surfaceOf(ctx);
          final textPrimary = AppColors.textPrimaryOf(ctx);
          final textSecondary = AppColors.textSecondaryOf(ctx);

          return Dialog(
            backgroundColor: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: AppColors.borderOf(ctx)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const OurSpaceLogo(size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Escolha seu visual',
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Você pode trocar a qualquer momento na Home ou na Conta.',
                                style: TextStyle(
                                  color: textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _ThemeOptionTile(
                      visual: AppVisualTheme.dark,
                      title: 'Preta (AMOLED)',
                      subtitle: 'Preto puro #000000 com azul e rosa vibrantes',
                      bgPreview: AppColors.amoledBlackBackground,
                      accent1: AppColors.primaryBlue,
                      accent2: AppColors.primaryPink,
                      icon: Icons.dark_mode_rounded,
                      selected: selected == AppVisualTheme.dark,
                      isDarkContext: isDark,
                      onTap: () => setState(() => selected = AppVisualTheme.dark),
                    ),
                    const SizedBox(height: 10),
                    _ThemeOptionTile(
                      visual: AppVisualTheme.light,
                      title: 'Branca (Clara)',
                      subtitle: 'Visual editorial suave e luminoso',
                      bgPreview: AppColors.softBlushBackground,
                      accent1: AppColors.primaryPink,
                      accent2: AppColors.primaryBlue,
                      icon: Icons.light_mode_rounded,
                      selected: selected == AppVisualTheme.light,
                      isDarkContext: isDark,
                      onTap: () =>
                          setState(() => selected = AppVisualTheme.light),
                    ),
                    const SizedBox(height: 10),
                    _ThemeOptionTile(
                      visual: AppVisualTheme.christmas,
                      title: 'Tematizada (Natal)',
                      subtitle: 'Pinheiro profundo, neve suave e logo natalina',
                      bgPreview: AppColors.christmasBackground,
                      accent1: AppColors.christmasRed,
                      accent2: AppColors.christmasEmerald,
                      icon: Icons.park_rounded,
                      selected: selected == AppVisualTheme.christmas,
                      isDarkContext: isDark,
                      onTap: () =>
                          setState(() => selected = AppVisualTheme.christmas),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: selected == AppVisualTheme.christmas
                            ? AppColors.christmasRed
                            : AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        AppThemeController.instance.setVisualTheme(
                          selected,
                          markPromptSeen: true,
                        );
                        Navigator.of(dialogCtx).pop();
                      },
                      child: const Text(
                        'Aplicar visual',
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
    },
  );

  AppThemeController.instance.markThemePromptSeen();
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.visual,
    required this.title,
    required this.subtitle,
    required this.bgPreview,
    required this.accent1,
    required this.accent2,
    required this.icon,
    required this.selected,
    required this.isDarkContext,
    required this.onTap,
  });

  final AppVisualTheme visual;
  final String title;
  final String subtitle;
  final Color bgPreview;
  final Color accent1;
  final Color accent2;
  final IconData icon;
  final bool selected;
  final bool isDarkContext;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected
        ? accent1
        : AppColors.borderOf(context);
    return InkWell(
      key: ValueKey('theme_option_${visual.code}'),
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? accent1.withValues(alpha: 0.10)
              : AppColors.elevatedSurfaceOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: borderColor,
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: bgPreview,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent1.withValues(alpha: 0.55)),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(icon, color: accent1, size: 20),
                  Positioned(
                    right: 5,
                    bottom: 5,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: accent2,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? accent1 : AppColors.textSecondaryOf(context),
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}
