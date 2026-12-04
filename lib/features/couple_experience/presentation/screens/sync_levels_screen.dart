import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme_controller.dart';
import '../../data/models/couple_tree_model.dart';
import '../../data/models/sync_level_model.dart';
import '../widgets/couple_tree_canvas.dart';

/// Menu completo de Níveis de Sintonia, Árvore Evolutiva do Casal e Loja Progressiva.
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
  TreeStoreCategory _selectedCategory = TreeStoreCategory.christmas;

  String get _coupleInitials {
    final a = widget.controller.bluePartnerProfile.initials;
    final b = widget.controller.pinkPartnerProfile.initials;
    final left = a.isNotEmpty ? a[0] : 'A';
    final right = b.isNotEmpty ? b[0] : 'B';
    return '$left ❤️ $right';
  }

  Future<void> _handleItemTap(CoupleTreeItem item) async {
    final exp = widget.controller.coupleExperienceController;
    final level = exp.syncLevel;
    final tree = exp.treeCustomization;
    final actorUid = widget.controller.activeViewer.uid;

    if (level.level < item.minLevel) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${item.emoji} ${item.name} desbloqueia no Nível ${item.minLevel}.',
          ),
        ),
      );
      return;
    }

    if (tree.isUnlocked(item.id)) {
      await exp.toggleEquipTreeItem(item, actorUid: actorUid);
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${item.emoji} ${item.name} comprado e equipado!'),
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

          final categoryItems = kCoupleTreeCatalog
              .where((i) => i.category == _selectedCategory)
              .toList();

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
                        Text(level.emoji, style: const TextStyle(fontSize: 26)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Nível ${level.level} — ${level.title}',
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 15.5,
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
                                '🪙 $available pts',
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

              // 2. Palco Interativo da Árvore Evolutiva
              CoupleTreeCanvas(
                level: level.level,
                equippedItemIds: tree.equippedItemIds,
                coupleInitials: _coupleInitials,
              ),
              const SizedBox(height: 14),

              // 3. Loja & Estúdio de Personalização da Árvore
              Text(
                'Loja & Estúdio da Árvore',
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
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
              ...categoryItems.map((item) {
                final lockedByLevel = level.level < item.minLevel;
                final unlocked = tree.isUnlocked(item.id);
                final equipped = tree.isEquipped(item.id);
                final canAfford = available >= item.cost;

                return Container(
                  key: ValueKey('tree_item_${item.id}'),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: equipped
                          ? accentBlue
                          : AppColors.borderOf(context),
                      width: equipped ? 1.4 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(item.emoji, style: const TextStyle(fontSize: 24)),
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
                                  ? '🔒 Desbloqueia no Nível ${item.minLevel}'
                                  : (unlocked
                                      ? (equipped
                                          ? '✅ Equipado na árvore'
                                          : '✅ Comprado • Toque para equipar')
                                      : '🪙 Nível ${item.minLevel}+ • ${item.cost} pts'),
                              style: TextStyle(
                                color: lockedByLevel
                                    ? AppColors.textSecondaryOf(context)
                                    : (equipped
                                        ? accentBlue
                                        : AppColors.textSecondaryOf(context)),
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
                            'Nível ${item.minLevel}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          avatar: const Icon(Icons.lock_outline_rounded, size: 14),
                        )
                      else if (unlocked)
                        FilledButton.tonal(
                          onPressed: () => _handleItemTap(item),
                          child: Text(equipped ? 'Equipado' : 'Equipar'),
                        )
                      else
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                canAfford ? accentPink : AppColors.elevatedSurfaceOf(context),
                            foregroundColor: canAfford
                                ? Colors.white
                                : AppColors.textSecondaryOf(context),
                          ),
                          onPressed: () => _handleItemTap(item),
                          child: Text('Comprar (${item.cost})'),
                        ),
                    ],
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
                emoji: '🌱',
                title: 'Nível 1 — Faísca (0–49 pts)',
                description:
                    'Broto jovem na Árvore do Casal, Toque Fantasma Batida de Coração e primeiros enfeites/itens natalinos.',
                unlocked: level.level >= 1,
              ),
              _RewardLevelCard(
                emoji: '✨',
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
                emoji: '🏅',
                title: 'Nível 3 — Cumplicidade (100–199 pts)',
                description:
                    'Árvore frondosa com partículas, Selos exclusivos nas Memórias e Cartinhas + luzes natalinas animadas.',
                unlocked: level.hasStamps,
              ),
              _RewardLevelCard(
                emoji: '🌌',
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
}

class _RewardLevelCard extends StatelessWidget {
  const _RewardLevelCard({
    required this.emoji,
    required this.title,
    required this.description,
    required this.unlocked,
  });

  final String emoji;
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
          Text(emoji, style: const TextStyle(fontSize: 18)),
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
