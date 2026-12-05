import 'package:cloud_firestore/cloud_firestore.dart';

/// 8 slots interativos do Cantinho Isométrico do Casal (57 itens no total).
enum TreeStoreCategory {
  wall('Parede'),
  floor('Piso & Tapete'),
  window('Janela'),
  frame('Quadro do Casal'),
  sofa('Sofá & Cama'),
  corner('Canto Direito'),
  table('Mesa & Detalhes'),
  pet('Pet & Chão');

  const TreeStoreCategory(this.label);
  final String label;
}

/// Slots de equipamento por camada do Cantinho Isométrico (todos singleSelect).
enum TreeItemSlot {
  wall(singleSelect: true),
  floor(singleSelect: true),
  window(singleSelect: true),
  frame(singleSelect: true),
  sofa(singleSelect: true),
  corner(singleSelect: true),
  table(singleSelect: true),
  pet(singleSelect: true);

  const TreeItemSlot({required this.singleSelect});
  final bool singleSelect;
}

class CoupleTreeItem {
  const CoupleTreeItem({
    required this.id,
    required this.name,
    required this.category,
    required this.slot,
    required this.minLevel,
    required this.cost,
    this.isChristmasItem = false,
  });

  final String id;
  final String name;
  final TreeStoreCategory category;
  final TreeItemSlot slot;
  final int minLevel;
  final int cost;
  final bool isChristmasItem;

  bool get isFreeStarter => cost == 0 && minLevel == 1;
}

/// Catálogo completo com 57 móveis e decorações isométricas em 8 slots.
const List<CoupleTreeItem> kCoupleTreeCatalog = [
  // =========================================================================
  // 1. PAREDE & PAPEL DE PAREDE (8 opções)
  // =========================================================================
  CoupleTreeItem(
    id: 'wall_white_brick',
    name: 'Tijolinho Branco',
    category: TreeStoreCategory.wall,
    slot: TreeItemSlot.wall,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'wall_nordic_wood',
    name: 'Madeira Nórdica',
    category: TreeStoreCategory.wall,
    slot: TreeItemSlot.wall,
    minLevel: 1,
    cost: 15,
  ),
  CoupleTreeItem(
    id: 'wall_night_blue',
    name: 'Azul Noturno',
    category: TreeStoreCategory.wall,
    slot: TreeItemSlot.wall,
    minLevel: 1,
    cost: 20,
  ),
  CoupleTreeItem(
    id: 'wall_xmas_pine_green',
    name: 'Verde Pinheiro Natalino',
    category: TreeStoreCategory.wall,
    slot: TreeItemSlot.wall,
    minLevel: 1,
    cost: 25,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'wall_rose',
    name: 'Papel Rosé',
    category: TreeStoreCategory.wall,
    slot: TreeItemSlot.wall,
    minLevel: 2,
    cost: 30,
  ),
  CoupleTreeItem(
    id: 'wall_rustic_stone',
    name: 'Pedra Rústica',
    category: TreeStoreCategory.wall,
    slot: TreeItemSlot.wall,
    minLevel: 2,
    cost: 40,
  ),
  CoupleTreeItem(
    id: 'wall_starry_sky',
    name: 'Céu Estrelado',
    category: TreeStoreCategory.wall,
    slot: TreeItemSlot.wall,
    minLevel: 3,
    cost: 50,
  ),
  CoupleTreeItem(
    id: 'wall_aurora',
    name: 'Aurora Boreal',
    category: TreeStoreCategory.wall,
    slot: TreeItemSlot.wall,
    minLevel: 4,
    cost: 65,
  ),

  // =========================================================================
  // 2. PISO & TAPETE CENTRAL (8 opções)
  // =========================================================================
  CoupleTreeItem(
    id: 'floor_oak_wood',
    name: 'Assoalho de Carvalho',
    category: TreeStoreCategory.floor,
    slot: TreeItemSlot.floor,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'floor_cream_rug',
    name: 'Tapete Felpudo Creme',
    category: TreeStoreCategory.floor,
    slot: TreeItemSlot.floor,
    minLevel: 1,
    cost: 15,
  ),
  CoupleTreeItem(
    id: 'floor_xmas_red_rug',
    name: 'Tapete Redondo Vermelho Natalino',
    category: TreeStoreCategory.floor,
    slot: TreeItemSlot.floor,
    minLevel: 1,
    cost: 25,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'floor_tatami',
    name: 'Tatame Japonês',
    category: TreeStoreCategory.floor,
    slot: TreeItemSlot.floor,
    minLevel: 2,
    cost: 30,
  ),
  CoupleTreeItem(
    id: 'floor_starry_rug',
    name: 'Tapete Estrelado',
    category: TreeStoreCategory.floor,
    slot: TreeItemSlot.floor,
    minLevel: 2,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'floor_marble',
    name: 'Piso Mármore',
    category: TreeStoreCategory.floor,
    slot: TreeItemSlot.floor,
    minLevel: 3,
    cost: 45,
  ),
  CoupleTreeItem(
    id: 'floor_pink_plush',
    name: 'Tapete Pelúcia Rosa',
    category: TreeStoreCategory.floor,
    slot: TreeItemSlot.floor,
    minLevel: 3,
    cost: 50,
  ),
  CoupleTreeItem(
    id: 'floor_winter_plaid',
    name: 'Tapete Xadrez Inverno',
    category: TreeStoreCategory.floor,
    slot: TreeItemSlot.floor,
    minLevel: 4,
    cost: 55,
    isChristmasItem: true,
  ),

  // =========================================================================
  // 3. JANELA & PAISAGEM LÁ FORA (7 opções)
  // =========================================================================
  CoupleTreeItem(
    id: 'window_sunny_morning',
    name: 'Manhã Ensolarada',
    category: TreeStoreCategory.window,
    slot: TreeItemSlot.window,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'window_beach_sunset',
    name: 'Pôr do Sol na Praia',
    category: TreeStoreCategory.window,
    slot: TreeItemSlot.window,
    minLevel: 1,
    cost: 20,
  ),
  CoupleTreeItem(
    id: 'window_soft_rain',
    name: 'Chuva Suave na Janela',
    category: TreeStoreCategory.window,
    slot: TreeItemSlot.window,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'window_full_moon',
    name: 'Noite de Lua Cheia',
    category: TreeStoreCategory.window,
    slot: TreeItemSlot.window,
    minLevel: 2,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'window_falling_snow',
    name: 'Neve Caindo Lá Fora',
    category: TreeStoreCategory.window,
    slot: TreeItemSlot.window,
    minLevel: 3,
    cost: 40,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'window_new_year_fireworks',
    name: 'Fogos de Ano Novo',
    category: TreeStoreCategory.window,
    slot: TreeItemSlot.window,
    minLevel: 3,
    cost: 55,
  ),
  CoupleTreeItem(
    id: 'window_aurora',
    name: 'Aurora Boreal',
    category: TreeStoreCategory.window,
    slot: TreeItemSlot.window,
    minLevel: 4,
    cost: 65,
  ),

  // =========================================================================
  // 4. QUADRO NA PAREDE — FOTO REAL DO CASAL (5 molduras)
  // =========================================================================
  CoupleTreeItem(
    id: 'frame_classic_wood',
    name: 'Moldura Madeira Clássica',
    category: TreeStoreCategory.frame,
    slot: TreeItemSlot.frame,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'frame_royal_gold',
    name: 'Moldura Dourada Real',
    category: TreeStoreCategory.frame,
    slot: TreeItemSlot.frame,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'frame_double_polaroid',
    name: 'Polaroid Dupla',
    category: TreeStoreCategory.frame,
    slot: TreeItemSlot.frame,
    minLevel: 2,
    cost: 30,
  ),
  CoupleTreeItem(
    id: 'frame_xmas_holly',
    name: 'Moldura Natalina com Azevinho',
    category: TreeStoreCategory.frame,
    slot: TreeItemSlot.frame,
    minLevel: 2,
    cost: 35,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'frame_neon_heart',
    name: 'Neon Coração',
    category: TreeStoreCategory.frame,
    slot: TreeItemSlot.frame,
    minLevel: 3,
    cost: 55,
  ),

  // =========================================================================
  // 5. CANTO PRINCIPAL — SOFÁ / CAMA / POLTRONA (7 opções)
  // =========================================================================
  CoupleTreeItem(
    id: 'sofa_cozy_cream',
    name: 'Sofá Creme Aconchegante',
    category: TreeStoreCategory.sofa,
    slot: TreeItemSlot.sofa,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'sofa_emerald_green',
    name: 'Sofá Verde Esmeralda',
    category: TreeStoreCategory.sofa,
    slot: TreeItemSlot.sofa,
    minLevel: 1,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'sofa_japanese_futon',
    name: 'Futon Japonês com Almofadas',
    category: TreeStoreCategory.sofa,
    slot: TreeItemSlot.sofa,
    minLevel: 2,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'sofa_reading_chair',
    name: 'Poltrona de Leitura + Mantinha',
    category: TreeStoreCategory.sofa,
    slot: TreeItemSlot.sofa,
    minLevel: 2,
    cost: 40,
  ),
  CoupleTreeItem(
    id: 'sofa_xmas_red',
    name: 'Sofá Vermelho Natalino',
    category: TreeStoreCategory.sofa,
    slot: TreeItemSlot.sofa,
    minLevel: 2,
    cost: 45,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'sofa_cloud_bed',
    name: 'Cama de Casal Cloud',
    category: TreeStoreCategory.sofa,
    slot: TreeItemSlot.sofa,
    minLevel: 3,
    cost: 60,
  ),
  CoupleTreeItem(
    id: 'sofa_hammock',
    name: 'Rede de Descanso',
    category: TreeStoreCategory.sofa,
    slot: TreeItemSlot.sofa,
    minLevel: 4,
    cost: 65,
  ),

  // =========================================================================
  // 6. CANTO DIREITO — ÁRVORE DE NATAL / PLANTAS / LAREIRA (8 opções)
  // =========================================================================
  CoupleTreeItem(
    id: 'corner_monstera',
    name: 'Vaso Costela-de-Adão',
    category: TreeStoreCategory.corner,
    slot: TreeItemSlot.corner,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'corner_mini_cherry',
    name: 'Cerejeira Miniatura',
    category: TreeStoreCategory.corner,
    slot: TreeItemSlot.corner,
    minLevel: 1,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'corner_xmas_pine_lit',
    name: 'Pinheiro de Natal Iluminado Completo',
    category: TreeStoreCategory.corner,
    slot: TreeItemSlot.corner,
    minLevel: 1,
    cost: 35,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'corner_snow_pine_gifts',
    name: 'Pinheiro Nevado com Presentes',
    category: TreeStoreCategory.corner,
    slot: TreeItemSlot.corner,
    minLevel: 2,
    cost: 45,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'corner_bookshelf',
    name: 'Estante de Livros & Discos',
    category: TreeStoreCategory.corner,
    slot: TreeItemSlot.corner,
    minLevel: 2,
    cost: 40,
  ),
  CoupleTreeItem(
    id: 'corner_coffee_nook',
    name: 'Cantinho do Café',
    category: TreeStoreCategory.corner,
    slot: TreeItemSlot.corner,
    minLevel: 2,
    cost: 45,
  ),
  CoupleTreeItem(
    id: 'corner_xmas_fireplace',
    name: 'Lareira Aconchegante com Meias de Natal',
    category: TreeStoreCategory.corner,
    slot: TreeItemSlot.corner,
    minLevel: 3,
    cost: 55,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'corner_floor_lamp',
    name: 'Luminária de Chão',
    category: TreeStoreCategory.corner,
    slot: TreeItemSlot.corner,
    minLevel: 3,
    cost: 35,
  ),

  // =========================================================================
  // 7. MESA DE CENTRO & DETALHES (7 opções)
  // =========================================================================
  CoupleTreeItem(
    id: 'table_couple_mugs',
    name: 'Mesa de Madeira com Canecas do Casal',
    category: TreeStoreCategory.table,
    slot: TreeItemSlot.table,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'table_cake_candles',
    name: 'Bolo & Velas',
    category: TreeStoreCategory.table,
    slot: TreeItemSlot.table,
    minLevel: 1,
    cost: 20,
  ),
  CoupleTreeItem(
    id: 'table_gingerbread_milk',
    name: 'Biscoitos de Gengibre & Leite',
    category: TreeStoreCategory.table,
    slot: TreeItemSlot.table,
    minLevel: 1,
    cost: 25,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'table_board_game',
    name: 'Jogo de Tabuleiro',
    category: TreeStoreCategory.table,
    slot: TreeItemSlot.table,
    minLevel: 2,
    cost: 30,
  ),
  CoupleTreeItem(
    id: 'table_xmas_gifts',
    name: 'Pilha de Presentes Embrulhados',
    category: TreeStoreCategory.table,
    slot: TreeItemSlot.table,
    minLevel: 2,
    cost: 35,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'table_flower_bouquet',
    name: 'Buquê de Flores',
    category: TreeStoreCategory.table,
    slot: TreeItemSlot.table,
    minLevel: 3,
    cost: 40,
  ),
  CoupleTreeItem(
    id: 'table_vinyl_player',
    name: 'Vitrola Tocando Música',
    category: TreeStoreCategory.table,
    slot: TreeItemSlot.table,
    minLevel: 3,
    cost: 45,
  ),

  // =========================================================================
  // 8. PET & COMPANHEIROS NO CHÃO (7 opções)
  // =========================================================================
  CoupleTreeItem(
    id: 'pet_sleeping_cat',
    name: 'Gatinho Dormindo no Tapete',
    category: TreeStoreCategory.pet,
    slot: TreeItemSlot.pet,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'pet_caramel_dog',
    name: 'Cachorrinho Caramelo',
    category: TreeStoreCategory.pet,
    slot: TreeItemSlot.pet,
    minLevel: 1,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'pet_mini_snowman',
    name: 'Boneco de Neve Miniatura',
    category: TreeStoreCategory.pet,
    slot: TreeItemSlot.pet,
    minLevel: 1,
    cost: 30,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'pet_xmas_reindeer',
    name: 'Rena de Pelúcia Natalina',
    category: TreeStoreCategory.pet,
    slot: TreeItemSlot.pet,
    minLevel: 2,
    cost: 40,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'pet_couple_bunnies',
    name: 'Casal de Coelhos',
    category: TreeStoreCategory.pet,
    slot: TreeItemSlot.pet,
    minLevel: 2,
    cost: 45,
  ),
  CoupleTreeItem(
    id: 'pet_floor_cushions',
    name: 'Almofadas no Chão',
    category: TreeStoreCategory.pet,
    slot: TreeItemSlot.pet,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'pet_floor_lanterns',
    name: 'Lanternas no Chão',
    category: TreeStoreCategory.pet,
    slot: TreeItemSlot.pet,
    minLevel: 4,
    cost: 50,
  ),
];

CoupleTreeItem? findTreeItemById(String id) {
  for (final item in kCoupleTreeCatalog) {
    if (item.id == id) return item;
  }
  return null;
}

const List<String> kDefaultStarterTreeItems = [
  'wall_white_brick',
  'floor_oak_wood',
  'window_sunny_morning',
  'frame_classic_wood',
  'sofa_cozy_cream',
  'corner_monstera',
  'table_couple_mugs',
  'pet_sleeping_cat',
];

/// Enfeite/móvel posicionado (mantido para compatibilidade retroativa).
class PlacedTreeOrnament {
  const PlacedTreeOrnament({
    required this.instanceId,
    required this.itemId,
    this.meshIndex = 0,
    required this.x,
    required this.y,
    required this.z,
    this.scale = 1.0,
    this.rotationY = 0.0,
  });

  final String instanceId;
  final String itemId;
  final int meshIndex;
  final double x;
  final double y;
  final double z;
  final double scale;
  final double rotationY;

  Map<String, dynamic> toMap() => {
        'instanceId': instanceId,
        'itemId': itemId,
        'meshIndex': meshIndex,
        'x': x,
        'y': y,
        'z': z,
        'scale': scale,
        'rotationY': rotationY,
      };

  factory PlacedTreeOrnament.fromMap(Map<String, dynamic> map) {
    return PlacedTreeOrnament(
      instanceId: (map['instanceId'] as String?) ?? '',
      itemId: (map['itemId'] as String?) ?? '',
      meshIndex: (map['meshIndex'] as num?)?.toInt() ?? 0,
      x: (map['x'] as num?)?.toDouble() ?? 0.0,
      y: (map['y'] as num?)?.toDouble() ?? 0.0,
      z: (map['z'] as num?)?.toDouble() ?? 0.0,
      scale: (map['scale'] as num?)?.toDouble() ?? 1.0,
      rotationY: (map['rotationY'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Estado persistido do Cantinho Isométrico do casal em
/// `/couples/{coupleId}/tree_customization/main`.
class CoupleTreeCustomizationModel {
  const CoupleTreeCustomizationModel({
    this.unlockedItemIds = kDefaultStarterTreeItems,
    this.equippedItemIds = kDefaultStarterTreeItems,
    this.selectedTreeModel = 'cozy_room_v1',
    this.placedOrnaments = const [],
    this.spentSyncPoints = 0,
    this.updatedBy = '',
    required this.updatedAt,
  });

  final List<String> unlockedItemIds;
  final List<String> equippedItemIds;
  final String selectedTreeModel;
  final List<PlacedTreeOrnament> placedOrnaments;
  final int spentSyncPoints;
  final String updatedBy;
  final DateTime updatedAt;

  factory CoupleTreeCustomizationModel.defaults() =>
      CoupleTreeCustomizationModel(
        updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
      );

  bool isUnlocked(String itemId) {
    final item = findTreeItemById(itemId);
    if (item != null && item.isFreeStarter) return true;
    return unlockedItemIds.contains(itemId);
  }

  bool isEquipped(String itemId) => equippedItemIds.contains(itemId);

  String equippedForSlot(TreeItemSlot slot, String fallbackId) {
    for (final id in equippedItemIds) {
      if (findTreeItemById(id)?.slot == slot) return id;
    }
    return fallbackId;
  }

  CoupleTreeCustomizationModel copyWith({
    List<String>? unlockedItemIds,
    List<String>? equippedItemIds,
    String? selectedTreeModel,
    List<PlacedTreeOrnament>? placedOrnaments,
    int? spentSyncPoints,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return CoupleTreeCustomizationModel(
      unlockedItemIds: unlockedItemIds ?? this.unlockedItemIds,
      equippedItemIds: equippedItemIds ?? this.equippedItemIds,
      selectedTreeModel: selectedTreeModel ?? this.selectedTreeModel,
      placedOrnaments: placedOrnaments ?? this.placedOrnaments,
      spentSyncPoints: spentSyncPoints ?? this.spentSyncPoints,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'unlockedTreeItems': unlockedItemIds,
      'equippedItemIds': equippedItemIds,
      'selectedTreeModel': selectedTreeModel,
      'placedOrnaments': placedOrnaments.map((o) => o.toMap()).toList(),
      'spentSyncPoints': spentSyncPoints,
      'updatedBy': updatedBy,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toRestMap() {
    return {
      'unlockedTreeItems': unlockedItemIds,
      'equippedItemIds': equippedItemIds,
      'selectedTreeModel': selectedTreeModel,
      'placedOrnaments': placedOrnaments.map((o) => o.toMap()).toList(),
      'spentSyncPoints': spentSyncPoints,
      'updatedBy': updatedBy,
      'updatedAt': updatedAt,
    };
  }

  factory CoupleTreeCustomizationModel.fromFirestore(
    Map<String, dynamic> data,
  ) {
    final unlocked = List<String>.from(
      data['unlockedTreeItems'] as List? ?? kDefaultStarterTreeItems,
    );
    for (final starter in kDefaultStarterTreeItems) {
      if (!unlocked.contains(starter)) unlocked.add(starter);
    }
    final equipped = List<String>.from(
      data['equippedItemIds'] as List? ?? kDefaultStarterTreeItems,
    );
    // Garante que todos os 8 slots tenham um item válido do catálogo atual.
    for (final starter in kDefaultStarterTreeItems) {
      final slot = findTreeItemById(starter)?.slot;
      if (slot != null &&
          !equipped.any((id) => findTreeItemById(id)?.slot == slot)) {
        equipped.add(starter);
      }
    }

    final rawPlaced = data['placedOrnaments'] as List? ?? const [];
    final placedOrnaments = rawPlaced
        .whereType<Map>()
        .map((m) => PlacedTreeOrnament.fromMap(Map<String, dynamic>.from(m)))
        .where((o) => o.itemId.isNotEmpty)
        .toList();
    final rawUpdated = data['updatedAt'];
    final updatedAt = rawUpdated is Timestamp
        ? rawUpdated.toDate()
        : (rawUpdated is String ? DateTime.tryParse(rawUpdated) : null) ??
            DateTime.now();

    return CoupleTreeCustomizationModel(
      unlockedItemIds: unlocked,
      equippedItemIds: equipped,
      selectedTreeModel:
          (data['selectedTreeModel'] as String?) ?? 'cozy_room_v1',
      placedOrnaments: placedOrnaments,
      spentSyncPoints: (data['spentSyncPoints'] as num?)?.toInt() ?? 0,
      updatedBy: (data['updatedBy'] as String?) ?? '',
      updatedAt: updatedAt,
    );
  }
}
