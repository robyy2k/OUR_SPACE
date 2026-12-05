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

/// Palco da Casa 2D Top-Down em Pixel Art (Planta Arquitetônica DreamyPixelArt)
/// com `FilterQuality.none`, modo "Mover Móveis" com snap no grid,
/// bonequinhos vivos e animação de entrega (`DeliveryUnboxingAnimation`).
class CoupleHouse2DStage extends StatefulWidget {
  const CoupleHouse2DStage({
    super.key,
    required this.level,
    required this.houseState,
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
    this.onMoveFurniture,
    this.onStoreFurniture,
  });

  final int level;
  final CoupleHouseStateModel houseState;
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
  final void Function(String itemId, int tileX, int tileY)? onMoveFurniture;
  final ValueChanged<String>? onStoreFurniture;

  @override
  State<CoupleHouse2DStage> createState() => _CoupleHouse2DStageState();
}

class _CoupleHouse2DStageState extends State<CoupleHouse2DStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  ui.Image? _spriteSheet;

  // Modo "Mover Móveis" (Drag & Drop no Grid)
  bool _moveMode = false;
  String? _selectedItemId;
  String? _draggingItemId;
  int? _hoverTileX;
  int? _hoverTileY;

  // Estado autônomo dos dois bonequinhos (coordenadas em tiles contínuos)
  Offset _blueTile = const Offset(7.5, 6.8);
  Offset _blueTarget = const Offset(10.0, 6.8);
  Offset _pinkTile = const Offset(9.5, 7.6);
  Offset _pinkTarget = const Offset(8.5, 6.2);
  bool _blueFacingRight = true;
  bool _pinkFacingRight = false;
  int _walkTick = 0;

  double _hugTimer = 0.0;
  String? _blueBubble;
  String? _pinkBubble;

  // Animação de entrega de móvel novo
  String? _deliveringItemId;
  Offset? _deliveryTile;
  double _deliveryProgress = 0.0;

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
    final (tx, ty) = widget.houseState.tileForItem(item);
    setState(() {
      _deliveringItemId = item.id;
      _deliveryTile = Offset(tx + 0.5, ty + 0.5);
      _deliveryProgress = 0.001;
      _blueTarget = Offset((tx - 1.0).clamp(1.5, 14.0), (ty + 1.0).clamp(5.5, 9.2));
      _pinkTarget = Offset((tx + 1.0).clamp(1.5, 14.0), (ty + 1.0).clamp(5.5, 9.2));
      _blueBubble = 'Novo móvel! ✨';
      _pinkBubble = 'Amei! ❤️';
    });
  }

  void _triggerCoupleHug() {
    final mid = Offset(
      ((_blueTile.dx + _pinkTile.dx) * 0.5).clamp(2.0, 13.5),
      ((_blueTile.dy + _pinkTile.dy) * 0.5).clamp(5.5, 9.0),
    );
    setState(() {
      _blueTarget = Offset(mid.dx - 0.55, mid.dy);
      _pinkTarget = Offset(mid.dx + 0.55, mid.dy);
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

    if (_deliveringItemId != null && _deliveryProgress > 0) {
      _deliveryProgress += dt * 0.42;
      if (_deliveryProgress >= 1.0) {
        _deliveringItemId = null;
        _deliveryTile = null;
        _deliveryProgress = 0.0;
        _blueBubble = null;
        _pinkBubble = null;
      }
    }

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

    if (!_moveMode) {
      _blueTile = _stepTowards(
        _blueTile,
        _blueTarget,
        dt * 1.9,
        onDir: (dx) => _blueFacingRight = dx >= 0,
      );
      _pinkTile = _stepTowards(
        _pinkTile,
        _pinkTarget,
        dt * 1.9,
        onDir: (dx) => _pinkFacingRight = dx >= 0,
      );

      if (_deliveringItemId == null && _hugTimer <= 0) {
        _aiTimer += dt;
        if (_aiTimer > 3.6) {
          _aiTimer = 0.0;
          _pickNextAutonomousTargets();
        }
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
    if (dist <= maxStep || dist < 0.05) return target;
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
      final (tx, ty) = widget.houseState.tileForItem(item);
      final targetY = item.isWallItem
          ? (ty == 4 ? 6.2 : 2.3)
          : (ty + 0.8).clamp(5.4, 9.2);
      final targetX = (tx + 0.5).clamp(1.6, 14.0);

      _blueTarget = Offset((targetX - 0.55).clamp(1.4, 14.2), targetY);
      _pinkTarget = Offset((targetX + 0.55).clamp(1.4, 14.2), targetY);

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
      // Caminha pelo quarto, passagem aberta ou sala
      const waypoints = [
        Offset(2.5, 7.5),
        Offset(5.2, 7.2),
        Offset(7.5, 6.2),
        Offset(10.5, 8.4),
        Offset(13.0, 6.5),
        Offset(8.5, 2.3),
      ];
      _blueTarget = waypoints[_rng.nextInt(waypoints.length)];
      _pinkTarget = waypoints[_rng.nextInt(waypoints.length)];
    }
  }

  Rect _computeBoardRect(double w, double h) {
    const padX = 10.0;
    const padTop = 36.0;
    const padBottom = 30.0;
    return Rect.fromLTRB(padX, padTop, w - padX, h - padBottom);
  }

  (int, int) _pixelToTile(Offset local, Rect board) {
    final tileW = board.width / kHouseGridCols;
    final tileH = board.height / kHouseGridRows;
    final tx = ((local.dx - board.left) / tileW).floor();
    final ty = ((local.dy - board.top) / tileH).floor();
    return (tx.clamp(0, kHouseGridCols - 1), ty.clamp(0, kHouseGridRows - 1));
  }

  HouseFurnitureItem? _hitTestFurniture(
    Offset local,
    Rect board,
    List<HouseFurnitureItem> items,
  ) {
    final tileW = board.width / kHouseGridCols;
    final tileH = board.height / kHouseGridRows;
    // Checa móveis de frente/topo primeiro (não-tapetes antes de tapetes)
    final ordered = [
      ...items.where((i) => !i.isRugItem),
      ...items.where((i) => i.isRugItem),
    ];
    for (final item in ordered) {
      final (tx, ty) = widget.houseState.tileForItem(item);
      final center = Offset(
        board.left + (tx + 0.5) * tileW,
        board.top + (ty + 0.5) * tileH,
      );
      if ((local - center).distance <= math.max(tileW, tileH) * 1.15) {
        return item;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final equippedItems = widget.equippedItemIds
        .map(findHouseItemById)
        .whereType<HouseFurnitureItem>()
        .toList();

    final frameItem = equippedItems
        .where((i) => i.category == HouseFurnitureCategory.frames)
        .firstOrNull;
    final selectedItem =
        _selectedItemId != null ? findHouseItemById(_selectedItemId!) : null;

    return Container(
      key: const ValueKey('couple_house_2d_stage'),
      height: 345,
      decoration: BoxDecoration(
        color: const Color(0xFF4D423A),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _moveMode
              ? AppColors.accentBlueOf(context)
              : AppColors.borderOf(context),
          width: _moveMode ? 2.0 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final board = _computeBoardRect(w, h);
          final tileW = board.width / kHouseGridCols;
          final tileH = board.height / kHouseGridRows;

          Offset? framePixelCenter;
          if (frameItem != null) {
            final (fx, fy) = widget.houseState.tileForItem(frameItem);
            framePixelCenter = Offset(
              board.left + (fx + 0.5) * tileW,
              board.top + (fy + 0.5) * tileH,
            );
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPressStart: (details) {
              final hit = _hitTestFurniture(
                details.localPosition,
                board,
                equippedItems,
              );
              if (hit != null) {
                final (tx, ty) = _pixelToTile(details.localPosition, board);
                setState(() {
                  _moveMode = true;
                  _selectedItemId = hit.id;
                  _draggingItemId = hit.id;
                  _hoverTileX = tx;
                  _hoverTileY = ty;
                });
              }
            },
            onPanStart: _moveMode
                ? (details) {
                    final hit = _hitTestFurniture(
                      details.localPosition,
                      board,
                      equippedItems,
                    );
                    if (hit != null) {
                      final (tx, ty) =
                          _pixelToTile(details.localPosition, board);
                      setState(() {
                        _selectedItemId = hit.id;
                        _draggingItemId = hit.id;
                        _hoverTileX = tx;
                        _hoverTileY = ty;
                      });
                    }
                  }
                : null,
            onPanUpdate: _moveMode
                ? (details) {
                    if (_draggingItemId == null) return;
                    final (tx, ty) = _pixelToTile(details.localPosition, board);
                    if (tx != _hoverTileX || ty != _hoverTileY) {
                      setState(() {
                        _hoverTileX = tx;
                        _hoverTileY = ty;
                      });
                    }
                  }
                : null,
            onPanEnd: _moveMode
                ? (_) {
                    final dragId = _draggingItemId;
                    final hx = _hoverTileX;
                    final hy = _hoverTileY;
                    if (dragId != null && hx != null && hy != null) {
                      final item = findHouseItemById(dragId);
                      if (item != null &&
                          isHouseTileValid(
                            hx,
                            hy,
                            isWallItem: item.isWallItem,
                          )) {
                        widget.onMoveFurniture?.call(dragId, hx, hy);
                      }
                    }
                    setState(() {
                      _draggingItemId = null;
                      _hoverTileX = null;
                      _hoverTileY = null;
                    });
                  }
                : null,
            onTapUp: (details) {
              if (_moveMode) {
                final hit = _hitTestFurniture(
                  details.localPosition,
                  board,
                  equippedItems,
                );
                if (hit != null) {
                  setState(() => _selectedItemId = hit.id);
                } else if (_selectedItemId != null) {
                  final (tx, ty) = _pixelToTile(details.localPosition, board);
                  final sel = findHouseItemById(_selectedItemId!);
                  if (sel != null &&
                      isHouseTileValid(tx, ty, isWallItem: sel.isWallItem)) {
                    widget.onMoveFurniture?.call(sel.id, tx, ty);
                  }
                }
                return;
              }

              final (tx, ty) = _pixelToTile(details.localPosition, board);
              final tappedTile = Offset(tx + 0.5, ty + 0.5);
              if ((tappedTile - _blueTile).distance < 1.8 ||
                  (tappedTile - _pinkTile).distance < 1.8) {
                _triggerCoupleHug();
              } else if (isHouseTileValid(tx, ty, isWallItem: false)) {
                setState(() => _blueTarget = tappedTile);
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Planta Arquitetônica DreamyPixelArt + Móveis + Bonequinhos + Grid
                CustomPaint(
                  painter: _CoupleHouse2DPainter(
                    board: board,
                    level: widget.level,
                    spriteSheet: _spriteSheet,
                    houseState: widget.houseState,
                    equippedItems: equippedItems,
                    moveMode: _moveMode,
                    selectedItemId: _selectedItemId,
                    draggingItemId: _draggingItemId,
                    hoverTileX: _hoverTileX,
                    hoverTileY: _hoverTileY,
                    blueTile: _blueTile,
                    pinkTile: _pinkTile,
                    blueMoving: (_blueTarget - _blueTile).distance > 0.12,
                    pinkMoving: (_pinkTarget - _pinkTile).distance > 0.12,
                    blueFacingRight: _blueFacingRight,
                    pinkFacingRight: _pinkFacingRight,
                    walkFrame: (_walkTick ~/ 10) % 2,
                    blueCharacter: widget.blueCharacter,
                    pinkCharacter: widget.pinkCharacter,
                    blueBubble: _blueBubble,
                    pinkBubble: _pinkBubble,
                    hugging: _hugTimer > 0,
                    deliveringItemId: _deliveringItemId,
                    deliveryTile: _deliveryTile,
                    deliveryProgress: _deliveryProgress,
                  ),
                  child: const SizedBox.expand(),
                ),

                // 2. Fotos Reais do Casal dentro do Quadro na Parede Superior
                if (framePixelCenter != null)
                  Positioned(
                    left: framePixelCenter.dx - 24,
                    top: framePixelCenter.dy - 14,
                    child: IgnorePointer(
                      child: Container(
                        key: const ValueKey('house_wall_couple_photos'),
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF7D5032),
                          border: Border.all(
                            color: const Color(0xFF3E2414),
                            width: 1.8,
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
                              radius: 8.5,
                              isBlueTheme: true,
                            ),
                            const SizedBox(width: 2),
                            CoupleAvatarWidget(
                              cacheKey:
                                  'house_pink_${widget.pinkName}_${widget.pinkAvatarBase64?.hashCode ?? 0}',
                              initials: widget.pinkName.isNotEmpty
                                  ? widget.pinkName[0]
                                  : 'B',
                              avatarBase64: widget.pinkAvatarBase64,
                              radius: 8.5,
                              isBlueTheme: false,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // 3. Badge do Nível (canto superior esquerdo)
                Positioned(
                  top: 8,
                  left: 10,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.56),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _houseLevelTitle(widget.level),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),

                // 4. Botões "Mover Móveis" e "Meu Bonequinho" (canto superior direito)
                Positioned(
                  top: 6,
                  right: 10,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        color: _moveMode
                            ? AppColors.christmasEmerald
                            : Colors.black.withValues(alpha: 0.58),
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          key: const ValueKey('toggle_move_furniture_btn'),
                          onTap: () {
                            setState(() {
                              _moveMode = !_moveMode;
                              if (!_moveMode) {
                                _selectedItemId = null;
                                _draggingItemId = null;
                                _hoverTileX = null;
                                _hoverTileY = null;
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(999),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _moveMode
                                      ? Icons.check_rounded
                                      : Icons.open_with_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _moveMode ? 'Concluir' : 'Mover Móveis',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (widget.onOpenCharacterEditor != null) ...[
                        const SizedBox(width: 6),
                        Material(
                          color: AppColors.accentBlueOf(context),
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
                            key: const ValueKey('open_character_editor_btn'),
                            onTap: widget.onOpenCharacterEditor,
                            borderRadius: BorderRadius.circular(999),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.face_retouching_natural_rounded,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Meu Bonequinho',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // 5. Barra inferior: "Guardar no Inventário" no modo Mover, ou dica normal
                Positioned(
                  bottom: 6,
                  left: 10,
                  right: 10,
                  child: Center(
                    child: _moveMode && selectedItem != null
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  selectedItem.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  key: const ValueKey('store_furniture_btn'),
                                  onTap: () {
                                    widget.onStoreFurniture
                                        ?.call(selectedItem.id);
                                    setState(() => _selectedItemId = null);
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      'Guardar no Inventário',
                                      style: TextStyle(
                                        color: Color(0xFFFFB703),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : IgnorePointer(
                            child: Container(
                              key: const ValueKey('house_2d_hud_hint'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.50),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                _moveMode
                                    ? 'Arraste qualquer móvel para um tile livre (verde)'
                                    : 'Toque em um bonequinho p/ abraçar • Segure um móvel p/ mover',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.8,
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
      1 => 'Nv. 1 • Quarto & Sala',
      2 => 'Nv. 2 • Casa Aconchegante',
      3 => 'Nv. 3 • Casa + Biblioteca',
      _ => 'Nv. 4 • Casa dos Sonhos',
    };
  }
}

class _CoupleHouse2DPainter extends CustomPainter {
  _CoupleHouse2DPainter({
    required this.board,
    required this.level,
    required this.spriteSheet,
    required this.houseState,
    required this.equippedItems,
    required this.moveMode,
    required this.selectedItemId,
    required this.draggingItemId,
    required this.hoverTileX,
    required this.hoverTileY,
    required this.blueTile,
    required this.pinkTile,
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
    required this.deliveryTile,
    required this.deliveryProgress,
  });

  final Rect board;
  final int level;
  final ui.Image? spriteSheet;
  final CoupleHouseStateModel houseState;
  final List<HouseFurnitureItem> equippedItems;
  final bool moveMode;
  final String? selectedItemId;
  final String? draggingItemId;
  final int? hoverTileX;
  final int? hoverTileY;
  final Offset blueTile;
  final Offset pinkTile;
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
  final Offset? deliveryTile;
  final double deliveryProgress;

  Rect _tileRect(int tx, int ty, double tw, double th) =>
      Rect.fromLTWH(board.left + tx * tw, board.top + ty * th, tw, th);

  Offset _tileCenter(double tx, double ty, double tw, double th) =>
      Offset(board.left + tx * tw, board.top + ty * th);

  @override
  void paint(Canvas canvas, Size size) {
    final tw = board.width / kHouseGridCols;
    final th = board.height / kHouseGridRows;

    // 1. PLANTA ARQUITETÔNICA EXATA DA REFERÊNCIA (Quarto à esq + Hall Superior + Escada + Sala à dir)
    _drawReferenceArchitecture(canvas, tw, th);

    // 2. GRADE SUTIL DE POSICIONAMENTO NO MODO "MOVER MÓVEIS"
    if (moveMode) {
      _drawPlacementGrid(canvas, tw, th);
    }

    // 3. TAPETES NO CHÃO
    for (final item in equippedItems.where((i) => i.isRugItem)) {
      _drawFurnitureItem(canvas, item, tw, th);
    }

    // 4. ITENS DE PAREDE (Janela, Relógio, Quadros)
    for (final item in equippedItems.where((i) => i.isWallItem)) {
      _drawFurnitureItem(canvas, item, tw, th);
    }

    // 5. ORDENAÇÃO POR PROFUNDIDADE Y (Móveis + Bonequinhos)
    final renderables = <_YRenderable>[];
    for (final item
        in equippedItems.where((i) => !i.isRugItem && !i.isWallItem)) {
      if (item.id == deliveringItemId && deliveryProgress < 0.55) continue;
      final (tx, ty) = houseState.tileForItem(item);
      final drawY = (item.id == draggingItemId && hoverTileY != null)
          ? (hoverTileY! + 0.5)
          : (ty + 0.5);
      renderables.add(
        _YRenderable(
          y: drawY,
          draw: () => _drawFurnitureItem(canvas, item, tw, th),
        ),
      );
    }

    renderables.add(
      _YRenderable(
        y: blueTile.dy,
        draw: () => PixelChibiPainter.drawChibi(
          canvas,
          center: _tileCenter(blueTile.dx, blueTile.dy, tw, th),
          config: blueCharacter,
          pixelSize: 2.0,
          walkFrame: blueMoving ? walkFrame : -1,
          facingRight: blueFacingRight,
          bubbleText: blueBubble,
        ),
      ),
    );

    renderables.add(
      _YRenderable(
        y: pinkTile.dy,
        draw: () => PixelChibiPainter.drawChibi(
          canvas,
          center: _tileCenter(pinkTile.dx, pinkTile.dy, tw, th),
          config: pinkCharacter,
          pixelSize: 2.0,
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

    // 6. CORAÇÕES NO ABRAÇO
    if (hugging) {
      final mid = _tileCenter(
        (blueTile.dx + pinkTile.dx) * 0.5,
        (blueTile.dy + pinkTile.dy) * 0.5,
        tw,
        th,
      );
      _drawPixelHeart(canvas, mid + const Offset(-8, -32), 1.8);
      _drawPixelHeart(canvas, mid + const Offset(8, -40), 1.5);
    }

    // 7. ANIMAÇÃO DE ENTREGA DE MÓVEL NOVO
    if (deliveringItemId != null && deliveryTile != null) {
      _drawDeliveryUnboxing(
        canvas,
        _tileCenter(deliveryTile!.dx, deliveryTile!.dy, tw, th),
        deliveryProgress,
      );
    }
  }

  void _drawReferenceArchitecture(Canvas canvas, double tw, double th) {
    final pOutline = Paint()
      ..color = const Color(0xFF3E271C)
      ..isAntiAlias = false;
    final pWallCap = Paint()
      ..color = const Color(0xFFB98A58)
      ..isAntiAlias = false;
    final pWallPlank = Paint()
      ..color = const Color(0xFFD7B686)
      ..isAntiAlias = false;
    final pWallSeam = Paint()
      ..color = const Color(0xFFC29F6E)
      ..strokeWidth = 1.2
      ..isAntiAlias = false;
    final pBaseboard = Paint()
      ..color = const Color(0xFFA47E4F)
      ..isAntiAlias = false;
    final pFloor = Paint()
      ..color = const Color(0xFF7D5435)
      ..isAntiAlias = false;
    final pFloorPlank = Paint()
      ..color = const Color(0xFF6B462B)
      ..strokeWidth = 1.2
      ..isAntiAlias = false;

    // A) Contorno externo escuro da casa em "L" (Quarto à esquerda + Ala Direita completa)
    final leftWingOuter = RRect.fromRectAndRadius(
      Rect.fromLTWH(board.left, board.top + 3.2 * th, 5.6 * tw, 7.2 * th),
      const Radius.circular(14),
    );
    final rightWingOuter = RRect.fromRectAndRadius(
      Rect.fromLTWH(board.left + 5.2 * tw, board.top, 10.6 * tw, 10.4 * th),
      const Radius.circular(14),
    );
    canvas.drawRRect(leftWingOuter, pOutline);
    canvas.drawRRect(rightWingOuter, pOutline);

    // Borda superior de madeira quente das paredes
    canvas.drawRRect(leftWingOuter.deflate(3), pWallCap);
    canvas.drawRRect(rightWingOuter.deflate(3), pWallCap);

    // B) Piso interno do Quarto (cols 1..4, rows 5.6..9.8) + Passagem (col 5, row 7)
    final bedroomFloor = Rect.fromLTWH(
      board.left + 0.55 * tw,
      board.top + 5.5 * th,
      4.55 * tw,
      4.4 * th,
    );
    canvas.drawRect(bedroomFloor, pFloor);

    // Piso interno do Hall Superior (cols 6..14, rows 2.0..3.4) e Sala (cols 6..14, rows 4.2..9.8)
    final hallFloor = Rect.fromLTWH(
      board.left + 5.65 * tw,
      board.top + 2.0 * th,
      9.7 * tw,
      1.6 * th,
    );
    final livingFloor = Rect.fromLTWH(
      board.left + 5.65 * tw,
      board.top + 4.1 * th,
      9.7 * tw,
      5.8 * th,
    );
    canvas.drawRect(hallFloor, pFloor);
    canvas.drawRect(livingFloor, pFloor);

    // Passagem aberta entre Quarto e Sala
    final passageRect = Rect.fromLTWH(
      board.left + 4.9 * tw,
      board.top + 6.5 * th,
      1.0 * tw,
      1.7 * th,
    );
    canvas.drawRect(passageRect, pFloor);

    // Entrada/degrau inferior central da sala (igual à referência)
    final porchRect = Rect.fromLTWH(
      board.left + 8.8 * tw,
      board.top + 9.8 * th,
      2.8 * tw,
      1.1 * th,
    );
    canvas.drawRect(porchRect, pFloor);

    // Tábuas horizontais do assoalho
    for (var y = board.top + 2.4 * th; y < board.top + 9.8 * th; y += th * 0.45) {
      if (y > board.top + 5.5 * th) {
        canvas.drawLine(
          Offset(bedroomFloor.left, y),
          Offset(bedroomFloor.right, y),
          pFloorPlank,
        );
      }
      canvas.drawLine(
        Offset(livingFloor.left, y),
        Offset(livingFloor.right, y),
        pFloorPlank,
      );
    }

    // C) Parede Superior do Quarto (tábuas verticais + rodapé)
    final bedroomWall = Rect.fromLTWH(
      board.left + 0.55 * tw,
      board.top + 3.65 * th,
      4.55 * tw,
      1.85 * th,
    );
    canvas.drawRect(bedroomWall, pWallPlank);
    for (var x = bedroomWall.left + tw * 0.5; x < bedroomWall.right; x += tw * 0.5) {
      canvas.drawLine(
        Offset(x, bedroomWall.top),
        Offset(x, bedroomWall.bottom),
        pWallSeam,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(bedroomWall.left, bedroomWall.bottom - 5, bedroomWall.width, 5),
      pBaseboard,
    );

    // D) Parede Superior Contínua do Hall (tábuas verticais + rodapé)
    final hallWall = Rect.fromLTWH(
      board.left + 5.65 * tw,
      board.top + 0.45 * th,
      9.7 * tw,
      1.65 * th,
    );
    canvas.drawRect(hallWall, pWallPlank);
    for (var x = hallWall.left + tw * 0.5; x < hallWall.right; x += tw * 0.5) {
      canvas.drawLine(
        Offset(x, hallWall.top),
        Offset(x, hallWall.bottom),
        pWallSeam,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(hallWall.left, hallWall.bottom - 5, hallWall.width, 5),
      pBaseboard,
    );

    // E) Parede Divisória Vertical entre Quarto e Sala (acima e abaixo da passagem)
    canvas.drawRect(
      Rect.fromLTWH(board.left + 5.1 * tw, board.top + 3.65 * th, 0.55 * tw, 2.85 * th),
      pWallCap,
    );
    canvas.drawRect(
      Rect.fromLTWH(board.left + 5.1 * tw, board.top + 8.2 * th, 0.55 * tw, 1.7 * th),
      pWallCap,
    );

    // F) Elementos Arquitetônicos Fixos da Referência usando sprites reais de Interior.png
    if (spriteSheet != null) {
      final pSprite = Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false;

      // Arco escuro à esquerda do hall superior
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(336, 200, 36, 40),
        Rect.fromLTWH(board.left + 6.5 * tw, board.top + 0.6 * th, 1.45 * tw, 1.55 * th),
        pSprite,
      );
      // Estante de livros central no hall superior
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(336, 38, 48, 58),
        Rect.fromLTWH(board.left + 8.3 * tw, board.top + 0.35 * th, 1.9 * tw, 1.85 * th),
        pSprite,
      );
      // Porta arqueada de madeira à direita do hall superior
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(384, 200, 36, 40),
        Rect.fromLTWH(board.left + 13.0 * tw, board.top + 0.6 * th, 1.45 * tw, 1.55 * th),
        pSprite,
      );
      // Balaustrada esquerda (cols 5.7..7.5, row 3.1)
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(432, 214, 40, 26),
        Rect.fromLTWH(board.left + 5.65 * tw, board.top + 3.1 * th, 1.85 * tw, 1.05 * th),
        pSprite,
      );
      // Escadinha central de madeira (3 degraus)
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(336, 246, 38, 58),
        Rect.fromLTWH(board.left + 7.55 * tw, board.top + 3.05 * th, 1.55 * tw, 1.95 * th),
        pSprite,
      );
      // Balaustrada direita (cols 9.1..15.3, row 3.1)
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(504, 214, 136, 26),
        Rect.fromLTWH(board.left + 9.15 * tw, board.top + 3.1 * th, 6.2 * tw, 1.05 * th),
        pSprite,
      );
    }
  }

  void _drawPlacementGrid(Canvas canvas, double tw, double th) {
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..isAntiAlias = false;

    final draggingItem =
        draggingItemId != null ? findHouseItemById(draggingItemId!) : null;
    final checkWall = draggingItem?.isWallItem ?? false;

    for (var tx = 0; tx < kHouseGridCols; tx++) {
      for (var ty = 0; ty < kHouseGridRows; ty++) {
        if (isHouseTileValid(tx, ty, isWallItem: checkWall)) {
          canvas.drawRect(_tileRect(tx, ty, tw, th), gridPaint);
        }
      }
    }

    // Destaque verde (livre) ou vermelho (bloqueado) no tile sob o dedo/mouse
    if (hoverTileX != null && hoverTileY != null) {
      final valid = isHouseTileValid(
        hoverTileX!,
        hoverTileY!,
        isWallItem: checkWall,
      );
      canvas.drawRect(
        _tileRect(hoverTileX!, hoverTileY!, tw, th),
        Paint()
          ..color = (valid ? const Color(0xFF2EC4B6) : const Color(0xFFE63946))
              .withValues(alpha: 0.48)
          ..isAntiAlias = false,
      );
    }
  }

  void _drawFurnitureItem(
    Canvas canvas,
    HouseFurnitureItem item,
    double tw,
    double th,
  ) {
    var (tx, ty) = houseState.tileForItem(item);
    final isDragging = item.id == draggingItemId;
    if (isDragging && hoverTileX != null && hoverTileY != null) {
      tx = hoverTileX!;
      ty = hoverTileY!;
    }

    final center = _tileCenter(tx + 0.5, ty + 0.5, tw, th);
    final baseUnit = math.min(tw, th) / 24.0;
    final dstW = item.spriteRect.width * item.scale * baseUnit * 1.15;
    final dstH = item.spriteRect.height * item.scale * baseUnit * 1.15;
    final dst = Rect.fromCenter(center: center, width: dstW, height: dstH);

    if (!item.isWallItem && !item.isRugItem) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(center.dx, dst.bottom - 2),
          width: dstW * 0.8,
          height: 8,
        ),
        Paint()..color = Colors.black.withValues(alpha: 0.24),
      );
    }

    if (spriteSheet != null) {
      canvas.drawImageRect(
        spriteSheet!,
        item.spriteRect,
        dst,
        Paint()
          ..filterQuality = FilterQuality.none
          ..isAntiAlias = false
          ..color = isDragging
              ? Colors.white.withValues(alpha: 0.82)
              : Colors.white,
      );
    } else {
      canvas.drawRect(
        dst,
        Paint()
          ..color = const Color(0xFF8C5B38)
          ..isAntiAlias = false,
      );
    }

    if (moveMode && item.id == selectedItemId) {
      canvas.drawRect(
        dst.inflate(2),
        Paint()
          ..color = const Color(0xFFFFD166)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..isAntiAlias = false,
      );
    }
  }

  void _drawDeliveryUnboxing(Canvas canvas, Offset target, double p) {
    if (p < 0.35) {
      final fallT = (p / 0.35).clamp(0.0, 1.0);
      final dropY = target.dy - (1.0 - fallT) * 85;
      _drawParcelBox(canvas, Offset(target.dx, dropY), open: false);
    } else if (p < 0.65) {
      final shake = math.sin(p * 60) * 4.0;
      _drawParcelBox(canvas, Offset(target.dx + shake, target.dy), open: p > 0.52);
      for (var i = 0; i < 6; i++) {
        final ang = (i / 6) * math.pi * 2;
        final dist = (p - 0.35) * 80;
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
      final floatUp = (p - 0.65) * 42;
      _drawPixelHeart(canvas, target + Offset(-10, -14 - floatUp), 1.8);
      _drawPixelHeart(canvas, target + Offset(10, -22 - floatUp), 1.5);
    }
  }

  void _drawParcelBox(Canvas canvas, Offset center, {required bool open}) {
    final boxRect = Rect.fromCenter(center: center, width: 26, height: 22);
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
    canvas.drawRect(
      Rect.fromCenter(center: center, width: 6, height: 22),
      Paint()
        ..color = const Color(0xFFD90429)
        ..isAntiAlias = false,
    );
    if (!open) {
      canvas.drawRect(
        Rect.fromCenter(center: center, width: 26, height: 6),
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
    double pixelSize = 2.0,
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

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + 2 * px),
        width: 11 * px,
        height: 4 * px,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.25),
    );

    final legOffsetL = walkFrame == 0 ? -1 : 0;
    final legOffsetR = walkFrame == 1 ? -1 : 0;
    pRect(3, 12 + legOffsetL, 2, 3, const Color(0xFF2B2D42));
    pRect(7, 12 + legOffsetR, 2, 3, const Color(0xFF2B2D42));

    final outfit = config.outfitColor;
    pRect(3, 8, 6, 4, outfit);
    if (config.outfitStyleIndex == 1) {
      pRect(2, 10, 8, 3, outfit);
    } else if (config.outfitStyleIndex == 2) {
      pRect(4, 8, 4, 1, Colors.white.withValues(alpha: 0.7));
    }

    pRect(2, 8, 1, 3, config.skinColor);
    pRect(9, 8, 1, 3, config.skinColor);

    pRect(2, 2, 8, 6, config.skinColor);
    final eyeX = facingRight ? 4 : 3;
    pRect(eyeX, 5, 1, 1, const Color(0xFF1D1E26));
    pRect(eyeX + 3, 5, 1, 1, const Color(0xFF1D1E26));

    final hair = config.hairColor;
    pRect(2, 1, 8, 2, hair);
    if (config.hairStyleIndex == 1 || config.hairStyleIndex == 3) {
      pRect(1, 2, 1, 6, hair);
      pRect(10, 2, 1, 6, hair);
    } else if (config.hairStyleIndex == 2) {
      pRect(4, 0, 4, 1, hair);
    } else if (config.hairStyleIndex == 4) {
      pRect(3, 3, 6, 1, hair);
    } else if (config.hairStyleIndex == 5) {
      pRect(1, 1, 10, 3, hair);
    }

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
