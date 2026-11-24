import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Card com cantos arredondados e sombra natural leve, adaptado automaticamente
/// aos temas Claro e Escuro (#101B38) do OUR SPACE.
class OurSpaceGlassCard extends StatelessWidget {
  const OurSpaceGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.useGradientBorder = false,
    this.backgroundColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool useGradientBorder;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final resolvedBg = backgroundColor ?? AppColors.surfaceOf(context);
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: resolvedBg,
        borderRadius: BorderRadius.circular(22),
        boxShadow: AppColors.cardShadowOf(context),
        border: Border.all(
          color: useGradientBorder
              ? (isDark
                  ? AppColors.primaryBlue.withValues(alpha: 0.45)
                  : AppColors.primaryPink.withValues(alpha: 0.28))
              : AppColors.borderOf(context),
          width: useGradientBorder ? 1.3 : 1.0,
        ),
      ),
      child: child,
    );
    if (onTap == null) return card;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: card,
    );
  }
}
