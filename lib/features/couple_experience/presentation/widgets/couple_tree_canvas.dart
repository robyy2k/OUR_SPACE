import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/models/couple_tree_model.dart';

/// Palco interativo da Árvore Ilustrada em 6 camadas vetoriais (ZERO emoji),
/// evoluindo em 4 estágios de crescimento real e suportando 54 personalizações.
class CoupleTreeCanvas extends StatefulWidget {
  const CoupleTreeCanvas({
    super.key,
    required this.level,
    required this.equippedItemIds,
    required this.coupleInitials,
    this.includeStageKey = true,
  });

  final int level;
  final List<String> equippedItemIds;
  final String coupleInitials;
  final bool includeStageKey;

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
      duration: const Duration(seconds: 7),
    )..repeat();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: widget.includeStageKey ? const ValueKey('couple_tree_stage') : null,
      height: 270,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.borderOf(context)),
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
              isDark: AppColors.isDark(context),
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

/// Miniatura vetorial (44x44) para cada item da loja (zero emojis).
class CoupleTreeItemThumbnail extends StatelessWidget {
  const CoupleTreeItemThumbnail({
    super.key,
    required this.item,
    this.size = 44,
  });

  final CoupleTreeItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.elevatedSurfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _TreeThumbnailPainter(item: item),
      ),
    );
  }
}

class _TreeAnchorPoints {
  const _TreeAnchorPoints({
    required this.top,
    required this.branches,
    required this.groundLeft,
    required this.groundRight,
    required this.groundCenter,
  });

  final Offset top;
  final List<Offset> branches;
  final Offset groundLeft;
  final Offset groundRight;
  final Offset groundCenter;
}

class _CoupleTreePainter extends CustomPainter {
  _CoupleTreePainter({
    required this.level,
    required this.equipped,
    required this.t,
    required this.coupleInitials,
    required this.isDark,
  });

  final int level;
  final Set<String> equipped;
  final double t;
  final String coupleInitials;
  final bool isDark;

  bool has(String id) => equipped.contains(id);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final groundY = size.height * 0.78;
    final sway = level >= 2 ? math.sin(t * 2 * math.pi) * 2.5 : 0.0;

    // CAMADA 1 — Céu & Atmosfera
    _paintSkyLayer(canvas, size, cx, groundY);

    // CAMADA 2 — Base / Vaso / Terreno
    _paintGroundLayer(canvas, size, cx, groundY);

    // CAMADA 3 — Tronco & Copa (com âncoras anatômicas)
    final anchors = _paintTreeLayer(canvas, size, cx, groundY, sway);

    // CAMADA 4 — Topo da Árvore
    _paintTopLayer(canvas, anchors.top);

    // CAMADA 5 — Luzes & Enfeites nos Galhos
    _paintOrnamentsAndLightsLayer(canvas, anchors, sway);

    // CAMADA 6 — Companheiros & Detalhes no Chão
    _paintCompanionsLayer(canvas, size, anchors, sway);
  }

  void _paintSkyLayer(Canvas canvas, Size size, double cx, double groundY) {
    final List<Color> skyColors;
    if (has('sky_galaxy_nebula')) {
      skyColors = const [Color(0xFF070417), Color(0xFF2B1055), Color(0xFF141E30)];
    } else if (has('sky_aurora_boreal')) {
      skyColors = const [Color(0xFF04111E), Color(0xFF0D2D3E), Color(0xFF132A4A)];
    } else if (has('sky_full_moon') || has('sky_meteor_shower')) {
      skyColors = const [Color(0xFF060B19), Color(0xFF132445)];
    } else if (has('sky_xmas_village')) {
      skyColors = const [Color(0xFF091926), Color(0xFF173042)];
    } else if (has('sky_beach_sunset')) {
      skyColors = const [Color(0xFF7C2D12), Color(0xFFFB7185), Color(0xFFFDE047)];
    } else if (has('sky_golden_afternoon')) {
      skyColors = const [Color(0xFFEA580C), Color(0xFFFBBF24), Color(0xFFFEF08A)];
    } else if (isDark) {
      skyColors = const [Color(0xFF0A1428), Color(0xFF162742)];
    } else {
      skyColors = const [Color(0xFFBAE6FD), Color(0xFFFDF2F8)];
    }

    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: skyColors,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    // Astros / Auroras / Meteoros / Vila
    if (has('sky_aurora_boreal')) {
      final auroraPath = Path()
        ..moveTo(0, groundY * 0.35)
        ..quadraticBezierTo(
          size.width * 0.35,
          groundY * (0.12 + 0.06 * math.sin(t * 2 * math.pi)),
          size.width * 0.65,
          groundY * 0.28,
        )
        ..quadraticBezierTo(
          size.width * 0.85,
          groundY * 0.42,
          size.width,
          groundY * 0.2,
        );
      canvas.drawPath(
        auroraPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 22
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10)
          ..shader = const LinearGradient(
            colors: [Color(0x882DD4BF), Color(0x88A855F7), Color(0x882DD4BF)],
          ).createShader(Rect.fromLTWH(0, 0, size.width, groundY)),
      );
    }

    if (has('sky_galaxy_nebula')) {
      canvas.drawCircle(
        Offset(size.width * 0.72, size.height * 0.24),
        46,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0x88E879F9), Color(0x446366F1), Colors.transparent],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * 0.72, size.height * 0.24),
              radius: 46,
            ),
          ),
      );
    }

    if (has('sky_full_moon') ||
        has('sky_meteor_shower') ||
        has('sky_galaxy_nebula') ||
        has('sky_xmas_village')) {
      final rnd = math.Random(19);
      for (var i = 0; i < 28; i++) {
        final sx = rnd.nextDouble() * size.width;
        final sy = rnd.nextDouble() * (groundY * 0.72);
        final alpha = 0.35 + 0.55 * (0.5 + 0.5 * math.sin(t * 2 * math.pi + i));
        canvas.drawCircle(
          Offset(sx, sy),
          1.1 + (i % 2) * 0.6,
          Paint()..color = Colors.white.withValues(alpha: alpha),
        );
      }
    }

    if (has('sky_full_moon')) {
      canvas.drawCircle(
        Offset(size.width * 0.8, size.height * 0.22),
        18,
        Paint()..color = const Color(0xFFFEF9C3),
      );
    } else if (has('sky_golden_afternoon') || has('sky_beach_sunset')) {
      canvas.drawCircle(
        Offset(size.width * 0.78, groundY * 0.42),
        22,
        Paint()
          ..color = const Color(0xFFFDE047).withValues(alpha: 0.9),
      );
    } else if (has('sky_serene_morning')) {
      // Nuvens suaves
      final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.42);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(size.width * 0.22, 42), width: 58, height: 18),
        cloudPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(size.width * 0.78, 56), width: 64, height: 20),
        cloudPaint,
      );
    }

    if (has('sky_meteor_shower')) {
      final mx = (t * size.width * 1.4) % (size.width + 60) - 30;
      final my = 24 + (mx * 0.28);
      canvas.drawLine(
        Offset(mx, my),
        Offset(mx - 26, my - 10),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.85)
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }

    if (has('sky_xmas_village')) {
      final housePaint = Paint()..color = const Color(0xFF1E293B);
      final winPaint = Paint()..color = const Color(0xFFFACC15);
      for (final hx in [28.0, 56.0, size.width - 52, size.width - 26]) {
        canvas.drawRect(Rect.fromLTWH(hx - 10, groundY - 22, 20, 22), housePaint);
        final roof = Path()
          ..moveTo(hx - 13, groundY - 22)
          ..lineTo(hx, groundY - 34)
          ..lineTo(hx + 13, groundY - 22)
          ..close();
        canvas.drawPath(roof, Paint()..color = const Color(0xFF991B1B));
        canvas.drawRect(Rect.fromLTWH(hx - 3, groundY - 14, 6, 6), winPaint);
      }
    }

    if (has('sky_couple_golden_aura') || level >= 4) {
      canvas.drawCircle(
        Offset(cx, groundY - 82),
        104,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFF59E0B).withValues(alpha: 0.25),
              const Color(0xFFF078B5).withValues(alpha: 0.08),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(center: Offset(cx, groundY - 82), radius: 104),
          ),
      );
    }
  }

  void _paintGroundLayer(Canvas canvas, Size size, double cx, double groundY) {
    final Color baseColor;
    if (has('ground_xmas_snow')) {
      baseColor = const Color(0xFFE2E8F0);
    } else if (has('ground_mirrored_lake')) {
      baseColor = const Color(0xFF0284C7);
    } else if (has('ground_zen_garden')) {
      baseColor = const Color(0xFFD6D3D1);
    } else if (has('ground_floating_island')) {
      baseColor = const Color(0xFF0F172A);
    } else if (has('ground_flower_lawn')) {
      baseColor = const Color(0xFF16A34A);
    } else {
      baseColor = const Color(0xFF1E3A2F);
    }

    if (has('ground_floating_island')) {
      final island = Path()
        ..moveTo(cx - 88, groundY)
        ..quadraticBezierTo(cx, groundY - 14, cx + 88, groundY)
        ..lineTo(cx + 32, size.height - 6)
        ..lineTo(cx - 32, size.height - 6)
        ..close();
      canvas.drawPath(island, Paint()..color = const Color(0xFF57534E));
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, groundY), width: 176, height: 22),
        Paint()..color = const Color(0xFF22C55E),
      );
      return;
    }

    canvas.drawPath(
      Path()
        ..moveTo(0, groundY + 4)
        ..quadraticBezierTo(cx, groundY - 10, size.width, groundY + 4)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = baseColor,
    );

    if (has('ground_terracotta') || has('ground_royal_ceramic')) {
      final potColor = has('ground_royal_ceramic')
          ? const Color(0xFFD97706)
          : const Color(0xFFC2410C);
      final rimColor = has('ground_royal_ceramic')
          ? const Color(0xFFFDE047)
          : const Color(0xFFEA580C);
      final pot = Path()
        ..moveTo(cx - 28, groundY - 4)
        ..lineTo(cx + 28, groundY - 4)
        ..lineTo(cx + 20, groundY + 26)
        ..lineTo(cx - 20, groundY + 26)
        ..close();
      canvas.drawPath(pot, Paint()..color = potColor);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, groundY - 4), width: 62, height: 10),
          const Radius.circular(4),
        ),
        Paint()..color = rimColor,
      );
    } else if (has('ground_marble_pedestal')) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, groundY + 10), width: 72, height: 26),
          const Radius.circular(4),
        ),
        Paint()..color = const Color(0xFFF1F5F9),
      );
    } else if (has('ground_flower_lawn')) {
      final flowerColors = [
        const Color(0xFFF472B6),
        const Color(0xFFFACC15),
        const Color(0xFFFFFFFF),
      ];
      for (var i = 0; i < 9; i++) {
        final fx = cx - 95 + i * 24.0;
        final fy = groundY + 10 + (i % 2) * 8.0;
        canvas.drawCircle(
          Offset(fx, fy),
          3.2,
          Paint()..color = flowerColors[i % flowerColors.length],
        );
      }
    } else if (has('ground_zen_garden')) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx - 56, groundY + 12), width: 28, height: 14),
        Paint()..color = const Color(0xFF78716C),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx + 58, groundY + 14), width: 22, height: 12),
        Paint()..color = const Color(0xFF57534E),
      );
    }
  }

  _TreeAnchorPoints _paintTreeLayer(
    Canvas canvas,
    Size size,
    double cx,
    double groundY,
    double sway,
  ) {
    final trunkH = switch (level) {
      1 => 56.0,
      2 => 80.0,
      3 => 96.0,
      _ => 110.0,
    };
    final trunkW = switch (level) {
      1 => 11.0,
      2 => 16.0,
      3 => 21.0,
      _ => 25.0,
    };

    final trunkColor = has('species_crystal_mystic')
        ? const Color(0xFF6366F1)
        : (has('species_golden_eternity')
            ? const Color(0xFFB45309)
            : const Color(0xFF6B4226));

    // Tronco orgânico com raízes e galhos ramificados
    final trunkPath = Path()
      ..moveTo(cx - trunkW * 0.9, groundY)
      ..quadraticBezierTo(
        cx - trunkW * 0.35,
        groundY - trunkH * 0.5,
        cx - trunkW * 0.3 + sway * 0.4,
        groundY - trunkH,
      )
      ..lineTo(cx + trunkW * 0.3 + sway * 0.4, groundY - trunkH)
      ..quadraticBezierTo(
        cx + trunkW * 0.35,
        groundY - trunkH * 0.5,
        cx + trunkW * 0.9,
        groundY,
      )
      ..close();
    canvas.drawPath(trunkPath, Paint()..color = trunkColor);

    // Galhos laterais
    final branchPaint = Paint()
      ..color = trunkColor
      ..strokeWidth = (trunkW * 0.36).clamp(3.0, 9.0)
      ..strokeCap = StrokeCap.round;
    final leftBranchTip = Offset(cx - 34 + sway * 0.7, groundY - trunkH + 6);
    final rightBranchTip = Offset(cx + 34 + sway * 0.7, groundY - trunkH + 4);
    canvas.drawLine(
      Offset(cx + sway * 0.3, groundY - trunkH * 0.68),
      leftBranchTip,
      branchPaint,
    );
    canvas.drawLine(
      Offset(cx + sway * 0.3, groundY - trunkH * 0.72),
      rightBranchTip,
      branchPaint,
    );

    final bool isPine =
        has('species_xmas_pine') || has('species_snow_pine');
    final Color leafMain;
    final Color leafLight;
    if (has('species_xmas_pine')) {
      leafMain = const Color(0xFF15803D);
      leafLight = const Color(0xFF22C55E);
    } else if (has('species_snow_pine')) {
      leafMain = const Color(0xFF0F766E);
      leafLight = const Color(0xFFE2E8F0);
    } else if (has('species_cherry')) {
      leafMain = const Color(0xFFEC4899);
      leafLight = const Color(0xFFFBCFE8);
    } else if (has('species_ipe')) {
      leafMain = const Color(0xFFEAB308);
      leafLight = const Color(0xFFFEF08A);
    } else if (has('species_jacaranda')) {
      leafMain = const Color(0xFF7E22CE);
      leafLight = const Color(0xFFD8B4FE);
    } else if (has('species_crystal_mystic')) {
      leafMain = const Color(0xFF06B6D4);
      leafLight = const Color(0xFFA5F3FC);
    } else if (has('species_golden_eternity')) {
      leafMain = const Color(0xFFD97706);
      leafLight = const Color(0xFFFDE047);
    } else {
      leafMain = const Color(0xFF16A34A);
      leafLight = const Color(0xFF4ADE80);
    }

    late final Offset topAnchor;
    final List<Offset> branchAnchors;

    if (isPine) {
      final layers = level == 1 ? 2 : 3;
      double highestY = groundY - trunkH;
      for (var i = 0; i < layers; i++) {
        final w = 48.0 + i * 24.0 + level * 4;
        final yBot = groundY - 26.0 - (layers - 1 - i) * 28.0;
        final yTop = yBot - 44.0;
        if (yTop < highestY) highestY = yTop;
        final p = Path()
          ..moveTo(cx + sway, yTop)
          ..lineTo(cx - w / 2 + sway * 0.5, yBot)
          ..lineTo(cx + w / 2 + sway * 0.5, yBot)
          ..close();
        canvas.drawPath(p, Paint()..color = leafMain);
        if (has('species_snow_pine')) {
          final snow = Path()
            ..moveTo(cx + sway, yTop)
            ..lineTo(cx - w * 0.22 + sway * 0.6, yTop + 14)
            ..lineTo(cx + w * 0.22 + sway * 0.6, yTop + 14)
            ..close();
          canvas.drawPath(snow, Paint()..color = leafLight);
        }
      }
      topAnchor = Offset(cx + sway, highestY);
      branchAnchors = [
        Offset(cx - 18 + sway, groundY - trunkH + 6),
        Offset(cx + 18 + sway, groundY - trunkH + 6),
        Offset(cx - 26 + sway, groundY - trunkH + 28),
        Offset(cx + 26 + sway, groundY - trunkH + 28),
        Offset(cx + sway, groundY - trunkH - 12),
      ];
    } else {
      final r = switch (level) {
        1 => 24.0,
        2 => 36.0,
        3 => 45.0,
        _ => 52.0,
      };
      final center = Offset(cx + sway, groundY - trunkH - r * 0.45);
      canvas.drawCircle(center, r, Paint()..color = leafMain);
      canvas.drawCircle(
        center + Offset(-r * 0.58, r * 0.25),
        r * 0.72,
        Paint()..color = leafMain,
      );
      canvas.drawCircle(
        center + Offset(r * 0.58, r * 0.25),
        r * 0.72,
        Paint()..color = leafMain,
      );
      canvas.drawCircle(
        center + Offset(-r * 0.18, -r * 0.22),
        r * 0.52,
        Paint()..color = leafLight.withValues(alpha: 0.65),
      );
      topAnchor = Offset(cx + sway, center.dy - r);
      branchAnchors = [
        center + Offset(-r * 0.62, r * 0.18),
        center + Offset(r * 0.62, r * 0.18),
        center + Offset(-r * 0.28, -r * 0.22),
        center + Offset(r * 0.28, -r * 0.22),
        center + Offset(0, r * 0.25),
      ];
    }

    return _TreeAnchorPoints(
      top: topAnchor,
      branches: branchAnchors,
      groundLeft: Offset(cx - 56, groundY + 2),
      groundRight: Offset(cx + 56, groundY + 2),
      groundCenter: Offset(cx, groundY - 4),
    );
  }

  void _paintTopLayer(Canvas canvas, Offset top) {
    if (has('top_none')) return;
    if (has('top_xmas_star')) {
      _drawStar(canvas, top - const Offset(0, 6), 12, const Color(0xFFFACC15));
    } else if (has('top_xmas_angel')) {
      canvas.drawCircle(
        top - const Offset(0, 8),
        12,
        Paint()..color = const Color(0xFFFDE047).withValues(alpha: 0.35),
      );
      final dress = Path()
        ..moveTo(top.dx, top.dy - 12)
        ..lineTo(top.dx - 8, top.dy + 2)
        ..lineTo(top.dx + 8, top.dy + 2)
        ..close();
      canvas.drawPath(dress, Paint()..color = const Color(0xFFFACC15));
      canvas.drawCircle(
        top - const Offset(0, 14),
        4.5,
        Paint()..color = const Color(0xFFFEF3C7),
      );
    } else if (has('top_xmas_santa_hat')) {
      final hat = Path()
        ..moveTo(top.dx - 11, top.dy + 2)
        ..lineTo(top.dx + 2, top.dy - 16)
        ..lineTo(top.dx + 11, top.dy + 2)
        ..close();
      canvas.drawPath(hat, Paint()..color = const Color(0xFFE11D48));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: top + const Offset(0, 2), width: 24, height: 6),
          const Radius.circular(3),
        ),
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(top + const Offset(2, -16), 3.5, Paint()..color = Colors.white);
    } else if (has('top_flower_crown')) {
      for (var i = -2; i <= 2; i++) {
        canvas.drawCircle(
          top + Offset(i * 5.0, (i.abs() * 1.5)),
          4,
          Paint()
            ..color = i.isEven
                ? const Color(0xFFF472B6)
                : const Color(0xFFFACC15),
        );
      }
    } else if (has('top_velvet_bow')) {
      final p = Paint()..color = const Color(0xFFBE123C);
      canvas.drawOval(
        Rect.fromCenter(center: top + const Offset(-7, -2), width: 14, height: 9),
        p,
      );
      canvas.drawOval(
        Rect.fromCenter(center: top + const Offset(7, -2), width: 14, height: 9),
        p,
      );
      canvas.drawCircle(top + const Offset(0, -2), 4, Paint()..color = const Color(0xFFF43F5E));
    } else if (has('top_crescent_moon')) {
      canvas.drawCircle(top - const Offset(0, 8), 9, Paint()..color = const Color(0xFFFEF08A));
      canvas.drawCircle(top - const Offset(-4, 10), 7.5, Paint()..color = const Color(0xFF0F172A));
    } else if (has('top_cosmic_heart')) {
      _drawHeart(canvas, top - const Offset(0, 6), 10, const Color(0xFFA855F7));
    }
  }

  void _paintOrnamentsAndLightsLayer(
    Canvas canvas,
    _TreeAnchorPoints anchors,
    double sway,
  ) {
    if (has('ornament_warm_lights') || has('ornament_colorful_lights')) {
      final colors = has('ornament_colorful_lights')
          ? const [
              Color(0xFFE11D48),
              Color(0xFF22C55E),
              Color(0xFFFACC15),
              Color(0xFF397BFA),
            ]
          : const [Color(0xFFFEF08A), Color(0xFFF59E0B)];
      for (var i = 0; i < anchors.branches.length; i++) {
        final pt = anchors.branches[i];
        final alpha = 0.45 + 0.55 * math.sin(t * 2 * math.pi + i * 1.1).abs();
        canvas.drawCircle(
          pt,
          4.2,
          Paint()..color = colors[i % colors.length].withValues(alpha: alpha),
        );
      }
    }

    if (has('ornament_xmas_balls')) {
      for (var i = 0; i < anchors.branches.length; i++) {
        canvas.drawCircle(
          anchors.branches[i] + const Offset(0, 4),
          4.5,
          Paint()
            ..color = i.isEven
                ? const Color(0xFFE11D48)
                : const Color(0xFFF59E0B),
        );
      }
    }
    if (has('ornament_xmas_canes')) {
      for (final pt in anchors.branches.take(3)) {
        canvas.drawLine(
          pt,
          pt + const Offset(0, 10),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(pt + const Offset(2, 0), 2, Paint()..color = const Color(0xFFE11D48));
      }
    }
    if (has('ornament_xmas_bows')) {
      for (final pt in anchors.branches.take(4)) {
        canvas.drawOval(
          Rect.fromCenter(center: pt, width: 10, height: 6),
          Paint()..color = const Color(0xFFBE123C),
        );
      }
    }
    if (has('ornament_xmas_bells')) {
      for (final pt in anchors.branches.take(3)) {
        final bell = Path()
          ..moveTo(pt.dx, pt.dy - 4)
          ..lineTo(pt.dx - 5, pt.dy + 5)
          ..lineTo(pt.dx + 5, pt.dy + 5)
          ..close();
        canvas.drawPath(bell, Paint()..color = const Color(0xFFFACC15));
      }
    }
    if (has('ornament_xmas_gingerbread')) {
      for (final pt in anchors.branches.take(3)) {
        canvas.drawCircle(pt, 4.5, Paint()..color = const Color(0xFFB45309));
      }
    }
    if (has('ornament_japanese_lanterns')) {
      for (final pt in anchors.branches.take(3)) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: pt + const Offset(0, 6), width: 9, height: 12),
            const Radius.circular(4),
          ),
          Paint()..color = const Color(0xFFEF4444),
        );
      }
    }
    if (has('ornament_crystal_hearts')) {
      for (final pt in anchors.branches.take(4)) {
        _drawHeart(canvas, pt, 5.5, const Color(0xFFF078B5));
      }
    }
    if (has('ornament_star_fruits')) {
      for (final pt in anchors.branches) {
        _drawStar(canvas, pt, 5, const Color(0xFFFDE047));
      }
    }
  }

  void _paintCompanionsLayer(
    Canvas canvas,
    Size size,
    _TreeAnchorPoints anchors,
    double sway,
  ) {
    if (has('companion_initials_plaque')) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: anchors.groundCenter, width: 48, height: 18),
        const Radius.circular(6),
      );
      canvas.drawRRect(rect, Paint()..color = const Color(0xFF78350F));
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
      tp.paint(
        canvas,
        anchors.groundCenter - Offset(tp.width / 2, tp.height / 2),
      );
    }

    if (has('companion_xmas_gifts')) {
      canvas.drawRect(
        Rect.fromCenter(center: anchors.groundLeft + const Offset(12, 0), width: 18, height: 16),
        Paint()..color = const Color(0xFFE11D48),
      );
      canvas.drawRect(
        Rect.fromCenter(center: anchors.groundLeft + const Offset(12, 0), width: 4, height: 16),
        Paint()..color = const Color(0xFFFACC15),
      );
      canvas.drawRect(
        Rect.fromCenter(center: anchors.groundLeft + const Offset(28, 3), width: 14, height: 12),
        Paint()..color = const Color(0xFF2563EB),
      );
    }

    if (has('companion_xmas_snowman')) {
      final sm = anchors.groundLeft;
      canvas.drawCircle(sm, 11, Paint()..color = Colors.white);
      canvas.drawCircle(sm - const Offset(0, 15), 8, Paint()..color = Colors.white);
      canvas.drawRect(
        Rect.fromCenter(center: sm - const Offset(0, 8), width: 14, height: 3.5),
        Paint()..color = const Color(0xFFE11D48),
      );
    }

    if (has('companion_xmas_sleigh')) {
      final sl = anchors.groundRight;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: sl, width: 26, height: 12),
          const Radius.circular(4),
        ),
        Paint()..color = const Color(0xFF991B1B),
      );
    }

    if (has('companion_forest_mushrooms')) {
      for (final dx in [-6.0, 8.0]) {
        final pos = anchors.groundRight + Offset(dx, 2);
        canvas.drawRect(
          Rect.fromCenter(center: pos + const Offset(0, 4), width: 4, height: 7),
          Paint()..color = const Color(0xFFFEF3C7),
        );
        canvas.drawArc(
          Rect.fromCenter(center: pos, width: 12, height: 10),
          math.pi,
          math.pi,
          true,
          Paint()..color = const Color(0xFFEF4444),
        );
      }
    }

    if (has('companion_wooden_swing') && anchors.branches.isNotEmpty) {
      final b = anchors.branches.first;
      canvas.drawLine(b, b + const Offset(0, 26), Paint()..color = const Color(0xFF78350F)..strokeWidth = 1.5);
      canvas.drawLine(b + const Offset(10, 0), b + const Offset(10, 26), Paint()..color = const Color(0xFF78350F)..strokeWidth = 1.5);
      canvas.drawRect(Rect.fromLTWH(b.dx - 2, b.dy + 25, 14, 4), Paint()..color = const Color(0xFF92400E));
    }

    if (has('companion_lovebirds') && anchors.branches.length >= 2) {
      final b = anchors.branches[1];
      canvas.drawCircle(b - const Offset(4, 4), 4.5, Paint()..color = const Color(0xFF397BFA));
      canvas.drawCircle(b + const Offset(4, -4), 4.5, Paint()..color = const Color(0xFFF078B5));
    }

    if (has('companion_xmas_stockings') && anchors.branches.isNotEmpty) {
      final b = anchors.branches.last;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: b + const Offset(0, 7), width: 8, height: 12),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xFFE11D48),
      );
    }

    if (has('companion_fireflies') || has('companion_butterflies')) {
      final c = has('companion_butterflies')
          ? const Color(0xFF38BDF8)
          : const Color(0xFFFDE047);
      for (var i = 0; i < 8; i++) {
        final px = anchors.groundCenter.dx - 75 + ((i * 23) % 150) + math.sin(t * 2 * math.pi + i) * 7;
        final py = anchors.groundCenter.dy - 24 - ((i * 19 + t * 70) % 100);
        canvas.drawCircle(Offset(px, py), 2.8, Paint()..color = c.withValues(alpha: 0.85));
      }
    }
  }

  static void _drawStar(Canvas canvas, Offset c, double r, Color color) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final radius = i.isEven ? r : r * 0.45;
      final angle = -math.pi / 2 + (i * math.pi / 5);
      final pt = Offset(c.dx + math.cos(angle) * radius, c.dy + math.sin(angle) * radius);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  static void _drawHeart(Canvas canvas, Offset c, double r, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy + r * 0.7)
      ..cubicTo(
        c.dx - r * 1.2,
        c.dy - r * 0.2,
        c.dx - r * 0.6,
        c.dy - r * 1.1,
        c.dx,
        c.dy - r * 0.35,
      )
      ..cubicTo(
        c.dx + r * 0.6,
        c.dy - r * 1.1,
        c.dx + r * 1.2,
        c.dy - r * 0.2,
        c.dx,
        c.dy + r * 0.7,
      );
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _CoupleTreePainter old) =>
      old.level != level ||
      old.t != t ||
      old.isDark != isDark ||
      old.equipped.length != equipped.length ||
      !old.equipped.containsAll(equipped);
}

class _TreeThumbnailPainter extends CustomPainter {
  _TreeThumbnailPainter({required this.item});

  final CoupleTreeItem item;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    switch (item.category) {
      case TreeStoreCategory.sky:
        final colors = switch (item.id) {
          'sky_golden_afternoon' => [const Color(0xFFEA580C), const Color(0xFFFDE047)],
          'sky_beach_sunset' => [const Color(0xFFFB7185), const Color(0xFFFDE047)],
          'sky_full_moon' => [const Color(0xFF060B19), const Color(0xFF1D4ED8)],
          'sky_aurora_boreal' => [const Color(0xFF04111E), const Color(0xFF2DD4BF)],
          'sky_galaxy_nebula' => [const Color(0xFF2B1055), const Color(0xFFE879F9)],
          'sky_xmas_village' => [const Color(0xFF091926), const Color(0xFF991B1B)],
          'sky_couple_golden_aura' => [const Color(0xFFF59E0B), const Color(0xFFF078B5)],
          _ => [const Color(0xFF7DD3FC), const Color(0xFFFCE7F3)],
        };
        canvas.drawRect(
          Rect.fromLTWH(0, 0, size.width, size.height),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
        );
        canvas.drawCircle(
          Offset(size.width * 0.7, size.height * 0.32),
          6,
          Paint()..color = Colors.white.withValues(alpha: 0.85),
        );
        break;
      case TreeStoreCategory.ground:
        final groundColor = switch (item.id) {
          'ground_terracotta' => const Color(0xFFC2410C),
          'ground_royal_ceramic' => const Color(0xFFD97706),
          'ground_flower_lawn' => const Color(0xFF16A34A),
          'ground_xmas_snow' => const Color(0xFFE2E8F0),
          'ground_mirrored_lake' => const Color(0xFF0284C7),
          'ground_marble_pedestal' => const Color(0xFFF1F5F9),
          'ground_floating_island' => const Color(0xFF22C55E),
          _ => const Color(0xFF78716C),
        };
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c + const Offset(0, 5), width: 28, height: 14),
            const Radius.circular(5),
          ),
          Paint()..color = groundColor,
        );
        break;
      case TreeStoreCategory.species:
        final canopyColor = switch (item.id) {
          'species_ipe' => const Color(0xFFEAB308),
          'species_cherry' => const Color(0xFFEC4899),
          'species_jacaranda' => const Color(0xFF7E22CE),
          'species_crystal_mystic' => const Color(0xFF06B6D4),
          'species_golden_eternity' => const Color(0xFFD97706),
          'species_snow_pine' => const Color(0xFF0F766E),
          _ => const Color(0xFF16A34A),
        };
        canvas.drawRect(
          Rect.fromCenter(center: c + const Offset(0, 10), width: 5, height: 12),
          Paint()..color = const Color(0xFF6B4226),
        );
        if (item.id.contains('pine')) {
          final p = Path()
            ..moveTo(c.dx, c.dy - 14)
            ..lineTo(c.dx - 13, c.dy + 7)
            ..lineTo(c.dx + 13, c.dy + 7)
            ..close();
          canvas.drawPath(p, Paint()..color = canopyColor);
        } else {
          canvas.drawCircle(c - const Offset(0, 3), 12, Paint()..color = canopyColor);
        }
        break;
      case TreeStoreCategory.top:
        if (item.id == 'top_none') {
          canvas.drawCircle(
            c,
            8,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8
              ..color = const Color(0xFF94A3B8),
          );
        } else if (item.id.contains('heart')) {
          _CoupleTreePainter._drawHeart(canvas, c, 10, const Color(0xFFA855F7));
        } else if (item.id == 'top_xmas_santa_hat' || item.id == 'top_velvet_bow') {
          final p = Path()
            ..moveTo(c.dx, c.dy - 11)
            ..lineTo(c.dx - 11, c.dy + 9)
            ..lineTo(c.dx + 11, c.dy + 9)
            ..close();
          canvas.drawPath(p, Paint()..color = const Color(0xFFE11D48));
        } else {
          _CoupleTreePainter._drawStar(canvas, c, 11, const Color(0xFFFACC15));
        }
        break;
      case TreeStoreCategory.lightsAndOrnaments:
        if (item.id == 'ornament_none') {
          canvas.drawCircle(
            c,
            8,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8
              ..color = const Color(0xFF94A3B8),
          );
        } else if (item.id.contains('heart')) {
          _CoupleTreePainter._drawHeart(canvas, c, 9, const Color(0xFFF078B5));
        } else {
          canvas.drawCircle(
            c - const Offset(6, 3),
            5,
            Paint()
              ..color = item.isChristmasItem
                  ? const Color(0xFFE11D48)
                  : const Color(0xFF397BFA),
          );
          canvas.drawCircle(
            c + const Offset(6, 4),
            5,
            Paint()..color = const Color(0xFFFACC15),
          );
        }
        break;
      case TreeStoreCategory.companions:
        if (item.id == 'companion_xmas_gifts') {
          canvas.drawRect(
            Rect.fromCenter(center: c, width: 18, height: 16),
            Paint()..color = const Color(0xFFE11D48),
          );
          canvas.drawRect(
            Rect.fromCenter(center: c, width: 4, height: 16),
            Paint()..color = const Color(0xFFFACC15),
          );
        } else if (item.id == 'companion_xmas_snowman') {
          canvas.drawCircle(c + const Offset(0, 6), 8, Paint()..color = Colors.white);
          canvas.drawCircle(c - const Offset(0, 5), 6, Paint()..color = Colors.white);
        } else if (item.id == 'companion_lovebirds') {
          canvas.drawCircle(c - const Offset(5, 0), 6, Paint()..color = const Color(0xFF397BFA));
          canvas.drawCircle(c + const Offset(5, 0), 6, Paint()..color = const Color(0xFFF078B5));
        } else {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: c, width: 22, height: 14),
              const Radius.circular(4),
            ),
            Paint()
              ..color = item.isChristmasItem
                  ? const Color(0xFFBE123C)
                  : const Color(0xFF92400E),
          );
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _TreeThumbnailPainter old) => old.item.id != item.id;
}
