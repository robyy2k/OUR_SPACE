import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/our_space_glass_card.dart';

/// Modal "Personalizar Início" para reordenar, mostrar/ocultar e restaurar os cartões da Home.
Future<void> showHomeCustomizeSheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
}) async {
  final exp = controller.coupleExperienceController;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.50,
        maxChildSize: 0.94,
        builder: (ctx, scrollController) {
          return ListenableBuilder(
            listenable: exp,
            builder: (ctx, _) {
              final userUid = controller.activeViewer.uid;
              final config = exp.homeLayoutFor(userUid);
              final items = config.allOrderedDefinitions;

              return SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 14, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Personalizar Início',
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(ctx),
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Reordene ou oculte cartões da sua Home modular',
                                  style: TextStyle(
                                    color: AppColors.textSecondaryOf(ctx),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            key: const ValueKey('home_customize_reset_btn'),
                            onPressed: () => exp.resetHomeLayoutToDefault(
                              userUid: userUid,
                            ),
                            icon: const Icon(Icons.restore_rounded, size: 17),
                            label: const Text('Padrão'),
                          ),
                        ],
                      ),
                    ),
                    Divider(color: AppColors.borderOf(ctx), height: 1),
                    Expanded(
                      child: ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (ctx, index) {
                          final def = items[index];
                          final visible = config.isVisible(def.id);
                          final currentWidth = config.widthFor(def.id);
                          final canMoveUp = index > 0;
                          final canMoveDown = index < items.length - 1;

                          return OurSpaceGlassCard(
                            key: ValueKey('customize_row_${def.id.id}'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: visible
                                        ? AppColors.softBlueOf(ctx)
                                        : AppColors.backgroundOf(ctx),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    def.icon,
                                    size: 18,
                                    color: visible
                                        ? AppColors.primaryBlue
                                        : AppColors.textSecondaryOf(ctx),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        def.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: visible
                                              ? AppColors.textPrimaryOf(ctx)
                                              : AppColors.textSecondaryOf(ctx),
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${currentWidth.label} • ${def.destinationLabel}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color:
                                              AppColors.textSecondaryOf(ctx),
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: ValueKey('toggle_width_${def.id.id}'),
                                  tooltip: 'Alternar largura (${currentWidth.label})',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => exp.toggleHomeCardWidth(
                                    userUid: userUid,
                                    cardId: def.id,
                                  ),
                                  icon: Icon(
                                    currentWidth.name == 'half'
                                        ? Icons.view_column_rounded
                                        : Icons.view_agenda_outlined,
                                    size: 18,
                                  ),
                                ),
                                IconButton(
                                  key: ValueKey('move_up_${def.id.id}'),
                                  tooltip: 'Subir',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: canMoveUp
                                      ? () => exp.moveHomeCardUp(
                                            userUid: userUid,
                                            cardId: def.id,
                                          )
                                      : null,
                                  icon: const Icon(
                                    Icons.arrow_upward_rounded,
                                    size: 18,
                                  ),
                                ),
                                IconButton(
                                  key: ValueKey('move_down_${def.id.id}'),
                                  tooltip: 'Descer',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: canMoveDown
                                      ? () => exp.moveHomeCardDown(
                                            userUid: userUid,
                                            cardId: def.id,
                                          )
                                      : null,
                                  icon: const Icon(
                                    Icons.arrow_downward_rounded,
                                    size: 18,
                                  ),
                                ),
                                Switch(
                                  key: ValueKey('toggle_vis_${def.id.id}'),
                                  value: visible,
                                  activeThumbColor: AppColors.primaryBlue,
                                  onChanged: (_) => exp.toggleHomeCardVisibility(
                                    userUid: userUid,
                                    cardId: def.id,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
    },
  );
}
