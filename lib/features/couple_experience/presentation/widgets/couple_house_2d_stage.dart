import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/couple_avatar_widget.dart';
import '../../data/models/couple_house_model.dart';
import '../../data/services/house_sound_service.dart';

/// Direções de visualização dos bonequinhos chibi em pixel art.
enum ChibiDirection { front, back, left, right }

/// Poses animadas dos bonequinhos durante a rotina na casa.
enum ChibiPose { idle, walking, sitting, coffee, reading, waving, hugging }

/// Âncoras (em fração do footprint do móvel) onde o bonequinho deve sentar ou
/// deitar. A cama de solteiro possui um único slot centralizado; camas de casal
/// e sofás de 2+ tiles oferecem slots esquerdo/direito para o casal.
List<Offset> getSeatAnchorOffsets(HouseFurnitureItem furniture) {
  if (furniture.interaction != FurnitureInteraction.rest) {
    return const [Offset(0.5, 0.5)];
  }
  if (furniture.heightTiles >= 2) {
    if (furniture.widthTiles >= 2) {
      // Cama de casal (2×2): um slot sobre cada travesseiro/colchão.
      return const [Offset(0.27, 0.68), Offset(0.73, 0.68)];
    }
    // Cama de solteiro (1×2): um único slot centralizado no colchão.
    return const [Offset(0.5, 0.74)];
  }
  if (furniture.widthTiles >= 2) {
    // Sofá de 2 tiles: assentos esquerdo e direito.
    return const [Offset(0.28, 0.62), Offset(0.72, 0.62)];
  }
  // Poltrona / assento de 1 tile: slot centralizado.
  return const [Offset(0.5, 0.62)];
}

/// Offset fracionário do assento `slotIndex`, limitado ao número de slots.
Offset getSeatAnchorOffset(
  HouseFurnitureItem furniture, {
  int slotIndex = 0,
}) {
  final anchors = getSeatAnchorOffsets(furniture);
  final safeSlot = slotIndex.clamp(0, anchors.length - 1);
  return anchors[safeSlot];
}

/// Converte a âncora fracionária do assento em coordenada de tile
/// (`(col + fração)`, `(row + fração)`), pronta para ser desenhada.
Offset seatTileCenterFor(
  HouseFurnitureItem furniture,
  int anchorX,
  int anchorY, {
  int slotIndex = 0,
}) {
  final anchor = getSeatAnchorOffset(furniture, slotIndex: slotIndex);
  return Offset(
    anchorX + anchor.dx * furniture.widthTiles,
    anchorY + anchor.dy * furniture.heightTiles,
  );
}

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

/// Palco da Casa 2D Top-Down em Pixel Art com Matriz Única (`18 × 11` tiles),
/// física de colisão real (`walkableGrid`), pathfinding BFS pela escada central,
/// bonequinhos 4 direções com poses, partículas ambientais e feedback sonoro.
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

  // Modo "Mover Móveis" & Som
  bool _moveMode = false;
  bool _soundMuted = false;
  String? _selectedItemId;
  String? _draggingItemId;
  int? _hoverTileX;
  int? _hoverTileY;
  int _dragOffsetCols = 0;
  int _dragOffsetRows = 0;

  // Estado autônomo dos dois bonequinhos + rotas BFS tile-a-tile
  Offset _blueTile = const Offset(8.5, 6.5);
  Offset _pinkTile = const Offset(10.5, 8.5);
  List<(int, int)> _bluePath = [];
  List<(int, int)> _pinkPath = [];
  ChibiDirection _blueDir = ChibiDirection.front;
  ChibiDirection _pinkDir = ChibiDirection.front;
  ChibiPose _bluePose = ChibiPose.idle;
  ChibiPose _pinkPose = ChibiPose.idle;
  ChibiPose _blueGoalPose = ChibiPose.idle;
  ChibiPose _pinkGoalPose = ChibiPose.idle;

  // Assento (cama/sofá) associado a cada bonequinho enquanto descansa.
  String? _blueSeatItemId;
  String? _pinkSeatItemId;
  int _blueSeatSlot = 0;
  int _pinkSeatSlot = 0;
  double _pinkPauseTimer = 0.0;

  int _walkTick = 0;
  double _animTime = 0.0;

  double _hugTimer = 0.0;
  String? _blueBubble;
  String? _pinkBubble;

  // Animação de entrega de móvel novo
  String? _deliveringItemId;
  Offset? _deliveryTile;
  double _deliveryProgress = 0.0;
  bool _deliverySoundPlayed = false;

  DateTime _lastFrame = DateTime.now();
  final math.Random _rng = math.Random();
  double _aiTimer = 0.0;

  List<List<bool>> _currentWalkableGrid() => buildWalkableGrid(
        widget.houseState,
        level: widget.level,
        activeEquippedIds: widget.equippedItemIds,
      );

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
    _ensureChibisOnWalkableTiles();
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
    // Se algum móvel foi movido ou equipado, garante que nenhum bonequinho fique preso dentro dele
    if (widget.houseState.placedFurniture !=
            oldWidget.houseState.placedFurniture ||
        widget.equippedItemIds.length != oldWidget.equippedItemIds.length ||
        widget.level != oldWidget.level) {
      _ensureChibisOnWalkableTiles();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _ensureChibisOnWalkableTiles() {
    final walkable = _currentWalkableGrid();
    final bCol = _blueTile.dx.floor().clamp(0, kHouseGridCols - 1);
    final bRow = _blueTile.dy.floor().clamp(0, kHouseGridRows - 1);
    if (!walkable[bRow][bCol]) {
      final safe = findNearestWalkableTile(walkable, bCol, bRow);
      if (safe != null) {
        _blueTile = Offset(safe.$1 + 0.5, safe.$2 + 0.5);
        _bluePath = [];
      }
    }
    final pCol = _pinkTile.dx.floor().clamp(0, kHouseGridCols - 1);
    final pRow = _pinkTile.dy.floor().clamp(0, kHouseGridRows - 1);
    if (!walkable[pRow][pCol]) {
      final safe = findNearestWalkableTile(walkable, pCol, pRow);
      if (safe != null) {
        _pinkTile = Offset(safe.$1 + 0.5, safe.$2 + 0.5);
        _pinkPath = [];
      }
    }
  }

  void _routeChibi({
    required bool isBlue,
    required (int, int) goalTile,
    ChibiPose arrivalPose = ChibiPose.idle,
    String? seatItemId,
    int seatSlot = 0,
  }) {
    final walkable = _currentWalkableGrid();
    final cur = isBlue ? _blueTile : _pinkTile;
    final start = (
      cur.dx.floor().clamp(0, kHouseGridCols - 1),
      cur.dy.floor().clamp(0, kHouseGridRows - 1),
    );
    final path = findTilePath(walkable, start, goalTile);
    if (path.isEmpty) return;
    if (isBlue) {
      _bluePath = path;
      _blueGoalPose = arrivalPose;
      _blueSeatItemId = seatItemId;
      _blueSeatSlot = seatSlot;
    } else {
      _pinkPath = path;
      _pinkGoalPose = arrivalPose;
      _pinkSeatItemId = seatItemId;
      _pinkSeatSlot = seatSlot;
    }
  }

  void _startDeliveryUnboxing(HouseFurnitureItem item) {
    final walkable = _currentWalkableGrid();
    final (tx, ty) = widget.houseState.tileForItem(item, level: widget.level);
    final centerTile = Offset(
      tx + item.widthTiles * 0.5,
      ty + item.heightTiles * 0.5,
    );
    final adj = findAdjacentWalkableTiles(walkable, item, tx, ty);
    if (adj.isNotEmpty) {
      _routeChibi(isBlue: true, goalTile: adj.first, arrivalPose: ChibiPose.waving);
      _routeChibi(
        isBlue: false,
        goalTile: adj.length > 1 ? adj[1] : adj.first,
        arrivalPose: ChibiPose.waving,
      );
    }
    setState(() {
      _deliveringItemId = item.id;
      _deliveryTile = centerTile;
      _deliveryProgress = 0.001;
      _deliverySoundPlayed = false;
      _blueBubble = 'Novo móvel! ✨';
      _pinkBubble = 'Amei! ❤️';
    });
  }

  void _triggerCoupleHug() {
    final walkable = _currentWalkableGrid();
    final bCol = _blueTile.dx.floor().clamp(0, kHouseGridCols - 1);
    final bRow = _blueTile.dy.floor().clamp(0, kHouseGridRows - 1);
    final target = findNearestWalkableTile(walkable, bCol + 1, bRow) ??
        findNearestWalkableTile(walkable, bCol - 1, bRow) ??
        (bCol, bRow);
    _routeChibi(isBlue: false, goalTile: target, arrivalPose: ChibiPose.hugging);
    HouseSoundService.instance.playHeartChime(muted: _soundMuted);
    setState(() {
      _bluePath = [];
      _bluePose = ChibiPose.hugging;
      _blueDir = ChibiDirection.front;
      _blueSeatItemId = null;
      _pinkSeatItemId = null;
      _hugTimer = 3.4;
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
    _animTime += dt;

    if (_deliveringItemId != null && _deliveryProgress > 0) {
      _deliveryProgress += dt * 0.42;
      if (_deliveryProgress >= 0.48 && !_deliverySoundPlayed) {
        _deliverySoundPlayed = true;
        HouseSoundService.instance.playDeliveryUnbox(muted: _soundMuted);
      }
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
        _bluePose = ChibiPose.idle;
        _pinkPose = ChibiPose.idle;
        if (_deliveringItemId == null) {
          _blueBubble = null;
          _pinkBubble = null;
        }
      }
    }

    if (!_moveMode) {
      _advanceChibiAlongPath(isBlue: true, stepDist: dt * 2.25);
      _advanceChibiAlongPath(isBlue: false, stepDist: dt * 2.15);

      if (_deliveringItemId == null &&
          _hugTimer <= 0 &&
          _bluePath.isEmpty &&
          _pinkPath.isEmpty) {
        _aiTimer += dt;
        if (_aiTimer > 3.2) {
          _aiTimer = 0.0;
          _pickNextAutonomousTargets();
        }
      }
    }

    if (mounted) setState(() {});
  }

  void _advanceChibiAlongPath({required bool isBlue, required double stepDist}) {
    final path = isBlue ? _bluePath : _pinkPath;
    if (path.isEmpty) {
      if (isBlue && _bluePose == ChibiPose.walking) {
        _bluePose = _blueGoalPose;
        _blueDir = ChibiDirection.front;
      } else if (!isBlue && _pinkPose == ChibiPose.walking) {
        _pinkPose = _pinkGoalPose;
        _pinkDir = ChibiDirection.front;
      }
      return;
    }

    final nextNode = path.first;
    final target = Offset(nextNode.$1 + 0.5, nextNode.$2 + 0.5);
    final cur = isBlue ? _blueTile : _pinkTile;
    final diff = target - cur;
    final dist = diff.distance;

    final dir = diff.dx.abs() >= diff.dy.abs()
        ? (diff.dx >= 0 ? ChibiDirection.right : ChibiDirection.left)
        : (diff.dy >= 0 ? ChibiDirection.front : ChibiDirection.back);

    final reached = dist <= stepDist;
    final nextPos = reached ? target : cur + (diff / dist) * stepDist;

    // Desvio suave com prioridade para o bonequinho azul (usuário): a parceira
    // pausa quando o próximo passo cruzaria a célula/posição do azul. O timer
    // evita deadlock caso ele fique parado no caminho por muito tempo.
    if (!isBlue && _hugTimer <= 0) {
      final blueNext = _bluePath.isNotEmpty ? _bluePath.first : null;
      final blueCell = (
        _blueTile.dx.floor(),
        _blueTile.dy.floor(),
      );
      final wouldCross = blueNext == nextNode || blueCell == nextNode;
      final tooClose = (nextPos - _blueTile).distance < 0.52;
      if (wouldCross || tooClose) {
        _pinkPauseTimer += stepDist / 2.15;
        if (_pinkPauseTimer < 1.4) {
          _pinkDir = dir;
          _pinkPose = ChibiPose.walking;
          return;
        }
      } else {
        _pinkPauseTimer = 0.0;
      }
    }

    if (isBlue) {
      _blueDir = dir;
      _bluePose = ChibiPose.walking;
      if (reached) {
        _blueTile = target;
        _bluePath.removeAt(0);
      } else {
        _blueTile = nextPos;
      }
    } else {
      _pinkDir = dir;
      _pinkPose = ChibiPose.walking;
      if (reached) {
        _pinkTile = target;
        _pinkPath.removeAt(0);
      } else {
        _pinkTile = nextPos;
      }
    }
  }

  /// Escolhe um tile walkable adjacente ao móvel para o assento `slotIndex`,
  /// evitando tiles já reservados pelo outro bonequinho.
  (int, int)? _adjacentTileForSeat(
    List<List<bool>> walkable,
    HouseFurnitureItem item,
    int tx,
    int ty,
    int slotIndex,
    Set<(int, int)> used,
  ) {
    final adjacent = findAdjacentWalkableTiles(walkable, item, tx, ty)
        .where((t) => !used.contains(t))
        .toList();
    if (adjacent.isEmpty) return null;
    final anchor = seatTileCenterFor(
      item,
      tx,
      ty,
      slotIndex: slotIndex,
    );
    adjacent.sort((a, b) {
      final da = (Offset(a.$1 + 0.5, a.$2 + 0.5) - anchor).distanceSquared;
      final db = (Offset(b.$1 + 0.5, b.$2 + 0.5) - anchor).distanceSquared;
      return da.compareTo(db);
    });
    return adjacent.first;
  }

  /// Reserva um tile de passeio livre, sempre diferente do tile do parceiro.
  (int, int)? _pickWanderGoal(
    List<List<bool>> walkable,
    Set<(int, int)> used,
  ) {
    const candidates = [
      (3, 7), // Quarto
      (5, 7), // Perto da passagem
      (8, 2), // Hall Superior esquerda (obriga subir escada!)
      (12, 2), // Hall Superior direita (obriga subir escada!)
      (8, 6), // Sala esquerda
      (13, 8), // Sala inferior direita
      (15, 6), // Sala direita
    ];
    var valid = candidates
        .where((t) => walkable[t.$2][t.$1] && !used.contains(t))
        .toList();
    if (valid.isEmpty) {
      // Fallback: qualquer célula caminhável ainda não reservada.
      valid = [
        for (var r = 1; r < kHouseGridRows - 1; r++)
          for (var c = 1; c < kHouseGridCols - 1; c++)
            if (walkable[r][c] && !used.contains((c, r))) (c, r),
      ];
    }
    if (valid.isEmpty) return null;
    return valid[_rng.nextInt(valid.length)];
  }

  void _routeWander({
    required bool isBlue,
    required List<List<bool>> walkable,
    required Set<(int, int)> used,
  }) {
    final goal = _pickWanderGoal(walkable, used);
    if (goal == null) return;
    used.add(goal);
    _routeChibi(isBlue: isBlue, goalTile: goal);
  }

  void _pickNextAutonomousTargets() {
    final walkable = _currentWalkableGrid();
    final equipped = widget.equippedItemIds
        .map(findHouseItemById)
        .whereType<HouseFurnitureItem>()
        .where((i) => !i.isRugItem && !i.isWallItem)
        .toList();
    final interactive = equipped
        .where((i) => i.interaction != FurnitureInteraction.none)
        .toList();

    // Reserva de destino: cada bonequinho escolhe um (col,row) diferente.
    final used = <(int, int)>{};

    if (interactive.isNotEmpty && _rng.nextDouble() < 0.72) {
      final item = interactive[_rng.nextInt(interactive.length)];
      final (tx, ty) = widget.houseState.tileForItem(item, level: widget.level);

      if (item.interaction == FurnitureInteraction.rest) {
        final seatCount = getSeatAnchorOffsets(item).length;
        var blueSeated = false;
        var pinkSeated = false;

        if (seatCount >= 2) {
          final blueSeat = _adjacentTileForSeat(
            walkable,
            item,
            tx,
            ty,
            0,
            used,
          );
          if (blueSeat != null) {
            used.add(blueSeat);
            blueSeated = true;
            _routeChibi(
              isBlue: true,
              goalTile: blueSeat,
              arrivalPose: ChibiPose.sitting,
              seatItemId: item.id,
              seatSlot: 0,
            );
          }
          final pinkSeat = _adjacentTileForSeat(
            walkable,
            item,
            tx,
            ty,
            1,
            used,
          );
          if (pinkSeat != null) {
            used.add(pinkSeat);
            pinkSeated = true;
            _routeChibi(
              isBlue: false,
              goalTile: pinkSeat,
              arrivalPose: ChibiPose.sitting,
              seatItemId: item.id,
              seatSlot: 1,
            );
          }
        } else {
          // Cama de solteiro/poltrona: apenas um slot centralizado.
          final seat = _adjacentTileForSeat(walkable, item, tx, ty, 0, used);
          if (seat != null) {
            used.add(seat);
            final blueSits = _rng.nextBool();
            blueSeated = blueSits;
            pinkSeated = !blueSits;
            _routeChibi(
              isBlue: blueSits,
              goalTile: seat,
              arrivalPose: ChibiPose.sitting,
              seatItemId: item.id,
              seatSlot: 0,
            );
          }
        }

        _blueBubble = blueSeated ? 'Descansando 💤' : null;
        _pinkBubble = pinkSeated ? 'Descansando 💤' : null;

        // Quem não conseguiu assento continua passeando, sem sobrepor o outro.
        if (!blueSeated) {
          _routeWander(isBlue: true, walkable: walkable, used: used);
        }
        if (!pinkSeated) {
          _routeWander(isBlue: false, walkable: walkable, used: used);
        }
        return;
      }

      final pose = switch (item.interaction) {
        FurnitureInteraction.rest => ChibiPose.sitting,
        FurnitureInteraction.coffee => ChibiPose.coffee,
        FurnitureInteraction.read => ChibiPose.reading,
        FurnitureInteraction.admire => ChibiPose.waving,
        FurnitureInteraction.none => ChibiPose.idle,
      };
      final blueGoal = _adjacentTileForSeat(walkable, item, tx, ty, 0, used);
      if (blueGoal != null) {
        used.add(blueGoal);
        _routeChibi(isBlue: true, goalTile: blueGoal, arrivalPose: pose);
      }
      final pinkGoal = _adjacentTileForSeat(walkable, item, tx, ty, 0, used);
      if (pinkGoal != null) {
        used.add(pinkGoal);
        _routeChibi(isBlue: false, goalTile: pinkGoal, arrivalPose: pose);
      } else {
        _routeWander(isBlue: false, walkable: walkable, used: used);
      }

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
          _blueBubble = 'Descansando 💤';
          _pinkBubble = null;
          break;
        case FurnitureInteraction.none:
          _blueBubble = null;
          _pinkBubble = null;
          break;
      }
      return;
    }

    // Passeio autônomo incluindo o Hall Superior (forçando subida/descida pela escada!)
    _blueBubble = null;
    _pinkBubble = null;
    _routeWander(isBlue: true, walkable: walkable, used: used);
    _routeWander(isBlue: false, walkable: walkable, used: used);
  }

  Rect _computeBoardRect(double w, double h) {
    const padX = 8.0;
    const padTop = 36.0;
    const padBottom = 28.0;
    final availW = math.max(18.0, w - padX * 2);
    final availH = math.max(11.0, h - padTop - padBottom);
    final tw = (availW / kHouseGridCols).floorToDouble();
    final th = (availH / kHouseGridRows).floorToDouble();
    final actualW = tw * kHouseGridCols;
    final actualH = th * kHouseGridRows;
    final left = ((w - actualW) * 0.5).floorToDouble();
    final top = (padTop + (availH - actualH) * 0.5).floorToDouble();
    return Rect.fromLTWH(left, top, actualW, actualH);
  }

  (int, int) _pixelToTile(Offset local, Rect board) {
    final tw = board.width / kHouseGridCols;
    final th = board.height / kHouseGridRows;
    final tx = ((local.dx - board.left) / tw).floor();
    final ty = ((local.dy - board.top) / th).floor();
    return (
      tx.clamp(0, kHouseGridCols - 1),
      ty.clamp(0, kHouseGridRows - 1),
    );
  }

  HouseFurnitureItem? _hitTestFurniture(
    Offset local,
    Rect board,
    List<HouseFurnitureItem> items,
  ) {
    final tw = board.width / kHouseGridCols;
    final th = board.height / kHouseGridRows;
    final ordered = [
      ...items.where((i) => !i.isRugItem),
      ...items.where((i) => i.isRugItem),
    ];
    for (final item in ordered) {
      final (tx, ty) = widget.houseState.tileForItem(item, level: widget.level);
      final footprint = Rect.fromLTWH(
        board.left + tx * tw,
        board.top + ty * th,
        item.widthTiles * tw,
        item.heightTiles * th,
      ).inflate(4);
      if (footprint.contains(local)) {
        return item;
      }
    }
    return null;
  }

  void _beginDraggingItem(
    HouseFurnitureItem hit,
    Offset localPos,
    Rect board,
  ) {
    final (pointerX, pointerY) = _pixelToTile(localPos, board);
    final (itemX, itemY) =
        widget.houseState.tileForItem(hit, level: widget.level);
    setState(() {
      _moveMode = true;
      _selectedItemId = hit.id;
      _draggingItemId = hit.id;
      _dragOffsetCols = (pointerX - itemX).clamp(0, hit.widthTiles - 1);
      _dragOffsetRows = (pointerY - itemY).clamp(0, hit.heightTiles - 1);
      _hoverTileX = itemX;
      _hoverTileY = itemY;
    });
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
      height: 360,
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
          final tw = board.width / kHouseGridCols;
          final th = board.height / kHouseGridRows;

          Rect? frameFootprintRect;
          if (frameItem != null) {
            var (fx, fy) =
                widget.houseState.tileForItem(frameItem, level: widget.level);
            if (_draggingItemId == frameItem.id &&
                _hoverTileX != null &&
                _hoverTileY != null) {
              fx = _hoverTileX!;
              fy = _hoverTileY!;
            }
            frameFootprintRect = Rect.fromLTWH(
              board.left + fx * tw,
              board.top + fy * th,
              frameItem.widthTiles * tw,
              frameItem.heightTiles * th,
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
                _beginDraggingItem(hit, details.localPosition, board);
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
                      _beginDraggingItem(hit, details.localPosition, board);
                    }
                  }
                : null,
            onPanUpdate: _moveMode
                ? (details) {
                    final dragId = _draggingItemId;
                    if (dragId == null) return;
                    final dragItem = findHouseItemById(dragId);
                    if (dragItem == null) return;
                    final (px, py) = _pixelToTile(details.localPosition, board);
                    final ax = (px - _dragOffsetCols).clamp(
                      0,
                      kHouseGridCols - dragItem.widthTiles,
                    );
                    final ay = (py - _dragOffsetRows).clamp(
                      0,
                      kHouseGridRows - dragItem.heightTiles,
                    );
                    if (ax != _hoverTileX || ay != _hoverTileY) {
                      setState(() {
                        _hoverTileX = ax;
                        _hoverTileY = ay;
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
                          widget.houseState.canPlaceItemAt(
                            item,
                            hx,
                            hy,
                            level: widget.level,
                            activeEquippedIds: widget.equippedItemIds,
                          )) {
                        HouseSoundService.instance
                            .playWoodSnap(muted: _soundMuted);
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
                  if (sel != null) {
                    final ax = tx.clamp(0, kHouseGridCols - sel.widthTiles);
                    final ay = ty.clamp(0, kHouseGridRows - sel.heightTiles);
                    if (widget.houseState.canPlaceItemAt(
                      sel,
                      ax,
                      ay,
                      level: widget.level,
                      activeEquippedIds: widget.equippedItemIds,
                    )) {
                      HouseSoundService.instance
                          .playWoodSnap(muted: _soundMuted);
                      widget.onMoveFurniture?.call(sel.id, ax, ay);
                    }
                  }
                }
                return;
              }

              final (tx, ty) = _pixelToTile(details.localPosition, board);
              final tappedTile = Offset(tx + 0.5, ty + 0.5);
              if ((tappedTile - _blueTile).distance < 1.6 ||
                  (tappedTile - _pinkTile).distance < 1.6) {
                _triggerCoupleHug();
              } else {
                final walkable = _currentWalkableGrid();
                if (walkable[ty][tx]) {
                  _routeChibi(isBlue: true, goalTile: (tx, ty));
                }
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Casa 2D (Matriz 18×11 + Partículas + Móveis + Bonequinhos 4D)
                CustomPaint(
                  painter: _CoupleHouse2DPainter(
                    board: board,
                    level: widget.level,
                    animTime: _animTime,
                    spriteSheet: _spriteSheet,
                    houseState: widget.houseState,
                    equippedItemIds: widget.equippedItemIds,
                    equippedItems: equippedItems,
                    moveMode: _moveMode,
                    selectedItemId: _selectedItemId,
                    draggingItemId: _draggingItemId,
                    hoverTileX: _hoverTileX,
                    hoverTileY: _hoverTileY,
                    blueTile: _blueTile,
                    pinkTile: _pinkTile,
                    blueDir: _blueDir,
                    pinkDir: _pinkDir,
                    bluePose: _bluePose,
                    pinkPose: _pinkPose,
                    blueSeatItemId: _blueSeatItemId,
                    pinkSeatItemId: _pinkSeatItemId,
                    blueSeatSlot: _blueSeatSlot,
                    pinkSeatSlot: _pinkSeatSlot,
                    walkFrame: (_walkTick ~/ 8) % 4,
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

                // 2. Quadro na célula `wallMount` exibindo fotos reais (`avatarBase64`)
                if (frameFootprintRect != null)
                  Positioned(
                    left: frameFootprintRect.left + 2,
                    top: frameFootprintRect.top + 1,
                    width: frameFootprintRect.width - 4,
                    height: frameFootprintRect.height - 4,
                    child: IgnorePointer(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Container(
                          key: const ValueKey('house_wall_couple_photos'),
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            color: frameItem?.id == 'frame_floral_holiday'
                                ? const Color(0xFF2B6E44)
                                : const Color(0xFF7D5032),
                            border: Border.all(
                              color: frameItem?.id == 'frame_landscape_gallery'
                                  ? const Color(0xFFFFD166)
                                  : const Color(0xFF3E2414),
                              width: 2.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.28),
                                blurRadius: 2,
                                offset: const Offset(0, 1.5),
                              ),
                            ],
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
                                radius: 9.0,
                                isBlueTheme: true,
                              ),
                              const SizedBox(width: 2.5),
                              CoupleAvatarWidget(
                                cacheKey:
                                    'house_pink_${widget.pinkName}_${widget.pinkAvatarBase64?.hashCode ?? 0}',
                                initials: widget.pinkName.isNotEmpty
                                    ? widget.pinkName[0]
                                    : 'B',
                                avatarBase64: widget.pinkAvatarBase64,
                                radius: 9.0,
                                isBlueTheme: false,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // 3. Badge do Nível (canto superior esquerdo)
                Positioned(
                  top: 6,
                  left: 10,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.58),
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

                // 4. Botões Som (Mute), "Mover Móveis" e "Meu Bonequinho"
                Positioned(
                  top: 6,
                  right: 10,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        color: Colors.black.withValues(alpha: 0.58),
                        shape: const CircleBorder(),
                        child: InkWell(
                          key: const ValueKey('toggle_house_sound_btn'),
                          customBorder: const CircleBorder(),
                          onTap: () =>
                              setState(() => _soundMuted = !_soundMuted),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              _soundMuted
                                  ? Icons.volume_off_rounded
                                  : Icons.volume_up_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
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

                // 5. Barra inferior: "Guardar no Inventário" ou dica
                Positioned(
                  bottom: 4,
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
                              color: Colors.black.withValues(alpha: 0.74),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${selectedItem.name} (${selectedItem.widthTiles}×${selectedItem.heightTiles})',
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
                                    ? 'Arraste para células verdes • Vermelho = parede/móvel'
                                    : 'Toque nos bonequinhos p/ abraçar • Segure um móvel p/ mover',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.6,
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
      2 => 'Nv. 2 • Casa + Copa & Café',
      3 => 'Nv. 3 • Casa + Lareira Aquecida',
      _ => 'Nv. 4 • Casa Completa + Varanda Jardim',
    };
  }
}

class _CoupleHouse2DPainter extends CustomPainter {
  _CoupleHouse2DPainter({
    required this.board,
    required this.level,
    required this.animTime,
    required this.spriteSheet,
    required this.houseState,
    required this.equippedItemIds,
    required this.equippedItems,
    required this.moveMode,
    required this.selectedItemId,
    required this.draggingItemId,
    required this.hoverTileX,
    required this.hoverTileY,
    required this.blueTile,
    required this.pinkTile,
    required this.blueDir,
    required this.pinkDir,
    required this.bluePose,
    required this.pinkPose,
    required this.blueSeatItemId,
    required this.pinkSeatItemId,
    required this.blueSeatSlot,
    required this.pinkSeatSlot,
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
  final double animTime;
  final ui.Image? spriteSheet;
  final CoupleHouseStateModel houseState;
  final List<String> equippedItemIds;
  final List<HouseFurnitureItem> equippedItems;
  final bool moveMode;
  final String? selectedItemId;
  final String? draggingItemId;
  final int? hoverTileX;
  final int? hoverTileY;
  final Offset blueTile;
  final Offset pinkTile;
  final ChibiDirection blueDir;
  final ChibiDirection pinkDir;
  final ChibiPose bluePose;
  final ChibiPose pinkPose;
  final String? blueSeatItemId;
  final String? pinkSeatItemId;
  final int blueSeatSlot;
  final int pinkSeatSlot;
  final int walkFrame;
  final CharacterConfig blueCharacter;
  final CharacterConfig pinkCharacter;
  final String? blueBubble;
  final String? pinkBubble;
  final bool hugging;
  final String? deliveringItemId;
  final Offset? deliveryTile;
  final double deliveryProgress;

  Rect _tileRect(int c, int r, double tw, double th) =>
      Rect.fromLTWH(board.left + c * tw, board.top + r * th, tw, th);

  Offset _tileCenter(double tx, double ty, double tw, double th) =>
      Offset(board.left + tx * tw, board.top + ty * th);

  /// Centro visual do bonequinho. Enquanto descansa (`sitting`), usa a âncora
  /// exata do colchão/assento do móvel; caso contrário, fica sobre o tile.
  Offset _chibiCenterFor({
    required Offset tilePos,
    required ChibiPose pose,
    required String? seatItemId,
    required int seatSlot,
    required double tw,
    required double th,
    required List<List<HouseTileType>> map,
  }) {
    if (seatItemId != null && pose == ChibiPose.sitting) {
      final seatItem = findHouseItemById(seatItemId);
      if (seatItem != null) {
        final (tx, ty) = houseState.tileForItem(seatItem, level: level);
        final seat = seatTileCenterFor(seatItem, tx, ty, slotIndex: seatSlot);
        return Offset(board.left + seat.dx * tw, board.top + seat.dy * th);
      }
    }
    return _tileCenter(tilePos.dx, tilePos.dy, tw, th) +
        Offset(0, _stairStepOffsetY(tilePos, map));
  }

  /// Garante que o bonequinho sentado seja desenhado DEPOIS do móvel, para
  /// não ser coberto pelo sprite da cama/sofá no teste de profundidade.
  double _chibiBottomY({
    required Offset center,
    required ChibiPose pose,
    required String? seatItemId,
    required double th,
    required double bias,
  }) {
    if (seatItemId != null && pose == ChibiPose.sitting) {
      final seatItem = findHouseItemById(seatItemId);
      if (seatItem != null) {
        final (_, ty) = houseState.tileForItem(seatItem, level: level);
        return board.top + (ty + seatItem.heightTiles) * th + bias;
      }
    }
    return center.dy + 4;
  }

  /// Deslocamento vertical suave ao subir/descer a escada central (`rows 3..4, cols 9..10`).
  double _stairStepOffsetY(Offset tilePos, List<List<HouseTileType>> map) {
    final c = tilePos.dx.floor().clamp(0, kHouseGridCols - 1);
    final r = tilePos.dy.floor().clamp(0, kHouseGridRows - 1);
    if (map[r][c] != HouseTileType.stairs) return 0.0;
    final stepBounce = math.sin(tilePos.dy * math.pi * 4).abs() * 2.5;
    final elevation = (4.8 - tilePos.dy).clamp(0.0, 2.0) * 2.2;
    return -(stepBounce + elevation);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final tw = board.width / kHouseGridCols;
    final th = board.height / kHouseGridRows;
    final map = buildHouseTileMap(level: level);

    // 1. ARQUITETURA PIXEL ART DESENHADA 1:1 A PARTIR DE `map[r][c]`
    _drawMatrixArchitecture(canvas, map, tw, th);

    // 2. SOMBRAS AMBIENTAIS & FEIXES DE LUZ QUENTE COM POEIRA DOURADA
    _drawAmbientShadowsAndLightBeams(canvas, map, tw, th);

    // 3. TAPETES
    for (final item in equippedItems.where((i) => i.isRugItem)) {
      _drawFurnitureItem(canvas, item, tw, th);
    }

    // 4. ITENS DE PAREDE
    for (final item in equippedItems.where((i) => i.isWallItem)) {
      if (item.category == HouseFurnitureCategory.frames) {
        if (moveMode && item.id == selectedItemId) {
          final (fx, fy) = houseState.tileForItem(item, level: level);
          canvas.drawRect(
            Rect.fromLTWH(
              board.left + fx * tw,
              board.top + fy * th,
              item.widthTiles * tw,
              item.heightTiles * th,
            ),
            Paint()
              ..color = const Color(0xFFFFD166)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..isAntiAlias = false,
          );
        }
        continue;
      }
      _drawFurnitureItem(canvas, item, tw, th);
    }

    // 5. LUZES FESTIVAS NO NÍVEL 4
    if (level >= 4) {
      _drawFestiveStringLights(canvas, tw, th);
    }

    // 6. GRADE DE POSICIONAMENTO EXATA
    if (moveMode) {
      _drawExactMatrixGrid(canvas, map, tw, th);
    }

    // 7. ORDENAÇÃO POR `bottomY` (PÉ DO SPRITE) PARA PROFUNDIDADE REAL
    final renderables = <_YRenderable>[];
    for (final item
        in equippedItems.where((i) => !i.isRugItem && !i.isWallItem)) {
      if (item.id == deliveringItemId && deliveryProgress < 0.55) continue;
      final (tx, ty) = houseState.tileForItem(item, level: level);
      final activeRowBottom = (item.id == draggingItemId && hoverTileY != null)
          ? (hoverTileY! + item.heightTiles)
          : (ty + item.heightTiles);
      final bottomY = board.top + activeRowBottom * th;
      renderables.add(
        _YRenderable(
          bottomY: bottomY,
          draw: () {
            _drawFurnitureItem(canvas, item, tw, th);
            // Vaporzinho subindo das canecas de café na mesa
            if (item.interaction == FurnitureInteraction.coffee) {
              final cx = board.left + (tx + item.widthTiles * 0.5) * tw;
              final cy = board.top + (ty + 0.35) * th;
              _drawCoffeeSteamParticles(canvas, Offset(cx, cy));
            }
          },
        ),
      );
    }

    var blueCenter = _chibiCenterFor(
      tilePos: blueTile,
      pose: bluePose,
      seatItemId: blueSeatItemId,
      seatSlot: blueSeatSlot,
      tw: tw,
      th: th,
      map: map,
    );
    var pinkCenter = _chibiCenterFor(
      tilePos: pinkTile,
      pose: pinkPose,
      seatItemId: pinkSeatItemId,
      seatSlot: pinkSeatSlot,
      tw: tw,
      th: th,
      map: map,
    );

    // Repulsão suave: se os dois cruzarem na mesma célula, empurra os centros
    // visuais para lados opostos para nunca desenhar um bonequinho por cima do outro.
    if (!hugging) {
      final blueSeated = blueSeatItemId != null && bluePose == ChibiPose.sitting;
      final pinkSeated = pinkSeatItemId != null && pinkPose == ChibiPose.sitting;
      final delta = pinkCenter - blueCenter;
      final dist = delta.distance;
      final minDist = math.min(tw, th) * 0.62;
      if (dist > 0.01 && dist < minDist) {
        final normal = delta / dist;
        if (blueSeated && !pinkSeated) {
          pinkCenter = blueCenter + normal * minDist;
        } else if (pinkSeated && !blueSeated) {
          blueCenter = pinkCenter - normal * minDist;
        } else {
          final push = (minDist - dist) * 0.5;
          blueCenter -= normal * push;
          pinkCenter += normal * push;
        }
      }
    }

    renderables.add(
      _YRenderable(
        bottomY: _chibiBottomY(
          center: blueCenter,
          pose: bluePose,
          seatItemId: blueSeatItemId,
          th: th,
          bias: 0.2,
        ),
        draw: () => PixelChibiPainter.drawChibi(
          canvas,
          center: blueCenter,
          config: blueCharacter,
          pixelSize: 2.0,
          walkFrame: bluePose == ChibiPose.walking ? walkFrame : -1,
          direction: blueDir,
          pose: bluePose,
          bubbleText: blueBubble,
        ),
      ),
    );

    renderables.add(
      _YRenderable(
        bottomY: _chibiBottomY(
          center: pinkCenter,
          pose: pinkPose,
          seatItemId: pinkSeatItemId,
          th: th,
          bias: 0.3,
        ),
        draw: () => PixelChibiPainter.drawChibi(
          canvas,
          center: pinkCenter,
          config: pinkCharacter,
          pixelSize: 2.0,
          walkFrame: pinkPose == ChibiPose.walking ? walkFrame : -1,
          direction: pinkDir,
          pose: pinkPose,
          bubbleText: pinkBubble,
        ),
      ),
    );

    renderables.sort((a, b) => a.bottomY.compareTo(b.bottomY));
    for (final r in renderables) {
      r.draw();
    }

    // 8. CORAÇÕES NO ABRAÇO
    if (hugging) {
      final mid = Offset(
        (blueCenter.dx + pinkCenter.dx) * 0.5,
        (blueCenter.dy + pinkCenter.dy) * 0.5,
      );
      final floatBob = math.sin(animTime * 5) * 3.0;
      _drawPixelHeart(canvas, mid + Offset(-8, -32 - floatBob), 1.8);
      _drawPixelHeart(canvas, mid + Offset(8, -40 + floatBob), 1.5);
    }

    // 9. ANIMAÇÃO DE ENTREGA DE MÓVEL NOVO
    if (deliveringItemId != null && deliveryTile != null) {
      _drawDeliveryUnboxing(
        canvas,
        _tileCenter(deliveryTile!.dx, deliveryTile!.dy, tw, th),
        deliveryProgress,
      );
    }
  }

  void _drawCoffeeSteamParticles(Canvas canvas, Offset origin) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.52)
      ..isAntiAlias = false;
    for (var i = 0; i < 3; i++) {
      final phase = (animTime * 0.9 + i * 0.33) % 1.0;
      final sx = origin.dx - 4 + i * 4 + math.sin(animTime * 3 + i) * 2.0;
      final sy = origin.dy - phase * 14.0;
      canvas.drawRect(
        Rect.fromLTWH(sx, sy, 2.2, 2.2),
        p..color = Colors.white.withValues(alpha: (1.0 - phase) * 0.55),
      );
    }
  }

  void _drawMatrixArchitecture(
    Canvas canvas,
    List<List<HouseTileType>> map,
    double tw,
    double th,
  ) {
    final pOutline = Paint()
      ..color = const Color(0xFF3A2318)
      ..isAntiAlias = false;
    final pWallCap = Paint()
      ..color = const Color(0xFFB98A58)
      ..isAntiAlias = false;
    final pWallHighlight = Paint()
      ..color = const Color(0xFFCEA06E)
      ..isAntiAlias = false;
    final pWallPlank = Paint()
      ..color = const Color(0xFFD9B889)
      ..isAntiAlias = false;
    final pWallSeam = Paint()
      ..color = const Color(0xFFC29E6D)
      ..strokeWidth = 1.0
      ..isAntiAlias = false;
    final pBaseboard = Paint()
      ..color = const Color(0xFF9E7748)
      ..isAntiAlias = false;
    final pFloor = Paint()
      ..color = const Color(0xFF7D5435)
      ..isAntiAlias = false;
    final pFloorSeam = Paint()
      ..color = const Color(0xFF694429)
      ..strokeWidth = 1.0
      ..isAntiAlias = false;

    if (level >= 4) {
      final gardenDeck = Rect.fromLTWH(
        board.left + 0.5 * tw,
        board.top + 0.3 * th,
        5.5 * tw,
        2.7 * th,
      );
      canvas.drawRect(
        gardenDeck,
        Paint()
          ..color = const Color(0xFF5D7A4C)
          ..isAntiAlias = false,
      );
      final deckInner = gardenDeck.deflate(3);
      canvas.drawRect(
        deckInner,
        Paint()
          ..color = const Color(0xFF8E6340)
          ..isAntiAlias = false,
      );
      for (var x = deckInner.left + tw * 0.5;
          x < deckInner.right;
          x += tw * 0.5) {
        canvas.drawLine(
          Offset(x, deckInner.top),
          Offset(x, deckInner.bottom),
          pFloorSeam,
        );
      }
      if (spriteSheet != null) {
        final sp = Paint()
          ..filterQuality = FilterQuality.none
          ..isAntiAlias = false;
        canvas.drawImageRect(
          spriteSheet!,
          const Rect.fromLTWH(504, 214, 136, 26),
          Rect.fromLTWH(board.left + 0.6 * tw, board.top + 0.2 * th, 5.2 * tw, 0.9 * th),
          sp,
        );
        canvas.drawImageRect(
          spriteSheet!,
          const Rect.fromLTWH(336, 424, 38, 24),
          Rect.fromLTWH(board.left + 0.8 * tw, board.top + 1.3 * th, 1.8 * tw, 1.2 * th),
          sp,
        );
        canvas.drawImageRect(
          spriteSheet!,
          const Rect.fromLTWH(126, 403, 31, 29),
          Rect.fromLTWH(board.left + 3.0 * tw, board.top + 1.2 * th, 1.3 * tw, 1.3 * th),
          sp,
        );
        canvas.drawImageRect(
          spriteSheet!,
          const Rect.fromLTWH(166, 403, 29, 29),
          Rect.fromLTWH(board.left + 4.4 * tw, board.top + 1.2 * th, 1.3 * tw, 1.3 * th),
          sp,
        );
      }
    }

    for (var r = 0; r < kHouseGridRows; r++) {
      for (var c = 0; c < kHouseGridCols; c++) {
        final type = map[r][c];
        if (type == HouseTileType.voidSpace) continue;

        final cellRect = _tileRect(c, r, tw, th);

        if (type == HouseTileType.outerWall) {
          canvas.drawRect(cellRect, pOutline);
          canvas.drawRect(cellRect.deflate(2.0), pWallCap);
          canvas.drawRect(
            Rect.fromLTWH(
              cellRect.left + 3,
              cellRect.top + 3,
              math.max(0, cellRect.width - 6),
              3,
            ),
            pWallHighlight,
          );
        } else if (type == HouseTileType.wallMount ||
            (type == HouseTileType.fixedDecor && (r == 1 || r == 4))) {
          if (r == 4 && type == HouseTileType.fixedDecor) {
            _drawWoodPlankFloorCell(canvas, cellRect, r, c, pFloor, pFloorSeam);
          } else {
            canvas.drawRect(cellRect, pWallPlank);
            final midX = cellRect.left + cellRect.width * 0.5;
            canvas.drawLine(
              Offset(midX, cellRect.top),
              Offset(midX, cellRect.bottom - 4),
              pWallSeam,
            );
            canvas.drawLine(
              Offset(cellRect.right, cellRect.top),
              Offset(cellRect.right, cellRect.bottom - 4),
              pWallSeam,
            );
            canvas.drawRect(
              Rect.fromLTWH(
                cellRect.left,
                cellRect.bottom - 4,
                cellRect.width,
                4,
              ),
              pBaseboard,
            );
          }
        } else {
          _drawWoodPlankFloorCell(canvas, cellRect, r, c, pFloor, pFloorSeam);
        }
      }
    }

    final pSprite = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;

    if (spriteSheet != null) {
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(336, 200, 36, 40),
        _tileRect(7, 1, tw, th).inflate(1),
        pSprite,
      );
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(336, 38, 48, 58),
        Rect.fromLTWH(board.left + 8.85 * tw, board.top + 0.65 * th, 1.3 * tw, 1.4 * th),
        pSprite,
      );
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(384, 200, 36, 40),
        _tileRect(14, 1, tw, th).inflate(1),
        pSprite,
      );
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(336, 544, 72, 55),
        _tileRect(14, 2, tw, th).deflate(2),
        pSprite,
      );
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(432, 214, 40, 26),
        Rect.fromLTWH(board.left + 7 * tw, board.top + 3 * th, 2 * tw, th),
        pSprite,
      );
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(336, 246, 38, 58),
        Rect.fromLTWH(board.left + 9 * tw, board.top + 3 * th, 2 * tw, 2 * th),
        pSprite,
      );
      canvas.drawImageRect(
        spriteSheet!,
        const Rect.fromLTWH(504, 214, 136, 26),
        Rect.fromLTWH(board.left + 11 * tw, board.top + 3 * th, 6 * tw, th),
        pSprite,
      );

      if (level >= 2) {
        canvas.drawImageRect(
          spriteSheet!,
          const Rect.fromLTWH(16, 387, 24, 45),
          Rect.fromLTWH(
            board.left + 15.05 * tw,
            board.top + 1.05 * th,
            0.9 * tw,
            1.85 * th,
          ),
          pSprite,
        );
        canvas.drawImageRect(
          spriteSheet!,
          const Rect.fromLTWH(52, 396, 35, 36),
          _tileRect(16, 2, tw, th),
          pSprite,
        );
        canvas.drawImageRect(
          spriteSheet!,
          const Rect.fromLTWH(122, 469, 12, 11),
          Rect.fromLTWH(
            board.left + 16.25 * tw,
            board.top + 1.85 * th,
            0.42 * tw,
            0.42 * th,
          ),
          pSprite,
        );
      }

      if (level >= 3 &&
          !equippedItems.any((i) =>
              i.isWallItem &&
              houseState.tileForItem(i, level: level).$1 == 8 &&
              houseState.tileForItem(i, level: level).$2 == 1)) {
        canvas.drawImageRect(
          spriteSheet!,
          const Rect.fromLTWH(572, 250, 40, 38),
          _tileRect(8, 1, tw, th),
          pSprite,
        );
      }
    }

    if (level >= 3) {
      _drawBrickFireplace(
        canvas,
        Rect.fromLTWH(board.left + 14 * tw, board.top + 3.85 * th, 2 * tw, 1.15 * th),
      );
    }

    final stepRect = Rect.fromLTWH(
      board.left + 11 * tw,
      board.top + 10 * th,
      2 * tw,
      th,
    );
    for (var s = 0; s < 3; s++) {
      final sy = stepRect.top + (s / 3.0) * stepRect.height;
      canvas.drawRect(
        Rect.fromLTWH(stepRect.left, sy, stepRect.width, stepRect.height / 3.0 - 1),
        Paint()
          ..color = Color.lerp(const Color(0xFF9C6B43), const Color(0xFF6B462B), s / 3.0)!
          ..isAntiAlias = false,
      );
    }
  }

  void _drawWoodPlankFloorCell(
    Canvas canvas,
    Rect cellRect,
    int r,
    int c,
    Paint pFloor,
    Paint pFloorSeam,
  ) {
    canvas.drawRect(cellRect, pFloor);
    final midY = cellRect.top + cellRect.height * 0.5;
    canvas.drawLine(
      Offset(cellRect.left, midY),
      Offset(cellRect.right, midY),
      pFloorSeam,
    );
    canvas.drawLine(
      Offset(cellRect.left, cellRect.bottom),
      Offset(cellRect.right, cellRect.bottom),
      pFloorSeam,
    );
    if ((r + c).isEven) {
      canvas.drawLine(
        Offset(cellRect.left + cellRect.width * 0.5, cellRect.top),
        Offset(cellRect.left + cellRect.width * 0.5, midY),
        pFloorSeam,
      );
    } else {
      canvas.drawLine(
        Offset(cellRect.left + cellRect.width * 0.3, midY),
        Offset(cellRect.left + cellRect.width * 0.3, cellRect.bottom),
        pFloorSeam,
      );
    }
  }

  void _drawBrickFireplace(Canvas canvas, Rect rect) {
    final glowPulse = 0.22 + 0.08 * math.sin(animTime * 7.5);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(rect.center.dx, rect.bottom + 12),
        width: rect.width * 1.5,
        height: 26,
      ),
      Paint()..color = const Color(0xFFFF9F1C).withValues(alpha: glowPulse),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xFF8D3B2D)
        ..isAntiAlias = false,
    );
    canvas.drawRect(
      Rect.fromLTWH(rect.left - 2, rect.top, rect.width + 4, 5),
      Paint()
        ..color = const Color(0xFF5C3A21)
        ..isAntiAlias = false,
    );
    final hearth = Rect.fromCenter(
      center: Offset(rect.center.dx, rect.bottom - rect.height * 0.36),
      width: rect.width * 0.54,
      height: rect.height * 0.58,
    );
    canvas.drawRect(
      hearth,
      Paint()
        ..color = const Color(0xFF221614)
        ..isAntiAlias = false,
    );
    final flicker = (animTime * 8).floor() % 2 == 0 ? -2.0 : 1.5;
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(hearth.center.dx, hearth.bottom - 5),
        width: hearth.width * 0.62,
        height: 8 + flicker.abs(),
      ),
      Paint()
        ..color = const Color(0xFFFF6B00)
        ..isAntiAlias = false,
    );
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(hearth.center.dx + flicker * 0.6, hearth.bottom - 6),
        width: hearth.width * 0.34,
        height: 5,
      ),
      Paint()
        ..color = const Color(0xFFFFD166)
        ..isAntiAlias = false,
    );

    // Faíscas / brasas subindo da lareira
    for (var i = 0; i < 4; i++) {
      final p = (animTime * 1.1 + i * 0.25) % 1.0;
      final ex = hearth.center.dx + math.sin(animTime * 4 + i * 2) * 5.0;
      final ey = hearth.bottom - 4 - p * 18.0;
      canvas.drawRect(
        Rect.fromLTWH(ex, ey, 2.2, 2.2),
        Paint()
          ..color = const Color(0xFFFFD166).withValues(alpha: (1.0 - p) * 0.9)
          ..isAntiAlias = false,
      );
    }
  }

  void _drawAmbientShadowsAndLightBeams(
    Canvas canvas,
    List<List<HouseTileType>> map,
    double tw,
    double th,
  ) {
    for (var r = 1; r < kHouseGridRows; r++) {
      for (var c = 1; c < kHouseGridCols; c++) {
        if (map[r][c] != HouseTileType.floor) continue;
        final rect = _tileRect(c, r, tw, th);

        final above = map[r - 1][c];
        if (above == HouseTileType.wallMount ||
            above == HouseTileType.railing ||
            above == HouseTileType.outerWall ||
            above == HouseTileType.fixedDecor) {
          final shadowRect =
              Rect.fromLTWH(rect.left, rect.top, rect.width, th * 0.36);
          canvas.drawRect(
            shadowRect,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.24),
                  Colors.transparent,
                ],
              ).createShader(shadowRect),
          );
        }

        final leftCell = map[r][c - 1];
        if (leftCell == HouseTileType.outerWall) {
          final sideShadow =
              Rect.fromLTWH(rect.left, rect.top, tw * 0.28, rect.height);
          canvas.drawRect(
            sideShadow,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Colors.black.withValues(alpha: 0.20),
                  Colors.transparent,
                ],
              ).createShader(sideShadow),
          );
        }
      }
    }

    for (final win in equippedItems.where(
      (i) => i.id == 'decor_window_blue' || i.id == 'decor_window_pink',
    )) {
      final (wx, wy) = houseState.tileForItem(win, level: level);
      _drawWarmWindowBeam(
        canvas,
        Rect.fromLTWH(
          board.left + wx * tw,
          board.top + (wy + 1) * th,
          win.widthTiles * tw,
          2.2 * th,
        ),
      );
    }

    if (level >= 3) {
      _drawWarmWindowBeam(
        canvas,
        Rect.fromLTWH(board.left + 8 * tw, board.top + 2 * th, tw, 1.5 * th),
      );
    }
  }

  void _drawWarmWindowBeam(Canvas canvas, Rect area) {
    final beam = Path()
      ..moveTo(area.left + 2, area.top)
      ..lineTo(area.right - 2, area.top)
      ..lineTo(area.right + 10, area.bottom)
      ..lineTo(area.left - 4, area.bottom)
      ..close();
    canvas.drawPath(
      beam,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFFFFE89E).withValues(alpha: 0.26),
            const Color(0xFFFFE89E).withValues(alpha: 0.0),
          ],
        ).createShader(area),
    );

    // Poeira dourada flutuando suavemente dentro do facho de luz
    for (var i = 0; i < 4; i++) {
      final p = (animTime * 0.35 + i * 0.27) % 1.0;
      final mx = area.left +
          (area.width * (0.2 + i * 0.22)) +
          math.sin(animTime * 1.6 + i) * 4.0;
      final my = area.top + p * area.height * 0.85;
      canvas.drawRect(
        Rect.fromLTWH(mx, my, 2.0, 2.0),
        Paint()
          ..color = const Color(0xFFFFF3B0)
              .withValues(alpha: math.sin(p * math.pi) * 0.72)
          ..isAntiAlias = false,
      );
    }
  }

  void _drawFestiveStringLights(Canvas canvas, double tw, double th) {
    const palette = [
      Color(0xFFFFD166),
      Color(0xFFFF6B9D),
      Color(0xFF56CFE1),
      Color(0xFF80ED99),
    ];
    for (var c = 7; c <= 16; c++) {
      final pulse = 0.55 + 0.45 * math.sin(animTime * 4.0 + c);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(board.left + (c + 0.5) * tw, board.top + 1.12 * th),
          width: 4,
          height: 4,
        ),
        Paint()
          ..color = palette[c % palette.length].withValues(alpha: pulse)
          ..isAntiAlias = false,
      );
    }
    for (var c = 1; c <= 5; c++) {
      final pulse = 0.55 + 0.45 * math.sin(animTime * 4.0 + c + 2);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(board.left + (c + 0.5) * tw, board.top + 4.12 * th),
          width: 4,
          height: 4,
        ),
        Paint()
          ..color = palette[(c + 1) % palette.length].withValues(alpha: pulse)
          ..isAntiAlias = false,
      );
    }
  }

  void _drawExactMatrixGrid(
    Canvas canvas,
    List<List<HouseTileType>> map,
    double tw,
    double th,
  ) {
    final activeItem = draggingItemId != null
        ? findHouseItemById(draggingItemId!)
        : (selectedItemId != null ? findHouseItemById(selectedItemId!) : null);
    final showWallMount = activeItem?.isWallItem ?? false;

    final gridStroke = Paint()
      ..color = const Color(0xFFFFF3D6).withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..isAntiAlias = false;

    final gridFill = Paint()
      ..color = const Color(0xFFFFF3D6).withValues(alpha: 0.06)
      ..isAntiAlias = false;

    for (var r = 0; r < kHouseGridRows; r++) {
      for (var c = 0; c < kHouseGridCols; c++) {
        final cell = map[r][c];
        final isValidCell = showWallMount
            ? cell == HouseTileType.wallMount
            : cell == HouseTileType.floor;
        if (isValidCell) {
          final rect = _tileRect(c, r, tw, th);
          canvas.drawRect(rect, gridFill);
          canvas.drawRect(rect.deflate(0.5), gridStroke);
        }
      }
    }

    if (draggingItemId != null && hoverTileX != null && hoverTileY != null) {
      final dragItem = findHouseItemById(draggingItemId!);
      if (dragItem != null) {
        final canPlace = houseState.canPlaceItemAt(
          dragItem,
          hoverTileX!,
          hoverTileY!,
          level: level,
          activeEquippedIds: equippedItemIds,
        );
        final highlightPaint = Paint()
          ..color = (canPlace
                  ? const Color(0xFF2EC4B6)
                  : const Color(0xFFE63946))
              .withValues(alpha: 0.52)
          ..isAntiAlias = false;
        final borderPaint = Paint()
          ..color = canPlace ? const Color(0xFF80FFDB) : const Color(0xFFFF6B6B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..isAntiAlias = false;

        for (var dy = 0; dy < dragItem.heightTiles; dy++) {
          for (var dx = 0; dx < dragItem.widthTiles; dx++) {
            final cx = hoverTileX! + dx;
            final cy = hoverTileY! + dy;
            if (cx >= 0 &&
                cx < kHouseGridCols &&
                cy >= 0 &&
                cy < kHouseGridRows) {
              canvas.drawRect(_tileRect(cx, cy, tw, th), highlightPaint);
            }
          }
        }
        canvas.drawRect(
          Rect.fromLTWH(
            board.left + hoverTileX! * tw,
            board.top + hoverTileY! * th,
            dragItem.widthTiles * tw,
            dragItem.heightTiles * th,
          ),
          borderPaint,
        );
      }
    }
  }

  void _drawFurnitureItem(
    Canvas canvas,
    HouseFurnitureItem item,
    double tw,
    double th,
  ) {
    var (tx, ty) = houseState.tileForItem(item, level: level);
    final isDragging = item.id == draggingItemId;
    if (isDragging && hoverTileX != null && hoverTileY != null) {
      tx = hoverTileX!;
      ty = hoverTileY!;
    }

    final footprint = Rect.fromLTWH(
      board.left + tx * tw,
      board.top + ty * th,
      item.widthTiles * tw,
      item.heightTiles * th,
    );

    final pad = item.isRugItem ? 1.0 : 2.0;
    final maxW = math.max(4.0, footprint.width - pad * 2);
    final maxH = math.max(4.0, footprint.height - pad * 2);
    final scale = math.min(
      maxW / item.spriteRect.width,
      maxH / item.spriteRect.height,
    );
    final dstW = item.spriteRect.width * scale;
    final dstH = item.spriteRect.height * scale;
    final dst = Rect.fromCenter(
      center: Offset(
        footprint.center.dx,
        item.isWallItem
            ? footprint.center.dy - 1
            : footprint.bottom - dstH * 0.5 - pad,
      ),
      width: dstW,
      height: dstH,
    );

    if (!item.isWallItem && !item.isRugItem) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(dst.center.dx, dst.bottom - 1.5),
          width: dstW * 0.84,
          height: 7,
        ),
        Paint()..color = Colors.black.withValues(alpha: 0.25),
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
              ? Colors.white.withValues(alpha: 0.84)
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

    if (moveMode && item.id == selectedItemId && !isDragging) {
      canvas.drawRect(
        footprint.deflate(0.5),
        Paint()
          ..color = const Color(0xFFFFD166)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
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
      _drawParcelBox(
        canvas,
        Offset(target.dx + shake, target.dy),
        open: p > 0.52,
      );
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
    canvas.drawRect(
      Rect.fromLTWH(center.dx - 2 * px, center.dy - px, px, px),
      p,
    );
    canvas.drawRect(Rect.fromLTWH(center.dx + px, center.dy - px, px, px), p);
    canvas.drawRect(
      Rect.fromLTWH(center.dx - 3 * px, center.dy, 7 * px, px),
      p,
    );
    canvas.drawRect(
      Rect.fromLTWH(center.dx - 2 * px, center.dy + px, 5 * px, px),
      p,
    );
    canvas.drawRect(
      Rect.fromLTWH(center.dx - px, center.dy + 2 * px, 3 * px, px),
      p,
    );
    canvas.drawRect(Rect.fromLTWH(center.dx, center.dy + 3 * px, px, px), p);
  }

  @override
  bool shouldRepaint(covariant _CoupleHouse2DPainter oldDelegate) => true;
}

class _YRenderable {
  _YRenderable({required this.bottomY, required this.draw});
  final double bottomY;
  final VoidCallback draw;
}

/// Renderizador de bonequinho chibi em pixel art 4 direções (`isAntiAlias = false`)
/// com poses animadas (caminhar, sentar, tomar café, ler, acenar e abraçar).
class PixelChibiPainter {
  static void drawChibi(
    Canvas canvas, {
    required Offset center,
    required CharacterConfig config,
    double pixelSize = 2.0,
    int walkFrame = -1,
    ChibiDirection direction = ChibiDirection.front,
    ChibiPose pose = ChibiPose.idle,
    String? bubbleText,
  }) {
    final px = pixelSize;
    final bodyBounce = (walkFrame == 1 || walkFrame == 3) ? -1 : 0;
    final sitDrop = pose == ChibiPose.sitting ? 2 : 0;
    final topLeft = Offset(
      center.dx - 6 * px,
      center.dy - (14 - bodyBounce - sitDrop) * px,
    );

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

    // Sombra elíptica no chão
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + 2 * px),
        width: 11 * px,
        height: 4 * px,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.26),
    );

    // Pernas (sentado ou caminhando em 4 fases)
    if (pose == ChibiPose.sitting) {
      pRect(3, 12, 6, 2, const Color(0xFF2B2D42));
    } else {
      final legL = walkFrame == 0 ? -1 : (walkFrame == 2 ? 1 : 0);
      final legR = walkFrame == 2 ? -1 : (walkFrame == 0 ? 1 : 0);
      pRect(3, 12 + legL, 2, 3, const Color(0xFF2B2D42));
      pRect(7, 12 + legR, 2, 3, const Color(0xFF2B2D42));
    }

    // Roupa
    final outfit = config.outfitColor;
    pRect(3, 8, 6, 4, outfit);
    if (config.outfitStyleIndex == 1) {
      pRect(2, 10, 8, 3, outfit);
    } else if (config.outfitStyleIndex == 2) {
      pRect(4, 8, 4, 1, Colors.white.withValues(alpha: 0.72));
    }

    // Braços (acenar / café / livro / caminhar)
    final armSwingL = walkFrame == 2 ? -1 : 0;
    final armSwingR = walkFrame == 0 ? -1 : 0;
    if (pose == ChibiPose.waving || pose == ChibiPose.hugging) {
      pRect(1, 6, 2, 3, config.skinColor);
      pRect(9, 6, 2, 3, config.skinColor);
    } else {
      pRect(2, 8 + armSwingL, 1, 3, config.skinColor);
      pRect(9, 8 + armSwingR, 1, 3, config.skinColor);
    }

    // Props na mão (caneca de café / livro aberto)
    if (pose == ChibiPose.coffee) {
      pRect(9, 9, 2, 2, Colors.white);
      pRect(9, 8, 1, 1, const Color(0xFF6F4E37));
    } else if (pose == ChibiPose.reading) {
      pRect(4, 9, 4, 2, const Color(0xFFFFF8E7));
      pRect(5, 9, 2, 2, const Color(0xFFD4A373));
    }

    // Cabeça Chibi
    pRect(2, 2, 8, 6, config.skinColor);

    // Expressão facial por direção (4 direções)
    if (direction == ChibiDirection.front) {
      pRect(4, 5, 1, 1, const Color(0xFF1D1E26));
      pRect(7, 5, 1, 1, const Color(0xFF1D1E26));
      // Bochechas rosadas fofas
      pRect(3, 6, 1, 1, const Color(0xFFFF8FAB).withValues(alpha: 0.65));
      pRect(8, 6, 1, 1, const Color(0xFFFF8FAB).withValues(alpha: 0.65));
    } else if (direction == ChibiDirection.right) {
      pRect(7, 5, 1, 1, const Color(0xFF1D1E26));
      pRect(8, 6, 1, 1, const Color(0xFFFF8FAB).withValues(alpha: 0.65));
    } else if (direction == ChibiDirection.left) {
      pRect(4, 5, 1, 1, const Color(0xFF1D1E26));
      pRect(3, 6, 1, 1, const Color(0xFFFF8FAB).withValues(alpha: 0.65));
    }
    // `ChibiDirection.back`: parte de trás da cabeça coberta pelo cabelo!

    // Cabelo
    final hair = config.hairColor;
    if (direction == ChibiDirection.back) {
      pRect(2, 1, 8, 6, hair);
      if (config.hairStyleIndex == 1 || config.hairStyleIndex == 3) {
        pRect(1, 2, 10, 7, hair);
      }
    } else {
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
    }

    // Acessórios
    if (config.accessoryIndex == 1 && direction != ChibiDirection.back) {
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

    // Balão de fala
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
