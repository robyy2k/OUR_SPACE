import 'package:flutter/material.dart';

import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/our_ai_memory_model.dart';
import '../../data/models/our_ai_message_model.dart';
import '../controllers/our_ai_chat_controller.dart';

enum _MemoryFilter { all, privateOnly, sharedOnly }

/// Painel de consulta, criação, edição e exclusão de memórias da OUR AI,
/// separando estritamente memórias privadas do integrante ativo e memórias
/// compartilhadas do casal.
class OurAiMemorySheet extends StatefulWidget {
  const OurAiMemorySheet({
    super.key,
    required this.controller,
  });

  final OurAiChatController controller;

  @override
  State<OurAiMemorySheet> createState() => _OurAiMemorySheetState();
}

class _OurAiMemorySheetState extends State<OurAiMemorySheet> {
  _MemoryFilter _filter = _MemoryFilter.all;
  bool _isSubmitting = false;

  Future<void> _openMemoryEditor({OurAiMemoryModel? existing}) async {
    final result = await showDialog<_OurAiMemoryEditorResult>(
      context: context,
      builder: (dialogCtx) => _OurAiMemoryEditorDialog(
        existing: existing,
        defaultScope: existing?.visibility ??
            (widget.controller.activeThreadKind == OurAiThreadKind.shared
                ? VisibilityScope.shared
                : VisibilityScope.privateScope),
      ),
    );

    if (result == null || !mounted) {
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (existing != null) {
        await widget.controller.updateMemory(
          existing: existing,
          newContent: result.content,
          newCategory: result.category,
          isPinned: result.isPinned,
        );
      } else if (result.scope == VisibilityScope.privateScope) {
        await widget.controller.createPrivateMemory(
          category: result.category,
          content: result.content,
          isPinned: result.isPinned,
        );
      } else {
        await widget.controller.createSharedMemory(
          category: result.category,
          content: result.content,
          isPinned: result.isPinned,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível salvar a memória: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _confirmDelete(OurAiMemoryModel memory) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceOf(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Excluir memória?'),
        content: Text(
          'Esta memória ${memory.isPrivate ? 'privada' : 'compartilhada'} deixará de ser considerada nas respostas da OUR AI.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Manter'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.alertCoral),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.deleteMemory(memory);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final List<OurAiMemoryModel> visibleList = switch (_filter) {
          _MemoryFilter.all => ctrl.allAccessibleMemories,
          _MemoryFilter.privateOnly => ctrl.privateMemories,
          _MemoryFilter.sharedOnly => ctrl.sharedMemories,
        };

        return DraggableScrollableSheet(
          initialChildSize: 0.82,
          minChildSize: 0.5,
          maxChildSize: 0.94,
          expand: false,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: AppColors.backgroundOf(context),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 44,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: AppColors.borderOf(context),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 16, 8),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppColors.badgePinkOf(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.psychology_alt_rounded,
                            color: AppColors.primaryPink,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Memórias da OUR AI',
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${ctrl.privateMemories.length} privada(s) • ${ctrl.sharedMemories.length} do casal',
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primaryPink,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          onPressed: _isSubmitting
                              ? null
                              : () => _openMemoryEditor(),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Nova'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.borderOf(context)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 16,
                            color: AppColors.primaryBlue,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Memórias privadas nunca são lidas no Chat Compartilhado nem transferidas para o casal automaticamente.',
                              style: TextStyle(
                                color: AppColors.textSecondaryOf(context),
                                fontSize: 11.5,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: const Text('Todas acessíveis'),
                          selected: _filter == _MemoryFilter.all,
                          selectedColor: AppColors.badgePinkOf(context),
                          onSelected: (_) =>
                              setState(() => _filter = _MemoryFilter.all),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Privadas (só você)'),
                          selected: _filter == _MemoryFilter.privateOnly,
                          selectedColor: AppColors.badgePinkOf(context),
                          onSelected: (_) => setState(
                            () => _filter = _MemoryFilter.privateOnly,
                          ),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Compartilhadas'),
                          selected: _filter == _MemoryFilter.sharedOnly,
                          selectedColor: AppColors.badgeBlueOf(context),
                          onSelected: (_) => setState(
                            () => _filter = _MemoryFilter.sharedOnly,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: visibleList.isEmpty
                        ? ListView(
                            controller: scrollController,
                            padding: const EdgeInsets.all(28),
                            children: [
                              Icon(
                                Icons.auto_awesome_outlined,
                                size: 38,
                                color: AppColors.primaryPink,
                              ),
                              SizedBox(height: 10),
                              Text(
                                'Nenhuma memória salva neste filtro ainda.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Adicione preferências, regras financeiras ou combinados para que a OUR AI personalize as respostas respeitando sua privacidade.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 12.5,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            controller: scrollController,
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                            itemCount: visibleList.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final mem = visibleList[index];
                              final accent = mem.isPrivate
                                  ? AppColors.primaryPink
                                  : AppColors.primaryBlue;
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceOf(context),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: mem.isPinned
                                        ? accent.withValues(alpha: 0.45)
                                        : AppColors.borderOf(context),
                                  ),
                                  boxShadow: AppColors.softCardShadow,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: mem.isPrivate
                                                      ? AppColors.badgePinkOf(context)
                                                      : AppColors.badgeBlueOf(context),
                                                  borderRadius:
                                                      BorderRadius.circular(999),
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      mem.isPrivate
                                                          ? Icons
                                                              .lock_outline_rounded
                                                          : Icons
                                                              .favorite_outline_rounded,
                                                      size: 11,
                                                      color: accent,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      mem.isPrivate
                                                          ? 'Privada'
                                                          : 'Casal',
                                                      style: TextStyle(
                                                        color: accent,
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AppColors
                                                      .softBlushBackground,
                                                  borderRadius:
                                                      BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  mem.category.label,
                                                  style: TextStyle(
                                                    color:
                                                        AppColors.textSecondaryOf(context),
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: mem.isPinned
                                              ? 'Desafixar'
                                              : 'Fixar',
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            mem.isPinned
                                                ? Icons.push_pin_rounded
                                                : Icons.push_pin_outlined,
                                            size: 18,
                                            color: mem.isPinned
                                                ? accent
                                                : AppColors.textSecondaryOf(context),
                                          ),
                                          onPressed: () => ctrl.updateMemory(
                                            existing: mem,
                                            newContent: mem.content,
                                            isPinned: !mem.isPinned,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Editar memória',
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                            color: AppColors.textSecondaryOf(context),
                                          ),
                                          onPressed: () =>
                                              _openMemoryEditor(existing: mem),
                                        ),
                                        IconButton(
                                          tooltip: 'Excluir memória',
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            size: 18,
                                            color: AppColors.alertCoral,
                                          ),
                                          onPressed: () => _confirmDelete(mem),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      mem.content,
                                      style: TextStyle(
                                        color: AppColors.textPrimaryOf(context),
                                        fontSize: 13.5,
                                        height: 1.4,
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
  }
}

class _OurAiMemoryEditorResult {
  const _OurAiMemoryEditorResult({
    required this.scope,
    required this.category,
    required this.content,
    required this.isPinned,
  });

  final VisibilityScope scope;
  final OurAiMemoryCategory category;
  final String content;
  final bool isPinned;
}

class _OurAiMemoryEditorDialog extends StatefulWidget {
  const _OurAiMemoryEditorDialog({
    required this.existing,
    required this.defaultScope,
  });

  final OurAiMemoryModel? existing;
  final VisibilityScope defaultScope;

  @override
  State<_OurAiMemoryEditorDialog> createState() =>
      _OurAiMemoryEditorDialogState();
}

class _OurAiMemoryEditorDialogState extends State<_OurAiMemoryEditorDialog> {
  late final TextEditingController _textController;
  late OurAiMemoryCategory _selectedCategory;
  late VisibilityScope _selectedScope;
  late bool _isPinned;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _textController =
        TextEditingController(text: widget.existing?.content ?? '');
    _selectedCategory =
        widget.existing?.category ?? OurAiMemoryCategory.preference;
    _selectedScope = widget.defaultScope;
    _isPinned = widget.existing?.isPinned ?? false;
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final isEditing = existing != null;

    return AlertDialog(
      backgroundColor: AppColors.surfaceOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      title: Text(
        isEditing ? 'Editar memória' : 'Nova memória da OUR AI',
        style: TextStyle(
          color: AppColors.textPrimaryOf(context),
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isEditing) ...[
              Text(
                'Privacidade',
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Privada (só você)'),
                      selected: _selectedScope == VisibilityScope.privateScope,
                      selectedColor: AppColors.badgePinkOf(context),
                      onSelected: (_) {
                        setState(() {
                          _selectedScope = VisibilityScope.privateScope;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Casal'),
                      selected: _selectedScope == VisibilityScope.shared,
                      selectedColor: AppColors.badgeBlueOf(context),
                      onSelected: (_) {
                        setState(() {
                          _selectedScope = VisibilityScope.shared;
                        });
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ] else ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: existing.isPrivate
                      ? AppColors.badgePinkOf(context)
                      : AppColors.badgeBlueOf(context),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  existing.isPrivate
                      ? 'Memória Privada (exclusiva sua)'
                      : 'Memória Compartilhada do Casal',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              'Categoria',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<OurAiMemoryCategory>(
              initialValue: _selectedCategory,
              decoration: InputDecoration(
                filled: true,
                fillColor: AppColors.backgroundOf(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: AppColors.borderOf(context)),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              items: OurAiMemoryCategory.values
                  .map(
                    (c) => DropdownMenuItem(
                      value: c,
                      child: Text(c.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedCategory = value);
                }
              },
            ),
            const SizedBox(height: 12),
            Text(
              'O que a OUR AI deve lembrar?',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _textController,
              maxLength: 280,
              maxLines: 3,
              decoration: InputDecoration(
                hintText:
                    'Ex.: Preferimos viagens curtas em pousadas tranquilas...',
                filled: true,
                fillColor: AppColors.backgroundOf(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: AppColors.borderOf(context)),
                ),
              ),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Fixar no contexto prioritário',
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              value: _isPinned,
              activeTrackColor: AppColors.primaryPink,
              onChanged: (val) => setState(() => _isPinned = val),
            ),
            if (_formError != null) ...[
              const SizedBox(height: 4),
              Text(
                _formError!,
                style: const TextStyle(
                  color: AppColors.alertCoral,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryPink,
          ),
          onPressed: () {
            final raw = _textController.text.trim();
            if (raw.isEmpty) {
              setState(() {
                _formError = 'Digite o conteúdo da memória.';
              });
              return;
            }
            Navigator.of(context).pop(
              _OurAiMemoryEditorResult(
                scope: _selectedScope,
                category: _selectedCategory,
                content: raw,
                isPinned: _isPinned,
              ),
            );
          },
          child: Text(isEditing ? 'Salvar' : 'Adicionar'),
        ),
      ],
    );
  }
}
