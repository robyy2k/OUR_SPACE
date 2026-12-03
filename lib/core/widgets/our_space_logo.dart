import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Logotipo vetorial exclusivo do OUR SPACE:
/// Duas órbitas entrelaçadas em Azul (#397BFA) e Rosa (#F078B5) formando
/// um espaço compartilhado com brilho central.
/// No modo Natalino, exibe gorro de Papai Noel estilizado e brilho dourado.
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
    final isChristmas = AppColors.isChristmas(context);
    final mark = CustomPaint(
      size: Size.square(showBadge ? size * 0.68 : size),
      painter: _OurSpaceLogoPainter(
        isDark: isDark,
        isChristmas: isChristmas,
      ),
    );

    final badgeContent = showBadge
        ? Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: isChristmas
                  ? AppColors.christmasElevatedSurface
                  : (isDark
                      ? AppColors.darkElevatedSurface
                      : AppColors.darkCardSurface),
              borderRadius: BorderRadius.circular(size * 0.34),
              border: Border.all(
                color: isChristmas
                    ? AppColors.christmasGold.withValues(alpha: 0.55)
                    : (isDark
                        ? AppColors.primaryBlue.withValues(alpha: 0.35)
                        : AppColors.primaryPink.withValues(alpha: 0.25)),
                width: 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: (isChristmas
                          ? AppColors.christmasGold
                          : AppColors.primaryBlue)
                      .withValues(alpha: isDark ? 0.24 : 0.16),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(child: mark),
          )
        : SizedBox.square(dimension: size, child: Center(child: mark));

    if (!isChristmas) {
      return badgeContent;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        badgeContent,
        Positioned(
          top: -size * 0.18,
          right: -size * 0.14,
          child: CustomPaint(
            size: Size(size * 0.44, size * 0.40),
            painter: const _SantaHatPainter(),
          ),
        ),
      ],
    );
  }
}

class _OurSpaceLogoPainter extends CustomPainter {
  const _OurSpaceLogoPainter({
    required this.isDark,
    required this.isChristmas,
  });

  final bool isDark;
  final bool isChristmas;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.shortestSide * 0.30;
    final strokeWidth = math.max(2.2, size.shortestSide * 0.105);

    // Órbita esquerda — Azul OUR SPACE (ou Esmeralda no Natal)
    final bluePaint = Paint()
      ..color = isChristmas ? AppColors.christmasEmerald : AppColors.primaryBlue
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    // Órbita direita — Rosa OUR SPACE (ou Vermelho no Natal)
    final pinkPaint = Paint()
      ..color = isChristmas ? AppColors.christmasRed : AppColors.primaryPink
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final leftCenter = Offset(cx - r * 0.44, cy);
    final rightCenter = Offset(cx + r * 0.44, cy);

    canvas.drawCircle(leftCenter, r, bluePaint);
    canvas.drawCircle(rightCenter, r, pinkPaint);

    // Arco superior sobrepondo o direito para criar efeito de entrelaçamento
    canvas.drawArc(
      Rect.fromCircle(center: leftCenter, radius: r),
      -math.pi * 0.35,
      math.pi * 0.55,
      false,
      bluePaint,
    );

    // Estrela/centelha central representando o espaço compartilhado
    final sparkPaint = Paint()
      ..color = isChristmas ? AppColors.christmasGold : Colors.white
      ..style = PaintingStyle.fill;
    final sparkR = size.shortestSide * (isChristmas ? 0.135 : 0.115);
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
      oldDelegate.isDark != isDark || oldDelegate.isChristmas != isChristmas;
}

class _SantaHatPainter extends CustomPainter {
  const _SantaHatPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final hatPath = Path()
      ..moveTo(w * 0.12, h * 0.72)
      ..quadraticBezierTo(w * 0.48, h * 0.05, w * 0.88, h * 0.28)
      ..quadraticBezierTo(w * 0.72, h * 0.48, w * 0.78, h * 0.76)
      ..close();

    canvas.drawPath(
      hatPath,
      Paint()
        ..color = AppColors.christmasRed
        ..style = PaintingStyle.fill,
    );

    // Barra branca do gorro
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.06, h * 0.66, w * 0.76, h * 0.24),
        Radius.circular(h * 0.12),
      ),
      Paint()..color = Colors.white,
    );

    // Pompom na ponta
    canvas.drawCircle(
      Offset(w * 0.88, h * 0.30),
      w * 0.14,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
