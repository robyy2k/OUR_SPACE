import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Moldura natalina sutil para balões/cards da Home (Saldo do Casal,
/// Próximo Encontro, Medalhão), ativa somente em `AppVisualTheme.christmas`.
class ChristmasBallonAccent extends StatelessWidget {
  const ChristmasBallonAccent({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.topLeftEmoji = '🎄',
    this.topRightEmoji = '✨',
    this.showBorder = true,
  });

  final Widget child;
  final double borderRadius;
  final String topLeftEmoji;
  final String topRightEmoji;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    if (!AppColors.isChristmas(context)) return child;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: showBorder
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(borderRadius),
                  border: Border.all(
                    color: AppColors.christmasGold.withValues(alpha: 0.42),
                    width: 1.15,
                  ),
                )
              : null,
          child: child,
        ),
        Positioned(
          top: -6,
          left: 10,
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.85,
              child: Text(
                topLeftEmoji,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ),
        Positioned(
          top: -6,
          right: 10,
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.82,
              child: Text(
                topRightEmoji,
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Adorno natalino discreto nos cantos dos botões principais quando o tema
/// Natalino está ativo, sem interferir nos cliques nem poluir a leitura.
class ChristmasButtonAccent extends StatelessWidget {
  const ChristmasButtonAccent({
    super.key,
    required this.child,
    this.cornerEmoji = '❄️',
  });

  final Widget child;
  final String cornerEmoji;

  @override
  Widget build(BuildContext context) {
    if (!AppColors.isChristmas(context)) return child;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -4,
          right: -3,
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.85,
              child: Text(
                cornerEmoji,
                style: const TextStyle(fontSize: 10),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -2,
          left: -2,
          child: IgnorePointer(
            child: Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.christmasGold.withValues(alpha: 0.85),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
