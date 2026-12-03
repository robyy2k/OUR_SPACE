import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utils/platform_runtime.dart';

/// Camada decorativa leve (~24 flocos de neve suaves) exibida apenas
/// quando o tema Natalino está ativo e fora de `flutter_test`.
class ChristmasSnowfallOverlay extends StatefulWidget {
  const ChristmasSnowfallOverlay({super.key});

  @override
  State<ChristmasSnowfallOverlay> createState() =>
      _ChristmasSnowfallOverlayState();
}

class _ChristmasSnowfallOverlayState extends State<ChristmasSnowfallOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_Snowflake> _flakes;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(20261225);
    _flakes = List.generate(24, (i) {
      return _Snowflake(
        xFraction: rng.nextDouble(),
        yOffset: rng.nextDouble(),
        radius: 1.4 + rng.nextDouble() * 2.2,
        speed: 0.45 + rng.nextDouble() * 0.55,
        drift: (rng.nextDouble() - 0.5) * 18,
        alpha: 0.16 + rng.nextDouble() * 0.28,
        isGold: i % 6 == 0,
      );
    });
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    );
    if (!isRunningInFlutterTest) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (isRunningInFlutterTest) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return CustomPaint(
              painter: _SnowfallPainter(
                progress: _controller.value,
                flakes: _flakes,
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }
}

class _Snowflake {
  const _Snowflake({
    required this.xFraction,
    required this.yOffset,
    required this.radius,
    required this.speed,
    required this.drift,
    required this.alpha,
    required this.isGold,
  });

  final double xFraction;
  final double yOffset;
  final double radius;
  final double speed;
  final double drift;
  final double alpha;
  final bool isGold;
}

class _SnowfallPainter extends CustomPainter {
  const _SnowfallPainter({
    required this.progress,
    required this.flakes,
  });

  final double progress;
  final List<_Snowflake> flakes;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..style = PaintingStyle.fill;

    for (final f in flakes) {
      final yNorm = (f.yOffset + progress * f.speed) % 1.0;
      final x = (f.xFraction * size.width) +
          math.sin(progress * math.pi * 2 + f.yOffset * 6) * f.drift;
      final y = yNorm * size.height;

      paint.color = (f.isGold ? AppColors.christmasGold : Colors.white)
          .withValues(alpha: f.alpha);
      canvas.drawCircle(Offset(x, y), f.radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowfallPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
