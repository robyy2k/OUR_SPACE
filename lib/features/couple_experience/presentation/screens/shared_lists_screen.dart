import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../data/models/shared_list_model.dart';
import 'couple_tasks_screen.dart';

/// Cartão modular de Listas Compartilhadas na Home (meia ou largura inteira).
class SharedListsHomeCard extends StatelessWidget {
  const SharedListsHomeCard({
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
        final lists = exp.sharedLists;
        final totalPendingListItems =
            lists.fold<int>(0, (sum, list) => sum + list.pendingCount);
        final pendingTasks = exp.pendingCoupleTasksCount;
        final totalPending = totalPendingListItems + pendingTasks;

        return OurSpaceGlassCard(
          key: const ValueKey('home_card_shared_lists'),
          padding: const EdgeInsets.all(14),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SharedListsScreen(controller: controller),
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
                      color: AppColors.softBlueOf(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.checklist_rounded,
                      color: AppColors.primaryBlue,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tarefas & Listas',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('home_open_couple_tasks_btn'),
                    tooltip: 'Tarefas do Casal',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              CoupleTasksScreen(controller: controller),
                        ),
                      );
                    },
                    icon: const Icon(
                      Icons.task_alt_rounded,
                      color: AppColors.primaryPink,
                      size: 18,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                (lists.isEmpty && exp.coupleTasks.isEmpty)
                    ? 'Nenhuma lista ou tarefa'
                    : '$pendingTasks ${pendingTasks == 1 ? 'tarefa' : 'tarefas'} • ${lists.length} ${lists.length == 1 ? 'lista' : 'listas'}',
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
                (lists.isEmpty && exp.coupleTasks.isEmpty)
                    ? 'To-Do com responsável, mercado e casa'
                    : totalPending == 0
                        ? 'Tudo concluído!'
                        : '$totalPending ${totalPending == 1 ? 'pendência ativa' : 'pendências ativas'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: totalPending > 0
                      ? AppColors.primaryBlue
                      : AppColors.textSecondaryOf(context),
                  fontSize: 11.5,
                  fontWeight:
                      totalPending > 0 ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Tela principal de Listas Compartilhadas do casal.
class SharedListsScreen extends StatelessWidget {
  const SharedListsScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Listas Compartilhadas'),
        actions: [
          IconButton(
            key: const ValueKey('open_couple_tasks_from_lists_btn'),
            tooltip: 'Tarefas do Casal',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CoupleTasksScreen(controller: controller),
                ),
              );
            },
            icon: const Icon(Icons.task_alt_rounded),
          ),
          IconButton(
            key: const ValueKey('create_shared_list_btn'),
            tooltip: 'Nova lista',
            onPressed: () => _showListFormDialog(
              context: context,
              controller: controller,
            ),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: exp,
        builder: (context, _) {
          final lists = exp.sharedLists;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: OurSpaceGlassCard(
                  key: const ValueKey('couple_tasks_banner_card'),
                  padding: const EdgeInsets.all(14),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            CoupleTasksScreen(controller: controller),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          gradient: AppColors.coupleGradient,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          Icons.task_alt_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tarefas do Casal (Quem faz e até quando)',
                              style: TextStyle(
                                color: AppColors.textPrimaryOf(context),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              exp.coupleTasks.isEmpty
                                  ? 'Toque para cadastrar tarefas com responsável e prazo'
                                  : '${exp.pendingCoupleTasksCount} pendente(s) • ${exp.completedCoupleTasksCount} concluída(s)',
                              style: TextStyle(
                                color: AppColors.textSecondaryOf(context),
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondaryOf(context),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: lists.isEmpty
                    ? _buildEmptyState(context)
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: lists.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (ctx, index) {
                          final list = lists[index];
                          return OurSpaceGlassCard(
                key: ValueKey('shared_list_card_${list.id}'),
                padding: const EdgeInsets.all(15),
                onTap: () {
                  Navigator.of(ctx).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SharedListDetailScreen(
                        controller: controller,
                        listId: list.id,
                      ),
                    ),
                  );
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.softBlueOf(ctx),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            _categoryIcon(list.category),
                            color: AppColors.primaryBlue,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                list.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(ctx),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                list.category.label,
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(ctx),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Editar lista',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _showListFormDialog(
                            context: ctx,
                            controller: controller,
                            existing: list,
                          ),
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: AppColors.textSecondaryOf(ctx),
                          ),
                        ),
                        IconButton(
                          key: ValueKey('delete_list_btn_${list.id}'),
                          tooltip: 'Excluir lista',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _confirmDeleteList(
                            context: ctx,
                            controller: controller,
                            list: list,
                          ),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: AppColors.alertCoral,
                          ),
                        ),
                      ],
                    ),
                    if (list.description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        list.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(ctx),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: list.progress,
                        minHeight: 7,
                        backgroundColor: AppColors.softBlueOf(ctx),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.primaryBlue,
                        ),
                      ),
                    ),
                      const SizedBox(height: 6),
                      Text(
                        '${list.completedCount}/${list.totalCount} concluído(s) • ${list.pendingCount} pendente(s)',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(ctx),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primaryBlue,
        foregroundColor: Colors.white,
        onPressed: () => _showListFormDialog(
          context: context,
          controller: controller,
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nova lista'),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        OurSpaceGlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Icon(
                Icons.checklist_rounded,
                size: 42,
                color: AppColors.primaryBlue,
              ),
              const SizedBox(height: 10),
              Text(
                'Organizem tudo juntos',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Criem listas sincronizadas em tempo real para mercado, casa, viagens ou tarefas.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final cat in const [
                    SharedListCategory.mercado,
                    SharedListCategory.compras,
                    SharedListCategory.casa,
                    SharedListCategory.viagens,
                    SharedListCategory.tarefas,
                  ])
                    ActionChip(
                      label: Text(cat.label),
                      onPressed: () => _showListFormDialog(
                        context: context,
                        controller: controller,
                        initialCategory: cat,
                        initialTitle: cat.label,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _ListItemFilter { all, pending, completed }

/// Tela de detalhes e itens de uma Lista Compartilhada.
class SharedListDetailScreen extends StatefulWidget {
  const SharedListDetailScreen({
    super.key,
    required this.controller,
    required this.listId,
  });

  final CoupleWorkspaceController controller;
  final String listId;

  @override
  State<SharedListDetailScreen> createState() => _SharedListDetailScreenState();
}

class _SharedListDetailScreenState extends State<SharedListDetailScreen> {
  _ListItemFilter _filter = _ListItemFilter.all;

  @override
  Widget build(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;

    return ListenableBuilder(
      listenable: exp,
      builder: (context, _) {
        final list = exp.findSharedListById(widget.listId);
        if (list == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Lista')),
            body: const Center(child: Text('Lista não encontrada.')),
          );
        }

        final filteredItems = list.items.where((item) {
          switch (_filter) {
            case _ListItemFilter.all:
              return true;
            case _ListItemFilter.pending:
              return !item.isCompleted;
            case _ListItemFilter.completed:
              return item.isCompleted;
          }
        }).toList(growable: false);

        return Scaffold(
          appBar: AppBar(
            title: Text(list.title),
            actions: [
              IconButton(
                tooltip: 'Editar lista',
                onPressed: () => _showListFormDialog(
                  context: context,
                  controller: widget.controller,
                  existing: list,
                ),
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: OurSpaceGlassCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (list.description.isNotEmpty) ...[
                        Text(
                          list.description,
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: list.progress,
                          minHeight: 8,
                          backgroundColor: AppColors.softBlueOf(context),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.primaryBlue,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            label: Text('Todos (${list.totalCount})'),
                            selected: _filter == _ListItemFilter.all,
                            onSelected: (_) =>
                                setState(() => _filter = _ListItemFilter.all),
                          ),
                          ChoiceChip(
                            label: Text('Pendentes (${list.pendingCount})'),
                            selected: _filter == _ListItemFilter.pending,
                            onSelected: (_) => setState(
                                () => _filter = _ListItemFilter.pending),
                          ),
                          ChoiceChip(
                            label: Text('Concluídos (${list.completedCount})'),
                            selected: _filter == _ListItemFilter.completed,
                            onSelected: (_) => setState(
                                () => _filter = _ListItemFilter.completed),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: filteredItems.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _filter == _ListItemFilter.completed
                                ? 'Nenhum item concluído ainda.'
                                : _filter == _ListItemFilter.pending
                                    ? 'Tudo concluído por aqui!'
                                    : 'Adicione o primeiro item desta lista.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                        itemCount: filteredItems.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (ctx, idx) {
                          final item = filteredItems[idx];
                          return OurSpaceGlassCard(
                            key: ValueKey('shared_item_${item.id}'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: item.isCompleted,
                                  activeColor: AppColors.primaryBlue,
                                  onChanged: (_) => exp.toggleSharedListItem(
                                    listId: list.id,
                                    itemId: item.id,
                                    actorUid:
                                        widget.controller.activeViewer.uid,
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.quantity.isNotEmpty
                                            ? '${item.title} (${item.quantity})'
                                            : item.title,
                                        style: TextStyle(
                                          color: item.isCompleted
                                              ? AppColors.textSecondaryOf(ctx)
                                              : AppColors.textPrimaryOf(ctx),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          decoration: item.isCompleted
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                      if (item.notes.isNotEmpty)
                                        Text(
                                          item.notes,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color:
                                                AppColors.textSecondaryOf(ctx),
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      Text(
                                        'Adicionado por ${item.addedByName}',
                                        style: TextStyle(
                                          color: AppColors.textSecondaryOf(ctx),
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Editar item',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _showItemFormDialog(
                                    context: ctx,
                                    controller: widget.controller,
                                    listId: list.id,
                                    existing: item,
                                  ),
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 17,
                                    color: AppColors.textSecondaryOf(ctx),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Remover item',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => exp.deleteSharedListItem(
                                    listId: list.id,
                                    itemId: item.id,
                                    actorUid:
                                        widget.controller.activeViewer.uid,
                                  ),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: AppColors.alertCoral,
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
          floatingActionButton: FloatingActionButton.extended(
            key: const ValueKey('add_shared_list_item_btn'),
            backgroundColor: AppColors.primaryBlue,
            foregroundColor: Colors.white,
            onPressed: () => _showItemFormDialog(
              context: context,
              controller: widget.controller,
              listId: list.id,
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Adicionar item'),
          ),
        );
      },
    );
  }
}

IconData _categoryIcon(SharedListCategory cat) {
  switch (cat) {
    case SharedListCategory.compras:
      return Icons.shopping_bag_rounded;
    case SharedListCategory.mercado:
      return Icons.shopping_cart_rounded;
    case SharedListCategory.casa:
      return Icons.home_rounded;
    case SharedListCategory.viagens:
      return Icons.flight_takeoff_rounded;
    case SharedListCategory.tarefas:
      return Icons.task_alt_rounded;
    case SharedListCategory.personalizada:
      return Icons.checklist_rounded;
  }
}

Future<void> _confirmDeleteList({
  required BuildContext context,
  required CoupleWorkspaceController controller,
  required SharedListModel list,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Excluir lista?'),
      content: Text(
        'Tem certeza que deseja excluir "${list.title}" e todos os seus ${list.totalCount} itens?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.alertCoral,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Excluir'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await controller.coupleExperienceController.deleteSharedList(list.id);
  }
}

Future<void> _showListFormDialog({
  required BuildContext context,
  required CoupleWorkspaceController controller,
  SharedListModel? existing,
  SharedListCategory? initialCategory,
  String? initialTitle,
}) async {
  final titleCtrl = TextEditingController(
    text: existing?.title ?? initialTitle ?? '',
  );
  final descCtrl = TextEditingController(text: existing?.description ?? '');
  SharedListCategory category =
      existing?.category ?? initialCategory ?? SharedListCategory.compras;

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(existing == null ? 'Nova lista' : 'Editar lista'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const ValueKey('shared_list_title_field'),
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nome da lista',
                      hintText: 'Ex.: Mercado da semana',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<SharedListCategory>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Categoria'),
                    items: SharedListCategory.values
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
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Descrição (opcional)',
                    ),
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
                key: const ValueKey('save_shared_list_dialog_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  if (titleCtrl.text.trim().isEmpty) return;
                  await controller.coupleExperienceController.saveSharedList(
                    existingId: existing?.id,
                    title: titleCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    category: category,
                    actorUid: controller.activeViewer.uid,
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
}

Future<void> _showItemFormDialog({
  required BuildContext context,
  required CoupleWorkspaceController controller,
  required String listId,
  SharedListItemModel? existing,
}) async {
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final qtyCtrl = TextEditingController(text: existing?.quantity ?? '');
  final notesCtrl = TextEditingController(text: existing?.notes ?? '');

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(existing == null ? 'Novo item' : 'Editar item'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('shared_item_title_field'),
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Item',
                hintText: 'Ex.: Café em grãos',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: qtyCtrl,
              decoration: const InputDecoration(
                labelText: 'Quantidade (opcional)',
                hintText: 'Ex.: 2 pacotes',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Observações (opcional)',
              ),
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
          key: const ValueKey('save_shared_item_dialog_btn'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryBlue,
            foregroundColor: Colors.white,
          ),
          onPressed: () async {
            if (titleCtrl.text.trim().isEmpty) return;
            await controller.coupleExperienceController.saveSharedListItem(
              listId: listId,
              existingItemId: existing?.id,
              title: titleCtrl.text.trim(),
              quantity: qtyCtrl.text.trim(),
              notes: notesCtrl.text.trim(),
              actorUid: controller.activeViewer.uid,
              actorName: controller.activeViewer.displayName,
            );
            if (ctx.mounted) Navigator.of(ctx).pop();
          },
          child: const Text('Salvar'),
        ),
      ],
    ),
  );

  titleCtrl.dispose();
  qtyCtrl.dispose();
  notesCtrl.dispose();
}
