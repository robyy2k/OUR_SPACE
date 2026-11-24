import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Logotipo vetorial exclusivo do OUR SPACE:
/// Duas órbitas entrelaçadas em Azul (#397BFA) e Rosa (#F078B5) formando
/// um espaço compartilhado com brilho central.
class OurSpaceLogo extends StatelessWidget {
  const OurSpaceLogo({
    super.key,
    this.size = 40,
    this.showBadge = true,
  });

  final double size;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final mark = CustomPaint(
      size: Size.square(showBadge ? size * 0.68 : size),
      painter: _OurSpaceLogoPainter(isDark: isDark),
    );

    if (!showBadge) {
      return SizedBox.square(dimension: size, child: Center(child: mark));
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkElevatedSurface : AppColors.darkNavyBackground,
        borderRadius: BorderRadius.circular(size * 0.34),
        border: Border.all(
          color: isDark
              ? AppColors.primaryBlue.withValues(alpha: 0.35)
              : AppColors.primaryPink.withValues(alpha: 0.25),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withValues(alpha: isDark ? 0.24 : 0.16),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Center(child: mark),
    );
  }
}

class _OurSpaceLogoPainter extends CustomPainter {
  const _OurSpaceLogoPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.shortestSide * 0.30;
    final strokeWidth = math.max(2.2, size.shortestSide * 0.105);

    // Órbita esquerda — Azul OUR SPACE (#397BFA)
    final bluePaint = Paint()
      ..color = AppColors.primaryBlue
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    // Órbita direita — Rosa OUR SPACE (#F078B5)
    final pinkPaint = Paint()
      ..color = AppColors.primaryPink
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final leftCenter = Offset(cx - r * 0.44, cy);
    final rightCenter = Offset(cx + r * 0.44, cy);

    canvas.drawCircle(leftCenter, r, bluePaint);
    canvas.drawCircle(rightCenter, r, pinkPaint);

    // Arco superior azul sobrepondo o rosa para criar efeito de entrelaçamento
    canvas.drawArc(
      Rect.fromCircle(center: leftCenter, radius: r),
      -math.pi * 0.35,
      math.pi * 0.55,
      false,
      bluePaint,
    );

    // Estrela/centelha central representando o espaço compartilhado
    final sparkPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final sparkR = size.shortestSide * 0.115;
    final sparkPath = Path()
      ..moveTo(cx, cy - sparkR)
      ..quadraticBezierTo(cx, cy, cx + sparkR, cy)
      ..quadraticBezierTo(cx, cy, cx, cy + sparkR)
      ..quadraticBezierTo(cx, cy, cx - sparkR, cy)
      ..quadraticBezierTo(cx, cy, cx, cy - sparkR)
      ..close();

    canvas.drawPath(sparkPath, sparkPaint);
  }

  @override
  bool shouldRepaint(covariant _OurSpaceLogoPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
