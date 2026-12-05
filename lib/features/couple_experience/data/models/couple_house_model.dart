import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Dimensões do grid arquitetônico da Casa 2D (16 colunas × 11 linhas).
const int kHouseGridCols = 16;
const int kHouseGridRows = 11;

/// Verifica se o tile `(tileX, tileY)` pertence a uma área válida da planta
/// arquitetônica da casa (Quarto à esquerda, Hall Superior, Sala à direita).
bool isHouseTileValid(
  int tileX,
  int tileY, {
  required bool isWallItem,
}) {
  if (tileX < 0 || tileX >= kHouseGridCols || tileY < 0 || tileY >= kHouseGridRows) {
    return false;
  }
  if (isWallItem) {
    // Parede superior do Quarto (cols 1..4, row 4) ou Hall Superior (cols 6..14, row 1)
    final bedroomWall = tileY == 4 && tileX >= 1 && tileX <= 4;
    final upperHallWall = tileY == 1 && tileX >= 6 && tileX <= 14;
    return bedroomWall || upperHallWall;
  }
  // Quarto à esquerda: cols 1..4, rows 6..9
  final inBedroom = tileX >= 1 && tileX <= 4 && tileY >= 6 && tileY <= 9;
  // Passagem aberta entre Quarto e Sala: col 5, row 7
  final inPassage = tileX == 5 && tileY == 7;
  // Hall superior: cols 6..14, row 2
  final inUpperHall = tileX >= 6 && tileX <= 14 && tileY == 2;
  // Sala de Estar à direita: cols 6..14, rows 5..9 (exceto degraus em col 8, row 4)
  final inLivingRoom = tileX >= 6 && tileX <= 14 && tileY >= 5 && tileY <= 9;
  return inBedroom || inPassage || inUpperHall || inLivingRoom;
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
    required this.minLevel,
    required this.cost,
    required this.spriteRect,
    required this.defaultTileX,
    required this.defaultTileY,
    this.scale = 1.15,
    this.isStarter = false,
    this.isChristmasItem = false,
    this.isWallItem = false,
    this.isRugItem = false,
    this.interaction = FurnitureInteraction.none,
  });

  final String id;
  final String name;
  final HouseFurnitureCategory category;
  final int minLevel;
  final int cost;

  /// Recorte exato em pixels dentro de `assets/room_sprites/Pixel_Interiors/Interior.png`.
  final Rect spriteRect;

  /// Coordenada padrão organizada no grid da planta (cols 0..15, rows 0..10).
  final int defaultTileX;
  final int defaultTileY;
  final double scale;
  final bool isStarter;
  final bool isChristmasItem;
  final bool isWallItem;
  final bool isRugItem;
  final FurnitureInteraction interaction;

  bool get isFreeStarter => isStarter || (cost == 0 && minLevel == 1);

  Offset get defaultNormalizedPos => Offset(
        (defaultTileX + 0.5) / kHouseGridCols,
        (defaultTileY + 0.5) / kHouseGridRows,
      );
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
      tileY: (map['tileY'] as num?)?.toInt() ?? 6,
    );
  }
}

/// Catálogo completo de móveis e decorações usando recortes reais de `Interior.png`,
/// com posições padrão coerentes na planta da referência.
const List<HouseFurnitureItem> kCoupleHouseCatalog = [
  // =========================================================================
  // 1. CAMAS & SOFÁS (Quarto à esquerda / Sala)
  // =========================================================================
  HouseFurnitureItem(
    id: 'bed_single_starter',
    name: 'Cama de Solteiro Inicial',
    category: HouseFurnitureCategory.bedsAndSofas,
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(64, 47, 30, 49),
    defaultTileX: 1,
    defaultTileY: 6,
    scale: 1.15,
    isStarter: true,
    interaction: FurnitureInteraction.rest,
  ),
  HouseFurnitureItem(
    id: 'sofa_armchair_reading',
    name: 'Poltrona de Leitura',
    category: HouseFurnitureCategory.bedsAndSofas,
    minLevel: 1,
    cost: 20,
    spriteRect: Rect.fromLTWH(240, 135, 26, 25),
    defaultTileX: 13,
    defaultTileY: 6,
    scale: 1.2,
    interaction: FurnitureInteraction.rest,
  ),
  HouseFurnitureItem(
    id: 'bed_double_blue',
    name: 'Cama de Casal Azul',
    category: HouseFurnitureCategory.bedsAndSofas,
    minLevel: 1,
    cost: 30,
    spriteRect: Rect.fromLTWH(16, 50, 43, 46),
    defaultTileX: 1,
    defaultTileY: 6,
    scale: 1.12,
    interaction: FurnitureInteraction.rest,
  ),
  HouseFurnitureItem(
    id: 'bed_double_pink',
    name: 'Cama de Casal Rosé',
    category: HouseFurnitureCategory.bedsAndSofas,
    minLevel: 2,
    cost: 40,
    spriteRect: Rect.fromLTWH(112, 50, 43, 46),
    defaultTileX: 1,
    defaultTileY: 6,
    scale: 1.12,
    interaction: FurnitureInteraction.rest,
  ),
  HouseFurnitureItem(
    id: 'bed_double_cozy_cream',
    name: 'Cama de Casal Aconchegante',
    category: HouseFurnitureCategory.bedsAndSofas,
    minLevel: 3,
    cost: 55,
    spriteRect: Rect.fromLTWH(208, 50, 43, 46),
    defaultTileX: 1,
    defaultTileY: 6,
    scale: 1.12,
    interaction: FurnitureInteraction.rest,
  ),

  // =========================================================================
  // 2. MESAS & BANCADAS (Centro da Sala)
  // =========================================================================
  HouseFurnitureItem(
    id: 'table_small_starter',
    name: 'Mesa Pequena Inicial',
    category: HouseFurnitureCategory.tables,
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(224, 288, 40, 32),
    defaultTileX: 11,
    defaultTileY: 7,
    scale: 1.15,
    isStarter: true,
    interaction: FurnitureInteraction.coffee,
  ),
  HouseFurnitureItem(
    id: 'table_round_coffee',
    name: 'Mesa de Centro com Café',
    category: HouseFurnitureCategory.tables,
    minLevel: 1,
    cost: 25,
    spriteRect: Rect.fromLTWH(195, 329, 45, 39),
    defaultTileX: 11,
    defaultTileY: 7,
    scale: 1.12,
    interaction: FurnitureInteraction.coffee,
  ),
  HouseFurnitureItem(
    id: 'table_dining_mugs',
    name: 'Mesa de Jantar com Canecas',
    category: HouseFurnitureCategory.tables,
    minLevel: 2,
    cost: 40,
    spriteRect: Rect.fromLTWH(16, 262, 108, 58),
    defaultTileX: 11,
    defaultTileY: 7,
    scale: 0.92,
    interaction: FurnitureInteraction.coffee,
  ),
  HouseFurnitureItem(
    id: 'table_wooden_desk',
    name: 'Escrivaninha de Madeira',
    category: HouseFurnitureCategory.tables,
    minLevel: 3,
    cost: 45,
    spriteRect: Rect.fromLTWH(140, 263, 64, 57),
    defaultTileX: 13,
    defaultTileY: 5,
    scale: 0.95,
    interaction: FurnitureInteraction.read,
  ),

  // =========================================================================
  // 3. ESTANTES & ARMÁRIOS (Encostados nas paredes)
  // =========================================================================
  HouseFurnitureItem(
    id: 'shelf_nightstand_lamp',
    name: 'Criado-Mudo com Abajur',
    category: HouseFurnitureCategory.shelves,
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(240, 181, 26, 27),
    defaultTileX: 3,
    defaultTileY: 6,
    scale: 1.15,
    isStarter: true,
    interaction: FurnitureInteraction.none,
  ),
  HouseFurnitureItem(
    id: 'shelf_classic_bookshelf',
    name: 'Estante de Livros Clássica',
    category: HouseFurnitureCategory.shelves,
    minLevel: 1,
    cost: 25,
    spriteRect: Rect.fromLTWH(336, 38, 48, 58),
    defaultTileX: 10,
    defaultTileY: 5,
    scale: 0.95,
    interaction: FurnitureInteraction.read,
  ),
  HouseFurnitureItem(
    id: 'shelf_wardrobe_wood',
    name: 'Armário de Madeira',
    category: HouseFurnitureCategory.shelves,
    minLevel: 2,
    cost: 35,
    spriteRect: Rect.fromLTWH(64, 115, 35, 45),
    defaultTileX: 4,
    defaultTileY: 6,
    scale: 1.0,
    interaction: FurnitureInteraction.none,
  ),
  HouseFurnitureItem(
    id: 'shelf_double_low',
    name: 'Estante Dupla',
    category: HouseFurnitureCategory.shelves,
    minLevel: 3,
    cost: 50,
    spriteRect: Rect.fromLTWH(400, 61, 48, 35),
    defaultTileX: 11,
    defaultTileY: 5,
    scale: 1.05,
    interaction: FurnitureInteraction.read,
  ),

  // =========================================================================
  // 4. TAPETES & PISOS (Centralizados na Sala / Quarto)
  // =========================================================================
  HouseFurnitureItem(
    id: 'rug_simple_cream',
    name: 'Tapete Simples Creme',
    category: HouseFurnitureCategory.rugs,
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(240, 544, 81, 62),
    defaultTileX: 11,
    defaultTileY: 7,
    scale: 1.25,
    isStarter: true,
    isRugItem: true,
  ),
  HouseFurnitureItem(
    id: 'rug_cozy_red',
    name: 'Tapete Redondo Aconchegante',
    category: HouseFurnitureCategory.rugs,
    minLevel: 1,
    cost: 20,
    spriteRect: Rect.fromLTWH(16, 544, 78, 46),
    defaultTileX: 2,
    defaultTileY: 8,
    scale: 1.15,
    isChristmasItem: true,
    isRugItem: true,
  ),
  HouseFurnitureItem(
    id: 'rug_living_large',
    name: 'Tapete Grande da Sala',
    category: HouseFurnitureCategory.rugs,
    minLevel: 2,
    cost: 35,
    spriteRect: Rect.fromLTWH(112, 544, 110, 77),
    defaultTileX: 11,
    defaultTileY: 7,
    scale: 1.1,
    isRugItem: true,
  ),
  HouseFurnitureItem(
    id: 'rug_blue_dream',
    name: 'Tapete Azul Sonho',
    category: HouseFurnitureCategory.rugs,
    minLevel: 3,
    cost: 40,
    spriteRect: Rect.fromLTWH(544, 544, 79, 60),
    defaultTileX: 11,
    defaultTileY: 7,
    scale: 1.22,
    isRugItem: true,
  ),

  // =========================================================================
  // 5. JANELAS, PLANTAS & DETALHES
  // =========================================================================
  HouseFurnitureItem(
    id: 'decor_window_blue',
    name: 'Janela com Cortina Azul',
    category: HouseFurnitureCategory.decor,
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(572, 250, 40, 38),
    defaultTileX: 2,
    defaultTileY: 4,
    scale: 1.05,
    isStarter: true,
    isWallItem: true,
  ),
  HouseFurnitureItem(
    id: 'decor_window_pink',
    name: 'Janela com Cortina Rosé',
    category: HouseFurnitureCategory.decor,
    minLevel: 1,
    cost: 20,
    spriteRect: Rect.fromLTWH(622, 250, 40, 38),
    defaultTileX: 2,
    defaultTileY: 4,
    scale: 1.05,
    isWallItem: true,
  ),
  HouseFurnitureItem(
    id: 'decor_small_plant',
    name: 'Vaso de Planta Pequeno',
    category: HouseFurnitureCategory.decor,
    minLevel: 1,
    cost: 15,
    spriteRect: Rect.fromLTWH(467, 424, 14, 24),
    defaultTileX: 6,
    defaultTileY: 5,
    scale: 1.35,
    isChristmasItem: true,
  ),
  HouseFurnitureItem(
    id: 'decor_corner_plant',
    name: 'Planta Grande de Canto',
    category: HouseFurnitureCategory.decor,
    minLevel: 2,
    cost: 30,
    spriteRect: Rect.fromLTWH(432, 424, 19, 24),
    defaultTileX: 14,
    defaultTileY: 5,
    scale: 1.35,
  ),
  HouseFurnitureItem(
    id: 'decor_wall_clock',
    name: 'Relógio de Parede',
    category: HouseFurnitureCategory.decor,
    minLevel: 2,
    cost: 25,
    spriteRect: Rect.fromLTWH(549, 381, 17, 18),
    defaultTileX: 12,
    defaultTileY: 1,
    scale: 1.25,
    isWallItem: true,
  ),
  HouseFurnitureItem(
    id: 'decor_treasure_chest',
    name: 'Baú de Lembranças',
    category: HouseFurnitureCategory.decor,
    minLevel: 4,
    cost: 55,
    spriteRect: Rect.fromLTWH(496, 428, 24, 20),
    defaultTileX: 6,
    defaultTileY: 9,
    scale: 1.35,
  ),

  // =========================================================================
  // 6. QUADROS NA PAREDE COM FOTOS REAIS DO CASAL
  // =========================================================================
  HouseFurnitureItem(
    id: 'frame_wood_couple',
    name: 'Quadros Madeira Clássica',
    category: HouseFurnitureCategory.frames,
    minLevel: 1,
    cost: 0,
    spriteRect: Rect.fromLTWH(581, 368, 25, 35),
    defaultTileX: 11,
    defaultTileY: 1,
    scale: 1.05,
    isStarter: true,
    isWallItem: true,
    interaction: FurnitureInteraction.admire,
  ),
  HouseFurnitureItem(
    id: 'frame_landscape_gallery',
    name: 'Galeria Paisagem + Fotos do Casal',
    category: HouseFurnitureCategory.frames,
    minLevel: 2,
    cost: 35,
    spriteRect: Rect.fromLTWH(501, 377, 36, 25),
    defaultTileX: 11,
    defaultTileY: 1,
    scale: 1.05,
    isWallItem: true,
    interaction: FurnitureInteraction.admire,
  ),
  HouseFurnitureItem(
    id: 'frame_floral_holiday',
    name: 'Moldura Floral Natalina',
    category: HouseFurnitureCategory.frames,
    minLevel: 3,
    cost: 45,
    spriteRect: Rect.fromLTWH(439, 378, 16, 22),
    defaultTileX: 11,
    defaultTileY: 1,
    scale: 1.15,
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

  Color get skinColor => skinTones[skinToneIndex.clamp(0, skinTones.length - 1)];
  Color get hairColor => hairColors[hairColorIndex.clamp(0, hairColors.length - 1)];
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

  (int, int) tileForItem(HouseFurnitureItem item) {
    for (final p in placedFurniture) {
      if (p.itemId == item.id &&
          isHouseTileValid(p.tileX, p.tileY, isWallItem: item.isWallItem)) {
        return (p.tileX, p.tileY);
      }
    }
    return (item.defaultTileX, item.defaultTileY);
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
