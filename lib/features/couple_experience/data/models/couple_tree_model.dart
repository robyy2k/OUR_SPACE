import 'package:cloud_firestore/cloud_firestore.dart';

/// Abas da Loja & Estúdio de Personalização da Árvore do Casal.
enum TreeStoreCategory {
  christmas('Natal 🎄'),
  species('Copa & Espécie'),
  topAndLights('Topo & Luzes'),
  ornamentsAndGround('Enfeites & Chão'),
  sceneryAndSky('Cenário & Céu');

  const TreeStoreCategory(this.label);
  final String label;
}

/// Slots de equipamento da árvore (itens do mesmo slot substituem o anterior;
/// `ornament` e `lights` permitem equipar múltiplos simultaneamente).
enum TreeItemSlot {
  species(singleSelect: true),
  top(singleSelect: true),
  lights(singleSelect: false),
  ornament(singleSelect: false),
  ground(singleSelect: true),
  scenery(singleSelect: true);

  const TreeItemSlot({required this.singleSelect});
  final bool singleSelect;
}

class CoupleTreeItem {
  const CoupleTreeItem({
    required this.id,
    required this.name,
    required this.emoji,
    required this.category,
    required this.slot,
    required this.minLevel,
    required this.cost,
    this.isChristmasItem = false,
  });

  final String id;
  final String name;
  final String emoji;
  final TreeStoreCategory category;
  final TreeItemSlot slot;
  final int minLevel;
  final int cost;
  final bool isChristmasItem;

  bool get isFreeStarter => cost == 0 && minLevel == 1;
}

/// Catálogo completo com 35 opções (incluindo 15 exclusivas de Natal)
/// distribuídas progressivamente entre os Níveis 1, 2, 3 e 4.
const List<CoupleTreeItem> kCoupleTreeCatalog = [
  // =========================================================================
  // NÍVEL 1 — FAÍSCA (0–49 pts)
  // =========================================================================
  CoupleTreeItem(
    id: 'species_oak',
    name: 'Carvalho Clássico',
    emoji: '🌳',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'ground_terracotta',
    name: 'Vaso de Terracota',
    emoji: '🪴',
    category: TreeStoreCategory.ornamentsAndGround,
    slot: TreeItemSlot.ground,
    minLevel: 1,
    cost: 0,
  ),
  CoupleTreeItem(
    id: 'ground_flower_lawn',
    name: 'Gramado Florido',
    emoji: '🌼',
    category: TreeStoreCategory.ornamentsAndGround,
    slot: TreeItemSlot.ground,
    minLevel: 1,
    cost: 15,
  ),
  CoupleTreeItem(
    id: 'ground_moss_stone',
    name: 'Pedra Musgosa',
    emoji: '🪨',
    category: TreeStoreCategory.ornamentsAndGround,
    slot: TreeItemSlot.ground,
    minLevel: 1,
    cost: 15,
  ),
  CoupleTreeItem(
    id: 'species_ipe',
    name: 'Ipê Dourado',
    emoji: '💛',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 1,
    cost: 20,
  ),
  // Natal Nível 1 (5)
  CoupleTreeItem(
    id: 'xmas_pine_tree',
    name: 'Pinheiro Clássico Natalino',
    emoji: '🎄',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.species,
    minLevel: 1,
    cost: 20,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_star_top',
    name: 'Estrela de Belém no Topo',
    emoji: '⭐',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.top,
    minLevel: 1,
    cost: 15,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_red_gold_balls',
    name: 'Bolas de Natal Vermelhas & Douradas',
    emoji: '🔴',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.ornament,
    minLevel: 1,
    cost: 20,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_candy_canes',
    name: 'Bengalas Doces (Candy Canes)',
    emoji: '🍬',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.ornament,
    minLevel: 1,
    cost: 15,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_velvet_bows',
    name: 'Laços de Veludo Vermelho',
    emoji: '🎀',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.ornament,
    minLevel: 1,
    cost: 15,
    isChristmasItem: true,
  ),

  // =========================================================================
  // NÍVEL 2 — CONEXÃO (50–99 pts)
  // =========================================================================
  CoupleTreeItem(
    id: 'species_cherry',
    name: 'Cerejeira Rosa',
    emoji: '🌸',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'ornament_swing',
    name: 'Balanço de Madeira',
    emoji: '🪵',
    category: TreeStoreCategory.ornamentsAndGround,
    slot: TreeItemSlot.ornament,
    minLevel: 2,
    cost: 30,
  ),
  CoupleTreeItem(
    id: 'ornament_initials_plaque',
    name: 'Plaquinha com Iniciais do Casal',
    emoji: '🪧',
    category: TreeStoreCategory.ornamentsAndGround,
    slot: TreeItemSlot.ornament,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'scenery_beach_sunset',
    name: 'Pôr do Sol na Praia',
    emoji: '🌅',
    category: TreeStoreCategory.sceneryAndSky,
    slot: TreeItemSlot.scenery,
    minLevel: 2,
    cost: 30,
  ),
  CoupleTreeItem(
    id: 'ground_garden_bench',
    name: 'Banco de Jardim',
    emoji: '🪑',
    category: TreeStoreCategory.ornamentsAndGround,
    slot: TreeItemSlot.ground,
    minLevel: 2,
    cost: 25,
  ),
  CoupleTreeItem(
    id: 'ornament_japanese_lantern',
    name: 'Lanterna Japonesa',
    emoji: '🏮',
    category: TreeStoreCategory.ornamentsAndGround,
    slot: TreeItemSlot.ornament,
    minLevel: 2,
    cost: 30,
  ),
  // Natal Nível 2 (4)
  CoupleTreeItem(
    id: 'xmas_snow_branches',
    name: 'Neve Fofa nos Galhos & Chão',
    emoji: '❄️',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.scenery,
    minLevel: 2,
    cost: 20,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_gift_pile',
    name: 'Pilha de Presentes no Pé da Árvore',
    emoji: '🎁',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.ground,
    minLevel: 2,
    cost: 30,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_stockings',
    name: 'Meias Natalinas com Iniciais',
    emoji: '🧦',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.ornament,
    minLevel: 2,
    cost: 25,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_golden_bells',
    name: 'Sinos Dourados de Natal',
    emoji: '🔔',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.ornament,
    minLevel: 2,
    cost: 20,
    isChristmasItem: true,
  ),

  // =========================================================================
  // NÍVEL 3 — CUMPLICIDADE (100–199 pts)
  // =========================================================================
  CoupleTreeItem(
    id: 'lights_fireflies',
    name: 'Vaga-lumes Dourados',
    emoji: '✨',
    category: TreeStoreCategory.topAndLights,
    slot: TreeItemSlot.lights,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'ornament_lovebirds',
    name: 'Casal de Passarinhos',
    emoji: '🕊️',
    category: TreeStoreCategory.ornamentsAndGround,
    slot: TreeItemSlot.ornament,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'lights_floating_hearts',
    name: 'Corações Flutuantes',
    emoji: '💖',
    category: TreeStoreCategory.topAndLights,
    slot: TreeItemSlot.lights,
    minLevel: 3,
    cost: 40,
  ),
  CoupleTreeItem(
    id: 'ground_glowing_mushrooms',
    name: 'Cogumelos Luminosos',
    emoji: '🍄',
    category: TreeStoreCategory.ornamentsAndGround,
    slot: TreeItemSlot.ground,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'ornament_blue_butterflies',
    name: 'Borboletas Azuis',
    emoji: '🦋',
    category: TreeStoreCategory.ornamentsAndGround,
    slot: TreeItemSlot.ornament,
    minLevel: 3,
    cost: 35,
  ),
  CoupleTreeItem(
    id: 'scenery_petal_rain',
    name: 'Chuva de Pétalas',
    emoji: '🌺',
    category: TreeStoreCategory.sceneryAndSky,
    slot: TreeItemSlot.scenery,
    minLevel: 3,
    cost: 40,
  ),
  // Natal Nível 3 (4)
  CoupleTreeItem(
    id: 'xmas_colorful_lights',
    name: 'Pisca-Pisca Colorido Animado',
    emoji: '💡',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.lights,
    minLevel: 3,
    cost: 30,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_warm_cascade',
    name: 'Luzes Cascata Branco-Quente',
    emoji: '🌟',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.lights,
    minLevel: 3,
    cost: 25,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_couple_snowman',
    name: 'Boneco de Neve do Casal',
    emoji: '⛄',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.ground,
    minLevel: 3,
    cost: 35,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_gingerbread',
    name: 'Biscoitos de Gengibre (Gingerbread)',
    emoji: '🍪',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.ornament,
    minLevel: 3,
    cost: 25,
    isChristmasItem: true,
  ),

  // =========================================================================
  // NÍVEL 4 — SINTONIA MÁXIMA (200+ pts)
  // =========================================================================
  CoupleTreeItem(
    id: 'species_mystic_violet',
    name: 'Árvore Mística Violeta',
    emoji: '🔮',
    category: TreeStoreCategory.species,
    slot: TreeItemSlot.species,
    minLevel: 4,
    cost: 60,
  ),
  CoupleTreeItem(
    id: 'scenery_starry_sky',
    name: 'Céu Estrelado',
    emoji: '🌌',
    category: TreeStoreCategory.sceneryAndSky,
    slot: TreeItemSlot.scenery,
    minLevel: 4,
    cost: 50,
  ),
  CoupleTreeItem(
    id: 'lights_aurora_aura',
    name: 'Aura Aurora Boreal',
    emoji: '🪄',
    category: TreeStoreCategory.topAndLights,
    slot: TreeItemSlot.lights,
    minLevel: 4,
    cost: 75,
  ),
  // Natal Nível 4 (2)
  CoupleTreeItem(
    id: 'xmas_golden_angel',
    name: 'Anjinho Dourado no Topo',
    emoji: '👼',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.top,
    minLevel: 4,
    cost: 45,
    isChristmasItem: true,
  ),
  CoupleTreeItem(
    id: 'xmas_santa_hat',
    name: 'Gorro do Papai Noel',
    emoji: '🎅',
    category: TreeStoreCategory.christmas,
    slot: TreeItemSlot.top,
    minLevel: 4,
    cost: 40,
    isChristmasItem: true,
  ),
];

CoupleTreeItem? findTreeItemById(String id) {
  for (final item in kCoupleTreeCatalog) {
    if (item.id == id) return item;
  }
  return null;
}

/// Estado persistido da árvore do casal em `/couples/{coupleId}/tree_customization/main`.
class CoupleTreeCustomizationModel {
  const CoupleTreeCustomizationModel({
    this.unlockedItemIds = const ['species_oak', 'ground_terracotta'],
    this.equippedItemIds = const ['species_oak', 'ground_terracotta'],
    this.spentSyncPoints = 0,
    this.updatedBy = '',
    required this.updatedAt,
  });

  final List<String> unlockedItemIds;
  final List<String> equippedItemIds;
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
    int? spentSyncPoints,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return CoupleTreeCustomizationModel(
      unlockedItemIds: unlockedItemIds ?? this.unlockedItemIds,
      equippedItemIds: equippedItemIds ?? this.equippedItemIds,
      spentSyncPoints: spentSyncPoints ?? this.spentSyncPoints,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'unlockedTreeItems': unlockedItemIds,
      'equippedItemIds': equippedItemIds,
      'spentSyncPoints': spentSyncPoints,
      'updatedBy': updatedBy,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toRestMap() {
    return {
      'unlockedTreeItems': unlockedItemIds,
      'equippedItemIds': equippedItemIds,
      'spentSyncPoints': spentSyncPoints,
      'updatedBy': updatedBy,
      'updatedAt': updatedAt,
    };
  }

  factory CoupleTreeCustomizationModel.fromFirestore(
    Map<String, dynamic> data,
  ) {
    final unlocked = List<String>.from(
      data['unlockedTreeItems'] as List? ??
          const ['species_oak', 'ground_terracotta'],
    );
    if (!unlocked.contains('species_oak')) unlocked.add('species_oak');
    if (!unlocked.contains('ground_terracotta')) {
      unlocked.add('ground_terracotta');
    }
    final equipped = List<String>.from(
      data['equippedItemIds'] as List? ??
          const ['species_oak', 'ground_terracotta'],
    );
    final rawUpdated = data['updatedAt'];
    final updatedAt = rawUpdated is Timestamp
        ? rawUpdated.toDate()
        : (rawUpdated is String ? DateTime.tryParse(rawUpdated) : null) ??
            DateTime.now();

    return CoupleTreeCustomizationModel(
      unlockedItemIds: unlocked,
      equippedItemIds: equipped,
      spentSyncPoints: (data['spentSyncPoints'] as num?)?.toInt() ?? 0,
      updatedBy: (data['updatedBy'] as String?) ?? '',
      updatedAt: updatedAt,
    );
  }
}
