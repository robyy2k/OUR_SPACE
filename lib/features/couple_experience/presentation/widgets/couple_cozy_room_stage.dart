import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/couple_avatar_widget.dart';
import '../../data/models/couple_tree_model.dart';

/// Cantinho Isométrico 2.5D do Casal (estilo Pocket Love / Unpacking),
/// 100% nativo em Flutter (60 FPS), com 8 slots interativos, 57 itens,
/// evolução visual por nível (1..4) e fotos reais dos parceiros no quadro.
class CoupleCozyRoomStage extends StatefulWidget {
  const CoupleCozyRoomStage({
    super.key,
    required this.level,
    required this.equippedItemIds,
    required this.selectedCategory,
    required this.onSlotSelected,
    required this.blueName,
    required this.pinkName,
    this.blueAvatarBase64,
    this.pinkAvatarBase64,
    this.avatarFrameId = 'gold',
  });

  final int level;
  final List<String> equippedItemIds;
  final TreeStoreCategory selectedCategory;
  final ValueChanged<TreeStoreCategory> onSlotSelected;
  final String blueName;
  final String pinkName;
  final String? blueAvatarBase64;
  final String? pinkAvatarBase64;
  final String avatarFrameId;

  @override
  State<CoupleCozyRoomStage> createState() => _CoupleCozyRoomStageState();
}

class _CoupleCozyRoomStageState extends State<CoupleCozyRoomStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  String _equipped(TreeItemSlot slot, String fallback) {
    for (final id in widget.equippedItemIds) {
      if (findTreeItemById(id)?.slot == slot) return id;
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final wallId = _equipped(TreeItemSlot.wall, 'wall_white_brick');
    final floorId = _equipped(TreeItemSlot.floor, 'floor_oak_wood');
    final windowId = _equipped(TreeItemSlot.window, 'window_sunny_morning');
    final frameId = _equipped(TreeItemSlot.frame, 'frame_classic_wood');
    final sofaId = _equipped(TreeItemSlot.sofa, 'sofa_cozy_cream');
    final cornerId = _equipped(TreeItemSlot.corner, 'corner_monstera');
    final tableId = _equipped(TreeItemSlot.table, 'table_couple_mugs');
    final petId = _equipped(TreeItemSlot.pet, 'pet_sleeping_cat');

    final isDark = AppColors.isDark(context);

    return Container(
      key: const ValueKey('couple_cozy_room_stage'),
      height: 300,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.borderOf(context)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [Color(0xFF0A1124), Color(0xFF131E3A)]
              : const [Color(0xFFEAF2FF), Color(0xFFFDF4EC)],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;

          return Stack(
            fit: StackFit.expand,
            children: [
              // Cenário Isométrico 2.5D pintado a 60 FPS
              AnimatedBuilder(
                animation: _anim,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _CozyRoomIsometricPainter(
                      level: widget.level,
                      t: _anim.value,
                      wallId: wallId,
                      floorId: floorId,
                      windowId: windowId,
                      frameId: frameId,
                      sofaId: sofaId,
                      cornerId: cornerId,
                      tableId: tableId,
                      petId: petId,
                      selectedCategory: widget.selectedCategory,
                      isDark: isDark,
                    ),
                    child: const SizedBox.expand(),
                  );
                },
              ),

              // Quadro na parede direita com fotos reais dos dois parceiros
              Positioned(
                left: w * 0.56,
                top: h * 0.16,
                child: GestureDetector(
                  key: const ValueKey('room_slot_frame'),
                  onTap: () => widget.onSlotSelected(TreeStoreCategory.frame),
                  child: _WallCouplePhotoFrame(
                    frameId: frameId,
                    blueName: widget.blueName,
                    pinkName: widget.pinkName,
                    blueAvatarBase64: widget.blueAvatarBase64,
                    pinkAvatarBase64: widget.pinkAvatarBase64,
                    selected: widget.selectedCategory == TreeStoreCategory.frame,
                  ),
                ),
              ),

              // Hotspots interativos discretos sobre os demais 7 slots
              _RoomSlotHotspot(
                key: const ValueKey('room_slot_window'),
                left: w * 0.25,
                top: h * 0.19,
                width: 68,
                height: 62,
                label: 'Janela',
                selected: widget.selectedCategory == TreeStoreCategory.window,
                onTap: () => widget.onSlotSelected(TreeStoreCategory.window),
              ),
              _RoomSlotHotspot(
                key: const ValueKey('room_slot_wall'),
                left: w * 0.43,
                top: h * 0.11,
                width: 56,
                height: 44,
                label: 'Parede',
                selected: widget.selectedCategory == TreeStoreCategory.wall,
                onTap: () => widget.onSlotSelected(TreeStoreCategory.wall),
              ),
              _RoomSlotHotspot(
                key: const ValueKey('room_slot_sofa'),
                left: w * 0.18,
                top: h * 0.42,
                width: 96,
                height: 64,
                label: 'Sofá',
                selected: widget.selectedCategory == TreeStoreCategory.sofa,
                onTap: () => widget.onSlotSelected(TreeStoreCategory.sofa),
              ),
              _RoomSlotHotspot(
                key: const ValueKey('room_slot_corner'),
                left: w * 0.65,
                top: h * 0.36,
                width: 78,
                height: 92,
                label: 'Canto',
                selected: widget.selectedCategory == TreeStoreCategory.corner,
                onTap: () => widget.onSlotSelected(TreeStoreCategory.corner),
              ),
              _RoomSlotHotspot(
                key: const ValueKey('room_slot_table'),
                left: w * 0.41,
                top: h * 0.56,
                width: 68,
                height: 52,
                label: 'Mesa',
                selected: widget.selectedCategory == TreeStoreCategory.table,
                onTap: () => widget.onSlotSelected(TreeStoreCategory.table),
              ),
              _RoomSlotHotspot(
                key: const ValueKey('room_slot_pet'),
                left: w * 0.54,
                top: h * 0.68,
                width: 64,
                height: 50,
                label: 'Pet',
                selected: widget.selectedCategory == TreeStoreCategory.pet,
                onTap: () => widget.onSlotSelected(TreeStoreCategory.pet),
              ),
              _RoomSlotHotspot(
                key: const ValueKey('room_slot_floor'),
                left: w * 0.25,
                top: h * 0.72,
                width: 72,
                height: 46,
                label: 'Piso',
                selected: widget.selectedCategory == TreeStoreCategory.floor,
                onTap: () => widget.onSlotSelected(TreeStoreCategory.floor),
              ),

              // Badge discreto do estágio do cantinho (Nível 1..4)
              Positioned(
                top: 10,
                left: 12,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.48),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _roomStageTitle(widget.level),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),

              // Dica sutil na base
              Positioned(
                bottom: 8,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      key: const ValueKey('cozy_room_hud_hint'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Toque em qualquer área do cantinho para decorar',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static String _roomStageTitle(int level) {
    return switch (level) {
      1 => 'Nv. 1 • Estúdio Inicial',
      2 => 'Nv. 2 • Sala & Café',
      3 => 'Nv. 3 • Duplex Panorâmico',
      _ => 'Nv. 4 • Cobertura dos Sonhos',
    };
  }
}

class _RoomSlotHotspot extends StatelessWidget {
  const _RoomSlotHotspot({
    super.key,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final double left;
  final double top;
  final double width;
  final double height;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: selected
            ? Align(
                alignment: Alignment.topCenter,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentBlueOf(context),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

/// Quadro na parede direita que exibe as fotos reais (`avatarBase64`) dos dois parceiros.
class _WallCouplePhotoFrame extends StatelessWidget {
  const _WallCouplePhotoFrame({
    required this.frameId,
    required this.blueName,
    required this.pinkName,
    required this.selected,
    this.blueAvatarBase64,
    this.pinkAvatarBase64,
  });

  final String frameId;
  final String blueName;
  final String pinkName;
  final bool selected;
  final String? blueAvatarBase64;
  final String? pinkAvatarBase64;

  @override
  Widget build(BuildContext context) {
    final borderColor = switch (frameId) {
      'frame_royal_gold' => const Color(0xFFFFD166),
      'frame_double_polaroid' => Colors.white,
      'frame_xmas_holly' => const Color(0xFF1F7A4C),
      'frame_neon_heart' => const Color(0xFFFF4D9D),
      _ => const Color(0xFF7D5032),
    };
    final bgColor = frameId == 'frame_neon_heart'
        ? const Color(0xFF1A0E2E)
        : frameId == 'frame_double_polaroid'
            ? Colors.white
            : const Color(0xFFFDF6EA);

    return Transform(
      transform: Matrix4.skewY(0.24),
      child: Container(
        padding: EdgeInsets.fromLTRB(
          5,
          5,
          5,
          frameId == 'frame_double_polaroid' ? 10 : 5,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(frameId == 'frame_neon_heart' ? 12 : 6),
          border: Border.all(
            color: selected ? AppColors.accentBlueOf(context) : borderColor,
            width: selected ? 2.6 : 2.2,
          ),
          boxShadow: [
            BoxShadow(
              color: frameId == 'frame_neon_heart'
                  ? const Color(0xFFFF4D9D).withValues(alpha: 0.45)
                  : Colors.black.withValues(alpha: 0.25),
              blurRadius: frameId == 'frame_neon_heart' ? 10 : 5,
              offset: const Offset(2, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoupleAvatarWidget(
              cacheKey: 'room_frame_blue_${blueName}_${blueAvatarBase64?.hashCode ?? 0}',
              initials: blueName.isNotEmpty ? blueName[0] : 'A',
              avatarBase64: blueAvatarBase64,
              radius: 12,
              isBlueTheme: true,
              accentColor: AppColors.primaryBlue,
            ),
            const SizedBox(width: 3),
            CoupleAvatarWidget(
              cacheKey: 'room_frame_pink_${pinkName}_${pinkAvatarBase64?.hashCode ?? 0}',
              initials: pinkName.isNotEmpty ? pinkName[0] : 'B',
              avatarBase64: pinkAvatarBase64,
              radius: 12,
              isBlueTheme: false,
              accentColor: AppColors.primaryPink,
            ),
          ],
        ),
      ),
    );
  }
}

class _CozyRoomIsometricPainter extends CustomPainter {
  _CozyRoomIsometricPainter({
    required this.level,
    required this.t,
    required this.wallId,
    required this.floorId,
    required this.windowId,
    required this.frameId,
    required this.sofaId,
    required this.cornerId,
    required this.tableId,
    required this.petId,
    required this.selectedCategory,
    required this.isDark,
  });

  final int level;
  final double t;
  final String wallId;
  final String floorId;
  final String windowId;
  final String frameId;
  final String sofaId;
  final String cornerId;
  final String tableId;
  final String petId;
  final TreeStoreCategory selectedCategory;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Coordenadas isométricas principais do cômodo em "L"
    final cx = w * 0.50;
    final topApex = Offset(cx, h * 0.08);
    final cornerMid = Offset(cx, h * 0.48);
    final leftTop = Offset(w * 0.10, h * 0.24);
    final leftMid = Offset(w * 0.10, h * 0.66);
    final rightTop = Offset(w * 0.90, h * 0.24);
    final rightMid = Offset(w * 0.90, h * 0.66);
    final floorFront = Offset(cx, h * 0.90);

    // 1. PAREDES + TEXTURAS
    _drawWalls(
      canvas,
      size,
      topApex: topApex,
      cornerMid: cornerMid,
      leftTop: leftTop,
      leftMid: leftMid,
      rightTop: rightTop,
      rightMid: rightMid,
    );

    // 2. PISO ISOMÉTRICO + TAPETE CENTRAL
    _drawFloorAndRug(
      canvas,
      cornerMid: cornerMid,
      leftMid: leftMid,
      rightMid: rightMid,
      floorFront: floorFront,
    );

    // 3. JANELA E PAISAGEM LÁ FORA (na parede esquerda)
    _drawWindow(canvas, size, cx, h);

    // 4. LUZES DE AMBIENTE (Nível 2..4)
    if (level >= 3) {
      _drawStringLights(canvas, leftTop, topApex, rightTop);
    }

    // 5. CANTO PRINCIPAL (SOFÁ / CAMA / POLTRONA)
    _drawSofaSlot(canvas, w, h);

    // 6. CANTO DIREITO (ÁRVORE DE NATAL / LAREIRA / PLANTAS / ESTANTE)
    _drawCornerSlot(canvas, w, h);

    // 7. MESA DE CENTRO & DETALHES
    _drawTableSlot(canvas, w, h);

    // 8. PET & COMPANHEIROS NO CHÃO
    _drawPetSlot(canvas, w, h);
  }

  void _drawWalls(
    Canvas canvas,
    Size size, {
    required Offset topApex,
    required Offset cornerMid,
    required Offset leftTop,
    required Offset leftMid,
    required Offset rightTop,
    required Offset rightMid,
  }) {
    final (leftCol, rightCol) = switch (wallId) {
      'wall_nordic_wood' => (const Color(0xFFDAB88B), const Color(0xFFC9A477)),
      'wall_night_blue' => (const Color(0xFF1A2D54), const Color(0xFF142445)),
      'wall_xmas_pine_green' => (const Color(0xFF1D4E3B), const Color(0xFF163D2E)),
      'wall_rose' => (const Color(0xFFF3C6D3), const Color(0xFFE7B3C3)),
      'wall_rustic_stone' => (const Color(0xFF9C958D), const Color(0xFF878078)),
      'wall_starry_sky' => (const Color(0xFF141736), const Color(0xFF0E1129)),
      'wall_aurora' => (const Color(0xFF0E2B3A), const Color(0xFF0A212E)),
      _ => (const Color(0xFFF4EFE8), const Color(0xFFEAE2D6)),
    };

    final leftWallPath = Path()
      ..moveTo(leftTop.dx, leftTop.dy)
      ..lineTo(topApex.dx, topApex.dy)
      ..lineTo(cornerMid.dx, cornerMid.dy)
      ..lineTo(leftMid.dx, leftMid.dy)
      ..close();

    final rightWallPath = Path()
      ..moveTo(topApex.dx, topApex.dy)
      ..lineTo(rightTop.dx, rightTop.dy)
      ..lineTo(rightMid.dx, rightMid.dy)
      ..lineTo(cornerMid.dx, cornerMid.dy)
      ..close();

    canvas.drawPath(leftWallPath, Paint()..color = leftCol);
    canvas.drawPath(rightWallPath, Paint()..color = rightCol);

    // Texturas sutis nas paredes
    if (wallId == 'wall_white_brick') {
      final brickPaint = Paint()
        ..color = Colors.brown.withValues(alpha: 0.12)
        ..strokeWidth = 1;
      for (var i = 1; i <= 4; i++) {
        final f = i / 5.0;
        canvas.drawLine(
          Offset.lerp(leftTop, leftMid, f)!,
          Offset.lerp(topApex, cornerMid, f)!,
          brickPaint,
        );
        canvas.drawLine(
          Offset.lerp(topApex, cornerMid, f)!,
          Offset.lerp(rightTop, rightMid, f)!,
          brickPaint,
        );
      }
    } else if (wallId == 'wall_starry_sky' || wallId == 'wall_aurora') {
      final starP = Paint()
        ..color = wallId == 'wall_aurora'
            ? const Color(0xFF6EF3C5).withValues(alpha: 0.55)
            : Colors.white.withValues(alpha: 0.65);
      for (var i = 0; i < 14; i++) {
        final sx = leftTop.dx + (rightTop.dx - leftTop.dx) * ((i * 19 % 100) / 100);
        final sy = topApex.dy + 22 + (i * 29 % 65);
        canvas.drawCircle(Offset(sx, sy), 1.4, starP);
      }
    }

    // Rodapés
    final baseboardPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.16)
      ..strokeWidth = 4;
    canvas.drawLine(leftMid, cornerMid, baseboardPaint);
    canvas.drawLine(cornerMid, rightMid, baseboardPaint);
  }

  void _drawFloorAndRug(
    Canvas canvas, {
    required Offset cornerMid,
    required Offset leftMid,
    required Offset rightMid,
    required Offset floorFront,
  }) {
    final floorColor = switch (floorId) {
      'floor_tatami' => const Color(0xFFCBBF8E),
      'floor_marble' => const Color(0xFFE7EDF5),
      _ => const Color(0xFFB88352),
    };

    final floorPath = Path()
      ..moveTo(cornerMid.dx, cornerMid.dy)
      ..lineTo(rightMid.dx, rightMid.dy)
      ..lineTo(floorFront.dx, floorFront.dy)
      ..lineTo(leftMid.dx, leftMid.dy)
      ..close();

    canvas.drawPath(floorPath, Paint()..color = floorColor);

    // Linhas de assoalho isométrico
    final lineP = Paint()
      ..color = Colors.black.withValues(alpha: 0.1)
      ..strokeWidth = 1;
    for (var i = 1; i <= 5; i++) {
      final f = i / 6.0;
      canvas.drawLine(
        Offset.lerp(cornerMid, leftMid, f)!,
        Offset.lerp(rightMid, floorFront, f)!,
        lineP,
      );
    }

    // Tapete Central (quando equipado)
    if (floorId != 'floor_oak_wood' &&
        floorId != 'floor_tatami' &&
        floorId != 'floor_marble') {
      final rugColor = switch (floorId) {
        'floor_cream_rug' => const Color(0xFFF6EFE2),
        'floor_xmas_red_rug' => const Color(0xFFB8252E),
        'floor_starry_rug' => const Color(0xFF283D78),
        'floor_pink_plush' => const Color(0xFFF39AC2),
        'floor_winter_plaid' => const Color(0xFF9C2935),
        _ => const Color(0xFFF6EFE2),
      };
      final center = Offset(
        (leftMid.dx + rightMid.dx) * 0.5,
        (cornerMid.dy + floorFront.dy) * 0.52,
      );
      final rugRect = Rect.fromCenter(center: center, width: 146, height: 64);
      canvas.drawOval(rugRect, Paint()..color = rugColor);
      canvas.drawOval(
        rugRect.deflate(6),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  void _drawWindow(Canvas canvas, Size size, double cx, double h) {
    final w = size.width;
    final winPath = Path()
      ..moveTo(w * 0.23, h * 0.21)
      ..lineTo(w * 0.37, h * 0.16)
      ..lineTo(w * 0.37, h * 0.36)
      ..lineTo(w * 0.23, h * 0.41)
      ..close();

    final skyGrad = switch (windowId) {
      'window_beach_sunset' => [const Color(0xFFFF7A59), const Color(0xFFFFD166)],
      'window_soft_rain' => [const Color(0xFF475B7A), const Color(0xFF7B93B8)],
      'window_full_moon' => [const Color(0xFF0C183B), const Color(0xFF26407A)],
      'window_falling_snow' => [const Color(0xFF233B66), const Color(0xFF6B8BB8)],
      'window_new_year_fireworks' => [const Color(0xFF140D33), const Color(0xFF431E6B)],
      'window_aurora' => [const Color(0xFF092330), const Color(0xFF2BD9A8)],
      _ => [const Color(0xFF67B8FF), const Color(0xFFCDE9FF)],
    };

    canvas.save();
    canvas.clipPath(winPath);
    canvas.drawRect(
      Rect.fromLTWH(w * 0.22, h * 0.15, w * 0.18, h * 0.28),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: skyGrad,
        ).createShader(Rect.fromLTWH(w * 0.22, h * 0.15, w * 0.18, h * 0.28)),
    );

    // Detalhes animados na janela
    if (windowId == 'window_falling_snow') {
      final snowP = Paint()..color = Colors.white.withValues(alpha: 0.9);
      for (var i = 0; i < 10; i++) {
        final sx = w * 0.24 + (i * 11 % 42);
        final sy = h * 0.18 + ((t * 65 + i * 17) % 55);
        canvas.drawCircle(Offset(sx, sy), 1.6, snowP);
      }
    } else if (windowId == 'window_soft_rain') {
      final rainP = Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = 1.2;
      for (var i = 0; i < 8; i++) {
        final rx = w * 0.24 + i * 6;
        final ry = h * 0.18 + ((t * 95 + i * 13) % 52);
        canvas.drawLine(Offset(rx, ry), Offset(rx - 2, ry + 7), rainP);
      }
    } else if (windowId == 'window_full_moon') {
      canvas.drawCircle(
        Offset(w * 0.32, h * 0.23),
        7,
        Paint()..color = const Color(0xFFFFF4C7),
      );
    } else if (windowId == 'window_new_year_fireworks') {
      final fwP = Paint()
        ..color = const Color(0xFFFFD166).withValues(alpha: 0.85)
        ..strokeWidth = 1.4;
      final fc = Offset(w * 0.30, h * 0.24);
      final r = 5 + math.sin(t * math.pi * 2) * 3;
      for (var a = 0; a < 8; a++) {
        final ang = a * math.pi / 4;
        canvas.drawLine(fc, fc + Offset(math.cos(ang) * r, math.sin(ang) * r), fwP);
      }
    }
    canvas.restore();

    // Moldura da janela
    canvas.drawPath(
      winPath,
      Paint()
        ..color = const Color(0xFF6B462B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  void _drawStringLights(
    Canvas canvas,
    Offset leftTop,
    Offset topApex,
    Offset rightTop,
  ) {
    final colors = [
      const Color(0xFFFFD166),
      const Color(0xFFFF6B9D),
      const Color(0xFF56CFE1),
      const Color(0xFF80ED99),
    ];
    for (var i = 1; i < 7; i++) {
      final f = i / 7.0;
      final p1 = Offset.lerp(leftTop, topApex, f)! + const Offset(0, 6);
      final p2 = Offset.lerp(topApex, rightTop, f)! + const Offset(0, 6);
      final glow = 0.55 + 0.45 * math.sin(t * math.pi * 4 + i);
      canvas.drawCircle(
        p1,
        3.2,
        Paint()..color = colors[i % colors.length].withValues(alpha: glow),
      );
      canvas.drawCircle(
        p2,
        3.2,
        Paint()..color = colors[(i + 1) % colors.length].withValues(alpha: glow),
      );
    }
  }

  void _drawSofaSlot(Canvas canvas, double w, double h) {
    final baseCol = switch (sofaId) {
      'sofa_emerald_green' => const Color(0xFF217A58),
      'sofa_japanese_futon' => const Color(0xFFE5D4B3),
      'sofa_reading_chair' => const Color(0xFF7B5EA7),
      'sofa_xmas_red' => const Color(0xFFC1272D),
      'sofa_cloud_bed' => const Color(0xFFF3F6FC),
      'sofa_hammock' => const Color(0xFFF2B572),
      _ => const Color(0xFFF2E6D6),
    };
    final shadowCol = Color.lerp(baseCol, Colors.black, 0.22)!;

    // Sombra no chão
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.28, h * 0.60), width: 88, height: 34),
      Paint()..color = Colors.black.withValues(alpha: 0.16),
    );

    // Base isométrica do sofá/cama
    final seatPath = Path()
      ..moveTo(w * 0.18, h * 0.54)
      ..lineTo(w * 0.34, h * 0.47)
      ..lineTo(w * 0.40, h * 0.52)
      ..lineTo(w * 0.24, h * 0.59)
      ..close();
    canvas.drawPath(seatPath, Paint()..color = baseCol);

    final backPath = Path()
      ..moveTo(w * 0.18, h * 0.54)
      ..lineTo(w * 0.18, h * 0.43)
      ..lineTo(w * 0.34, h * 0.36)
      ..lineTo(w * 0.34, h * 0.47)
      ..close();
    canvas.drawPath(backPath, Paint()..color = shadowCol);

    // Almofada fofa
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.26, h * 0.49), width: 18, height: 14),
        const Radius.circular(5),
      ),
      Paint()..color = AppColors.primaryPink.withValues(alpha: 0.85),
    );
  }

  void _drawCornerSlot(Canvas canvas, double w, double h) {
    final cx = w * 0.75;
    final baseY = h * 0.60;

    // Sombra suave
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, baseY + 6), width: 58, height: 22),
      Paint()..color = Colors.black.withValues(alpha: 0.16),
    );

    if (cornerId == 'corner_xmas_pine_lit' ||
        cornerId == 'corner_snow_pine_gifts') {
      final isSnow = cornerId == 'corner_snow_pine_gifts';
      final pineCol = isSnow ? const Color(0xFF28664E) : const Color(0xFF1C6B3B);
      for (var i = 0; i < 3; i++) {
        final top = Offset(cx, baseY - 82 + i * 20);
        final halfW = 18.0 + i * 9;
        final tri = Path()
          ..moveTo(top.dx, top.dy)
          ..lineTo(top.dx + halfW, top.dy + 28)
          ..lineTo(top.dx - halfW, top.dy + 28)
          ..close();
        canvas.drawPath(tri, Paint()..color = pineCol);
        if (isSnow) {
          final cap = Path()
            ..moveTo(top.dx, top.dy)
            ..lineTo(top.dx + halfW * 0.6, top.dy + 11)
            ..lineTo(top.dx - halfW * 0.6, top.dy + 11)
            ..close();
          canvas.drawPath(cap, Paint()..color = Colors.white);
        }
      }
      // Estrela no topo + luzes piscando
      canvas.drawCircle(
        Offset(cx, baseY - 85),
        5.5,
        Paint()..color = const Color(0xFFFFD166),
      );
      for (var b = 0; b < 6; b++) {
        final alpha = 0.55 + 0.45 * math.sin(t * math.pi * 4 + b);
        canvas.drawCircle(
          Offset(cx - 10 + (b % 3) * 10, baseY - 60 + (b ~/ 3) * 20),
          2.8,
          Paint()
            ..color = (b.isEven
                    ? const Color(0xFFFF4D6D)
                    : const Color(0xFFFFD166))
                .withValues(alpha: alpha),
        );
      }
    } else if (cornerId == 'corner_xmas_fireplace') {
      // Lareira + Fogo animado + Meias
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, baseY - 26), width: 54, height: 52),
          const Radius.circular(6),
        ),
        Paint()..color = const Color(0xFF8C4630),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, baseY - 14), width: 28, height: 24),
          const Radius.circular(4),
        ),
        Paint()..color = const Color(0xFF231715),
      );
      final flameH = 12 + math.sin(t * math.pi * 6) * 3;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, baseY - 9),
          width: 14,
          height: flameH,
        ),
        Paint()..color = const Color(0xFFFF8C2B),
      );
      // Meias de Natal penduradas
      canvas.drawRect(
        Rect.fromLTWH(cx - 18, baseY - 48, 8, 12),
        Paint()..color = const Color(0xFFD90429),
      );
      canvas.drawRect(
        Rect.fromLTWH(cx + 10, baseY - 48, 8, 12),
        Paint()..color = const Color(0xFF2B9348),
      );
    } else if (cornerId == 'corner_mini_cherry') {
      canvas.drawRect(
        Rect.fromCenter(center: Offset(cx, baseY - 8), width: 18, height: 18),
        Paint()..color = const Color(0xFFC96444),
      );
      canvas.drawCircle(
        Offset(cx, baseY - 42),
        24,
        Paint()..color = const Color(0xFFFFA6C9),
      );
    } else if (cornerId == 'corner_bookshelf' || cornerId == 'corner_coffee_nook') {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, baseY - 30), width: 44, height: 60),
          const Radius.circular(5),
        ),
        Paint()..color = const Color(0xFF7D5032),
      );
      canvas.drawRect(
        Rect.fromLTWH(cx - 16, baseY - 48, 32, 10),
        Paint()..color = const Color(0xFFE9C46A),
      );
      canvas.drawRect(
        Rect.fromLTWH(cx - 16, baseY - 30, 32, 10),
        Paint()..color = const Color(0xFF4CC9F0),
      );
    } else if (cornerId == 'corner_floor_lamp') {
      canvas.drawLine(
        Offset(cx, baseY),
        Offset(cx, baseY - 58),
        Paint()
          ..color = const Color(0xFF495057)
          ..strokeWidth = 3,
      );
      canvas.drawCircle(
        Offset(cx, baseY - 62),
        14,
        Paint()..color = const Color(0xFFFFE599),
      );
    } else {
      // corner_monstera
      canvas.drawRect(
        Rect.fromCenter(center: Offset(cx, baseY - 8), width: 20, height: 18),
        Paint()..color = const Color(0xFFC96444),
      );
      canvas.drawCircle(
        Offset(cx - 8, baseY - 34),
        13,
        Paint()..color = const Color(0xFF2D8A56),
      );
      canvas.drawCircle(
        Offset(cx + 8, baseY - 38),
        14,
        Paint()..color = const Color(0xFF39A96B),
      );
    }
  }

  void _drawTableSlot(Canvas canvas, double w, double h) {
    final cx = w * 0.48;
    final cy = h * 0.65;

    // Tampo isométrico da mesa
    final top = Path()
      ..moveTo(cx, cy - 12)
      ..lineTo(cx + 28, cy)
      ..lineTo(cx, cy + 12)
      ..lineTo(cx - 28, cy)
      ..close();
    canvas.drawPath(top, Paint()..color = const Color(0xFF9C6644));

    if (tableId == 'table_xmas_gifts') {
      canvas.drawRect(
        Rect.fromCenter(center: Offset(cx - 6, cy - 6), width: 14, height: 14),
        Paint()..color = const Color(0xFFD90429),
      );
      canvas.drawRect(
        Rect.fromCenter(center: Offset(cx + 8, cy - 4), width: 12, height: 12),
        Paint()..color = const Color(0xFF2B9348),
      );
    } else if (tableId == 'table_cake_candles') {
      canvas.drawCircle(
        Offset(cx, cy - 4),
        9,
        Paint()..color = const Color(0xFFFFB5C2),
      );
      canvas.drawCircle(
        Offset(cx, cy - 12),
        2.5,
        Paint()..color = const Color(0xFFFFD166),
      );
    } else if (tableId == 'table_vinyl_player') {
      canvas.drawCircle(
        Offset(cx, cy - 2),
        8,
        Paint()..color = const Color(0xFF1D1E26),
      );
    } else if (tableId == 'table_flower_bouquet') {
      canvas.drawCircle(
        Offset(cx, cy - 8),
        8,
        Paint()..color = const Color(0xFFFF70A6),
      );
    } else {
      // Canecas / Biscoitos
      canvas.drawCircle(
        Offset(cx - 6, cy - 3),
        4,
        Paint()..color = AppColors.primaryBlue,
      );
      canvas.drawCircle(
        Offset(cx + 6, cy - 3),
        4,
        Paint()..color = AppColors.primaryPink,
      );
    }
  }

  void _drawPetSlot(Canvas canvas, double w, double h) {
    final cx = w * 0.60;
    final cy = h * 0.76;
    final breath = 1.0 + math.sin(t * math.pi * 2) * 0.05;

    if (petId == 'pet_mini_snowman') {
      canvas.drawCircle(Offset(cx, cy), 9, Paint()..color = Colors.white);
      canvas.drawCircle(Offset(cx, cy - 12), 7, Paint()..color = Colors.white);
      canvas.drawRect(
        Rect.fromLTWH(cx - 6, cy - 8, 12, 3),
        Paint()..color = const Color(0xFFD90429),
      );
    } else if (petId == 'pet_floor_lanterns') {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, cy - 4), width: 14, height: 18),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xFFFFD166),
      );
    } else {
      final petColor = switch (petId) {
        'pet_caramel_dog' => const Color(0xFFD98A4E),
        'pet_xmas_reindeer' => const Color(0xFFA46338),
        'pet_couple_bunnies' => Colors.white,
        'pet_floor_cushions' => AppColors.primaryPink,
        _ => const Color(0xFFF4A261),
      };
      canvas.save();
      canvas.translate(cx, cy);
      canvas.scale(breath);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 22, height: 14),
        Paint()..color = petColor,
      );
      canvas.drawCircle(const Offset(-7, -5), 6, Paint()..color = petColor);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CozyRoomIsometricPainter oldDelegate) {
    return oldDelegate.t != t ||
        oldDelegate.level != level ||
        oldDelegate.wallId != wallId ||
        oldDelegate.floorId != floorId ||
        oldDelegate.windowId != windowId ||
        oldDelegate.frameId != frameId ||
        oldDelegate.sofaId != sofaId ||
        oldDelegate.cornerId != cornerId ||
        oldDelegate.tableId != tableId ||
        oldDelegate.petId != petId ||
        oldDelegate.selectedCategory != selectedCategory ||
        oldDelegate.isDark != isDark;
  }
}

/// Miniatura vetorial limpa (44x44, zero emoji) para cada móvel/item do Cantinho.
class CoupleRoomItemThumbnail extends StatelessWidget {
  const CoupleRoomItemThumbnail({
    super.key,
    required this.item,
    this.size = 44,
  });

  final CoupleTreeItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = switch (item.category) {
      TreeStoreCategory.wall => const Color(0xFF7B9ACC),
      TreeStoreCategory.floor => const Color(0xFFC98A5B),
      TreeStoreCategory.window => const Color(0xFF56CFE1),
      TreeStoreCategory.frame => const Color(0xFFFFD166),
      TreeStoreCategory.sofa => const Color(0xFFF078B5),
      TreeStoreCategory.corner =>
        item.isChristmasItem ? const Color(0xFF2D935C) : const Color(0xFF4CA862),
      TreeStoreCategory.table => const Color(0xFF9C6644),
      TreeStoreCategory.pet => const Color(0xFFF4A261),
    };

    final icon = switch (item.category) {
      TreeStoreCategory.wall => Icons.wallpaper_rounded,
      TreeStoreCategory.floor => Icons.grid_on_rounded,
      TreeStoreCategory.window => Icons.window_rounded,
      TreeStoreCategory.frame => Icons.photo_library_rounded,
      TreeStoreCategory.sofa => Icons.weekend_rounded,
      TreeStoreCategory.corner =>
        item.isChristmasItem ? Icons.park_rounded : Icons.deck_rounded,
      TreeStoreCategory.table => Icons.coffee_rounded,
      TreeStoreCategory.pet => Icons.pets_rounded,
    };

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Icon(icon, color: color, size: size * 0.54),
    );
  }
}
