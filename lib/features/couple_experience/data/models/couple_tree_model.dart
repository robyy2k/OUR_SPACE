import 'package:cloud_firestore/cloud_firestore.dart';

/// 6 camadas arquitetônicas da Árvore Ilustrada & Loja Progressiva.
enum TreeStoreCategory {
  sky('Céu & Atmosfera'),
  ground('Base & Terreno'),
  species('Tronco & Copa'),
  top('Topo da Árvore'),
  lightsAndOrnaments('Luzes & Enfeites'),
  companions('Companheiros & Chão');

  const TreeStoreCategory(this.label);
  final String label;
}

/// Slots de equipamento por camada (singleSelect substitui o item da camada;
/// `ornament` e `companion` permitem múltiplos itens simultâneos).
enum TreeItemSlot {
  sky(singleSelect: true),
  ground(singleSelect: true),
  species(singleSelect: true),
  top(singleSelect: true),
  ornament(singleSelect: false),
  companion(singleSelect: false);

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

/// Catálogo completo com 54 personalizações vetoriais (16 Nv.1, 14 Nv.2, 13 Nv.3, 11 Nv.4).
const List<CoupleTreeItem> kCoupleTreeCatalog = [
  // =========================================================================
  // NÍVEL 1 — FAÍSCA (0–49 pts, 16 itens: 6 gratuitos + 10 compráveis)
  // =========================================================================
  CoupleTreeItem(
    id: 'sky_serene_morning',
    name: 'Céu Manhã Serena',
    category: TreeStoreCategory.sky,
    slot: TreeItemSlot.sky,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'ground_terracotta',
    name: 'Vaso de Terracota Clássico',
    category: TreeStoreCategory.ground,
    slot: TreeItemSlot.ground,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'species_young_oak',
    name: 'Carvalho Jovem',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'top_none',
    name: 'Sem Topo',
    category: TreeStoreCategory.top,
    slot: TreeItemSlot.top,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'ornament_none',
    name: 'Sem Luzes',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'companion_initials_plaque',
    name: 'Plaquinha com Iniciais do Casal',
    category: TreeStoreCategory.companions,
    slot: TreeItemSlot.companion,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'ground_flower_lawn',
    name: 'Colina de Grama Florida',
    category: TreeStoreCategory.ground,
    slot: TreeItemSlot.ground,
    minLevel: 1,
    cost: 15,
  ),
  CoupleTreeItem(
    id: 'species_ipe',
    name: 'Ipê Amarelo',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 1,
    cost: 20,
  ),
  CoupleTreeItem(
    id: 'species_xmas_pine',
    name: 'Pinheiro Clássico Natalino',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 1,
    cost: 20,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'top_xmas_star',
    name: 'Estrela de Belém Dourada',
    category: TreeStoreCategory.top,
    slot: TreeItemSlot.top,
    minLevel: 1,
    cost: 15,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'ornament_xmas_balls',
    name: 'Bolas Vermelhas & Douradas',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 1,
    cost: 20,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'ornament_xmas_canes',
    name: 'Bengalas Doces',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 1,
    cost: 15,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'ornament_xmas_bows',
    name: 'Laços de Veludo Vermelho',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 1,
    cost: 15,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'ground_xmas_snow',
    name: 'Tapete de Neve Fofa',
    category: TreeStoreCategory.ground,
    slot: TreeItemSlot.ground,
    minLevel: 1,
    cost: 15,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'companion_forest_mushrooms',
    name: 'Cogumelos do Bosque',
    category: TreeStoreCategory.companions,
    slot: TreeItemSlot.companion,
    minLevel: 1,
    cost: 15,
  ),
  CoupleTreeItem(
    id: 'sky_golden_afternoon',
    name: 'Céu Tarde Dourada',
    category: TreeStoreCategory.sky,
    slot: TreeItemSlot.sky,
    minLevel: 1,
    cost: 15,
  ),

  // =========================================================================
  // NÍVEL 2 — CONEXÃO (50–99 pts, 14 itens)
  // =========================================================================
  CoupleTreeItem(
    id: 'species_cherry',
    name: 'Cerejeira Rosa',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'ground_royal_ceramic',
    name: 'Vaso Cerâmico Real',
    category: TreeStoreCategory.ground,
    slot: TreeItemSlot.ground,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'ground_zen_garden',
    name: 'Jardim Zen com Pedras',
    category: TreeStoreCategory.ground,
    slot: TreeItemSlot.ground,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'sky_beach_sunset',
    name: 'Pôr do Sol na Praia',
    category: TreeStoreCategory.sky,
    slot: TreeItemSlot.sky,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'sky_full_moon',
    name: 'Noite de Lua Cheia',
    category: TreeStoreCategory.sky,
    slot: TreeItemSlot.sky,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'companion_wooden_swing',
    name: 'Balanço de Madeira no Galho',
    category: TreeStoreCategory.companions,
    slot: TreeItemSlot.companion,
    minLevel: 2,
    cost: 30,
  ),
  CoupleTreeItem(
    id: 'companion_lovebirds',
    name: 'Casal de Passarinhos',
    category: TreeStoreCategory.companions,
    slot: TreeItemSlot.companion,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'companion_xmas_gifts',
    name: 'Pilha de Presentes Natalinos',
    category: TreeStoreCategory.companions,
    slot: TreeItemSlot.companion,
    minLevel: 2,
    cost: 30,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'companion_xmas_stockings',
    name: 'Meias Natalinas com Iniciais',
    category: TreeStoreCategory.companions,
    slot: TreeItemSlot.companion,
    minLevel: 2,
    cost: 25,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'ornament_xmas_bells',
    name: 'Sinos Dourados de Natal',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 2,
    cost: 20,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'top_flower_crown',
    name: 'Coroa de Flores',
    category: TreeStoreCategory.top,
    slot: TreeItemSlot.top,
    minLevel: 2,
    cost: 20,
  ),
  CoupleTreeItem(
    id: 'ornament_japanese_lanterns',
    name: 'Lanternas Japonesas',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 2,
    cost: 30,
  ),
  CoupleTreeItem(
    id: 'ground_marble_pedestal',
    name: 'Pedestal de Mármore',
    category: TreeStoreCategory.ground,
    slot: TreeItemSlot.ground,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'ornament_warm_lights',
    name: 'Fios de Luz Branco-Quente',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 2,
    cost: 25,
    isChristmasItem: true,
  ),

  // =========================================================================
  // NÍVEL 3 — CUMPLICIDADE (100–199 pts, 13 itens)
  // =========================================================================
  CoupleTreeItem(
    id: 'species_jacaranda',
    name: 'Jacarandá Roxo',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'species_snow_pine',
    name: 'Pinheiro Nevado Real',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 3,
    cost: 35,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'ground_mirrored_lake',
    name: 'Lago Espelhado',
    category: TreeStoreCategory.ground,
    slot: TreeItemSlot.ground,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'sky_meteor_shower',
    name: 'Céu Chuva de Meteoros',
    category: TreeStoreCategory.sky,
    slot: TreeItemSlot.sky,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'ornament_colorful_lights',
    name: 'Pisca-Pisca Colorido Animado',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 3,
    cost: 30,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'companion_xmas_snowman',
    name: 'Boneco de Neve do Casal',
    category: TreeStoreCategory.companions,
    slot: TreeItemSlot.companion,
    minLevel: 3,
    cost: 35,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'ornament_xmas_gingerbread',
    name: 'Biscoitos de Gengibre',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 3,
    cost: 25,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'top_xmas_santa_hat',
    name: 'Gorro do Papai Noel',
    category: TreeStoreCategory.top,
    slot: TreeItemSlot.top,
    minLevel: 3,
    cost: 25,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'companion_fireflies',
    name: 'Vaga-lumes Dourados',
    category: TreeStoreCategory.companions,
    slot: TreeItemSlot.companion,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'companion_butterflies',
    name: 'Borboletas Luminosas',
    category: TreeStoreCategory.companions,
    slot: TreeItemSlot.companion,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'ornament_crystal_hearts',
    name: 'Corações de Cristal',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'top_velvet_bow',
    name: 'Laço Gigante no Topo',
    category: TreeStoreCategory.top,
    slot: TreeItemSlot.top,
    minLevel: 3,
    cost: 30,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'companion_xmas_sleigh',
    name: 'Trenó Miniatura no Chão',
    category: TreeStoreCategory.companions,
    slot: TreeItemSlot.companion,
    minLevel: 3,
    cost: 40,
    isChristmasItem: true,
  ),

  // =========================================================================
  // NÍVEL 4 — SINTONIA MÁXIMA (200+ pts, 11 itens)
  // =========================================================================
  CoupleTreeItem(
    id: 'species_crystal_mystic',
    name: 'Árvore Mística de Cristal',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 4,
    cost: 60,
  ),
  CoupleTreeItem(
    id: 'species_golden_eternity',
    name: 'Árvore Dourada da Eternidade',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 4,
    cost: 65,
  ),
  CoupleTreeItem(
    id: 'ground_floating_island',
    name: 'Ilha Flutuante Celeste',
    category: TreeStoreCategory.ground,
    slot: TreeItemSlot.ground,
    minLevel: 4,
    cost: 55,
  ),
  CoupleTreeItem(
    id: 'sky_aurora_boreal',
    name: 'Céu Aurora Boreal Animado',
    category: TreeStoreCategory.sky,
    slot: TreeItemSlot.sky,
    minLevel: 4,
    cost: 60,
  ),
  CoupleTreeItem(
    id: 'sky_galaxy_nebula',
    name: 'Galáxia & Nebulosa',
    category: TreeStoreCategory.sky,
    slot: TreeItemSlot.sky,
    minLevel: 4,
    cost: 65,
  ),
  CoupleTreeItem(
    id: 'top_xmas_angel',
    name: 'Anjinho Dourado Radiante',
    category: TreeStoreCategory.top,
    slot: TreeItemSlot.top,
    minLevel: 4,
    cost: 45,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'top_crescent_moon',
    name: 'Lua Crescente Estelar',
    category: TreeStoreCategory.top,
    slot: TreeItemSlot.top,
    minLevel: 4,
    cost: 45,
  ),
  CoupleTreeItem(
    id: 'top_cosmic_heart',
    name: 'Coração Cósmico no Topo',
    category: TreeStoreCategory.top,
    slot: TreeItemSlot.top,
    minLevel: 4,
    cost: 50,
  ),
  CoupleTreeItem(
    id: 'ornament_star_fruits',
    name: 'Frutos Estelares Luminosos',
    category: TreeStoreCategory.lightsAndOrnaments,
    slot: TreeItemSlot.ornament,
    minLevel: 4,
    cost: 50,
  ),
  CoupleTreeItem(
    id: 'sky_xmas_village',
    name: 'Vila Natalina Iluminada ao Fundo',
    category: TreeStoreCategory.sky,
    slot: TreeItemSlot.sky,
    minLevel: 4,
    cost: 55,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'sky_couple_golden_aura',
    name: 'Aura Dourada do Casal',
    category: TreeStoreCategory.sky,
    slot: TreeItemSlot.sky,
    minLevel: 4,
    cost: 60,
  ),
];

CoupleTreeItem? findTreeItemById(String id) {
  for (final item in kCoupleTreeCatalog) {
    if (item.id == id) return item;
  }
  return null;
}

const List<String> kDefaultStarterTreeItems = [
  'sky_serene_morning',
  'ground_terracotta',
  'species_young_oak',
  'top_none',
  'ornament_none',
  'companion_initials_plaque',
];

/// Enfeite 3D posicionado manualmente pelo casal em um galho, no topo ou no chão.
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

  PlacedTreeOrnament copyWith({
    String? instanceId,
    String? itemId,
    int? meshIndex,
    double? x,
    double? y,
    double? z,
    double? scale,
    double? rotationY,
  }) {
    return PlacedTreeOrnament(
      instanceId: instanceId ?? this.instanceId,
      itemId: itemId ?? this.itemId,
      meshIndex: meshIndex ?? this.meshIndex,
      x: x ?? this.x,
      y: y ?? this.y,
      z: z ?? this.z,
      scale: scale ?? this.scale,
      rotationY: rotationY ?? this.rotationY,
    );
  }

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

/// Estado persistido da árvore do casal em `/couples/{coupleId}/tree_customization/main`.
class CoupleTreeCustomizationModel {
  const CoupleTreeCustomizationModel({
    this.unlockedItemIds = kDefaultStarterTreeItems,
    this.equippedItemIds = kDefaultStarterTreeItems,
    this.selectedTreeModel = 'species_young_oak',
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
    final speciesFromEquipped = equipped.firstWhere(
      (id) => id.startsWith('species_'),
      orElse: () => 'species_young_oak',
    );
    final selectedTreeModel =
        (data['selectedTreeModel'] as String?)?.trim().isNotEmpty == true
            ? (data['selectedTreeModel'] as String).trim()
            : speciesFromEquipped;
    final rawPlaced = data['placedOrnaments'] as List? ?? const [];
    final placedOrnaments = rawPlaced
        .whereType<Map>()
        .map(
          (m) => PlacedTreeOrnament.fromMap(
            Map<String, dynamic>.from(m),
          ),
        )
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
      selectedTreeModel: selectedTreeModel,
      placedOrnaments: placedOrnaments,
      spentSyncPoints: (data['spentSyncPoints'] as num?)?.toInt() ?? 0,
      updatedBy: (data['updatedBy'] as String?) ?? '',
      updatedAt: updatedAt,
    );
  }
}
