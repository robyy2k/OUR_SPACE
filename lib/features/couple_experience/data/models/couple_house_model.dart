import 'dart:collection';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Dimensões da matriz única da Casa 2D (18 colunas × 11 linhas).
const int kHouseGridCols = 18;
const int kHouseGridRows = 11;

/// Tipos de célula na matriz única (`houseTileMap`) que governa simultaneamente
/// o desenho arquitetônico, o grid de "Mover Móveis" e a colisão.
enum HouseTileType {
  /// Área externa fora das paredes (ou varanda jardim no Nível 4).
  voidSpace,

  /// Parede estrutural externa ou parede divisória interna (bloqueado).
  outerWall,

  /// Cerca / balaustrada interna de madeira (bloqueado para móveis).
  railing,

  /// Escadinha de madeira ligando Hall Superior à Sala (caminhável, sem móveis).
  stairs,

  /// Elemento arquitetônico fixo (arco, porta, copa Nv.2, lareira Nv.3).
  fixedDecor,

  /// Faixa de parede interna com rodapé onde quadros, janelas e relógios encaixam.
  wallMount,

  /// Piso de madeira livre onde móveis de chão, tapetes e bonequinhos ficam.
  floor,
}

/// Constrói a matriz `11 × 18` (`map[row][col]`) da planta baixa da casa
/// conforme o nível atual do casal (`1..4`).
List<List<HouseTileType>> buildHouseTileMap({int level = 1}) {
  final map = List<List<HouseTileType>>.generate(
    kHouseGridRows,
    (_) => List<HouseTileType>.filled(
      kHouseGridCols,
      HouseTileType.voidSpace,
    ),
  );

  // --- ALA DIREITA SUPERIOR: HALL / CORREDOR (cols 6..17, rows 0..3) ---
  for (var c = 6; c <= 17; c++) {
    map[0][c] = HouseTileType.outerWall;
  }
  map[1][6] = HouseTileType.outerWall;
  map[1][7] = HouseTileType.fixedDecor; // Arco escuro
  map[1][8] = HouseTileType.wallMount;
  map[1][9] = HouseTileType.fixedDecor; // Estante embutida do hall
  map[1][10] = HouseTileType.wallMount;
  map[1][11] = HouseTileType.wallMount; // Quadro do casal (11..12)
  map[1][12] = HouseTileType.wallMount;
  map[1][13] = HouseTileType.wallMount; // Relógio / parede livre
  map[1][14] = HouseTileType.fixedDecor; // Porta de entrada arqueada
  map[1][15] = level >= 2
      ? HouseTileType.fixedDecor // Prateleiras da Copa/Cozinha (Nv.2+)
      : HouseTileType.wallMount;
  map[1][16] = level >= 2
      ? HouseTileType.fixedDecor
      : HouseTileType.wallMount;
  map[1][17] = HouseTileType.outerWall;

  // Row 2: Piso do corredor superior (e bancada da Copa no Nv.2+)
  map[2][6] = HouseTileType.outerWall;
  for (var c = 7; c <= 16; c++) {
    map[2][c] = (level >= 2 && c >= 15)
        ? HouseTileType.fixedDecor // Bancada com pia & cafeteira (Nv.2+)
        : HouseTileType.floor;
  }
  map[2][17] = HouseTileType.outerWall;

  // Row 3: Topo da parede do Quarto (cols 0..6) + Balaustrada & Escada (cols 7..16)
  for (var c = 0; c <= 6; c++) {
    map[3][c] = HouseTileType.outerWall;
  }
  map[3][7] = HouseTileType.railing;
  map[3][8] = HouseTileType.railing;
  map[3][9] = HouseTileType.stairs;
  map[3][10] = HouseTileType.stairs;
  for (var c = 11; c <= 16; c++) {
    map[3][c] = HouseTileType.railing;
  }
  map[3][17] = HouseTileType.outerWall;

  // --- QUARTO À ESQUERDA (cols 0..5, rows 4..10) & SALA À DIREITA (cols 7..17, rows 4..10) ---
  // Row 4: Parede interna do Quarto (cols 1..5) + topo da Sala (cols 7..16)
  map[4][0] = HouseTileType.outerWall;
  for (var c = 1; c <= 5; c++) {
    map[4][c] = HouseTileType.wallMount;
  }
  map[4][6] = HouseTileType.outerWall; // Parede divisória
  map[4][7] = HouseTileType.floor;
  map[4][8] = HouseTileType.floor;
  map[4][9] = HouseTileType.stairs;
  map[4][10] = HouseTileType.stairs;
  for (var c = 11; c <= 16; c++) {
    map[4][c] = (level >= 3 && (c == 14 || c == 15))
        ? HouseTileType.fixedDecor // Lareira de tijolos com fogo animado (Nv.3+)
        : HouseTileType.floor;
  }
  map[4][17] = HouseTileType.outerWall;

  // Rows 5..9: Pisos internos do Quarto e da Sala + Passagem aberta em col 6, rows 6..7
  for (var r = 5; r <= 9; r++) {
    map[r][0] = HouseTileType.outerWall;
    for (var c = 1; c <= 5; c++) {
      map[r][c] = HouseTileType.floor;
    }
    // Col 6: Parede divisória, exceto passagem aberta nas linhas 6 e 7
    map[r][6] = (r == 6 || r == 7)
        ? HouseTileType.floor
        : HouseTileType.outerWall;
    for (var c = 7; c <= 16; c++) {
      map[r][c] = HouseTileType.floor;
    }
    map[r][17] = HouseTileType.outerWall;
  }

  // Row 10: Parede externa inferior com degrau de entrada em cols 11..12
  for (var c = 0; c <= 17; c++) {
    map[10][c] = (c == 11 || c == 12)
        ? HouseTileType.stairs
        : HouseTileType.outerWall;
  }

  return map;
}

/// Verifica se uma única célula `(tileX, tileY)` é válida na matriz da casa.
bool isHouseTileValid(
  int tileX,
  int tileY, {
  required bool isWallItem,
  int level = 1,
}) {
  if (tileX < 0 ||
      tileX >= kHouseGridCols ||
      tileY < 0 ||
      tileY >= kHouseGridRows) {
    return false;
  }
  final map = buildHouseTileMap(level: level);
  final cell = map[tileY][tileX];
  return isWallItem
      ? cell == HouseTileType.wallMount
      : cell == HouseTileType.floor;
}

/// Categorias da Casa 2D Top-Down em Pixel Art (DreamyPixelArt Interior.png).
enum HouseFurnitureCategory {
  bedsAndSofas('Camas & Sofás'),
  tables('Mesas & Bancadas'),
  shelves('Estantes & Armários'),
  rugs('Tapetes & Pisos'),
  decor('Janelas, Plantas & Detalhes'),
  frames('Quadros do Casal');

  const HouseFurnitureCategory(this.label);
  final String label;
}

/// Tipo de interação autônoma dos bonequinhos com o móvel.
enum FurnitureInteraction {
  none,
  rest,
  coffee,
  read,
  admire,
}

class HouseFurnitureItem {
  const HouseFurnitureItem({
    required this.id,
    required this.name,
    required this.category,
    required this.slotGroup,
    required this.minLevel,
    required this.cost,
    required this.spriteRect,
    required this.defaultTileX,
    required this.defaultTileY,
    this.widthTiles = 1,
    this.heightTiles = 1,
    this.isStarter = false,
    this.isChristmasItem = false,
    this.isWallItem = false,
    this.isRugItem = false,
    this.interaction = FurnitureInteraction.none,
  });

  final String id;
  final String name;
  final HouseFurnitureCategory category;

  /// Grupo de substituição (ex.: trocar `bed_single` por `bed_double`, mas
  /// permitir ter `bed` + `armchair` juntos na casa!).
  final String slotGroup;
  final int minLevel;
  final int cost;

  /// Recorte exato em pixels dentro de `assets/room_sprites/Pixel_Interiors/Interior.png`.
  final Rect spriteRect;

  /// Âncora superior-esquerda `(col, row)` padrão na matriz `18 × 11`.
  final int defaultTileX;
  final int defaultTileY;

  /// Quantas colunas e linhas da matriz este móvel ocupa (`1x1`, `2x1`, `1x2`, `2x2`, `3x2`).
  final int widthTiles;
  final int heightTiles;

  final bool isStarter;
  final bool isChristmasItem;
  final bool isWallItem;
  final bool isRugItem;
  final FurnitureInteraction interaction;

  bool get isFreeStarter => isStarter || (cost == 0 && minLevel == 1);

  /// Móveis sólidos de chão bloqueiam o movimento dos bonequinhos; tapetes e itens de parede não.
  bool get blocksMovement => !isWallItem && !isRugItem;
}

/// Constrói a matriz booleana `walkableGrid[row][col]` combinando `houseTileMap`
/// com todos os móveis sólidos posicionados (`blocksMovement == true`).
/// Apenas `floor` e `stairs` internos (rows 0..9) são caminháveis — forçando a
/// passagem entre o Hall Superior e a Sala pela escada central.
List<List<bool>> buildWalkableGrid(
  CoupleHouseStateModel houseState, {
  int level = 1,
  List<String>? activeEquippedIds,
}) {
  final map = buildHouseTileMap(level: level);
  final grid = List<List<bool>>.generate(
    kHouseGridRows,
    (r) => List<bool>.generate(kHouseGridCols, (c) {
      if (r >= kHouseGridRows - 1) return false; // mantém bonequinhos dentro da casa
      final cell = map[r][c];
      return cell == HouseTileType.floor || cell == HouseTileType.stairs;
    }),
  );

  final ids = activeEquippedIds ?? houseState.equippedItemIds;
  for (final id in ids) {
    final item = findHouseItemById(id);
    if (item == null || !item.blocksMovement) continue;
    final (tx, ty) = houseState.tileForItem(item, level: level);
    for (var dy = 0; dy < item.heightTiles; dy++) {
      for (var dx = 0; dx < item.widthTiles; dx++) {
        final cx = tx + dx;
        final cy = ty + dy;
        if (cx >= 0 &&
            cx < kHouseGridCols &&
            cy >= 0 &&
            cy < kHouseGridRows) {
          grid[cy][cx] = false;
        }
      }
    }
  }
  return grid;
}

/// Encontra o tile caminhável mais próximo de `(startX, startY)` via BFS.
(int, int)? findNearestWalkableTile(
  List<List<bool>> walkable,
  int startX,
  int startY,
) {
  final sx = startX.clamp(0, kHouseGridCols - 1);
  final sy = startY.clamp(0, kHouseGridRows - 1);
  if (walkable[sy][sx]) return (sx, sy);

  final visited = List<List<bool>>.generate(
    kHouseGridRows,
    (_) => List<bool>.filled(kHouseGridCols, false),
  );
  final queue = Queue<(int, int)>()..add((sx, sy));
  visited[sy][sx] = true;
  const dirs = [(0, -1), (0, 1), (-1, 0), (1, 0)];

  while (queue.isNotEmpty) {
    final (cx, cy) = queue.removeFirst();
    for (final (dx, dy) in dirs) {
      final nx = cx + dx;
      final ny = cy + dy;
      if (nx < 0 ||
          nx >= kHouseGridCols ||
          ny < 0 ||
          ny >= kHouseGridRows ||
          visited[ny][nx]) {
        continue;
      }
      if (walkable[ny][nx]) return (nx, ny);
      visited[ny][nx] = true;
      queue.add((nx, ny));
    }
  }
  return null;
}

/// Retorna os tiles caminháveis imediatamente adjacentes ao retângulo de um móvel.
List<(int, int)> findAdjacentWalkableTiles(
  List<List<bool>> walkable,
  HouseFurnitureItem item,
  int anchorX,
  int anchorY,
) {
  final result = <(int, int)>[];
  final seen = <int>{};

  void tryAdd(int x, int y) {
    if (x < 0 || x >= kHouseGridCols || y < 0 || y >= kHouseGridRows) return;
    if (!walkable[y][x]) return;
    final key = y * kHouseGridCols + x;
    if (seen.add(key)) result.add((x, y));
  }

  // Prioriza a frente (linha abaixo do móvel), depois laterais e topo
  for (var dx = 0; dx < item.widthTiles; dx++) {
    tryAdd(anchorX + dx, anchorY + item.heightTiles);
  }
  for (var dy = 0; dy < item.heightTiles; dy++) {
    tryAdd(anchorX - 1, anchorY + dy);
    tryAdd(anchorX + item.widthTiles, anchorY + dy);
  }
  for (var dx = 0; dx < item.widthTiles; dx++) {
    tryAdd(anchorX + dx, anchorY - 1);
  }
  return result;
}

/// Calcula a menor rota ortogonal (BFS 4 direções, sem cortar quinas) sobre
/// `walkableGrid` entre `start` e `goal`. Retorna a lista de tiles `(col, row)`
/// incluindo o destino (ou vazia se inalcançável).
List<(int, int)> findTilePath(
  List<List<bool>> walkable,
  (int, int) start,
  (int, int) goal,
) {
  final safeStart = findNearestWalkableTile(walkable, start.$1, start.$2);
  if (safeStart == null) return const [];
  final (sx, sy) = safeStart;
  final (gx, gy) = goal;
  if (gx < 0 ||
      gx >= kHouseGridCols ||
      gy < 0 ||
      gy >= kHouseGridRows ||
      !walkable[gy][gx]) {
    return const [];
  }
  if (sx == gx && sy == gy) return [(sx, sy)];

  final parent = List<List<(int, int)?>>.generate(
    kHouseGridRows,
    (_) => List<(int, int)?>.filled(kHouseGridCols, null),
  );
  final visited = List<List<bool>>.generate(
    kHouseGridRows,
    (_) => List<bool>.filled(kHouseGridCols, false),
  );
  final queue = Queue<(int, int)>()..add((sx, sy));
  visited[sy][sx] = true;
  const dirs = [(0, -1), (0, 1), (-1, 0), (1, 0)];

  var found = false;
  while (queue.isNotEmpty) {
    final (cx, cy) = queue.removeFirst();
    if (cx == gx && cy == gy) {
      found = true;
      break;
    }
    for (final (dx, dy) in dirs) {
      final nx = cx + dx;
      final ny = cy + dy;
      if (nx < 0 ||
          nx >= kHouseGridCols ||
          ny < 0 ||
          ny >= kHouseGridRows ||
          visited[ny][nx] ||
          !walkable[ny][nx]) {
        continue;
      }
      visited[ny][nx] = true;
      parent[ny][nx] = (cx, cy);
      queue.add((nx, ny));
    }
  }

  if (!found) return const [];
  final path = <(int, int)>[];
  (int, int)? cur = (gx, gy);
  while (cur != null && !(cur.$1 == sx && cur.$2 == sy)) {
    path.add(cur);
    cur = parent[cur.$2][cur.$1];
  }
  return path.reversed.toList();
}

/// Posição customizada de um móvel no grid, persistida em Firestore.
class PlacedHouseFurniture {
  const PlacedHouseFurniture({
    required this.itemId,
    required this.tileX,
    required this.tileY,
  });

  final String itemId;
  final int tileX;
  final int tileY;

  Map<String, dynamic> toMap() => {
        'itemId': itemId,
        'tileX': tileX,
        'tileY': tileY,
      };

  factory PlacedHouseFurniture.fromMap(Map<String, dynamic> map) {
    return PlacedHouseFurniture(
      itemId: (map['itemId'] as String?) ?? '',
      tileX: (map['tileX'] as num?)?.toInt() ?? 1,
      tileY: (map['tileY'] as num?)?.toInt() ?? 5,
    );
  }
}

/// Catálogo completo de móveis e decorações alinhados ao grid `18 × 11`.
const List<HouseFurnitureItem> kCoupleHouseCatalog = [
  // =========================================================================
  // 1. CAMAS & SOFÁS
  // =========================================================================
  HouseFurnitureItem(
    id: 'bed_single_starter',
    name: 'Cama de Solteiro Inicial',
    category: HouseFurnitureCategory.bedsAndSofas,
    slotGroup: 'bed',
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(64, 47, 30, 49),
    defaultTileX: 1,
    defaultTileY: 5,
    widthTiles: 1,
    heightTiles: 2,
    isStarter: true,
    interaction: FurnitureInteraction.rest,
  ),
  HouseFurnitureItem(
    id: 'sofa_armchair_reading',
    name: 'Poltrona de Leitura',
    category: HouseFurnitureCategory.bedsAndSofas,
    slotGroup: 'armchair',
    minLevel: 1,
    cost: 20,
    spriteRect: Rect.fromLTWH(240, 135, 26, 25),
    defaultTileX: 14,
    defaultTileY: 7,
    widthTiles: 1,
    heightTiles: 1,
    interaction: FurnitureInteraction.rest,
  ),
  HouseFurnitureItem(
    id: 'bed_double_blue',
    name: 'Cama de Casal Azul',
    category: HouseFurnitureCategory.bedsAndSofas,
    slotGroup: 'bed',
    minLevel: 1,
    cost: 30,
    spriteRect: Rect.fromLTWH(16, 50, 43, 46),
    defaultTileX: 1,
    defaultTileY: 5,
    widthTiles: 2,
    heightTiles: 2,
    interaction: FurnitureInteraction.rest,
  ),
  HouseFurnitureItem(
    id: 'bed_double_pink',
    name: 'Cama de Casal Rosé',
    category: HouseFurnitureCategory.bedsAndSofas,
    slotGroup: 'bed',
    minLevel: 2,
    cost: 40,
    spriteRect: Rect.fromLTWH(112, 50, 43, 46),
    defaultTileX: 1,
    defaultTileY: 5,
    widthTiles: 2,
    heightTiles: 2,
    interaction: FurnitureInteraction.rest,
  ),
  HouseFurnitureItem(
    id: 'bed_double_cozy_cream',
    name: 'Cama de Casal Aconchegante',
    category: HouseFurnitureCategory.bedsAndSofas,
    slotGroup: 'bed',
    minLevel: 3,
    cost: 55,
    spriteRect: Rect.fromLTWH(208, 50, 43, 46),
    defaultTileX: 1,
    defaultTileY: 5,
    widthTiles: 2,
    heightTiles: 2,
    interaction: FurnitureInteraction.rest,
  ),

  // =========================================================================
  // 2. MESAS & BANCADAS
  // =========================================================================
  HouseFurnitureItem(
    id: 'table_small_starter',
    name: 'Mesa Pequena Inicial',
    category: HouseFurnitureCategory.tables,
    slotGroup: 'main_table',
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(224, 288, 40, 32),
    defaultTileX: 11,
    defaultTileY: 7,
    widthTiles: 2,
    heightTiles: 1,
    isStarter: true,
    interaction: FurnitureInteraction.coffee,
  ),
  HouseFurnitureItem(
    id: 'table_round_coffee',
    name: 'Mesa de Centro com Café',
    category: HouseFurnitureCategory.tables,
    slotGroup: 'main_table',
    minLevel: 1,
    cost: 25,
    spriteRect: Rect.fromLTWH(195, 329, 45, 39),
    defaultTileX: 11,
    defaultTileY: 7,
    widthTiles: 2,
    heightTiles: 2,
    interaction: FurnitureInteraction.coffee,
  ),
  HouseFurnitureItem(
    id: 'table_dining_mugs',
    name: 'Mesa de Jantar com Canecas',
    category: HouseFurnitureCategory.tables,
    slotGroup: 'main_table',
    minLevel: 2,
    cost: 40,
    spriteRect: Rect.fromLTWH(16, 262, 108, 58),
    defaultTileX: 11,
    defaultTileY: 7,
    widthTiles: 3,
    heightTiles: 2,
    interaction: FurnitureInteraction.coffee,
  ),
  HouseFurnitureItem(
    id: 'table_wooden_desk',
    name: 'Escrivaninha de Madeira',
    category: HouseFurnitureCategory.tables,
    slotGroup: 'desk',
    minLevel: 3,
    cost: 45,
    spriteRect: Rect.fromLTWH(140, 263, 64, 57),
    defaultTileX: 7,
    defaultTileY: 8,
    widthTiles: 2,
    heightTiles: 2,
    interaction: FurnitureInteraction.read,
  ),

  // =========================================================================
  // 3. ESTANTES & ARMÁRIOS
  // =========================================================================
  HouseFurnitureItem(
    id: 'shelf_nightstand_lamp',
    name: 'Criado-Mudo com Abajur',
    category: HouseFurnitureCategory.shelves,
    slotGroup: 'nightstand',
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(240, 181, 26, 27),
    defaultTileX: 3,
    defaultTileY: 5,
    widthTiles: 1,
    heightTiles: 1,
    isStarter: true,
    interaction: FurnitureInteraction.none,
  ),
  HouseFurnitureItem(
    id: 'shelf_classic_bookshelf',
    name: 'Estante de Livros Clássica',
    category: HouseFurnitureCategory.shelves,
    slotGroup: 'bookshelf',
    minLevel: 1,
    cost: 25,
    spriteRect: Rect.fromLTWH(336, 38, 48, 58),
    defaultTileX: 11,
    defaultTileY: 4,
    widthTiles: 2,
    heightTiles: 2,
    interaction: FurnitureInteraction.read,
  ),
  HouseFurnitureItem(
    id: 'shelf_wardrobe_wood',
    name: 'Armário de Madeira',
    category: HouseFurnitureCategory.shelves,
    slotGroup: 'wardrobe',
    minLevel: 2,
    cost: 35,
    spriteRect: Rect.fromLTWH(64, 115, 35, 45),
    defaultTileX: 4,
    defaultTileY: 5,
    widthTiles: 1,
    heightTiles: 2,
    interaction: FurnitureInteraction.none,
  ),
  HouseFurnitureItem(
    id: 'shelf_double_low',
    name: 'Estante Dupla',
    category: HouseFurnitureCategory.shelves,
    slotGroup: 'bookshelf',
    minLevel: 3,
    cost: 50,
    spriteRect: Rect.fromLTWH(400, 61, 48, 35),
    defaultTileX: 11,
    defaultTileY: 4,
    widthTiles: 2,
    heightTiles: 1,
    interaction: FurnitureInteraction.read,
  ),

  // =========================================================================
  // 4. TAPETES & PISOS
  // =========================================================================
  HouseFurnitureItem(
    id: 'rug_simple_cream',
    name: 'Tapete Simples Creme',
    category: HouseFurnitureCategory.rugs,
    slotGroup: 'living_rug',
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(240, 544, 81, 62),
    defaultTileX: 11,
    defaultTileY: 7,
    widthTiles: 3,
    heightTiles: 2,
    isStarter: true,
    isRugItem: true,
  ),
  HouseFurnitureItem(
    id: 'rug_cozy_red',
    name: 'Tapete Redondo Aconchegante',
    category: HouseFurnitureCategory.rugs,
    slotGroup: 'bedroom_rug',
    minLevel: 1,
    cost: 20,
    spriteRect: Rect.fromLTWH(16, 544, 78, 46),
    defaultTileX: 2,
    defaultTileY: 8,
    widthTiles: 2,
    heightTiles: 2,
    isChristmasItem: true,
    isRugItem: true,
  ),
  HouseFurnitureItem(
    id: 'rug_living_large',
    name: 'Tapete Grande da Sala',
    category: HouseFurnitureCategory.rugs,
    slotGroup: 'living_rug',
    minLevel: 2,
    cost: 35,
    spriteRect: Rect.fromLTWH(112, 544, 110, 77),
    defaultTileX: 10,
    defaultTileY: 6,
    widthTiles: 4,
    heightTiles: 3,
    isRugItem: true,
  ),
  HouseFurnitureItem(
    id: 'rug_blue_dream',
    name: 'Tapete Azul Sonho',
    category: HouseFurnitureCategory.rugs,
    slotGroup: 'living_rug',
    minLevel: 3,
    cost: 40,
    spriteRect: Rect.fromLTWH(544, 544, 79, 60),
    defaultTileX: 11,
    defaultTileY: 7,
    widthTiles: 3,
    heightTiles: 2,
    isRugItem: true,
  ),

  // =========================================================================
  // 5. JANELAS, PLANTAS & DETALHES
  // =========================================================================
  HouseFurnitureItem(
    id: 'decor_window_blue',
    name: 'Janela com Cortina Azul',
    category: HouseFurnitureCategory.decor,
    slotGroup: 'bedroom_window',
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(572, 250, 40, 38),
    defaultTileX: 2,
    defaultTileY: 4,
    widthTiles: 2,
    heightTiles: 1,
    isStarter: true,
    isWallItem: true,
  ),
  HouseFurnitureItem(
    id: 'decor_window_pink',
    name: 'Janela com Cortina Rosé',
    category: HouseFurnitureCategory.decor,
    slotGroup: 'bedroom_window',
    minLevel: 1,
    cost: 20,
    spriteRect: Rect.fromLTWH(622, 250, 40, 38),
    defaultTileX: 2,
    defaultTileY: 4,
    widthTiles: 2,
    heightTiles: 1,
    isWallItem: true,
  ),
  HouseFurnitureItem(
    id: 'decor_small_plant',
    name: 'Vaso de Planta Pequeno',
    category: HouseFurnitureCategory.decor,
    slotGroup: 'plant_small',
    minLevel: 1,
    cost: 15,
    spriteRect: Rect.fromLTWH(467, 424, 14, 24),
    defaultTileX: 7,
    defaultTileY: 4,
    widthTiles: 1,
    heightTiles: 1,
    isChristmasItem: true,
  ),
  HouseFurnitureItem(
    id: 'decor_corner_plant',
    name: 'Planta Grande de Canto',
    category: HouseFurnitureCategory.decor,
    slotGroup: 'plant_corner',
    minLevel: 2,
    cost: 30,
    spriteRect: Rect.fromLTWH(432, 424, 19, 24),
    defaultTileX: 16,
    defaultTileY: 5,
    widthTiles: 1,
    heightTiles: 1,
  ),
  HouseFurnitureItem(
    id: 'decor_wall_clock',
    name: 'Relógio de Parede',
    category: HouseFurnitureCategory.decor,
    slotGroup: 'wall_clock',
    minLevel: 2,
    cost: 25,
    spriteRect: Rect.fromLTWH(549, 381, 17, 18),
    defaultTileX: 13,
    defaultTileY: 1,
    widthTiles: 1,
    heightTiles: 1,
    isWallItem: true,
  ),
  HouseFurnitureItem(
    id: 'decor_treasure_chest',
    name: 'Baú de Lembranças',
    category: HouseFurnitureCategory.decor,
    slotGroup: 'chest',
    minLevel: 4,
    cost: 55,
    spriteRect: Rect.fromLTWH(496, 428, 24, 20),
    defaultTileX: 1,
    defaultTileY: 9,
    widthTiles: 1,
    heightTiles: 1,
  ),

  // =========================================================================
  // 6. QUADROS NA PAREDE COM FOTOS REAIS DO CASAL
  // =========================================================================
  HouseFurnitureItem(
    id: 'frame_wood_couple',
    name: 'Quadros Madeira Clássica',
    category: HouseFurnitureCategory.frames,
    slotGroup: 'couple_frame',
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(581, 368, 25, 35),
    defaultTileX: 11,
    defaultTileY: 1,
    widthTiles: 2,
    heightTiles: 1,
    isStarter: true,
    isWallItem: true,
    interaction: FurnitureInteraction.admire,
  ),
  HouseFurnitureItem(
    id: 'frame_landscape_gallery',
    name: 'Galeria Paisagem + Fotos do Casal',
    category: HouseFurnitureCategory.frames,
    slotGroup: 'couple_frame',
    minLevel: 2,
    cost: 35,
    spriteRect: Rect.fromLTWH(501, 377, 36, 25),
    defaultTileX: 11,
    defaultTileY: 1,
    widthTiles: 2,
    heightTiles: 1,
    isWallItem: true,
    interaction: FurnitureInteraction.admire,
  ),
  HouseFurnitureItem(
    id: 'frame_floral_holiday',
    name: 'Moldura Floral Natalina',
    category: HouseFurnitureCategory.frames,
    slotGroup: 'couple_frame',
    minLevel: 3,
    cost: 45,
    spriteRect: Rect.fromLTWH(439, 378, 16, 22),
    defaultTileX: 11,
    defaultTileY: 1,
    widthTiles: 2,
    heightTiles: 1,
    isChristmasItem: true,
    isWallItem: true,
    interaction: FurnitureInteraction.admire,
  ),
];

HouseFurnitureItem? findHouseItemById(String id) {
  for (final item in kCoupleHouseCatalog) {
    if (item.id == id) return item;
  }
  return null;
}

const List<String> kDefaultStarterHouseItems = [
  'bed_single_starter',
  'table_small_starter',
  'shelf_nightstand_lamp',
  'rug_simple_cream',
  'decor_window_blue',
  'frame_wood_couple',
];

/// Configuração personalizável do bonequinho chibi em pixel art de cada parceiro.
class CharacterConfig {
  const CharacterConfig({
    this.skinToneIndex = 1,
    this.hairStyleIndex = 0,
    this.hairColorIndex = 0,
    this.outfitStyleIndex = 0,
    this.outfitColorIndex = 0,
    this.accessoryIndex = 0,
  });

  final int skinToneIndex;
  final int hairStyleIndex;
  final int hairColorIndex;
  final int outfitStyleIndex;
  final int outfitColorIndex;
  final int accessoryIndex;

  static const List<Color> skinTones = [
    Color(0xFFFFDFC4),
    Color(0xFFF0C09B),
    Color(0xFFD69A6E),
    Color(0xFFA66B46),
    Color(0xFF6B4228),
  ];

  static const List<Color> hairColors = [
    Color(0xFF2B211E),
    Color(0xFF5A3825),
    Color(0xFFD49B4B),
    Color(0xFFB5442E),
    Color(0xFFF078B5),
    Color(0xFF397BFA),
    Color(0xFFECEFF4),
  ];

  static const List<Color> outfitColors = [
    Color(0xFF397BFA),
    Color(0xFFF078B5),
    Color(0xFF2B9348),
    Color(0xFFD90429),
    Color(0xFFFFBE0B),
    Color(0xFF7B5EA7),
    Color(0xFF343A40),
  ];

  static const List<String> hairStyles = [
    'Curto Clássico',
    'Longo Liso',
    'Coque / Rabo',
    'Ondulado',
    'Franja Fofa',
    'Cacheado',
  ];

  static const List<String> outfitStyles = [
    'Camiseta',
    'Vestido',
    'Suéter',
  ];

  static const List<String> accessories = [
    'Nenhum',
    'Óculos',
    'Laço',
    'Chapéu',
    'Gorro Natalino',
  ];

  Color get skinColor =>
      skinTones[skinToneIndex.clamp(0, skinTones.length - 1)];
  Color get hairColor =>
      hairColors[hairColorIndex.clamp(0, hairColors.length - 1)];
  Color get outfitColor =>
      outfitColors[outfitColorIndex.clamp(0, outfitColors.length - 1)];

  CharacterConfig copyWith({
    int? skinToneIndex,
    int? hairStyleIndex,
    int? hairColorIndex,
    int? outfitStyleIndex,
    int? outfitColorIndex,
    int? accessoryIndex,
  }) {
    return CharacterConfig(
      skinToneIndex: skinToneIndex ?? this.skinToneIndex,
      hairStyleIndex: hairStyleIndex ?? this.hairStyleIndex,
      hairColorIndex: hairColorIndex ?? this.hairColorIndex,
      outfitStyleIndex: outfitStyleIndex ?? this.outfitStyleIndex,
      outfitColorIndex: outfitColorIndex ?? this.outfitColorIndex,
      accessoryIndex: accessoryIndex ?? this.accessoryIndex,
    );
  }

  Map<String, dynamic> toMap() => {
        'skinToneIndex': skinToneIndex,
        'hairStyleIndex': hairStyleIndex,
        'hairColorIndex': hairColorIndex,
        'outfitStyleIndex': outfitStyleIndex,
        'outfitColorIndex': outfitColorIndex,
        'accessoryIndex': accessoryIndex,
      };

  factory CharacterConfig.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const CharacterConfig();
    return CharacterConfig(
      skinToneIndex: (map['skinToneIndex'] as num?)?.toInt() ?? 1,
      hairStyleIndex: (map['hairStyleIndex'] as num?)?.toInt() ?? 0,
      hairColorIndex: (map['hairColorIndex'] as num?)?.toInt() ?? 0,
      outfitStyleIndex: (map['outfitStyleIndex'] as num?)?.toInt() ?? 0,
      outfitColorIndex: (map['outfitColorIndex'] as num?)?.toInt() ?? 0,
      accessoryIndex: (map['accessoryIndex'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Estado persistido da Casa 2D do casal em `/couples/{coupleId}/tree_customization/main`.
class CoupleHouseStateModel {
  const CoupleHouseStateModel({
    this.unlockedItemIds = kDefaultStarterHouseItems,
    this.equippedItemIds = kDefaultStarterHouseItems,
    this.placedFurniture = const [],
    this.spentSyncPoints = 0,
    this.updatedBy = '',
    required this.updatedAt,
  });

  final List<String> unlockedItemIds;
  final List<String> equippedItemIds;
  final List<PlacedHouseFurniture> placedFurniture;
  final int spentSyncPoints;
  final String updatedBy;
  final DateTime updatedAt;

  factory CoupleHouseStateModel.defaults() => CoupleHouseStateModel(
        updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
      );

  bool isUnlocked(String itemId) {
    final item = findHouseItemById(itemId);
    if (item != null && item.isFreeStarter) return true;
    return unlockedItemIds.contains(itemId);
  }

  bool isEquipped(String itemId) => equippedItemIds.contains(itemId);

  /// Valida se todas as células `widthTiles × heightTiles` de `item` em
  /// `(anchorX, anchorY)` pertencem a células livres da matriz (sem atravessar
  /// paredes, cercas, escadas ou outros móveis sólidos da mesma camada).
  bool canPlaceItemAt(
    HouseFurnitureItem item,
    int anchorX,
    int anchorY, {
    int level = 1,
    List<String>? activeEquippedIds,
  }) {
    final map = buildHouseTileMap(level: level);

    for (var dy = 0; dy < item.heightTiles; dy++) {
      for (var dx = 0; dx < item.widthTiles; dx++) {
        final cx = anchorX + dx;
        final cy = anchorY + dy;
        if (cx < 0 ||
            cx >= kHouseGridCols ||
            cy < 0 ||
            cy >= kHouseGridRows) {
          return false;
        }
        final cell = map[cy][cx];
        if (item.isWallItem) {
          if (cell != HouseTileType.wallMount) return false;
        } else {
          if (cell != HouseTileType.floor) return false;
        }
      }
    }

    // Verifica colisão com outros móveis já posicionados na mesma camada
    final idsToCheck = activeEquippedIds ?? equippedItemIds;
    final myRect = Rect.fromLTWH(
      anchorX.toDouble(),
      anchorY.toDouble(),
      item.widthTiles.toDouble(),
      item.heightTiles.toDouble(),
    );

    for (final otherId in idsToCheck) {
      if (otherId == item.id) continue;
      final other = findHouseItemById(otherId);
      if (other == null || other.slotGroup == item.slotGroup) continue;
      // Tapetes só colidem com outros tapetes; parede só com parede; chão sólido com chão sólido
      if (item.isWallItem != other.isWallItem) continue;
      if (item.isRugItem != other.isRugItem) continue;

      final (ox, oy) = _rawSavedOrDefaultTile(other, map);
      final otherRect = Rect.fromLTWH(
        ox.toDouble(),
        oy.toDouble(),
        other.widthTiles.toDouble(),
        other.heightTiles.toDouble(),
      );
      if (myRect.overlaps(otherRect)) {
        return false;
      }
    }

    return true;
  }

  (int, int) _rawSavedOrDefaultTile(
    HouseFurnitureItem item,
    List<List<HouseTileType>> map,
  ) {
    for (final p in placedFurniture) {
      if (p.itemId == item.id && _fitsMapOnly(item, p.tileX, p.tileY, map)) {
        return (p.tileX, p.tileY);
      }
    }
    if (_fitsMapOnly(item, item.defaultTileX, item.defaultTileY, map)) {
      return (item.defaultTileX, item.defaultTileY);
    }
    // Fallback caso um upgrade de nível (ex.: lareira Nv.3) ocupe o defaultTile
    for (var r = 0; r < kHouseGridRows; r++) {
      for (var c = 0; c < kHouseGridCols; c++) {
        if (_fitsMapOnly(item, c, r, map)) return (c, r);
      }
    }
    return (item.defaultTileX, item.defaultTileY);
  }

  static bool _fitsMapOnly(
    HouseFurnitureItem item,
    int ax,
    int ay,
    List<List<HouseTileType>> map,
  ) {
    for (var dy = 0; dy < item.heightTiles; dy++) {
      for (var dx = 0; dx < item.widthTiles; dx++) {
        final cx = ax + dx;
        final cy = ay + dy;
        if (cx < 0 ||
            cx >= kHouseGridCols ||
            cy < 0 ||
            cy >= kHouseGridRows) {
          return false;
        }
        final cell = map[cy][cx];
        if (item.isWallItem && cell != HouseTileType.wallMount) return false;
        if (!item.isWallItem && cell != HouseTileType.floor) return false;
      }
    }
    return true;
  }

  (int, int) tileForItem(HouseFurnitureItem item, {int level = 1}) {
    final map = buildHouseTileMap(level: level);
    return _rawSavedOrDefaultTile(item, map);
  }

  CoupleHouseStateModel copyWith({
    List<String>? unlockedItemIds,
    List<String>? equippedItemIds,
    List<PlacedHouseFurniture>? placedFurniture,
    int? spentSyncPoints,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return CoupleHouseStateModel(
      unlockedItemIds: unlockedItemIds ?? this.unlockedItemIds,
      equippedItemIds: equippedItemIds ?? this.equippedItemIds,
      placedFurniture: placedFurniture ?? this.placedFurniture,
      spentSyncPoints: spentSyncPoints ?? this.spentSyncPoints,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'unlockedTreeItems': unlockedItemIds,
      'equippedItemIds': equippedItemIds,
      'placedFurniture': placedFurniture.map((p) => p.toMap()).toList(),
      'spentSyncPoints': spentSyncPoints,
      'updatedBy': updatedBy,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toRestMap() {
    return {
      'unlockedTreeItems': unlockedItemIds,
      'equippedItemIds': equippedItemIds,
      'placedFurniture': placedFurniture.map((p) => p.toMap()).toList(),
      'spentSyncPoints': spentSyncPoints,
      'updatedBy': updatedBy,
      'updatedAt': updatedAt,
    };
  }

  factory CoupleHouseStateModel.fromFirestore(Map<String, dynamic> data) {
    final unlocked = List<String>.from(
      data['unlockedTreeItems'] as List? ?? kDefaultStarterHouseItems,
    );
    for (final starter in kDefaultStarterHouseItems) {
      if (!unlocked.contains(starter)) unlocked.add(starter);
    }
    final equipped = List<String>.from(
      data['equippedItemIds'] as List? ?? kDefaultStarterHouseItems,
    );
    final rawPlaced = data['placedFurniture'] as List? ?? const [];
    final placed = rawPlaced
        .whereType<Map>()
        .map((m) => PlacedHouseFurniture.fromMap(Map<String, dynamic>.from(m)))
        .where((p) => p.itemId.isNotEmpty)
        .toList();

    final rawUpdated = data['updatedAt'];
    final updatedAt = rawUpdated is Timestamp
        ? rawUpdated.toDate()
        : (rawUpdated is String ? DateTime.tryParse(rawUpdated) : null) ??
            DateTime.now();

    return CoupleHouseStateModel(
      unlockedItemIds: unlocked,
      equippedItemIds: equipped,
      placedFurniture: placed,
      spentSyncPoints: (data['spentSyncPoints'] as num?)?.toInt() ?? 0,
      updatedBy: (data['updatedBy'] as String?) ?? '',
      updatedAt: updatedAt,
    );
  }
}
