import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../features/planning/data/services/encounter_theme_service.dart';
import '../theme/app_colors.dart';

/// Ornamento floral discreto para o topo direito das telas, inspirado na
/// estética editorial de `womanglog-app.jpg` (feito via CustomPainter vetorial
/// para consumo zero de RAM com imagens).
class TopRightFloralHeader extends StatelessWidget {
  const TopRightFloralHeader({
    super.key,
    this.width = 160,
    this.height = 68,
  });

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _TopRightFloralPainter(),
        ),
      ),
    );
  }
}

class _TopRightFloralPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Desenha três pequenas flores estilizadas com pétalas suaves em tons de rosa, coral e azul suave
    _drawFlowerCluster(
      canvas,
      center: Offset(size.width * 0.28, size.height * 0.35),
      radius: 22,
      petalColor: const Color(0xFFF58298).withValues(alpha: 0.42),
      centerColor: AppColors.primaryPink.withValues(alpha: 0.65),
    );

    _drawFlowerCluster(
      canvas,
      center: Offset(size.width * 0.58, size.height * 0.28),
      radius: 25,
      petalColor: AppColors.primaryPink.withValues(alpha: 0.35),
      centerColor: const Color(0xFFD84B8A).withValues(alpha: 0.65),
    );

    _drawFlowerCluster(
      canvas,
      center: Offset(size.width * 0.86, size.height * 0.42),
      radius: 24,
      petalColor: AppColors.primaryBlue.withValues(alpha: 0.25),
      centerColor: AppColors.primaryPink.withValues(alpha: 0.55),
    );
  }

  void _drawFlowerCluster(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color petalColor,
    required Color centerColor,
  }) {
    final petalPaint = Paint()
      ..color = petalColor
      ..style = PaintingStyle.fill;

    const int petalCount = 6;
    for (int i = 0; i < petalCount; i++) {
      final angle = (i * 2 * math.pi) / petalCount;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(angle);

      final rect = Rect.fromCenter(
        center: Offset(0, -radius * 0.52),
        width: radius * 0.58,
        height: radius * 0.95,
      );
      canvas.drawOval(rect, petalPaint);
      canvas.restore();
    }

    // Pistilos delicados no centro
    final centerPaint = Paint()
      ..color = centerColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.18, centerPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Medalhão circular central com pétalas florais suaves ao fundo e suporte
/// à tematização dinâmica pastel de acordo com o próximo encontro.
class FloralHeroMedallion extends StatelessWidget {
  const FloralHeroMedallion({
    super.key,
    required this.child,
    this.size = 216,
    this.themeSpec,
    this.showThemeMotif = true,
  });

  final Widget child;
  final double size;
  final EncounterThemeSpec? themeSpec;
  final bool showThemeMotif;

  @override
  Widget build(BuildContext context) {
    final spec = themeSpec ?? EncounterThemeSpec.defaultRomantic;
    final bool useCustomColors = showThemeMotif && !spec.isDefaultTheme;
    final bool isDark = AppColors.isDark(context);
    final gradientColors = useCustomColors
        ? spec.backgroundGradientOf(isDark)
        : (isDark
            ? const [AppColors.darkCardSurface, AppColors.darkElevatedSurface]
            : const [AppColors.pureWhite, AppColors.pureWhite]);
    final borderColor = useCustomColors
        ? spec.ringColorOf(isDark).withValues(alpha: isDark ? 0.65 : 0.85)
        : (isDark
            ? AppColors.primaryPink.withValues(alpha: 0.45)
            : AppColors.pastelPink);

    return SizedBox(
      width: size + 48,
      height: size + 24,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Pétalas botânicas discretas harmonizadas ao tema atual
          CustomPaint(
            size: Size(size + 48, size + 24),
            painter: _MedallionPetalsPainter(
              primaryPetalColor: useCustomColors
                  ? spec.petalPrimaryColor
                  : const Color(0xFFF37A96),
              secondaryPetalColor: useCustomColors
                  ? spec.petalSecondaryColor
                  : AppColors.primaryBlue,
              softPinkFallback: AppColors.primaryPink,
            ),
          ),
          // Círculo elevado com transição suave de gradiente e borda temática
          AnimatedContainer(
            duration: const Duration(milliseconds: 360),
            curve: Curves.easeOutCubic,
            width: size,
            height: size,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradientColors,
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: (useCustomColors
                          ? spec.ringColor
                          : AppColors.primaryPink)
                      .withValues(alpha: 0.14),
                  blurRadius: 24,
                  spreadRadius: 1,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: isDark
                      ? const Color(0x66000000)
                      : const Color(0x0D493B50),
                  blurRadius: 12,
                  offset: Offset(0, 3),
                ),
              ],
              border: Border.all(
                color: borderColor,
                width: 2.5,
              ),
            ),
            child: ClipOval(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (useCustomColors)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _EncounterThemeMotifPainter(
                            themeType: spec.type,
                            accentColor: spec.motifColor,
                            secondaryColor: spec.petalSecondaryColor,
                            isDark: isDark,
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: child,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EncounterThemeMotifPainter extends CustomPainter {
  const _EncounterThemeMotifPainter({
    required this.themeType,
    required this.accentColor,
    required this.secondaryColor,
    this.isDark = false,
  });

  final EncounterThemeType themeType;
  final Color accentColor;
  final Color secondaryColor;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokePaint = Paint()
      ..color = accentColor.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    switch (themeType) {
      case EncounterThemeType.beach:
        // Sol discreto no canto superior direito e ondas suaves na base
        canvas.drawCircle(
          Offset(w * 0.78, h * 0.22),
          w * 0.08,
          Paint()..color = secondaryColor.withValues(alpha: 0.28),
        );
        final sandPaint = Paint()
          ..color = const Color(0xFFF3D59B).withValues(alpha: 0.28)
          ..style = PaintingStyle.fill;
        final sandPath = Path()
          ..moveTo(0, h * 0.86)
          ..quadraticBezierTo(w * 0.5, h * 0.78, w, h * 0.86)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
        canvas.drawPath(sandPath, sandPaint);

        final wavePath = Path()
          ..moveTo(w * 0.08, h * 0.80)
          ..quadraticBezierTo(w * 0.30, h * 0.75, w * 0.52, h * 0.80)
          ..quadraticBezierTo(w * 0.75, h * 0.85, w * 0.94, h * 0.79);
        canvas.drawPath(wavePath, strokePaint..strokeWidth = 2.4);
        break;

      case EncounterThemeType.romanticDinner:
        // Brilho quente suave de velas e aura dourada inferior
        canvas.drawCircle(
          Offset(w * 0.5, h * 0.82),
          w * 0.22,
          Paint()..color = secondaryColor.withValues(alpha: 0.16),
        );
        canvas.drawCircle(
          Offset(w * 0.24, h * 0.26),
          3.5,
          Paint()..color = secondaryColor.withValues(alpha: 0.32),
        );
        canvas.drawCircle(
          Offset(w * 0.78, h * 0.28),
          4.0,
          Paint()..color = accentColor.withValues(alpha: 0.22),
        );
        break;

      case EncounterThemeType.atHome:
        // Lua crescente discreta e nuvens acolhedoras
        final moonPaint = Paint()
          ..color = secondaryColor.withValues(alpha: 0.22)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(Offset(w * 0.78, h * 0.24), w * 0.075, moonPaint);
        canvas.drawCircle(
          Offset(w * 0.81, h * 0.22),
          w * 0.062,
          Paint()
            ..color = isDark
                ? AppColors.darkElevatedSurface
                : const Color(0xFFF6F5FE),
        );
        final cloudPaint = Paint()
          ..color = accentColor.withValues(alpha: 0.11)
          ..style = PaintingStyle.fill;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(w * 0.32, h * 0.85),
            width: w * 0.38,
            height: h * 0.12,
          ),
          cloudPaint,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(w * 0.64, h * 0.87),
            width: w * 0.32,
            height: h * 0.10,
          ),
          cloudPaint,
        );
        break;

      case EncounterThemeType.cinema:
        // Feixe sutil de projeção e estrelinhas
        final conePath = Path()
          ..moveTo(w * 0.5, h * 0.06)
          ..lineTo(w * 0.18, h * 0.44)
          ..lineTo(w * 0.82, h * 0.44)
          ..close();
        canvas.drawPath(
          conePath,
          Paint()..color = secondaryColor.withValues(alpha: 0.12),
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(w * 0.5, h * 0.5), radius: w * 0.43),
          0.35,
          2.44,
          false,
          strokePaint,
        );
        break;

      case EncounterThemeType.travel:
        // Trilha curva de viagem no topo
        final arcPath = Path()
          ..moveTo(w * 0.18, h * 0.79)
          ..quadraticBezierTo(w * 0.50, h * 0.90, w * 0.82, h * 0.79);
        canvas.drawPath(arcPath, strokePaint);
        canvas.drawCircle(
          Offset(w * 0.76, h * 0.23),
          w * 0.07,
          Paint()..color = secondaryColor.withValues(alpha: 0.18),
        );
        break;

      case EncounterThemeType.cafe:
        // Vapor suave de café no alto e pires sutil na base
        for (final dx in [0.40, 0.50, 0.60]) {
          final steam = Path()
            ..moveTo(w * dx, h * 0.17)
            ..quadraticBezierTo(
              w * (dx + 0.03),
              h * 0.12,
              w * (dx - 0.01),
              h * 0.08,
            );
          canvas.drawPath(steam, strokePaint);
        }
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(w * 0.5, h * 0.84),
            width: w * 0.48,
            height: h * 0.09,
          ),
          0,
          math.pi,
          false,
          strokePaint,
        );
        break;

      case EncounterThemeType.park:
        // Colina botânica suave e luz solar leve
        final hillPath = Path()
          ..moveTo(0, h * 0.85)
          ..quadraticBezierTo(w * 0.45, h * 0.75, w, h * 0.85)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
        canvas.drawPath(
          hillPath,
          Paint()..color = accentColor.withValues(alpha: 0.13),
        );
        canvas.drawCircle(
          Offset(w * 0.79, h * 0.21),
          w * 0.065,
          Paint()..color = secondaryColor.withValues(alpha: 0.24),
        );
        break;

      case EncounterThemeType.shopping:
      case EncounterThemeType.outing:
        // Pétalas delicadas e brilhos discretos nas bordas
        canvas.drawCircle(
          Offset(w * 0.22, h * 0.24),
          5,
          Paint()..color = accentColor.withValues(alpha: 0.20),
        );
        canvas.drawCircle(
          Offset(w * 0.79, h * 0.25),
          4.5,
          Paint()..color = secondaryColor.withValues(alpha: 0.24),
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(w * 0.5, h * 0.5), radius: w * 0.42),
          0.4,
          2.35,
          false,
          strokePaint,
        );
        break;

      case EncounterThemeType.defaultRomantic:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _EncounterThemeMotifPainter oldDelegate) {
    return oldDelegate.themeType != themeType ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.secondaryColor != secondaryColor ||
        oldDelegate.isDark != isDark;
  }
}

class _MedallionPetalsPainter extends CustomPainter {
  const _MedallionPetalsPainter({
    required this.primaryPetalColor,
    required this.secondaryPetalColor,
    required this.softPinkFallback,
  });

  final Color primaryPetalColor;
  final Color secondaryPetalColor;
  final Color softPinkFallback;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = size.height * 0.42;

    // Pétalas à esquerda harmonizadas com o tema
    _drawSidePetal(
      canvas,
      origin: center.translate(-baseRadius * 0.78, -baseRadius * 0.25),
      angle: -0.7,
      width: 34,
      height: 64,
      color: primaryPetalColor.withValues(alpha: 0.44),
    );
    _drawSidePetal(
      canvas,
      origin: center.translate(-baseRadius * 0.85, baseRadius * 0.18),
      angle: -1.2,
      width: 30,
      height: 58,
      color: primaryPetalColor.withValues(alpha: 0.34),
    );
    _drawSidePetal(
      canvas,
      origin: center.translate(-baseRadius * 0.65, baseRadius * 0.52),
      angle: -1.8,
      width: 26,
      height: 48,
      color: secondaryPetalColor.withValues(alpha: 0.28),
    );

    // Pétalas à direita harmonizadas com o tema
    _drawSidePetal(
      canvas,
      origin: center.translate(baseRadius * 0.78, -baseRadius * 0.22),
      angle: 0.7,
      width: 34,
      height: 62,
      color: primaryPetalColor.withValues(alpha: 0.40),
    );
    _drawSidePetal(
      canvas,
      origin: center.translate(baseRadius * 0.84, baseRadius * 0.22),
      angle: 1.3,
      width: 32,
      height: 58,
      color: softPinkFallback.withValues(alpha: 0.34),
    );
    _drawSidePetal(
      canvas,
      origin: center.translate(baseRadius * 0.62, -baseRadius * 0.58),
      angle: 0.35,
      width: 26,
      height: 48,
      color: secondaryPetalColor.withValues(alpha: 0.30),
    );
  }

  void _drawSidePetal(
    Canvas canvas, {
    required Offset origin,
    required double angle,
    required double width,
    required double height,
    required Color color,
  }) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.rotate(angle);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: width, height: height),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MedallionPetalsPainter oldDelegate) {
    return oldDelegate.primaryPetalColor != primaryPetalColor ||
        oldDelegate.secondaryPetalColor != secondaryPetalColor ||
        oldDelegate.softPinkFallback != softPinkFallback;
  }
}

/// Indicador circular / gráfico de rosca suave (Donut/Ring Chart) inspirado
/// nos gráficos de tendências e ciclos da referência.
class SoftCircularRingIndicator extends StatelessWidget {
  const SoftCircularRingIndicator({
    super.key,
    required this.progress,
    this.size = 64,
    this.strokeWidth = 7.5,
    this.activeColor = AppColors.primaryPink,
    this.trackColor,
    this.centerChild,
  });

  final double progress;
  final double size;
  final double strokeWidth;
  final Color activeColor;
  final Color? trackColor;
  final Widget? centerChild;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _RingPainter(
              progress: progress.clamp(0.0, 1.0),
              strokeWidth: strokeWidth,
              activeColor: activeColor,
              trackColor: trackColor ?? AppColors.softPinkOf(context),
            ),
          ),
          ?centerChild,
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.strokeWidth,
    required this.activeColor,
    required this.trackColor,
  });

  final double progress;
  final double strokeWidth;
  final Color activeColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor;
  }
}

/// Gráfico de rosca multissegmentos (estilo "Tendencias" da referência) para Finanças.
class SoftMultiSegmentDonut extends StatelessWidget {
  const SoftMultiSegmentDonut({
    super.key,
    required this.segments,
    this.size = 112,
    this.strokeWidth = 18,
    this.centerLabel,
  });

  final List<DonutSegmentData> segments;
  final double size;
  final double strokeWidth;
  final String? centerLabel;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _MultiDonutPainter(
              segments: segments,
              strokeWidth: strokeWidth,
            ),
          ),
          if (centerLabel != null)
            Text(
              centerLabel!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }
}

class DonutSegmentData {
  const DonutSegmentData({
    required this.label,
    required this.fraction,
    required this.color,
    required this.percentageText,
  });

  final String label;
  final double fraction;
  final Color color;
  final String percentageText;
}

class _MultiDonutPainter extends CustomPainter {
  _MultiDonutPainter({
    required this.segments,
    required this.strokeWidth,
  });

  final List<DonutSegmentData> segments;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    double startAngle = -math.pi / 2;
    for (final seg in segments) {
      final sweep = (seg.fraction.clamp(0.0, 1.0)) * 2 * math.pi;
      if (sweep <= 0) continue;
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawArc(rect, startAngle, sweep, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _MultiDonutPainter oldDelegate) => false;
}
