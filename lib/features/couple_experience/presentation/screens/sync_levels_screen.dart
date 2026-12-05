import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme_controller.dart';
import '../../../../core/widgets/couple_avatar_widget.dart';
import '../../data/models/couple_tree_model.dart';
import '../../data/models/sync_level_model.dart';
import '../widgets/couple_tree_3d_stage.dart';
import '../widgets/couple_tree_canvas.dart';

/// Menu completo de Níveis de Sintonia, Árvore Ilustrada 2.0 (6 camadas vetoriais)
/// e Loja Progressiva com 54 personalizações + prévia ao vivo.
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
  TreeStoreCategory _selectedCategory = TreeStoreCategory.species;
  bool _christmasOnly = false;
  String? _previewItemId;
  CoupleTreeItem? _placingItem;
  String? _selectedPlacedInstanceId;
  String? _selectedPlacedItemId;

  String get _coupleInitials {
    final a = widget.controller.bluePartnerProfile.initials;
    final b = widget.controller.pinkPartnerProfile.initials;
    final left = a.isNotEmpty ? a[0] : 'A';
    final right = b.isNotEmpty ? b[0] : 'B';
    return '$left & $right';
  }

  List<String> _effectiveEquippedWithPreview(List<String> base) {
    final pid = _previewItemId;
    if (pid == null) return base;
    final previewItem = findTreeItemById(pid);
    if (previewItem == null) return base;
    final next = List<String>.from(base);
    if (previewItem.slot.singleSelect) {
      next.removeWhere((id) => findTreeItemById(id)?.slot == previewItem.slot);
    }
    if (!next.contains(previewItem.id)) {
      next.add(previewItem.id);
    }
    return next;
  }

  Future<void> _handleBuyOrEquip(CoupleTreeItem item) async {
    final exp = widget.controller.coupleExperienceController;
    final level = exp.syncLevel;
    final tree = exp.treeCustomization;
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

    if (tree.isUnlocked(item.id)) {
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
      setState(() => _previewItemId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${item.name} comprado e equipado na árvore!'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        title: const Text('Níveis & Árvore do Casal'),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          widget.controller.coupleExperienceController,
          AppThemeController.instance,
        ]),
        builder: (context, _) {
          final exp = widget.controller.coupleExperienceController;
          final level = exp.syncLevel;
          final tree = exp.treeCustomization;
          final available = exp.availableSyncPoints;
          final themeCtrl = AppThemeController.instance;
          final accentBlue = AppColors.accentBlueOf(context);
          final accentPink = AppColors.accentPinkOf(context);

          final previewItem =
              _previewItemId != null ? findTreeItemById(_previewItemId!) : null;
          final stageEquipped =
              _effectiveEquippedWithPreview(tree.equippedItemIds);

          final categoryItems = kCoupleTreeCatalog.where((i) {
            if (_christmasOnly && !i.isChristmasItem) return false;
            return _christmasOnly ? true : i.category == _selectedCategory;
          }).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              // 1. Nível Atual + Carteira de Pontos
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
                          width: 44,
                          height: 28,
                          child: Stack(
                            children: [
                              Positioned(
                                left: 0,
                                child: CoupleAvatarWidget(
                                  cacheKey:
                                      'tree_${widget.controller.bluePartnerProfile.uid}',
                                  initials: widget
                                      .controller
                                      .bluePartnerProfile
                                      .initials,
                                  avatarBase64: widget
                                      .controller
                                      .bluePartnerProfile
                                      .avatarBase64,
                                  radius: 13,
                                  isBlueTheme: true,
                                  showLuminousFrame: level.hasAvatarFrames,
                                  fontSize: 9.5,
                                ),
                              ),
                              Positioned(
                                left: 18,
                                child: CoupleAvatarWidget(
                                  cacheKey:
                                      'tree_${widget.controller.pinkPartnerProfile.uid}',
                                  initials: widget
                                      .controller
                                      .pinkPartnerProfile
                                      .initials,
                                  avatarBase64: widget
                                      .controller
                                      .pinkPartnerProfile
                                      .avatarBase64,
                                  radius: 13,
                                  isBlueTheme: false,
                                  showLuminousFrame: level.hasAvatarFrames,
                                  fontSize: 9.5,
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
                                'Nível ${level.level} — ${level.title}',
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${level.syncPoints} pts acumulados (nunca regride)',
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

              // 2. Palco Interativo 3D da Árvore do Casal (Blender GLB + Raycaster)
              CoupleTree3DStage(
                level: level.level,
                equippedItemIds: stageEquipped,
                selectedTreeModel: previewItem != null &&
                        previewItem.slot == TreeItemSlot.species
                    ? previewItem.id
                    : tree.selectedTreeModel,
                placedOrnaments: tree.placedOrnaments,
                coupleInitials: _coupleInitials,
                activePlacingItem: _placingItem,
                onCancelPlacing: () => setState(() => _placingItem = null),
                onOrnamentPlaced: (orn) async {
                  final actorUid = widget.controller.activeViewer.uid;
                  await exp.placeOrMoveTreeOrnament(orn, actorUid: actorUid);
                  if (mounted) {
                    setState(() {
                      _placingItem = null;
                      _selectedPlacedInstanceId = orn.instanceId;
                      _selectedPlacedItemId = orn.itemId;
                    });
                  }
                },
                onOrnamentSelected: (instanceId, itemId) {
                  setState(() {
                    _selectedPlacedInstanceId = instanceId;
                    _selectedPlacedItemId = itemId;
                  });
                },
              ),

              if (_selectedPlacedInstanceId != null) ...[
                const SizedBox(height: 8),
                Container(
                  key: const ValueKey('placed_ornament_action_bar'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.badgeBlueOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: accentBlue.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          findTreeItemById(_selectedPlacedItemId ?? '')?.name ??
                              'Enfeite selecionado',
                          style: TextStyle(
                            color: AppColors.textPrimaryOf(context),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          final item =
                              findTreeItemById(_selectedPlacedItemId ?? '');
                          if (item != null) {
                            setState(() => _placingItem = item);
                          }
                        },
                        child: const Text('Mover'),
                      ),
                      TextButton(
                        onPressed: () async {
                          final actorUid = widget.controller.activeViewer.uid;
                          await exp.removePlacedTreeOrnament(
                            _selectedPlacedInstanceId!,
                            actorUid: actorUid,
                          );
                          if (mounted) {
                            setState(() {
                              _selectedPlacedInstanceId = null;
                              _selectedPlacedItemId = null;
                            });
                          }
                        },
                        child: const Text('Guardar'),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 10),
              // Bandeja de Enfeites Comprados (Arrastar e Soltar na Árvore 3D)
              _buildPurchasedOrnamentTray(
                context,
                exp: exp,
                tree: tree,
                accentBlue: accentBlue,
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
                        onPressed: () => setState(() => _previewItemId = null),
                        child: const Text('Limpar'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // 3. Loja & Estúdio de Personalização da Árvore (54 itens vetoriais)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Loja & Estúdio (${kCoupleTreeCatalog.length} itens)',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilterChip(
                    key: const ValueKey('tree_filter_christmas'),
                    label: const Text('Natal'),
                    selected: _christmasOnly,
                    onSelected: (v) => setState(() => _christmasOnly = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (!_christmasOnly) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: TreeStoreCategory.values.map((cat) {
                      final selected = _selectedCategory == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          key: ValueKey('tree_tab_${cat.name}'),
                          label: Text(cat.label),
                          selected: selected,
                          onSelected: (_) =>
                              setState(() => _selectedCategory = cat),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              ...categoryItems.map((item) {
                final lockedByLevel = level.level < item.minLevel;
                final unlocked = tree.isUnlocked(item.id);
                final equipped = tree.isEquipped(item.id);
                final isPreviewing = _previewItemId == item.id;
                final canAfford = available >= item.cost;

                return InkWell(
                  key: ValueKey('tree_item_${item.id}'),
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() {
                    _previewItemId = isPreviewing ? null : item.id;
                  }),
                  child: Container(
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
                        width: (isPreviewing || equipped) ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        CoupleTreeItemThumbnail(item: item, size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                lockedByLevel
                                    ? 'Desbloqueia no Nível ${item.minLevel} (toque p/ prévia)'
                                    : (unlocked
                                        ? (equipped
                                            ? 'Equipado na árvore'
                                            : 'Comprado • Toque p/ prévia ou equipar')
                                        : 'Nível ${item.minLevel}+ • ${item.cost} pts (toque p/ prévia)'),
                                style: TextStyle(
                                  color: equipped
                                      ? accentBlue
                                      : AppColors.textSecondaryOf(context),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (lockedByLevel)
                          Chip(
                            label: Text(
                              'Nv. ${item.minLevel}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            avatar: const Icon(Icons.lock_outline_rounded, size: 14),
                          )
                        else if (unlocked)
                          FilledButton.tonal(
                            onPressed: () => _handleBuyOrEquip(item),
                            child: Text(equipped ? 'Equipado' : 'Equipar'),
                          )
                        else
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: canAfford
                                  ? accentPink
                                  : AppColors.elevatedSurfaceOf(context),
                              foregroundColor: canAfford
                                  ? Colors.white
                                  : AppColors.textSecondaryOf(context),
                            ),
                            onPressed: () => _handleBuyOrEquip(item),
                            child: Text('Comprar (${item.cost})'),
                          ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 16),

              // 4. Trilha de Recompensas dos Níveis
              Text(
                'Trilha de Recompensas dos Níveis',
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              _RewardLevelCard(
                icon: Icons.eco_rounded,
                title: 'Nível 1 — Faísca (0–49 pts)',
                description:
                    'Broto jovem na Árvore do Casal, Toque Fantasma Batida de Coração e primeiros enfeites/itens natalinos.',
                unlocked: level.level >= 1,
              ),
              _RewardLevelCard(
                icon: Icons.auto_awesome_rounded,
                title: 'Nível 2 — Conexão (50–99 pts)',
                description:
                    'Árvore média animada, Molduras luminosas no Avatar e Toques Fantasma SOS Saudade & Beijo Triplo.',
                unlocked: level.hasAvatarFrames,
              ),
              if (level.hasAvatarFrames) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: kAvatarFrameOptions.map((frame) {
                      return ChoiceChip(
                        label: Text(
                          frame.label,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        selected: themeCtrl.avatarFrameId == frame.id,
                        onSelected: (_) => themeCtrl.setAvatarFrameId(frame.id),
                      );
                    }).toList(),
                  ),
                ),
              ],
              _RewardLevelCard(
                icon: Icons.workspace_premium_rounded,
                title: 'Nível 3 — Cumplicidade (100–199 pts)',
                description:
                    'Árvore frondosa com partículas, Selos exclusivos nas Memórias e Cartinhas + luzes natalinas animadas.',
                unlocked: level.hasStamps,
              ),
              _RewardLevelCard(
                icon: Icons.nights_stay_rounded,
                title: 'Nível 4 — Sintonia Máxima (200+ pts)',
                description:
                    'Árvore majestosa luminosa, itens lendários e Tema Visual Secreto Aurora Boreal.',
                unlocked: level.hasAuroraTheme,
              ),
              if (level.hasAuroraTheme)
                OutlinedButton.icon(
                  onPressed: () => themeCtrl.setVisualTheme(
                    AppVisualTheme.aurora,
                    markPromptSeen: true,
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

  Widget _buildPurchasedOrnamentTray(
    BuildContext context, {
    required dynamic exp,
    required CoupleTreeCustomizationModel tree,
    required Color accentBlue,
  }) {
    final trayItems = tree.unlockedItemIds
        .map(findTreeItemById)
        .whereType<CoupleTreeItem>()
        .where(
          (i) =>
              i.id != 'top_none' &&
              i.id != 'ornament_none' &&
              (i.slot == TreeItemSlot.top ||
                  i.slot == TreeItemSlot.ornament ||
                  i.slot == TreeItemSlot.companion),
        )
        .toList();

    return Container(
      key: const ValueKey('purchased_ornaments_tray'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.drag_indicator_rounded, size: 17, color: accentBlue),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Bandeja de Enfeites (${trayItems.length})',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('auto_decorate_button'),
                onPressed: trayItems.isEmpty
                    ? null
                    : () async {
                        await exp.autoDecoratePlacedOrnaments(
                          actorUid: widget.controller.activeViewer.uid,
                        );
                      },
                icon: const Icon(Icons.auto_fix_high_rounded, size: 15),
                label: const Text('Auto-Decorar'),
              ),
            ],
          ),
          if (trayItems.isEmpty)
            Text(
              'Compre enfeites, luzes ou itens natalinos na loja abaixo para arrastar e pendurar nos galhos!',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 11.5,
              ),
            )
          else ...[
            Text(
              'Arraste um item para a árvore 3D ou toque nele e depois no galho.',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 74,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: trayItems.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (ctx, idx) {
                  final item = trayItems[idx];
                  final isPlacing = _placingItem?.id == item.id;
                  final chip = Container(
                    width: 88,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isPlacing
                          ? AppColors.badgeBlueOf(context)
                          : AppColors.elevatedSurfaceOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isPlacing
                            ? accentBlue
                            : AppColors.borderOf(context),
                        width: isPlacing ? 1.5 : 1.0,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CoupleTreeItemThumbnail(item: item, size: 34),
                        const SizedBox(height: 4),
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textPrimaryOf(context),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  );

                  return Draggable<CoupleTreeItem>(
                    data: item,
                    feedback: Material(
                      color: Colors.transparent,
                      child: Opacity(
                        opacity: 0.88,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceOf(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: accentBlue, width: 1.5),
                          ),
                          child: CoupleTreeItemThumbnail(item: item, size: 42),
                        ),
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        setState(() {
                          _placingItem = isPlacing ? null : item;
                        });
                      },
                      child: chip,
                    ),
                  );
                },
              ),
            ),
          ],
        ],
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
              ? AppColors.accentBlueOf(context).withValues(alpha: 0.45)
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
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(
                      unlocked
                          ? Icons.lock_open_rounded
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
