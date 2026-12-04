import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Palco interativo da Árvore do Casal Evolutiva (4 estágios + 35 itens).
class CoupleTreeCanvas extends StatefulWidget {
  const CoupleTreeCanvas({
    super.key,
    required this.level,
    required this.equippedItemIds,
    required this.coupleInitials,
  });

  final int level;
  final List<String> equippedItemIds;
  final String coupleInitials;

  @override
  State<CoupleTreeCanvas> createState() => _CoupleTreeCanvasState();
}

class _CoupleTreeCanvasState extends State<CoupleTreeCanvas>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  bool _has(String id) => widget.equippedItemIds.contains(id);

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final isChristmas = AppColors.isChristmas(context);

    final skyTop = _has('scenery_starry_sky')
        ? const Color(0xFF060B1A)
        : (_has('scenery_beach_sunset')
            ? const Color(0xFFFB7185)
            : (isChristmas
                ? const Color(0xFF0A1D17)
                : (isDark
                    ? const Color(0xFF0B1324)
                    : const Color(0xFFE7F0FF))));
    final skyBottom = _has('scenery_starry_sky')
        ? const Color(0xFF132242)
        : (_has('scenery_beach_sunset')
            ? const Color(0xFFFDE047)
            : (isChristmas
                ? const Color(0xFF143127)
                : (isDark
                    ? const Color(0xFF131D33)
                    : const Color(0xFFFFF5FA))));

    return Container(
      key: const ValueKey('couple_tree_stage'),
      height: 250,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.borderOf(context)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [skyTop, skyBottom],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          return CustomPaint(
            painter: _CoupleTreePainter(
              level: widget.level,
              equipped: widget.equippedItemIds.toSet(),
              t: _anim.value,
              coupleInitials: widget.coupleInitials,
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _CoupleTreePainter extends CustomPainter {
  _CoupleTreePainter({
    required this.level,
    required this.equipped,
    required this.t,
    required this.coupleInitials,
  });

  final int level;
  final Set<String> equipped;
  final double t;
  final String coupleInitials;

  bool has(String id) => equipped.contains(id);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final groundY = size.height * 0.80;

    // 1. Céu / Aurora / Estrelas / Pétalas / Neve
    if (has('scenery_starry_sky')) {
      final starPaint = Paint()..color = Colors.white.withValues(alpha: 0.78);
      final rnd = math.Random(7);
      for (var i = 0; i < 28; i++) {
        final sx = rnd.nextDouble() * size.width;
        final sy = rnd.nextDouble() * (groundY * 0.75);
        final twinkle = 0.5 + 0.5 * math.sin((t * 2 * math.pi) + i);
        starPaint.color = Colors.white.withValues(alpha: 0.35 + twinkle * 0.6);
        canvas.drawCircle(Offset(sx, sy), 1.1 + (i % 2) * 0.7, starPaint);
      }
    }

    if (level >= 4 || has('lights_aurora_aura')) {
      final auraPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            (has('lights_aurora_aura')
                    ? const Color(0xFF2DD4BF)
                    : const Color(0xFFF59E0B))
                .withValues(alpha: 0.28),
            (has('lights_aurora_aura')
                    ? const Color(0xFFA855F7)
                    : const Color(0xFFF078B5))
                .withValues(alpha: 0.12),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(center: Offset(cx, groundY - 82), radius: 118),
        );
      canvas.drawCircle(Offset(cx, groundY - 82), 118, auraPaint);
    }

    // 2. Chão / Vaso / Gramado / Neve / Praia
    final groundColor = has('xmas_snow_branches')
        ? const Color(0xFFE2E8F0)
        : (has('scenery_beach_sunset')
            ? const Color(0xFFFCD34D)
            : (has('ground_flower_lawn')
                ? const Color(0xFF16A34A)
                : const Color(0xFF1E3A2F)));
    canvas.drawRect(
      Rect.fromLTRB(0, groundY, size.width, size.height),
      Paint()..color = groundColor.withValues(alpha: 0.85),
    );

    if (has('ground_terracotta') &&
        !has('ground_flower_lawn') &&
        !has('xmas_gift_pile')) {
      final potRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, groundY + 8), width: 58, height: 28),
        const Radius.circular(8),
      );
      canvas.drawRRect(potRect, Paint()..color = const Color(0xFFC2410C));
    }
    if (has('ground_moss_stone')) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx - 56, groundY + 6), width: 34, height: 18),
        Paint()..color = const Color(0xFF4D7C0F),
      );
    }
    if (has('ground_garden_bench')) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx + 68, groundY - 4), width: 40, height: 12),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xFF92400E),
      );
    }
    if (has('ground_glowing_mushrooms')) {
      for (final dx in [-42.0, 44.0]) {
        canvas.drawCircle(
          Offset(cx + dx, groundY - 2),
          7,
          Paint()..color = const Color(0xFF2DD4BF),
        );
      }
    }

    // 3. Tronco & Copa evolutiva (Estágios 1..4)
    final sway = level >= 2 ? math.sin(t * 2 * math.pi) * 2.8 : 0.0;
    final trunkHeight = switch (level) {
      1 => 46.0,
      2 => 72.0,
      3 => 86.0,
      _ => 98.0,
    };
    final trunkWidth = switch (level) {
      1 => 8.0,
      2 => 14.0,
      3 => 18.0,
      _ => 22.0,
    };

    final trunkPaint = Paint()
      ..color = const Color(0xFF6B4226)
      ..strokeWidth = trunkWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(cx, groundY),
      Offset(cx + sway * 0.4, groundY - trunkHeight),
      trunkPaint,
    );

    final canopyColor = has('xmas_pine_tree')
        ? const Color(0xFF15803D)
        : (has('species_cherry')
            ? const Color(0xFFF472B6)
            : (has('species_ipe')
                ? const Color(0xFFFACC15)
                : (has('species_mystic_violet')
                    ? const Color(0xFFA855F7)
                    : const Color(0xFF22C55E))));

    final canopyTopY = groundY - trunkHeight - (level == 1 ? 16 : 44);
    if (has('xmas_pine_tree')) {
      // Pinheiro natalino em 3 camadas
      for (var layer = 0; layer < 3; layer++) {
        final w = 42.0 + layer * 22.0 + (level * 4);
        final yBottom = groundY - 28.0 - (2 - layer) * 26.0;
        final yTop = yBottom - 44.0;
        final path = Path()
          ..moveTo(cx + sway, yTop)
          ..lineTo(cx - w / 2 + sway * 0.5, yBottom)
          ..lineTo(cx + w / 2 + sway * 0.5, yBottom)
          ..close();
        canvas.drawPath(path, Paint()..color = canopyColor);
      }
    } else if (level == 1) {
      // Estágio 1: Broto jovem com 2 folhas
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx - 12 + sway, groundY - trunkHeight - 4),
          width: 22,
          height: 12,
        ),
        Paint()..color = canopyColor,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx + 12 + sway, groundY - trunkHeight - 8),
          width: 22,
          height: 12,
        ),
        Paint()..color = canopyColor.withValues(alpha: 0.9),
      );
    } else {
      final baseRadius = switch (level) {
        2 => 36.0,
        3 => 46.0,
        _ => 54.0,
      };
      final canopyPaint = Paint()..color = canopyColor;
      canvas.drawCircle(
        Offset(cx + sway, groundY - trunkHeight - 24),
        baseRadius,
        canopyPaint,
      );
      canvas.drawCircle(
        Offset(cx - baseRadius * 0.55 + sway, groundY - trunkHeight - 10),
        baseRadius * 0.72,
        canopyPaint,
      );
      canvas.drawCircle(
        Offset(cx + baseRadius * 0.55 + sway, groundY - trunkHeight - 10),
        baseRadius * 0.72,
        canopyPaint,
      );
    }

    // Neve nos galhos
    if (has('xmas_snow_branches')) {
      final snowPaint = Paint()..color = Colors.white.withValues(alpha: 0.88);
      for (var i = 0; i < 6; i++) {
        final angle = i * 1.05;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(
              cx + math.cos(angle) * 28 + sway,
              groundY - trunkHeight - 22 + math.sin(angle) * 14,
            ),
            width: 16,
            height: 6,
          ),
          snowPaint,
        );
      }
    }

    // 4. Enfeites & Luzes na copa
    if (has('xmas_red_gold_balls')) {
      final spots = [
        Offset(cx - 18, groundY - trunkHeight - 10),
        Offset(cx + 18, groundY - trunkHeight - 16),
        Offset(cx, groundY - trunkHeight - 34),
        Offset(cx - 24, groundY - trunkHeight + 6),
        Offset(cx + 24, groundY - trunkHeight + 4),
      ];
      for (var i = 0; i < spots.length; i++) {
        canvas.drawCircle(
          spots[i] + Offset(sway * 0.6, 0),
          4.5,
          Paint()
            ..color = i.isEven
                ? const Color(0xFFE11D48)
                : const Color(0xFFF59E0B),
        );
      }
    }

    if (has('xmas_colorful_lights') || has('xmas_warm_cascade')) {
      final palette = has('xmas_colorful_lights')
          ? const [
              Color(0xFFE11D48),
              Color(0xFF22C55E),
              Color(0xFFF59E0B),
              Color(0xFF397BFA),
            ]
          : const [Color(0xFFFDE68A), Color(0xFFF59E0B)];
      for (var i = 0; i < 8; i++) {
        final pulse = 0.45 + 0.55 * math.sin((t * 2 * math.pi) + i * 0.9);
        final lx = cx - 32 + (i * 9.0) + sway * 0.5;
        final ly = groundY - trunkHeight - 24 + (i % 3) * 14.0;
        canvas.drawCircle(
          Offset(lx, ly),
          3.4,
          Paint()..color = palette[i % palette.length].withValues(alpha: pulse),
        );
      }
    }

    // Partículas flutuantes (Nível 3+ ou Vaga-lumes / Corações / Pétalas)
    if (level >= 3 ||
        has('lights_fireflies') ||
        has('lights_floating_hearts') ||
        has('scenery_petal_rain')) {
      final pColor = has('lights_floating_hearts')
          ? const Color(0xFFF078B5)
          : (has('scenery_petal_rain')
              ? const Color(0xFFFDA4AF)
              : const Color(0xFFFDE047));
      for (var i = 0; i < 9; i++) {
        final px = cx - 78 + ((i * 23) % 156) + math.sin(t * 2 * math.pi + i) * 6;
        final py = (groundY - 20) - ((i * 19 + t * 80) % 110);
        canvas.drawCircle(
          Offset(px, py),
          2.6,
          Paint()..color = pColor.withValues(alpha: 0.78),
        );
      }
    }

    // 5. Emojis de Topo / Acessórios de Chão / Enfeites
    void drawEmoji(String emoji, Offset pos, double fontSize) {
      final tp = TextPainter(
        text: TextSpan(text: emoji, style: TextStyle(fontSize: fontSize)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }

    if (has('xmas_golden_angel')) {
      drawEmoji('👼', Offset(cx + sway, canopyTopY - 8), 22);
    } else if (has('xmas_santa_hat')) {
      drawEmoji('🎅', Offset(cx + sway, canopyTopY - 8), 22);
    } else if (has('xmas_star_top')) {
      drawEmoji('⭐', Offset(cx + sway, canopyTopY - 6), 22);
    }

    if (has('xmas_candy_canes')) {
      drawEmoji('🍬', Offset(cx - 22 + sway, groundY - trunkHeight - 2), 14);
    }
    if (has('xmas_velvet_bows')) {
      drawEmoji('🎀', Offset(cx + 22 + sway, groundY - trunkHeight - 4), 14);
    }
    if (has('xmas_golden_bells')) {
      drawEmoji('🔔', Offset(cx + sway, groundY - trunkHeight - 18), 15);
    }
    if (has('xmas_gingerbread')) {
      drawEmoji('🍪', Offset(cx - 12 + sway, groundY - trunkHeight + 8), 14);
    }
    if (has('xmas_stockings')) {
      drawEmoji('🧦', Offset(cx + 14 + sway, groundY - trunkHeight + 10), 14);
    }
    if (has('ornament_lovebirds')) {
      drawEmoji('🕊️', Offset(cx - 34 + sway, canopyTopY + 14), 16);
    }
    if (has('ornament_blue_butterflies')) {
      drawEmoji('🦋', Offset(cx + 36 + sway, canopyTopY + 18), 16);
    }
    if (has('ornament_japanese_lantern')) {
      drawEmoji('🏮', Offset(cx - 34 + sway, groundY - trunkHeight + 12), 16);
    }
    if (has('ornament_swing')) {
      drawEmoji('🪵', Offset(cx + 28, groundY - 22), 15);
    }
    if (has('xmas_gift_pile')) {
      drawEmoji('🎁', Offset(cx - 24, groundY - 8), 20);
      drawEmoji('🎁', Offset(cx + 20, groundY - 6), 17);
    }
    if (has('xmas_couple_snowman')) {
      drawEmoji('⛄', Offset(cx - 62, groundY - 12), 24);
    }
    if (has('ornament_initials_plaque')) {
      final badgeRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, groundY - 14), width: 46, height: 18),
        const Radius.circular(6),
      );
      canvas.drawRRect(badgeRect, Paint()..color = const Color(0xFF78350F));
      final tp = TextPainter(
        text: TextSpan(
          text: coupleInitials,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, groundY - 14 - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _CoupleTreePainter old) =>
      old.level != level ||
      old.t != t ||
      old.equipped.length != equipped.length ||
      !old.equipped.containsAll(equipped);
}
