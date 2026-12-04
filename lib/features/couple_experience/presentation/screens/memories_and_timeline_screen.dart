import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/image_sync_codec.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../../our_ai/data/services/our_ai_attachment_native_channel.dart';
import '../../data/models/couple_memory_model.dart';
import '../../data/models/special_date_model.dart';
import '../../data/models/sync_level_model.dart';

/// Cartão modular de Memórias & Linha do Tempo na Home (redimensionável: inteira ou meia largura).
class MemoriesHomeCard extends StatelessWidget {
  const MemoriesHomeCard({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;
    return ListenableBuilder(
      listenable: exp,
      builder: (context, _) {
        final viewerUid = controller.activeViewer.uid;
        final memories = exp.visibleMemoriesFor(viewerUid);
        final favoritesCount = memories.where((m) => m.isFavorite).length;
        final latest = memories.isEmpty ? null : memories.first;

        return OurSpaceGlassCard(
          key: const ValueKey('home_card_memories'),
          padding: const EdgeInsets.all(14),
          useGradientBorder: latest != null,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    MemoriesAndTimelineScreen(controller: controller),
              ),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: AppColors.coupleGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.auto_stories_rounded,
                      color: Colors.white,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Memórias & Linha do Tempo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.textSecondaryOf(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (latest == null) ...[
                Text(
                  'Comecem o álbum do casal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Registrem momentos marcantes e acompanhem a linha do tempo juntos.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11.5,
                  ),
                ),
              ] else ...[
                Text(
                  latest.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${memories.length} ${memories.length == 1 ? 'memória' : 'memórias'} • $favoritesCount favorita(s)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.primaryPink,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Tela completa da Etapa 4 com 2 abas: Memórias do Casal e Linha do Tempo do Relacionamento.
class MemoriesAndTimelineScreen extends StatefulWidget {
  const MemoriesAndTimelineScreen({
    super.key,
    required this.controller,
    this.initialTabIndex = 0,
  });

  final CoupleWorkspaceController controller;
  final int initialTabIndex;

  @override
  State<MemoriesAndTimelineScreen> createState() =>
      _MemoriesAndTimelineScreenState();
}

class _MemoriesAndTimelineScreenState extends State<MemoriesAndTimelineScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  CoupleMemoryCategory? _selectedCategory;
  bool _onlyFavorites = false;
  bool _newestFirst = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Memórias'),
        actions: [
          IconButton(
            tooltip: _newestFirst
                ? 'Mais recentes primeiro'
                : 'Mais antigas primeiro',
            onPressed: () => setState(() => _newestFirst = !_newestFirst),
            icon: Icon(
              _newestFirst
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
              size: 20,
            ),
          ),
          IconButton(
            key: const ValueKey('add_memory_header_btn'),
            tooltip: 'Nova memória',
            onPressed: () => showMemoryFormDialog(
              context: context,
              controller: widget.controller,
            ),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primaryPink,
          labelColor: AppColors.textPrimaryOf(context),
          unselectedLabelColor: AppColors.textSecondaryOf(context),
          tabs: const [
            Tab(text: 'Memórias'),
            Tab(text: 'Linha do Tempo'),
          ],
        ),
      ),
      body: ListenableBuilder(
        listenable: exp,
        builder: (context, _) {
          return TabBarView(
            controller: _tabController,
            children: [
              _buildMemoriesTab(context),
              _buildTimelineTab(context),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('fab_new_memory'),
        backgroundColor: AppColors.primaryPink,
        foregroundColor: Colors.white,
        onPressed: () => showMemoryFormDialog(
          context: context,
          controller: widget.controller,
        ),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Nova memória'),
      ),
    );
  }

  Widget _buildMemoriesTab(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    final viewerUid = widget.controller.activeViewer.uid;
    final memories = exp.visibleMemoriesFor(
      viewerUid,
      category: _selectedCategory,
      onlyFavorites: _onlyFavorites,
      newestFirst: _newestFirst,
    );

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Row(
            children: [
              FilterChip(
                label: const Text('Favoritas'),
                selected: _onlyFavorites,
                onSelected: (v) => setState(() => _onlyFavorites = v),
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('Todas'),
                selected: _selectedCategory == null,
                onSelected: (_) => setState(() => _selectedCategory = null),
              ),
              const SizedBox(width: 6),
              for (final cat in CoupleMemoryCategory.values) ...[
                FilterChip(
                  label: Text(cat.label),
                  selected: _selectedCategory == cat,
                  onSelected: (_) => setState(
                    () => _selectedCategory =
                        _selectedCategory == cat ? null : cat,
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        Expanded(
          child: memories.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: OurSpaceGlassCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_stories_rounded,
                            size: 40,
                            color: AppColors.primaryPink,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Registrem a primeira memória',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Guardem legendas, datas, locais, reações e fotos locais para montar a história do casal.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                  itemCount: memories.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (ctx, idx) =>
                      _buildMemoryCard(ctx, memories[idx], viewerUid),
                ),
        ),
      ],
    );
  }

  Widget _buildMemoryCard(
    BuildContext context,
    CoupleMemoryModel memory,
    String viewerUid,
  ) {
    final exp = widget.controller.coupleExperienceController;
    final localPath = exp.localPhotoPathForMemory(
      memory: memory,
      viewerUid: viewerUid,
    );
    final civilDate = memory.eventCivilDate;

    return OurSpaceGlassCard(
      key: ValueKey('memory_card_${memory.id}'),
      padding: const EdgeInsets.all(15),
      onTap: () => _showMemoryDetailSheet(
        context: context,
        controller: widget.controller,
        memory: memory,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      memory.title,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Text(
                          memory.category.label,
                          style: const TextStyle(
                            color: AppColors.primaryPink,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (civilDate != null)
                          Text(
                            '• ${CivilDateUtils.formatBr(civilDate)}',
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 11.5,
                            ),
                          ),
                        if (findCoupleStampById(memory.stampId) case final stamp?)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.badgePinkOf(context),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${stamp.emoji} ${stamp.label}',
                              style: TextStyle(
                                color: AppColors.accentPinkOf(context),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (memory.location.isNotEmpty)
                          Text(
                            '• ${memory.location}',
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 11.5,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                key: ValueKey('fav_memory_btn_${memory.id}'),
                tooltip: memory.isFavorite
                    ? 'Remover dos favoritos'
                    : 'Favoritar memória',
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () async {
                  try {
                    await exp.toggleMemoryFavorite(
                      memoryId: memory.id,
                      actorUid: viewerUid,
                    );
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            e.toString().replaceFirst('Bad state: ', ''),
                          ),
                        ),
                      );
                    }
                  }
                },
                icon: Icon(
                  memory.isFavorite
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  color: memory.isFavorite
                      ? AppColors.warningAmber
                      : AppColors.textSecondaryOf(context),
                  size: 20,
                ),
              ),
            ],
          ),
          if (memory.hasSyncedPhoto || localPath != null) ...[
            const SizedBox(height: 10),
            MemoryPhotoView(
              memory: memory,
              localPath: localPath,
              height: 150,
            ),
          ] else if (memory.hasLocalPhoto) ...[
            const SizedBox(height: 8),
            _LegacyLocalPhotoNote(memory: memory),
          ],
          if (memory.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              memory.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12.5,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final emoji in const ['❤️', '🥹', '😂', '✨', '🎉'])
                InkWell(
                  borderRadius: BorderRadius.circular(99),
                  onTap: () async {
                    try {
                      await exp.setMemoryReaction(
                        memoryId: memory.id,
                        actorUid: viewerUid,
                        emoji: emoji,
                      );
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              e.toString().replaceFirst('Bad state: ', ''),
                            ),
                          ),
                        );
                      }
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: memory.reactions[viewerUid] == emoji
                          ? AppColors.softPinkOf(context)
                          : AppColors.backgroundOf(context),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: memory.reactions[viewerUid] == emoji
                            ? AppColors.primaryPink
                            : AppColors.borderOf(context),
                      ),
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 13)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Criada por ${memory.createdByName}',
            style: TextStyle(
              color: AppColors.textSecondaryOf(context),
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineTab(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    final viewerUid = widget.controller.activeViewer.uid;
    final entries = exp.buildTimelineFor(
      viewerUid,
      newestFirst: _newestFirst,
    );

    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: OurSpaceGlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.timeline_rounded,
                  size: 40,
                  color: AppColors.primaryBlue,
                ),
                const SizedBox(height: 10),
                Text(
                  'Sua Linha do Tempo começa aqui',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Configure a data de início, adicione datas especiais ou registre sua primeira memória.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Agrupa por Ano e Mês preservando ordem
    final groupedWidgets = <Widget>[];
    String? lastMonthKey;

    for (final entry in entries) {
      if (entry.yearMonthKey != lastMonthKey) {
        lastMonthKey = entry.yearMonthKey;
        groupedWidgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Text(
              entry.monthGroupLabel.toUpperCase(),
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
          ),
        );
      }
      groupedWidgets.add(_buildTimelineNode(context, entry));
      groupedWidgets.add(const SizedBox(height: 10));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      children: groupedWidgets,
    );
  }

  Widget _buildTimelineNode(
    BuildContext context,
    RelationshipTimelineEntry entry,
  ) {
    final Color nodeColor;
    final IconData nodeIcon;
    switch (entry.kind) {
      case TimelineEntryKind.relationshipStart:
        nodeColor = AppColors.primaryPink;
        nodeIcon = Icons.favorite_rounded;
      case TimelineEntryKind.specialDatePast:
        nodeColor = AppColors.primaryBlue;
        nodeIcon = Icons.cake_rounded;
      case TimelineEntryKind.specialDateUpcoming:
        nodeColor = AppColors.warningAmber;
        nodeIcon = Icons.event_available_rounded;
      case TimelineEntryKind.achievement:
        nodeColor = AppColors.successMint;
        nodeIcon = Icons.emoji_events_rounded;
      case TimelineEntryKind.memory:
        nodeColor = AppColors.primaryPink;
        nodeIcon = Icons.auto_stories_rounded;
    }

    final civil = CivilDateUtils.parseIso(entry.dateIso);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: nodeColor.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                  border: Border.all(color: nodeColor, width: 1.5),
                ),
                child: Icon(nodeIcon, size: 15, color: nodeColor),
              ),
              Expanded(
                child: Container(
                  width: 2,
                  color: AppColors.borderOf(context),
                ),
              ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OurSpaceGlassCard(
              padding: const EdgeInsets.all(13),
              onTap: () {
                if (entry.memory != null) {
                  _showMemoryDetailSheet(
                    context: context,
                    controller: widget.controller,
                    memory: entry.memory!,
                  );
                } else if (entry.specialDate != null) {
                  showMemoryFormDialog(
                    context: context,
                    controller: widget.controller,
                    fromSpecialDate: entry.specialDate,
                  );
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        entry.kind.label,
                        style: TextStyle(
                          color: nodeColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (civil != null)
                        Text(
                          '• ${CivilDateUtils.formatBr(civil)}',
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 11,
                          ),
                        ),
                      if (entry.isFuture)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.softBlueOf(context),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            'Futura',
                            style: TextStyle(
                              color: AppColors.primaryBlue,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    entry.title,
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (entry.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      entry.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if (entry.specialDate != null &&
                      entry.linkedMemoriesCount > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${entry.linkedMemoriesCount} memória(s) vinculada(s)',
                      style: const TextStyle(
                        color: AppColors.primaryPink,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _showMemoryDetailSheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
  required CoupleMemoryModel memory,
}) async {
  final exp = controller.coupleExperienceController;
  final viewerUid = controller.activeViewer.uid;
  final localPath = exp.localPhotoPathForMemory(
    memory: memory,
    viewerUid: viewerUid,
  );
  final civil = memory.eventCivilDate;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                memory.title,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(ctx),
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${memory.category.label}${civil != null ? ' • ${CivilDateUtils.formatBr(civil)}' : ''}${memory.location.isNotEmpty ? ' • ${memory.location}' : ''}',
                style: TextStyle(
                  color: AppColors.textSecondaryOf(ctx),
                  fontSize: 12.5,
                ),
              ),
              if (memory.hasSyncedPhoto || localPath != null) ...[
                const SizedBox(height: 12),
                MemoryPhotoView(
                  memory: memory,
                  localPath: localPath,
                  height: 220,
                ),
              ] else if (memory.hasLocalPhoto) ...[
                const SizedBox(height: 10),
                _LegacyLocalPhotoNote(memory: memory),
              ],
              if (memory.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  memory.description,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(ctx),
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                'Registrada por ${memory.createdByName}',
                style: TextStyle(
                  color: AppColors.textSecondaryOf(ctx),
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await showMemoryFormDialog(
                        context: context,
                        controller: controller,
                        existing: memory,
                      );
                    },
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('Editar'),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: ctx,
                        builder: (dCtx) => AlertDialog(
                          title: const Text('Excluir memória?'),
                          content: Text(
                            'Deseja excluir "${memory.title}" da história do casal?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(dCtx).pop(false),
                              child: const Text('Cancelar'),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.alertCoral,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => Navigator.of(dCtx).pop(true),
                              child: const Text('Excluir'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        try {
                          await exp.deleteMemory(
                            memoryId: memory.id,
                            actorUid: viewerUid,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text(
                                  e.toString().replaceFirst('Bad state: ', ''),
                                ),
                              ),
                            );
                          }
                        }
                      }
                    },
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.alertCoral,
                      size: 18,
                    ),
                    label: const Text(
                      'Excluir',
                      style: TextStyle(color: AppColors.alertCoral),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Modal para criar ou editar uma Memória do Casal (com suporte opcional a foto local
/// e vínculo direto a uma Data Especial da Etapa 2).
Future<void> showMemoryFormDialog({
  required BuildContext context,
  required CoupleWorkspaceController controller,
  CoupleMemoryModel? existing,
  SpecialDateModel? fromSpecialDate,
}) async {
  final titleCtrl = TextEditingController(
    text: existing?.title ?? fromSpecialDate?.title ?? '',
  );
  final descCtrl = TextEditingController(
    text: existing?.description ?? fromSpecialDate?.description ?? '',
  );
  final locationCtrl = TextEditingController(text: existing?.location ?? '');
  DateTime eventDate =
      existing?.eventCivilDate ?? fromSpecialDate?.civilDate ?? DateTime.now();
  CoupleMemoryCategory category = existing?.category ??
      (fromSpecialDate != null
          ? CoupleMemoryCategory.specialDates
          : CoupleMemoryCategory.dailyLife);
  bool isFavorite = existing?.isFavorite ?? false;
  VisibilityScope visibility =
      existing?.audit.visibility ?? VisibilityScope.shared;
  String? linkedSpecialDateId =
      existing?.linkedSpecialDateId ?? fromSpecialDate?.id;
  String? selectedStampId = existing?.stampId;

  MemoryLocalPhotoInfo? pickedLocalPhoto;
  bool compressingPhoto = false;
  bool photoCompressionFailed = false;
  bool clearExistingPhoto = false;
  bool isSaving = false;
  String? errorMessage;
  final nativeChannel = OurAiAttachmentNativeChannel();

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          final hasPhotoNow =
              pickedLocalPhoto != null ||
              (!clearExistingPhoto &&
                  ((existing?.hasLocalPhoto ?? false) ||
                      (existing?.hasSyncedPhoto ?? false)));

          return AlertDialog(
            title: Text(existing == null ? 'Nova memória' : 'Editar memória'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const ValueKey('memory_title_field'),
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Título',
                      hintText: 'Ex.: Nosso pôr do sol na praia',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Legenda ou descrição',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<CoupleMemoryCategory>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Categoria'),
                    items: CoupleMemoryCategory.values
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(c.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => category = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: locationCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Local (opcional)',
                      hintText: 'Ex.: Gramado, RS',
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.calendar_today_rounded,
                      color: AppColors.primaryBlue,
                    ),
                    title: Text(CivilDateUtils.formatBr(eventDate)),
                    subtitle: const Text('Data do acontecimento'),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: eventDate,
                        firstDate: DateTime(1950, 1, 1),
                        lastDate: DateTime(2100, 12, 31),
                      );
                      if (picked != null) {
                        setDialogState(() {
                          eventDate =
                              DateTime(picked.year, picked.month, picked.day);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        final picked = await nativeChannel.pickAttachmentFile(
                          source: OurAiAttachmentPickerSource.gallery,
                          storageSubdir: 'couple_memories',
                        );
                        if (picked != null) {
                          setDialogState(() => compressingPhoto = true);
                          String? compressedBase64;
                          try {
                            compressedBase64 =
                                (await ImageSyncCodec.compressFileForFirestore(
                              picked.filePath,
                              nativeChannel: nativeChannel,
                            ))
                                    .base64Data;
                          } catch (_) {
                            compressedBase64 = null;
                          }
                          setDialogState(() {
                            compressingPhoto = false;
                            clearExistingPhoto = false;
                            photoCompressionFailed = compressedBase64 == null;
                            pickedLocalPhoto = MemoryLocalPhotoInfo(
                              fileName: picked.fileName,
                              ownerUid: controller.activeViewer.uid,
                              sha256: picked.sha256,
                              localFilePath: picked.filePath,
                              photoBase64: compressedBase64,
                            );
                          });
                        }
                      } catch (_) {
                        setDialogState(() => compressingPhoto = false);
                        // Canal nativo indisponível em ambiente sem Android
                      }
                    },
                    icon: compressingPhoto
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.photo_library_outlined, size: 17),
                    label: Text(
                      compressingPhoto
                          ? 'Comprimindo foto...'
                          : (hasPhotoNow
                              ? 'Trocar foto'
                              : 'Anexar foto da galeria'),
                    ),
                  ),
                  if (hasPhotoNow) ...[
                    const SizedBox(height: 4),
                    Text(
                      photoCompressionFailed
                          ? 'Não foi possível comprimir esta foto; ela ficará só neste aparelho.'
                          : 'Foto comprimida pronta para sincronizar com seu par.',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(ctx),
                        fontSize: 11,
                      ),
                    ),
                    TextButton(
                      onPressed: () => setDialogState(() {
                        pickedLocalPhoto = null;
                        clearExistingPhoto = true;
                      }),
                      child: const Text('Remover foto'),
                    ),
                  ],
                  if (controller.coupleExperienceController.syncLevel.hasStamps) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Selo exclusivo (Nível 3+)',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(ctx),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: kCoupleStamps.map((stamp) {
                        final selected = selectedStampId == stamp.id;
                        return ChoiceChip(
                          label: Text(
                            '${stamp.emoji} ${stamp.label}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          selected: selected,
                          onSelected: (v) => setDialogState(() {
                            selectedStampId = v ? stamp.id : null;
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Marcar como favorita'),
                    value: isFavorite,
                    onChanged: (v) => setDialogState(() => isFavorite = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Compartilhar com meu par'),
                    value: visibility == VisibilityScope.shared,
                    onChanged: (v) => setDialogState(
                      () => visibility = v
                          ? VisibilityScope.shared
                          : VisibilityScope.privateScope,
                    ),
                  ),
                  if (errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      key: const ValueKey('memory_save_error_banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.alertCoral.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.alertCoral.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        errorMessage!,
                        style: const TextStyle(
                          color: AppColors.alertCoral,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const ValueKey('save_memory_dialog_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryPink,
                  foregroundColor: Colors.white,
                ),
                onPressed: isSaving
                    ? null
                    : () async {
                        if (titleCtrl.text.trim().isEmpty) {
                          setDialogState(() {
                            errorMessage = 'Informe um título para a memória.';
                          });
                          return;
                        }
                        setDialogState(() {
                          isSaving = true;
                          errorMessage = null;
                        });
                        try {
                          await controller.coupleExperienceController.saveMemory(
                            existingId: existing?.id,
                            title: titleCtrl.text.trim(),
                            description: descCtrl.text.trim(),
                            eventDate: eventDate,
                            category: category,
                            location: locationCtrl.text.trim(),
                            isFavorite: isFavorite,
                            linkedSpecialDateId: linkedSpecialDateId,
                            visibility: visibility,
                            localPhoto: pickedLocalPhoto,
                            clearLocalPhoto: clearExistingPhoto,
                            stampId: selectedStampId,
                            clearStamp: selectedStampId == null,
                            actorUid: controller.activeViewer.uid,
                            actorName: controller.activeViewer.displayName,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } catch (e) {
                          final msg =
                              e.toString().replaceFirst('Bad state: ', '');
                          if (ctx.mounted) {
                            setDialogState(() {
                              isSaving = false;
                              errorMessage = msg;
                            });
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(msg)),
                            );
                          }
                        }
                      },
                child: isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Salvar'),
              ),
            ],
          );
        },
      );
    },
  );

  titleCtrl.dispose();
  descCtrl.dispose();
  locationCtrl.dispose();
}

/// Foto da memória: prioriza a versão comprimida sincronizada via Firestore
/// (visível nos dois aparelhos) e cai para o arquivo local legado.
class MemoryPhotoView extends StatelessWidget {
  const MemoryPhotoView({
    super.key,
    required this.memory,
    this.localPath,
    this.height = 150,
  });

  final CoupleMemoryModel memory;
  final String? localPath;
  final double height;

  @override
  Widget build(BuildContext context) {
    final syncedBytes = ImageSyncCodec.decodePhotoCached(
      cacheKey: memory.id,
      photoBase64: memory.photoBase64,
    );
    final Widget image;
    if (syncedBytes != null) {
      image = Image.memory(
        syncedBytes,
        key: ValueKey('memory_synced_photo_${memory.id}'),
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _placeholder(context),
      );
    } else if (localPath != null) {
      image = Image.file(
        File(localPath!),
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(context),
      );
    } else {
      image = _placeholder(context);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: image,
    );
  }

  Widget _placeholder(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      color: AppColors.elevatedSurfaceOf(context),
      alignment: Alignment.center,
      child: Icon(
        Icons.broken_image_outlined,
        color: AppColors.textMutedOf(context),
      ),
    );
  }
}

/// Aviso neutro para memórias antigas cuja foto foi salva antes da sincronização.
class _LegacyLocalPhotoNote extends StatelessWidget {
  const _LegacyLocalPhotoNote({required this.memory});

  final CoupleMemoryModel memory;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.badgeBlueOf(context),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.photo_outlined,
            size: 15,
            color: AppColors.primaryBlue,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Foto antiga no aparelho de ${memory.createdByName}. Edite a memória e anexe novamente para sincronizar.',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
