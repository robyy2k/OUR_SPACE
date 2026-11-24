import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../data/models/wishlist_model.dart';

/// Cartão modular de Wishlist do Casal na Home (meia ou largura inteira).
class WishlistHomeCard extends StatelessWidget {
  const WishlistHomeCard({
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
        final wishes = exp.wishlistItems;
        final partnerWishesCount = wishes
            .where((w) => w.ownerUid != controller.activeViewer.uid)
            .length;

        return OurSpaceGlassCard(
          key: const ValueKey('home_card_wishlist'),
          padding: const EdgeInsets.all(14),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => WishlistScreen(controller: controller),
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
                      color: AppColors.softPinkOf(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.card_giftcard_rounded,
                      color: AppColors.primaryPink,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Wishlist',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                wishes.isEmpty
                    ? 'Nenhum desejo ainda'
                    : '${wishes.length} ${wishes.length == 1 ? 'desejo' : 'desejos'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                wishes.isEmpty
                    ? 'Presentes com reserva secreta'
                    : '$partnerWishesCount do seu par para explorar',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

enum _WishlistScopeFilter { all, mine, partner, shared }

/// Tela completa da Wishlist do Casal com Reserva Secreta.
///
/// SIGILO GARANTIDO NA INTERFACE:
/// - Exibe apenas: `Disponível`, `Reservado em segredo` ou `Minha reserva`.
/// - Nunca exibe nome, UID ou qualquer pista sobre quem reservou um desejo do dono.
class WishlistScreen extends StatefulWidget {
  const WishlistScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends State<WishlistScreen> {
  _WishlistScopeFilter _scopeFilter = _WishlistScopeFilter.all;
  WishlistCategory? _categoryFilter;

  @override
  Widget build(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    final viewerUid = widget.controller.activeViewer.uid;
    final partnerName = widget.controller.companionViewer.displayName;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Wishlist do Casal'),
        actions: [
          IconButton(
            key: const ValueKey('add_wishlist_item_btn'),
            tooltip: 'Novo desejo',
            onPressed: () => _showWishFormDialog(
              context: context,
              controller: widget.controller,
            ),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: exp,
        builder: (context, _) {
          final filtered = exp.wishlistItems.where((w) {
            if (_categoryFilter != null && w.category != _categoryFilter) {
              return false;
            }
            switch (_scopeFilter) {
              case _WishlistScopeFilter.all:
                return true;
              case _WishlistScopeFilter.mine:
                return w.ownerUid == viewerUid && !w.isSharedWish;
              case _WishlistScopeFilter.partner:
                return w.ownerUid != viewerUid && !w.isSharedWish;
              case _WishlistScopeFilter.shared:
                return w.isSharedWish;
            }
          }).toList(growable: false);

          return Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                child: Row(
                  children: [
                    _scopeChip('Todos', _WishlistScopeFilter.all),
                    const SizedBox(width: 8),
                    _scopeChip('Meus', _WishlistScopeFilter.mine),
                    const SizedBox(width: 8),
                    _scopeChip('De $partnerName', _WishlistScopeFilter.partner),
                    const SizedBox(width: 8),
                    _scopeChip('Do casal', _WishlistScopeFilter.shared),
                  ],
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('Todas categorias'),
                      selected: _categoryFilter == null,
                      onSelected: (_) =>
                          setState(() => _categoryFilter = null),
                    ),
                    const SizedBox(width: 6),
                    for (final cat in WishlistCategory.values) ...[
                      FilterChip(
                        label: Text(cat.label),
                        selected: _categoryFilter == cat,
                        onSelected: (_) => setState(
                          () => _categoryFilter =
                              _categoryFilter == cat ? null : cat,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: OurSpaceGlassCard(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.card_giftcard_rounded,
                                  size: 40,
                                  color: AppColors.primaryPink,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Nenhum desejo encontrado',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(context),
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Adicione desejos com link e preço estimado. Seu par poderá reservar em segredo sem estragar a surpresa.',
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
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (ctx, idx) => _buildWishCard(
                          ctx,
                          filtered[idx],
                          viewerUid,
                        ),
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primaryPink,
        foregroundColor: Colors.white,
        onPressed: () => _showWishFormDialog(
          context: context,
          controller: widget.controller,
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Novo desejo'),
      ),
    );
  }

  Widget _scopeChip(String label, _WishlistScopeFilter value) {
    return ChoiceChip(
      label: Text(label),
      selected: _scopeFilter == value,
      onSelected: (_) => setState(() => _scopeFilter = value),
    );
  }

  Widget _buildWishCard(
    BuildContext context,
    WishlistItemModel wish,
    String viewerUid,
  ) {
    final exp = widget.controller.coupleExperienceController;
    final isOwner = wish.ownerUid == viewerUid;
    final displayState = exp.reservationStateFor(
      wish: wish,
      viewerUid: viewerUid,
    );
    final canReserve = exp.canViewerReserveWish(
      wish: wish,
      viewerUid: viewerUid,
    );
    final canCancel = exp.canViewerCancelReservation(
      wish: wish,
      viewerUid: viewerUid,
    );

    final Color statusBg;
    final Color statusFg;
    final IconData statusIcon;
    switch (displayState) {
      case WishlistReservationDisplayState.available:
        statusBg = AppColors.softBlueOf(context);
        statusFg = AppColors.primaryBlue;
        statusIcon = Icons.check_circle_outline_rounded;
      case WishlistReservationDisplayState.reservedInSecret:
        statusBg = AppColors.softPinkOf(context);
        statusFg = AppColors.primaryPink;
        statusIcon = Icons.lock_rounded;
      case WishlistReservationDisplayState.myReservation:
        statusBg = AppColors.softBlueOf(context);
        statusFg = AppColors.primaryBlue;
        statusIcon = Icons.verified_rounded;
    }

    return OurSpaceGlassCard(
      key: ValueKey('wish_card_${wish.id}'),
      padding: const EdgeInsets.all(15),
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
                      wish.title,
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
                          wish.isSharedWish
                              ? 'Desejo do casal'
                              : (isOwner
                                  ? 'Meu desejo'
                                  : 'De ${wish.ownerName}'),
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '• ${wish.category.label}',
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 11.5,
                          ),
                        ),
                        Text(
                          '• Prioridade ${wish.priority.label}',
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
              if (isOwner) ...[
                IconButton(
                  tooltip: 'Editar desejo',
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: () => _showWishFormDialog(
                    context: context,
                    controller: widget.controller,
                    existing: wish,
                  ),
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
                IconButton(
                  tooltip: 'Excluir desejo',
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: () => exp.deleteWishlistItem(
                    wishId: wish.id,
                    actorUid: viewerUid,
                  ),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: AppColors.alertCoral,
                  ),
                ),
              ],
            ],
          ),
          if (wish.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              wish.description,
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12.5,
              ),
            ),
          ],
          if (wish.estimatedPrice != null || wish.externalLink.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                if (wish.estimatedPrice != null)
                  Text(
                    'Estimativa: R\$ ${wish.estimatedPrice!.toStringAsFixed(2).replaceAll('.', ',')}',
                    style: const TextStyle(
                      color: AppColors.primaryBlue,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (wish.externalLink.isNotEmpty)
                  Text(
                    wish.externalLink,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 11.5,
                      decoration: TextDecoration.underline,
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Container(
                key: ValueKey('wish_status_badge_${wish.id}'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 14, color: statusFg),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        displayState.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: statusFg,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (canReserve)
                FilledButton.icon(
                  key: ValueKey('reserve_wish_btn_${wish.id}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryPink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                  ),
                  onPressed: () async {
                    try {
                      await exp.reserveWishSecretly(
                        wishId: wish.id,
                        reserverUid: viewerUid,
                      );
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(e.toString())),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.lock_outline_rounded, size: 15),
                  label: const Text('Reservar em segredo'),
                ),
              if (canCancel)
                OutlinedButton.icon(
                  key: ValueKey('cancel_reserve_btn_${wish.id}'),
                  onPressed: () async {
                    try {
                      await exp.cancelSecretReservation(
                        wishId: wish.id,
                        actorUid: viewerUid,
                      );
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(e.toString())),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.close_rounded, size: 15),
                  label: const Text('Cancelar reserva'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _showWishFormDialog({
  required BuildContext context,
  required CoupleWorkspaceController controller,
  WishlistItemModel? existing,
}) async {
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final descCtrl = TextEditingController(text: existing?.description ?? '');
  final priceCtrl = TextEditingController(
    text: existing?.estimatedPrice?.toStringAsFixed(2) ?? '',
  );
  final linkCtrl = TextEditingController(text: existing?.externalLink ?? '');
  final imageCtrl = TextEditingController(text: existing?.imageUrl ?? '');
  WishlistCategory category = existing?.category ?? WishlistCategory.outros;
  WishlistPriority priority = existing?.priority ?? WishlistPriority.medium;
  bool isSharedWish = existing?.isSharedWish ?? false;

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(existing == null ? 'Novo desejo' : 'Editar desejo'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const ValueKey('wish_title_field'),
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Título do desejo',
                      hintText: 'Ex.: Fone Bluetooth',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Descrição (opcional)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<WishlistCategory>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Categoria'),
                    items: WishlistCategory.values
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
                  DropdownButtonFormField<WishlistPriority>(
                    initialValue: priority,
                    decoration: const InputDecoration(labelText: 'Prioridade'),
                    items: WishlistPriority.values
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(p.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => priority = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: priceCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Preço estimado R\$ (opcional)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: linkCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Link externo (opcional)',
                      hintText: 'https://...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: imageCtrl,
                    decoration: const InputDecoration(
                      labelText: 'URL da imagem (opcional)',
                      hintText: 'https://...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Desejo compartilhado do casal'),
                    value: isSharedWish,
                    onChanged: (v) => setDialogState(() => isSharedWish = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const ValueKey('save_wish_dialog_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryPink,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  if (titleCtrl.text.trim().isEmpty) return;
                  final parsedPrice = double.tryParse(
                    priceCtrl.text.trim().replaceAll(',', '.'),
                  );
                  await controller.coupleExperienceController.saveWishlistItem(
                    existingId: existing?.id,
                    title: titleCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    category: category,
                    priority: priority,
                    estimatedPrice: parsedPrice,
                    externalLink: linkCtrl.text.trim(),
                    imageUrl: imageCtrl.text.trim(),
                    isSharedWish: isSharedWish,
                    actorUid: controller.activeViewer.uid,
                    actorName: controller.activeViewer.displayName,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                child: const Text('Salvar'),
              ),
            ],
          );
        },
      );
    },
  );

  titleCtrl.dispose();
  descCtrl.dispose();
  priceCtrl.dispose();
  linkCtrl.dispose();
  imageCtrl.dispose();
}
