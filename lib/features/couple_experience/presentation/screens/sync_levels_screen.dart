import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme_controller.dart';
import '../../../../core/widgets/couple_avatar_widget.dart';
import '../../data/models/couple_house_model.dart';
import '../widgets/couple_avatar_editor_sheet.dart';
import '../widgets/couple_house_2d_stage.dart';

/// Tela de Níveis de Sintonia, Casa 2D Top-Down em Pixel Art com Bonequinhos Vivos
/// e Loja de Móveis com Animação de Entrega (`DeliveryUnboxingAnimation`).
class SyncLevelsScreen extends StatefulWidget {
  const SyncLevelsScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<SyncLevelsScreen> createState() => _SyncLevelsScreenState();
}

class _SyncLevelsScreenState extends State<SyncLevelsScreen> {
  HouseFurnitureCategory _selectedCategory =
      HouseFurnitureCategory.bedsAndSofas;
  bool _christmasOnly = false;
  String? _previewItemId;
  String? _newlyPurchasedItemId;
  int _purchaseCounter = 0;

  List<String> _effectiveEquippedWithPreview(List<String> base) {
    final pid = _previewItemId;
    if (pid == null) return base;
    final previewItem = findHouseItemById(pid);
    if (previewItem == null) return base;
    final next = List<String>.from(base);
    next.removeWhere(
      (id) => findHouseItemById(id)?.slotGroup == previewItem.slotGroup,
    );
    next.add(previewItem.id);
    return next;
  }

  Future<void> _handleBuyOrEquip(HouseFurnitureItem item) async {
    final exp = widget.controller.coupleExperienceController;
    final level = exp.syncLevel;
    final house = exp.treeCustomization;
    final actorUid = widget.controller.activeViewer.uid;

    if (level.level < item.minLevel) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${item.name} desbloqueia no Nível ${item.minLevel}.',
          ),
        ),
      );
      return;
    }

    if (house.isUnlocked(item.id)) {
      await exp.toggleEquipTreeItem(item, actorUid: actorUid);
      if (mounted) setState(() => _previewItemId = null);
      return;
    }

    if (exp.availableSyncPoints < item.cost) {
      final missing = item.cost - exp.availableSyncPoints;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Faltam $missing pts no saldo para comprar ${item.name}. Conclua Desafios (+10) ou Pergunta do Dia (+25)!',
          ),
        ),
      );
      return;
    }

    final ok = await exp.buyTreeItem(item, actorUid: actorUid);
    if (ok && mounted) {
      setState(() {
        _previewItemId = null;
        _newlyPurchasedItemId = item.id;
        _purchaseCounter++;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${item.name} entregue e instalado na casa!'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        title: const Text('Níveis & Nossa Casa'),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          widget.controller,
          widget.controller.coupleExperienceController,
          AppThemeController.instance,
        ]),
        builder: (context, _) {
          final exp = widget.controller.coupleExperienceController;
          final level = exp.syncLevel;
          final house = exp.treeCustomization;
          final available = exp.availableSyncPoints;
          final themeCtrl = AppThemeController.instance;
          final accentBlue = AppColors.accentBlueOf(context);
          final accentPink = AppColors.accentPinkOf(context);

          final previewItem =
              _previewItemId != null ? findHouseItemById(_previewItemId!) : null;
          final stageEquipped =
              _effectiveEquippedWithPreview(house.equippedItemIds);

          final categoryItems = kCoupleHouseCatalog.where((i) {
            if (_christmasOnly && !i.isChristmasItem) return false;
            return _christmasOnly ? true : i.category == _selectedCategory;
          }).toList();

          final blue = widget.controller.bluePartnerProfile;
          final pink = widget.controller.pinkPartnerProfile;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              // 1. Cabeçalho Compacto com Nível, Avatares e Economia Dual
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceOf(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.borderOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 58,
                          height: 36,
                          child: Stack(
                            children: [
                              Positioned(
                                left: 0,
                                child: CoupleAvatarWidget(
                                  cacheKey:
                                      'levels_blue_${blue.uid}_${blue.avatarBase64?.hashCode ?? 0}',
                                  initials: blue.initials,
                                  avatarBase64: blue.avatarBase64,
                                  radius: 17,
                                  isBlueTheme: true,
                                  showLuminousFrame: level.level >= 2,
                                  accentColor: AppColors.primaryBlue,
                                ),
                              ),
                              Positioned(
                                left: 22,
                                child: CoupleAvatarWidget(
                                  cacheKey:
                                      'levels_pink_${pink.uid}_${pink.avatarBase64?.hashCode ?? 0}',
                                  initials: pink.initials,
                                  avatarBase64: pink.avatarBase64,
                                  radius: 17,
                                  isBlueTheme: false,
                                  showLuminousFrame: level.level >= 2,
                                  accentColor: AppColors.primaryPink,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Nível ${level.level} • ${level.title}',
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${level.syncPoints} pts acumulados',
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          key: const ValueKey('wallet_available_points'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.badgeBlueOf(context),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '$available pts',
                                style: TextStyle(
                                  color: accentBlue,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Saldo p/ loja',
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 9.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: level.progressToNextLevel,
                        minHeight: 7,
                        backgroundColor: AppColors.elevatedSurfaceOf(context),
                        color: accentBlue,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      level.nextLevelPoints == null
                          ? 'Nível máximo atingido! Desafios (+10 pts) e Pergunta do Dia (+25 pts) seguem somando saldo para a loja.'
                          : 'Faltam ${level.pointsToNextLevel} pts para o Nível ${level.level + 1} • Desafios (+10) e Pergunta do Dia (+25).',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. Casa 2D Top-Down em Pixel Art com Planta Arquitetônica & Mover Móveis
              CoupleHouse2DStage(
                level: level.level,
                houseState: house,
                equippedItemIds: stageEquipped,
                blueName: blue.displayName,
                pinkName: pink.displayName,
                blueCharacter: blue.characterConfig ??
                    const CharacterConfig(outfitColorIndex: 0),
                pinkCharacter: pink.characterConfig ??
                    const CharacterConfig(
                      hairStyleIndex: 1,
                      outfitStyleIndex: 1,
                      outfitColorIndex: 1,
                    ),
                blueAvatarBase64: blue.avatarBase64,
                pinkAvatarBase64: pink.avatarBase64,
                newlyPurchasedItemId: _newlyPurchasedItemId,
                purchaseCounter: _purchaseCounter,
                onOpenCharacterEditor: () => showCoupleAvatarEditorSheet(
                  context,
                  controller: widget.controller,
                ),
                onMoveFurniture: (itemId, tileX, tileY) {
                  exp.moveHouseFurniture(
                    itemId,
                    tileX,
                    tileY,
                    actorUid: widget.controller.activeViewer.uid,
                  );
                },
                onStoreFurniture: (itemId) {
                  exp.storeHouseFurniture(
                    itemId,
                    actorUid: widget.controller.activeViewer.uid,
                  );
                },
              ),

              if (previewItem != null) ...[
                const SizedBox(height: 8),
                Container(
                  key: const ValueKey('tree_live_preview_banner'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.badgePinkOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: accentPink.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.visibility_outlined, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Prévia ao vivo: ${previewItem.name}',
                          style: TextStyle(
                            color: AppColors.textPrimaryOf(context),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _handleBuyOrEquip(previewItem),
                        child: Text(
                          house.isUnlocked(previewItem.id)
                              ? 'Equipar'
                              : 'Comprar (${previewItem.cost} pts)',
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _previewItemId = null),
                        child: const Text('Limpar'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // 3. Loja de Móveis & Decorações Pixel Art
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Loja da Casa (${kCoupleHouseCatalog.length} móveis)',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilterChip(
                    selected: _christmasOnly,
                    label: const Text('Natal'),
                    onSelected: (v) => setState(() => _christmasOnly = v),
                    selectedColor: AppColors.christmasRed.withValues(alpha: 0.22),
                    checkmarkColor: AppColors.christmasRed,
                  ),
                ],
              ),
              const SizedBox(height: 8),

              if (!_christmasOnly) ...[
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: HouseFurnitureCategory.values.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (ctx, idx) {
                      final cat = HouseFurnitureCategory.values[idx];
                      final selected = _selectedCategory == cat;
                      return ChoiceChip(
                        label: Text(
                          cat.label,
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: selected,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = cat),
                        selectedColor: accentBlue.withValues(alpha: 0.2),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
              ],

              ...categoryItems.map((item) {
                final unlocked = house.isUnlocked(item.id);
                final equipped = house.isEquipped(item.id);
                final levelLocked = level.level < item.minLevel;
                final isPreviewing = _previewItemId == item.id;

                return Container(
                  key: ValueKey('house_item_${item.id}'),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isPreviewing
                          ? accentPink
                          : (equipped
                              ? accentBlue
                              : AppColors.borderOf(context)),
                      width: (equipped || isPreviewing) ? 1.5 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() {
                        _previewItemId = isPreviewing ? null : item.id;
                      });
                    },
                    child: Row(
                      children: [
                        HouseItemThumbnail(item: item, size: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      item.name,
                                      style: TextStyle(
                                        color: AppColors.textPrimaryOf(context),
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (item.isChristmasItem) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.christmasRed
                                            .withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: const Text(
                                        'Natal',
                                        style: TextStyle(
                                          color: AppColors.christmasRed,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                levelLocked
                                    ? 'Desbloqueia no Nível ${item.minLevel} • ${item.cost} pts'
                                    : unlocked
                                        ? (equipped
                                            ? 'Instalado na casa'
                                            : 'Comprado • Toque para prévia ou equipar')
                                        : 'Nível ${item.minLevel}+ • ${item.cost} pts (toque p/ prévia)',
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (levelLocked)
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: AppColors.textSecondaryOf(context),
                          )
                        else if (unlocked)
                          FilledButton.tonal(
                            onPressed: () => _handleBuyOrEquip(item),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              equipped ? 'Equipado' : 'Equipar',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          )
                        else
                          FilledButton(
                            onPressed: () => _handleBuyOrEquip(item),
                            style: FilledButton.styleFrom(
                              backgroundColor: available >= item.cost
                                  ? accentBlue
                                  : AppColors.elevatedSurfaceOf(context),
                              foregroundColor: available >= item.cost
                                  ? Colors.white
                                  : AppColors.textSecondaryOf(context),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              'Comprar (${item.cost})',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }),

              const SizedBox(height: 16),
              // 4. Mapa de Recompensas por Nível + Molduras + Aurora Boreal
              Text(
                'Recompensas por Nível de Sintonia',
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              _RewardLevelCard(
                icon: Icons.favorite_rounded,
                title: 'Nível 1 • Faísca (0–49 pts)',
                description:
                    'Quarto Aconchegante Inicial na Casa 2D, Toque Fantasma Batida de Coração e primeiros móveis.',
                unlocked: true,
              ),
              _RewardLevelCard(
                icon: Icons.bolt_rounded,
                title: 'Nível 2 • Conexão (50–99 pts)',
                description:
                    'Expande para Quarto + Sala de Estar & Café, Molduras Luminosas de Avatar e SOS Saudade.',
                unlocked: level.level >= 2,
              ),
              _RewardLevelCard(
                icon: Icons.auto_awesome_rounded,
                title: 'Nível 3 • Cumplicidade (100–199 pts)',
                description:
                    'Casa Ampliada com Biblioteca, Selos especiais de Memórias & Cartinhas e Beijo Triplo.',
                unlocked: level.level >= 3,
              ),
              _RewardLevelCard(
                icon: Icons.nights_stay_rounded,
                title: 'Nível 4 • Sintonia Máxima (200+ pts)',
                description:
                    'Casa Completa dos Sonhos com Varanda/Jardim de Inverno e Tema Secreto Aurora Boreal.',
                unlocked: level.level >= 4,
              ),

              const SizedBox(height: 10),
              if (level.level >= 2) ...[
                Text(
                  'Moldura do Avatar',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final entry in const {
                      'gold': 'Dourada',
                      'neon': 'Neon',
                      'christmas': 'Natalina',
                      'none': 'Clássica',
                    }.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: themeCtrl.avatarFrameId == entry.key,
                        onSelected: (_) =>
                            themeCtrl.setAvatarFrameId(entry.key),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              if (level.level >= 4)
                FilledButton.icon(
                  onPressed: () => themeCtrl.setVisualTheme(
                    themeCtrl.isAurora
                        ? AppVisualTheme.dark
                        : AppVisualTheme.aurora,
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: Text(
                    themeCtrl.isAurora
                        ? 'Tema Aurora Boreal ativo'
                        : 'Ativar Tema Aurora Boreal',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _RewardLevelCard extends StatelessWidget {
  const _RewardLevelCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.unlocked,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: unlocked
              ? AppColors.accentBlueOf(context).withValues(alpha: 0.4)
              : AppColors.borderOf(context),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 20,
            color: unlocked
                ? AppColors.accentBlueOf(context)
                : AppColors.textSecondaryOf(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(
                      unlocked
                          ? Icons.check_circle_rounded
                          : Icons.lock_outline_rounded,
                      size: 15,
                      color: unlocked
                          ? AppColors.accentBlueOf(context)
                          : AppColors.textSecondaryOf(context),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
