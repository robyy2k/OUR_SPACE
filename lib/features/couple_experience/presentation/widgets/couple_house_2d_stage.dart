import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/couple_avatar_widget.dart';
import '../../data/models/couple_house_model.dart';

/// Cache global do spritesheet `assets/room_sprites/Pixel_Interiors/Interior.png`.
class InteriorSpriteCache {
  InteriorSpriteCache._();

  static ui.Image? _image;
  static Future<ui.Image?>? _loading;

  static ui.Image? get cachedImage => _image;

  static Future<ui.Image?> ensureLoaded() {
    if (_image != null) return Future.value(_image);
    _loading ??= _loadInternal();
    return _loading!;
  }

  static Future<ui.Image?> _loadInternal() async {
    try {
      final data = await rootBundle.load(
        'assets/room_sprites/Pixel_Interiors/Interior.png',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final frame = await codec.getNextFrame();
      _image = frame.image;
      return _image;
    } catch (_) {
      return null;
    }
  }
}

/// Palco da Casa 2D Top-Down em Pixel Art (FilterQuality.none) com
/// bonequinhos vivos, expansão de cômodos por nível, quadros com fotos reais
/// do casal e animação de entrega (`DeliveryUnboxingAnimation`).
class CoupleHouse2DStage extends StatefulWidget {
  const CoupleHouse2DStage({
    super.key,
    required this.level,
    required this.equippedItemIds,
    required this.blueName,
    required this.pinkName,
    required this.blueCharacter,
    required this.pinkCharacter,
    this.blueAvatarBase64,
    this.pinkAvatarBase64,
    this.newlyPurchasedItemId,
    this.purchaseCounter = 0,
    this.onOpenCharacterEditor,
  });

  final int level;
  final List<String> equippedItemIds;
  final String blueName;
  final String pinkName;
  final CharacterConfig blueCharacter;
  final CharacterConfig pinkCharacter;
  final String? blueAvatarBase64;
  final String? pinkAvatarBase64;
  final String? newlyPurchasedItemId;
  final int purchaseCounter;
  final VoidCallback? onOpenCharacterEditor;

  @override
  State<CoupleHouse2DStage> createState() => _CoupleHouse2DStageState();
}

class _CoupleHouse2DStageState extends State<CoupleHouse2DStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  ui.Image? _spriteSheet;

  // Estado autônomo dos dois bonequinhos (coordenadas normalizadas 0..1)
  Offset _bluePos = const Offset(0.36, 0.48);
  Offset _blueTarget = const Offset(0.45, 0.56);
  Offset _pinkPos = const Offset(0.62, 0.52);
  Offset _pinkTarget = const Offset(0.54, 0.58);
  bool _blueFacingRight = true;
  bool _pinkFacingRight = false;
  int _walkTick = 0;

  // Animação de abraço ao tocar em um bonequinho
  double _hugTimer = 0.0;
  String? _blueBubble;
  String? _pinkBubble;

  // Animação de entrega de móvel novo (`DeliveryUnboxingAnimation`)
  String? _deliveringItemId;
  Offset? _deliveryPos;
  double _deliveryProgress = 0.0; // 0.0 .. 1.0 (queda -> abertura -> festa)

  DateTime _lastFrame = DateTime.now();
  final math.Random _rng = math.Random();
  double _aiTimer = 0.0;

  @override
  void initState() {
    super.initState();
    _spriteSheet = InteriorSpriteCache.cachedImage;
    if (_spriteSheet == null) {
      InteriorSpriteCache.ensureLoaded().then((img) {
        if (mounted && img != null) {
          setState(() => _spriteSheet = img);
        }
      });
    }
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )
      ..addListener(_onTick)
      ..repeat();
  }

  @override
  void didUpdateWidget(covariant CoupleHouse2DStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.purchaseCounter != oldWidget.purchaseCounter &&
        widget.newlyPurchasedItemId != null) {
      final item = findHouseItemById(widget.newlyPurchasedItemId!);
      if (item != null) {
        _startDeliveryUnboxing(item);
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _startDeliveryUnboxing(HouseFurnitureItem item) {
    setState(() {
      _deliveringItemId = item.id;
      _deliveryPos = item.defaultPos;
      _deliveryProgress = 0.001;
      _blueTarget = Offset(
        (item.defaultPos.dx - 0.09).clamp(0.14, 0.86),
        (item.defaultPos.dy + 0.08).clamp(0.28, 0.82),
      );
      _pinkTarget = Offset(
        (item.defaultPos.dx + 0.09).clamp(0.14, 0.86),
        (item.defaultPos.dy + 0.08).clamp(0.28, 0.82),
      );
      _blueBubble = 'Novo móvel! ✨';
      _pinkBubble = 'Amei! ❤️';
    });
  }

  void _triggerCoupleHug() {
    final mid = Offset(
      ((_bluePos.dx + _pinkPos.dx) * 0.5).clamp(0.22, 0.78),
      ((_bluePos.dy + _pinkPos.dy) * 0.5).clamp(0.32, 0.78),
    );
    setState(() {
      _blueTarget = Offset(mid.dx - 0.04, mid.dy);
      _pinkTarget = Offset(mid.dx + 0.04, mid.dy);
      _hugTimer = 3.2;
      _blueBubble = 'Te amo! ❤️';
      _pinkBubble = 'Saudade! 💕';
    });
  }

  void _onTick() {
    final now = DateTime.now();
    final dt = (now.difference(_lastFrame).inMilliseconds / 1000.0).clamp(
      0.001,
      0.05,
    );
    _lastFrame = now;
    _walkTick++;

    // Atualiza entrega de móvel novo
    if (_deliveringItemId != null && _deliveryProgress > 0) {
      _deliveryProgress += dt * 0.42; // ~2.4s de animação completa
      if (_deliveryProgress >= 1.0) {
        _deliveringItemId = null;
        _deliveryPos = null;
        _deliveryProgress = 0.0;
        _blueBubble = null;
        _pinkBubble = null;
      }
    }

    // Atualiza abraço
    if (_hugTimer > 0) {
      _hugTimer -= dt;
      if (_hugTimer <= 0) {
        _hugTimer = 0;
        if (_deliveringItemId == null) {
          _blueBubble = null;
          _pinkBubble = null;
        }
      }
    }

    // Move os bonequinhos suavemente em direção ao alvo
    _bluePos = _stepTowards(
      _bluePos,
      _blueTarget,
      dt * 0.14,
      onDir: (dx) => _blueFacingRight = dx >= 0,
    );
    _pinkPos = _stepTowards(
      _pinkPos,
      _pinkTarget,
      dt * 0.14,
      onDir: (dx) => _pinkFacingRight = dx >= 0,
    );

    // Rotina autônoma quando não há entrega/abraço ativo
    if (_deliveringItemId == null && _hugTimer <= 0) {
      _aiTimer += dt;
      if (_aiTimer > 3.6) {
        _aiTimer = 0.0;
        _pickNextAutonomousTargets();
      }
    }

    if (mounted) setState(() {});
  }

  Offset _stepTowards(
    Offset cur,
    Offset target,
    double maxStep, {
    required ValueChanged<double> onDir,
  }) {
    final diff = target - cur;
    final dist = diff.distance;
    if (dist <= maxStep || dist < 0.004) return target;
    onDir(diff.dx);
    return cur + (diff / dist) * maxStep;
  }

  void _pickNextAutonomousTargets() {
    final equipped = widget.equippedItemIds
        .map(findHouseItemById)
        .whereType<HouseFurnitureItem>()
        .where((i) => !i.isRugItem)
        .toList();

    if (equipped.isNotEmpty && _rng.nextDouble() < 0.72) {
      final item = equipped[_rng.nextInt(equipped.length)];
      final base = item.defaultPos;
      final ty = item.isWallItem ? 0.28 : (base.dy + 0.08).clamp(0.28, 0.80);
      _blueTarget = Offset((base.dx - 0.05).clamp(0.14, 0.86), ty);
      _pinkTarget = Offset((base.dx + 0.05).clamp(0.14, 0.86), ty);

      switch (item.interaction) {
        case FurnitureInteraction.coffee:
          _blueBubble = 'Café? ☕';
          _pinkBubble = 'Sim! 🍰';
          break;
        case FurnitureInteraction.read:
          _blueBubble = 'Lendo 📖';
          _pinkBubble = null;
          break;
        case FurnitureInteraction.admire:
          _pinkBubble = 'Nossa foto! 🥰';
          _blueBubble = null;
          break;
        case FurnitureInteraction.rest:
        case FurnitureInteraction.none:
          _blueBubble = null;
          _pinkBubble = null;
          break;
      }
    } else {
      _blueBubble = null;
      _pinkBubble = null;
      _blueTarget = Offset(
        0.18 + _rng.nextDouble() * 0.64,
        0.30 + _rng.nextDouble() * 0.48,
      );
      _pinkTarget = Offset(
        0.18 + _rng.nextDouble() * 0.64,
        0.30 + _rng.nextDouble() * 0.48,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final equippedItems = widget.equippedItemIds
        .map(findHouseItemById)
        .whereType<HouseFurnitureItem>()
        .toList();

    final hasFrame = equippedItems.any(
      (i) => i.category == HouseFurnitureCategory.frames,
    );

    return Container(
      key: const ValueKey('couple_house_2d_stage'),
      height: 315,
      decoration: BoxDecoration(
        color: const Color(0xFF2B211E),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              final local = details.localPosition;
              final norm = Offset(local.dx / w, local.dy / h);
              if ((norm - _bluePos).distance < 0.16 ||
                  (norm - _pinkPos).distance < 0.16) {
                _triggerCoupleHug();
              } else {
                setState(() {
                  _blueTarget = Offset(
                    norm.dx.clamp(0.14, 0.86),
                    norm.dy.clamp(0.28, 0.82),
                  );
                });
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Casa Top-Down Pixel Art + Móveis + Bonequinhos (FilterQuality.none)
                CustomPaint(
                  painter: _CoupleHouse2DPainter(
                    level: widget.level,
                    spriteSheet: _spriteSheet,
                    equippedItems: equippedItems,
                    bluePos: _bluePos,
                    pinkPos: _pinkPos,
                    blueMoving: (_blueTarget - _bluePos).distance > 0.01,
                    pinkMoving: (_pinkTarget - _pinkPos).distance > 0.01,
                    blueFacingRight: _blueFacingRight,
                    pinkFacingRight: _pinkFacingRight,
                    walkFrame: (_walkTick ~/ 10) % 2,
                    blueCharacter: widget.blueCharacter,
                    pinkCharacter: widget.pinkCharacter,
                    blueBubble: _blueBubble,
                    pinkBubble: _pinkBubble,
                    hugging: _hugTimer > 0,
                    deliveringItemId: _deliveringItemId,
                    deliveryPos: _deliveryPos,
                    deliveryProgress: _deliveryProgress,
                  ),
                  child: const SizedBox.expand(),
                ),

                // 2. Fotos Reais do Casal dentro dos Quadros Pixel Art na Parede
                if (hasFrame)
                  Positioned(
                    left: w * 0.52 - 28,
                    top: h * 0.06,
                    child: Container(
                      key: const ValueKey('house_wall_couple_photos'),
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7D5032),
                        border: Border.all(
                          color: const Color(0xFF3E2414),
                          width: 2,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CoupleAvatarWidget(
                            cacheKey:
                                'house_blue_${widget.blueName}_${widget.blueAvatarBase64?.hashCode ?? 0}',
                            initials: widget.blueName.isNotEmpty
                                ? widget.blueName[0]
                                : 'A',
                            avatarBase64: widget.blueAvatarBase64,
                            radius: 10,
                            isBlueTheme: true,
                          ),
                          const SizedBox(width: 3),
                          CoupleAvatarWidget(
                            cacheKey:
                                'house_pink_${widget.pinkName}_${widget.pinkAvatarBase64?.hashCode ?? 0}',
                            initials: widget.pinkName.isNotEmpty
                                ? widget.pinkName[0]
                                : 'B',
                            avatarBase64: widget.pinkAvatarBase64,
                            radius: 10,
                            isBlueTheme: false,
                          ),
                        ],
                      ),
                    ),
                  ),

                // 3. Badge do Nível / Expansão da Casa
                Positioned(
                  top: 10,
                  left: 10,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.58),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _houseLevelTitle(widget.level),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),

                // 4. Botão "Meu Bonequinho"
                if (widget.onOpenCharacterEditor != null)
                  Positioned(
                    top: 8,
                    right: 10,
                    child: Material(
                      color: AppColors.accentBlueOf(context),
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        key: const ValueKey('open_character_editor_btn'),
                        onTap: widget.onOpenCharacterEditor,
                        borderRadius: BorderRadius.circular(999),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.face_retouching_natural_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Meu Bonequinho',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // 5. Dica sutil na base
                Positioned(
                  bottom: 8,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        key: const ValueKey('house_2d_hud_hint'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.50),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Toque em um bonequinho para dar um abraço ❤️',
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
            ),
          );
        },
      ),
    );
  }

  static String _houseLevelTitle(int level) {
    return switch (level) {
      1 => 'Nv. 1 • Quarto Inicial',
      2 => 'Nv. 2 • Quarto + Sala & Café',
      3 => 'Nv. 3 • Casa + Biblioteca',
      _ => 'Nv. 4 • Casa Completa + Varanda',
    };
  }
}

class _CoupleHouse2DPainter extends CustomPainter {
  _CoupleHouse2DPainter({
    required this.level,
    required this.spriteSheet,
    required this.equippedItems,
    required this.bluePos,
    required this.pinkPos,
    required this.blueMoving,
    required this.pinkMoving,
    required this.blueFacingRight,
    required this.pinkFacingRight,
    required this.walkFrame,
    required this.blueCharacter,
    required this.pinkCharacter,
    required this.blueBubble,
    required this.pinkBubble,
    required this.hugging,
    required this.deliveringItemId,
    required this.deliveryPos,
    required this.deliveryProgress,
  });

  final int level;
  final ui.Image? spriteSheet;
  final List<HouseFurnitureItem> equippedItems;
  final Offset bluePos;
  final Offset pinkPos;
  final bool blueMoving;
  final bool pinkMoving;
  final bool blueFacingRight;
  final bool pinkFacingRight;
  final int walkFrame;
  final CharacterConfig blueCharacter;
  final CharacterConfig pinkCharacter;
  final String? blueBubble;
  final String? pinkBubble;
  final bool hugging;
  final String? deliveringItemId;
  final Offset? deliveryPos;
  final double deliveryProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. PISO & PAREDES TOP-DOWN PIXEL ART (expande conforme nível 1..4)
    _drawFloorAndWalls(canvas, w, h);

    // 2. TAPETES (sempre no chão abaixo de móveis e bonequinhos)
    for (final item in equippedItems.where((i) => i.isRugItem)) {
      _drawFurnitureSprite(canvas, item, w, h);
    }

    // 3. ITENS DE PAREDE (Janelas, Relógio, Quadros)
    for (final item in equippedItems.where((i) => i.isWallItem)) {
      _drawFurnitureSprite(canvas, item, w, h);
    }

    // 4. ORDENAÇÃO POR PROFUNDIDADE Y (Móveis de chão + Bonequinhos)
    final renderables = <_YRenderable>[];
    for (final item
        in equippedItems.where((i) => !i.isRugItem && !i.isWallItem)) {
      // Se o item está no meio da queda da caixa de entrega, só aparece após abrir (t >= 0.55)
      if (item.id == deliveringItemId && deliveryProgress < 0.55) {
        continue;
      }
      renderables.add(
        _YRenderable(
          y: item.defaultPos.dy * h,
          draw: () => _drawFurnitureSprite(canvas, item, w, h),
        ),
      );
    }

    renderables.add(
      _YRenderable(
        y: bluePos.dy * h,
        draw: () => PixelChibiPainter.drawChibi(
          canvas,
          center: Offset(bluePos.dx * w, bluePos.dy * h),
          config: blueCharacter,
          pixelSize: 2.2,
          walkFrame: blueMoving ? walkFrame : -1,
          facingRight: blueFacingRight,
          bubbleText: blueBubble,
        ),
      ),
    );

    renderables.add(
      _YRenderable(
        y: pinkPos.dy * h,
        draw: () => PixelChibiPainter.drawChibi(
          canvas,
          center: Offset(pinkPos.dx * w, pinkPos.dy * h),
          config: pinkCharacter,
          pixelSize: 2.2,
          walkFrame: pinkMoving ? walkFrame : -1,
          facingRight: pinkFacingRight,
          bubbleText: pinkBubble,
        ),
      ),
    );

    renderables.sort((a, b) => a.y.compareTo(b.y));
    for (final r in renderables) {
      r.draw();
    }

    // 5. CORAÇÕES FLUTUANTES NO ABRAÇO
    if (hugging) {
      final mid = Offset(
        (bluePos.dx + pinkPos.dx) * 0.5 * w,
        (bluePos.dy + pinkPos.dy) * 0.5 * h - 38,
      );
      _drawPixelHeart(canvas, mid + const Offset(-8, -6), 2.0);
      _drawPixelHeart(canvas, mid + const Offset(8, -14), 1.6);
    }

    // 6. ANIMAÇÃO DE ENTREGA DE MÓVEL NOVO (DeliveryUnboxingAnimation)
    if (deliveringItemId != null && deliveryPos != null) {
      _drawDeliveryUnboxing(
        canvas,
        Offset(deliveryPos!.dx * w, deliveryPos!.dy * h),
        deliveryProgress,
      );
    }
  }

  void _drawFloorAndWalls(Canvas canvas, double w, double h) {
    final wallH = h * 0.22;
    // Parede superior de madeira aconchegante
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, wallH),
      Paint()
        ..color = const Color(0xFFF3DEC0)
        ..isAntiAlias = false,
    );
    // Moldura superior e rodapé
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, 10),
      Paint()
        ..color = const Color(0xFF6B452B)
        ..isAntiAlias = false,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, wallH - 8, w, 8),
      Paint()
        ..color = const Color(0xFF8C5B38)
        ..isAntiAlias = false,
    );

    // Assoalho de madeira pixel art
    canvas.drawRect(
      Rect.fromLTWH(0, wallH, w, h - wallH),
      Paint()
        ..color = const Color(0xFFC9925D)
        ..isAntiAlias = false,
    );

    final plankPaint = Paint()
      ..color = const Color(0xFFB37B48)
      ..strokeWidth = 2
      ..isAntiAlias = false;
    for (var y = wallH + 16; y < h; y += 16) {
      canvas.drawLine(Offset(0, y), Offset(w, y), plankPaint);
    }

    // Divisão / expansão de cômodos conforme Nível 1..4
    if (level == 1) {
      // Área direita ainda em construção/sombreada no Nível 1
      canvas.drawRect(
        Rect.fromLTWH(w * 0.72, wallH, w * 0.28, h - wallH),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.28)
          ..isAntiAlias = false,
      );
    } else if (level >= 3) {
      // Tapete / piso especial da Biblioteca (Nv.3+)
      canvas.drawRect(
        Rect.fromLTWH(w * 0.68, wallH, w * 0.32, h * 0.30),
        Paint()
          ..color = const Color(0xFFAE7643)
          ..isAntiAlias = false,
      );
    }

    if (level >= 4) {
      // Varanda / Jardim de Inverno na lateral direita (Nv.4)
      canvas.drawRect(
        Rect.fromLTWH(w * 0.84, h * 0.56, w * 0.16, h * 0.44),
        Paint()
          ..color = const Color(0xFF5C9E64)
          ..isAntiAlias = false,
      );
    }

    // Bordas laterais de madeira da casa
    final borderWall = Paint()
      ..color = const Color(0xFF6B452B)
      ..isAntiAlias = false;
    canvas.drawRect(Rect.fromLTWH(0, 0, 8, h), borderWall);
    canvas.drawRect(Rect.fromLTWH(w - 8, 0, 8, h), borderWall);
    canvas.drawRect(Rect.fromLTWH(0, h - 8, w, 8), borderWall);
  }

  void _drawFurnitureSprite(
    Canvas canvas,
    HouseFurnitureItem item,
    double w,
    double h,
  ) {
    final center = Offset(item.defaultPos.dx * w, item.defaultPos.dy * h);
    final dstW = item.spriteRect.width * item.scale;
    final dstH = item.spriteRect.height * item.scale;
    final dst = Rect.fromCenter(center: center, width: dstW, height: dstH);

    // Sombra suave no chão
    if (!item.isWallItem && !item.isRugItem) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(center.dx, dst.bottom - 3),
          width: dstW * 0.82,
          height: 10,
        ),
        Paint()..color = Colors.black.withValues(alpha: 0.22),
      );
    }

    if (spriteSheet != null) {
      canvas.drawImageRect(
        spriteSheet!,
        item.spriteRect,
        dst,
        Paint()
          ..filterQuality = FilterQuality.none
          ..isAntiAlias = false,
      );
    } else {
      // Fallback nítido em pixel art para testes unitários sem decode assíncrono
      canvas.drawRect(
        dst,
        Paint()
          ..color = const Color(0xFF8C5B38)
          ..isAntiAlias = false,
      );
    }
  }

  void _drawDeliveryUnboxing(Canvas canvas, Offset target, double p) {
    if (p < 0.35) {
      // Fase 1: Caixa caindo do topo com sombra crescente
      final fallT = (p / 0.35).clamp(0.0, 1.0);
      final dropY = target.dy - (1.0 - fallT) * 90;
      canvas.drawOval(
        Rect.fromCenter(
          center: target + const Offset(0, 14),
          width: 28 * fallT,
          height: 10 * fallT,
        ),
        Paint()..color = Colors.black.withValues(alpha: 0.3),
      );
      _drawParcelBox(canvas, Offset(target.dx, dropY), open: false);
    } else if (p < 0.65) {
      // Fase 2: Caixa balançando e abrindo com partículas douradas
      final shake = math.sin(p * 60) * 4.0;
      _drawParcelBox(canvas, Offset(target.dx + shake, target.dy), open: p > 0.52);
      for (var i = 0; i < 6; i++) {
        final ang = (i / 6) * math.pi * 2;
        final dist = (p - 0.35) * 90;
        canvas.drawRect(
          Rect.fromCenter(
            center: target + Offset(math.cos(ang) * dist, math.sin(ang) * dist),
            width: 5,
            height: 5,
          ),
          Paint()
            ..color = const Color(0xFFFFD166)
            ..isAntiAlias = false,
        );
      }
    } else {
      // Fase 3: Corações e estrelas comemorando o móvel novo
      final floatUp = (p - 0.65) * 45;
      _drawPixelHeart(canvas, target + Offset(-12, -16 - floatUp), 2.0);
      _drawPixelHeart(canvas, target + Offset(12, -24 - floatUp), 1.6);
    }
  }

  void _drawParcelBox(Canvas canvas, Offset center, {required bool open}) {
    final boxRect = Rect.fromCenter(center: center, width: 28, height: 24);
    canvas.drawRect(
      boxRect,
      Paint()
        ..color = const Color(0xFFD49B54)
        ..isAntiAlias = false,
    );
    canvas.drawRect(
      boxRect,
      Paint()
        ..color = const Color(0xFF5C3A21)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..isAntiAlias = false,
    );
    // Fita vermelha do presente
    canvas.drawRect(
      Rect.fromCenter(center: center, width: 6, height: 24),
      Paint()
        ..color = const Color(0xFFD90429)
        ..isAntiAlias = false,
    );
    if (!open) {
      canvas.drawRect(
        Rect.fromCenter(center: center, width: 28, height: 6),
        Paint()
          ..color = const Color(0xFFD90429)
          ..isAntiAlias = false,
      );
    }
  }

  void _drawPixelHeart(Canvas canvas, Offset center, double px) {
    final p = Paint()
      ..color = const Color(0xFFFF4D6D)
      ..isAntiAlias = false;
    canvas.drawRect(Rect.fromLTWH(center.dx - 2 * px, center.dy - px, px, px), p);
    canvas.drawRect(Rect.fromLTWH(center.dx + px, center.dy - px, px, px), p);
    canvas.drawRect(Rect.fromLTWH(center.dx - 3 * px, center.dy, 7 * px, px), p);
    canvas.drawRect(Rect.fromLTWH(center.dx - 2 * px, center.dy + px, 5 * px, px), p);
    canvas.drawRect(Rect.fromLTWH(center.dx - px, center.dy + 2 * px, 3 * px, px), p);
    canvas.drawRect(Rect.fromLTWH(center.dx, center.dy + 3 * px, px, px), p);
  }

  @override
  bool shouldRepaint(covariant _CoupleHouse2DPainter oldDelegate) => true;
}

class _YRenderable {
  _YRenderable({required this.y, required this.draw});
  final double y;
  final VoidCallback draw;
}

/// Renderizador de bonequinho chibi em pixel art (`isAntiAlias = false`),
/// reutilizado na Casa 2D e na prévia ampliada do `CoupleAvatarEditorSheet`.
class PixelChibiPainter {
  static void drawChibi(
    Canvas canvas, {
    required Offset center,
    required CharacterConfig config,
    double pixelSize = 2.2,
    int walkFrame = -1,
    bool facingRight = true,
    String? bubbleText,
  }) {
    final px = pixelSize;
    final topLeft = Offset(center.dx - 6 * px, center.dy - 14 * px);

    void pRect(int gx, int gy, int gw, int gh, Color col) {
      canvas.drawRect(
        Rect.fromLTWH(
          topLeft.dx + gx * px,
          topLeft.dy + gy * px,
          gw * px,
          gh * px,
        ),
        Paint()
          ..color = col
          ..isAntiAlias = false,
      );
    }

    // Sombra no chão
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + 2 * px),
        width: 11 * px,
        height: 4 * px,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.25),
    );

    // Pernas (com animação walk_frame_1 / walk_frame_2)
    final legOffsetL = walkFrame == 0 ? -1 : 0;
    final legOffsetR = walkFrame == 1 ? -1 : 0;
    pRect(3, 12 + legOffsetL, 2, 3, const Color(0xFF2B2D42));
    pRect(7, 12 + legOffsetR, 2, 3, const Color(0xFF2B2D42));

    // Roupa (Camiseta / Vestido / Suéter)
    final outfit = config.outfitColor;
    pRect(3, 8, 6, 4, outfit);
    if (config.outfitStyleIndex == 1) {
      // Vestido mais largo na base
      pRect(2, 10, 8, 3, outfit);
    } else if (config.outfitStyleIndex == 2) {
      // Suéter com gola
      pRect(4, 8, 4, 1, Colors.white.withValues(alpha: 0.7));
    }

    // Braços
    pRect(2, 8, 1, 3, config.skinColor);
    pRect(9, 8, 1, 3, config.skinColor);

    // Cabeça Chibi
    pRect(2, 2, 8, 6, config.skinColor);
    // Olhos
    final eyeX = facingRight ? 4 : 3;
    pRect(eyeX, 5, 1, 1, const Color(0xFF1D1E26));
    pRect(eyeX + 3, 5, 1, 1, const Color(0xFF1D1E26));

    // Cabelo (6 estilos)
    final hair = config.hairColor;
    pRect(2, 1, 8, 2, hair);
    if (config.hairStyleIndex == 1 || config.hairStyleIndex == 3) {
      // Longo / Ondulado
      pRect(1, 2, 1, 6, hair);
      pRect(10, 2, 1, 6, hair);
    } else if (config.hairStyleIndex == 2) {
      // Coque no topo
      pRect(4, 0, 4, 1, hair);
    } else if (config.hairStyleIndex == 4) {
      // Franja
      pRect(3, 3, 6, 1, hair);
    } else if (config.hairStyleIndex == 5) {
      // Cacheado volumoso
      pRect(1, 1, 10, 3, hair);
    }

    // Acessórios (0=Nenhum, 1=Óculos, 2=Laço, 3=Chapéu, 4=Gorro Natalino)
    if (config.accessoryIndex == 1) {
      pRect(3, 5, 3, 1, const Color(0xFF111111));
      pRect(6, 5, 3, 1, const Color(0xFF111111));
    } else if (config.accessoryIndex == 2) {
      pRect(8, 1, 3, 2, const Color(0xFFFF4D6D));
    } else if (config.accessoryIndex == 3) {
      pRect(1, 1, 10, 1, const Color(0xFF8C5B38));
      pRect(3, 0, 6, 1, const Color(0xFF8C5B38));
    } else if (config.accessoryIndex == 4) {
      pRect(2, 0, 8, 2, const Color(0xFFD90429));
      pRect(2, 1, 8, 1, Colors.white);
      pRect(9, 0, 2, 1, Colors.white);
    }

    // Balão de fala pixel art
    if (bubbleText != null && bubbleText.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: bubbleText,
          style: const TextStyle(
            color: Color(0xFF1B1F2E),
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final bw = tp.width + 12;
      final bh = tp.height + 6;
      final bRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(center.dx, topLeft.dy - 12),
          width: bw,
          height: bh,
        ),
        const Radius.circular(8),
      );
      canvas.drawRRect(bRect, Paint()..color = Colors.white);
      canvas.drawRRect(
        bRect,
        Paint()
          ..color = const Color(0xFF3A4159)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      tp.paint(
        canvas,
        Offset(center.dx - tp.width * 0.5, topLeft.dy - 12 - tp.height * 0.5),
      );
    }
  }
}

/// Miniatura em Pixel Art (`FilterQuality.none`) recortada diretamente de `Interior.png`.
class HouseItemThumbnail extends StatelessWidget {
  const HouseItemThumbnail({
    super.key,
    required this.item,
    this.size = 46,
  });

  final HouseFurnitureItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final img = InteriorSpriteCache.cachedImage;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: img != null
          ? CustomPaint(
              painter: _SpriteThumbnailPainter(
                image: img,
                srcRect: item.spriteRect,
              ),
              child: const SizedBox.expand(),
            )
          : Icon(
              Icons.chair_rounded,
              size: size * 0.5,
              color: AppColors.accentBlueOf(context),
            ),
    );
  }
}

class _SpriteThumbnailPainter extends CustomPainter {
  _SpriteThumbnailPainter({required this.image, required this.srcRect});

  final ui.Image image;
  final Rect srcRect;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(
      size.width / srcRect.width,
      size.height / srcRect.height,
    );
    final dw = srcRect.width * scale;
    final dh = srcRect.height * scale;
    final dst = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.5),
      width: dw,
      height: dh,
    );
    canvas.drawImageRect(
      image,
      srcRect,
      dst,
      Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false,
    );
  }

  @override
  bool shouldRepaint(covariant _SpriteThumbnailPainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.srcRect != srcRect;
}
