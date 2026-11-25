import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/detailed_goal_model.dart';
import '../../data/models/goal_category_model.dart';

/// Modal completo de Criação e Edição de Meta (Seção 2 da Etapa 3),
/// preservando integralmente a estética floral pastel aprovada.
class GoalFormSheet extends StatefulWidget {
  const GoalFormSheet({
    super.key,
    required this.controller,
    this.existingGoal,
  });

  final CoupleWorkspaceController controller;
  final DetailedGoalModel? existingGoal;

  static Future<void> show(
    BuildContext context, {
    required CoupleWorkspaceController controller,
    DetailedGoalModel? existingGoal,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GoalFormSheet(
        controller: controller,
        existingGoal: existingGoal,
      ),
    );
  }

  @override
  State<GoalFormSheet> createState() => _GoalFormSheetState();
}

class _GoalFormSheetState extends State<GoalFormSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _targetAmountController;
  late final TextEditingController _initialAmountController;

  late String _coverImageKey;
  late String _categoryName;
  late DateTime _startDate;
  late DateTime _endDate;
  late String _responsibleUid;
  late bool _isSharedType;
  late VisibilityScope _visibility;
  late String _colorHex;

  bool _isSaving = false;
  String? _errorText;

  static const List<String> _paletteHexOptions = [
    '#F078B5',
    '#397BFA',
    '#E57399',
    '#5C8DF6',
    '#4DB6AC',
    '#FFB74D',
    '#8E7CC3',
    '#BA68C8',
  ];

  @override
  void initState() {
    super.initState();
    final existing = widget.existingGoal;
    final viewerUid = widget.controller.activeViewer.uid;
    final now = DateTime.now();

    _titleController = TextEditingController(text: existing?.title ?? '');
    _descriptionController =
        TextEditingController(text: existing?.description ?? '');
    _targetAmountController = TextEditingController(
      text: existing != null
          ? existing.targetAmount.toStringAsFixed(2)
          : '',
    );
    _initialAmountController = TextEditingController(
      text: existing != null
          ? existing.initialSavedAmount.toStringAsFixed(2)
          : '0.00',
    );

    _coverImageKey =
        existing?.coverImageKey ?? GoalCoverPreset.presets.first.key;
    _categoryName = existing?.categoryName ?? 'Viagens';
    _startDate = existing?.startDate ?? now;
    _endDate = existing?.endDate ?? now.add(const Duration(days: 180));
    _responsibleUid = existing?.responsibleUid ?? viewerUid;
    _isSharedType = existing?.isSharedType ?? true;
    _visibility = existing?.audit.visibility ?? VisibilityScope.shared;
    _colorHex = existing?.colorHex ?? '#F078B5';
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _targetAmountController.dispose();
    _initialAmountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2036),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) {
          _endDate = _startDate.add(const Duration(days: 30));
        }
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _openCreateCategoryDialog() async {
    final nameCtrl = TextEditingController();
    var selectedIcon = 'projects';
    var selectedColor = '#F078B5';

    final created = await showDialog<GoalCategoryModel>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surfaceOf(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              title: Text(
                'Nova Categoria de Meta',
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nome da categoria',
                        hintText: 'Ex.: Casamento, Intercâmbio...',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Cor da categoria',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _paletteHexOptions.map((hex) {
                        final selected = selectedColor == hex;
                        final col = Color(
                          int.parse('FF${hex.replaceAll("#", "")}', radix: 16),
                        );
                        return GestureDetector(
                          onTap: () =>
                              setDialogState(() => selectedColor = hex),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: col,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? AppColors.textPrimaryOf(context)
                                    : Colors.transparent,
                                width: 2.2,
                              ),
                            ),
                            child: selected
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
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
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) return;
                    final saved = await widget.controller.saveGoalCategory(
                      name: name,
                      iconKey: selectedIcon,
                      colorHex: selectedColor,
                    );
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop(saved);
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryPink,
                  ),
                  child: const Text('Criar'),
                ),
              ],
            );
          },
        );
      },
    );

    if (created != null && mounted) {
      setState(() {
        _categoryName = created.name;
      });
    }
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    final target = double.tryParse(
          _targetAmountController.text.replaceAll(',', '.').trim(),
        ) ??
        0.0;
    final initial = double.tryParse(
          _initialAmountController.text.replaceAll(',', '.').trim(),
        ) ??
        0.0;

    if (title.isEmpty) {
      setState(() => _errorText = 'Informe o nome da meta.');
      return;
    }
    if (target <= 0) {
      setState(
        () => _errorText = 'O valor total desejado deve ser maior que zero.',
      );
      return;
    }
    if (initial < 0) {
      setState(
        () => _errorText = 'O valor inicial guardado não pode ser negativo.',
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final existing = widget.existingGoal;
      if (existing == null) {
        await widget.controller.createDetailedGoal(
          title: title,
          description:
              description.isEmpty ? 'Meta planejada no OUR SPACE' : description,
          coverImageKey: _coverImageKey,
          categoryName: _categoryName,
          targetAmount: target,
          initialSavedAmount: initial,
          startDate: _startDate,
          endDate: _endDate,
          responsibleUid: _responsibleUid,
          isSharedType: _isSharedType,
          visibility: _visibility,
          colorHex: _colorHex,
        );
      } else {
        await widget.controller.updateDetailedGoal(
          existing.copyWith(
            title: title,
            description: description.isEmpty
                ? 'Meta planejada no OUR SPACE'
                : description,
            coverImageKey: _coverImageKey,
            categoryName: _categoryName,
            targetAmount: target,
            initialSavedAmount: initial,
            startDate: _startDate,
            endDate: _endDate,
            responsibleUid: _responsibleUid,
            isSharedType: _isSharedType,
            colorHex: _colorHex,
            audit: existing.audit.copyWithUpdate(
              updatedBy: widget.controller.activeViewer.uid,
              updatedAt: DateTime.now(),
              newVisibility: _visibility,
            ),
          ),
        );
      }

      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorText = e.toString();
          _isSaving = false;
        });
      }
    }
  }

  String _formatDate(DateTime d) {
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    return '$day/$month/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.controller.goalCategories;
    final partnerA = widget.controller.bluePartnerProfile;
    final partnerB = widget.controller.pinkPartnerProfile;
    final isEditing = widget.existingGoal != null;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: BoxDecoration(
        color: AppColors.backgroundOf(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.borderOf(context),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.badgePinkOf(context),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.flag_rounded,
                      color: AppColors.primaryPink,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEditing ? 'Editar Meta' : 'Nova Meta do Casal',
                          style: TextStyle(
                            color: AppColors.textPrimaryOf(context),
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Configure objetivo, capa, prazo, responsável e privacidade',
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  22,
                  16,
                  22,
                  MediaQuery.of(context).viewInsets.bottom + 24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_errorText != null) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.alertCoral.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.alertCoral.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          _errorText!,
                          style: const TextStyle(
                            color: AppColors.alertCoral,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],

                    // Nome & Descrição
                    TextField(
                      key: const Key('goal_form_title_field'),
                      controller: _titleController,
                      decoration: const InputDecoration(
                        labelText: 'Nome da meta *',
                        hintText: 'Ex.: Viagem para Bariloche, Reserva Lar...',
                        prefixIcon: Icon(Icons.title_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('goal_form_desc_field'),
                      controller: _descriptionController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Descrição / motivação',
                        hintText: 'Detalhes sobre o objetivo e plano de conquista',
                        prefixIcon: Icon(Icons.notes_rounded),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Valores (Desejado e Inicial Guardado)
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('goal_form_target_field'),
                            controller: _targetAmountController,
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Valor total (R\$) *',
                              hintText: '10000.00',
                              prefixIcon: Icon(Icons.savings_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            key: const Key('goal_form_initial_field'),
                            controller: _initialAmountController,
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Valor já guardado (R\$)',
                              hintText: '0.00',
                              prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Imagem de capa ilustrada
                    Text(
                      'IMAGEM DE CAPA DA META',
                      style: TextStyle(
                        color: AppColors.textMutedOf(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 76,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: GoalCoverPreset.presets.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, index) {
                          final preset = GoalCoverPreset.presets[index];
                          final selected = _coverImageKey == preset.key;
                          final primaryCol = Color(
                            int.parse(
                              'FF${preset.primaryColorHex.replaceAll("#", "")}',
                              radix: 16,
                            ),
                          );
                          return InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () =>
                                setState(() => _coverImageKey = preset.key),
                            child: Container(
                              width: 136,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: selected
                                    ? primaryCol.withValues(alpha: 0.14)
                                    : AppColors.surfaceOf(context),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selected
                                      ? primaryCol
                                      : AppColors.borderOf(context),
                                  width: selected ? 1.8 : 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: primaryCol.withValues(alpha: 0.16),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      preset.icon,
                                      size: 18,
                                      color: primaryCol,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      preset.label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: AppColors.textPrimaryOf(context),
                                        fontSize: 11.5,
                                        fontWeight: selected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Categoria
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'CATEGORIA DA META',
                          style: TextStyle(
                            color: AppColors.textMutedOf(context),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _openCreateCategoryDialog,
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text(
                            'Nova categoria',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: categories.map((cat) {
                        final selected = _categoryName.toLowerCase() ==
                            cat.name.toLowerCase();
                        return ChoiceChip(
                          label: Text(cat.name),
                          avatar: Icon(
                            cat.iconData,
                            size: 15,
                            color: selected
                                ? Colors.white
                                : cat.displayColor,
                          ),
                          selected: selected,
                          selectedColor: AppColors.primaryPink,
                          backgroundColor: AppColors.surfaceOf(context),
                          labelStyle: TextStyle(
                            color: selected
                                ? Colors.white
                                : AppColors.textPrimaryOf(context),
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                          onSelected: (_) =>
                              setState(() => _categoryName = cat.name),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),

                    // Datas de Início e Prazo Final
                    Text(
                      'PERÍODO E PRAZO FINAL',
                      style: TextStyle(
                        color: AppColors.textMutedOf(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _pickDate(isStart: true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceOf(context),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.borderOf(context),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 16,
                                    color: AppColors.primaryBlue,
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Início',
                                        style: TextStyle(
                                          color: AppColors.textMutedOf(context),
                                          fontSize: 10.5,
                                        ),
                                      ),
                                      Text(
                                        _formatDate(_startDate),
                                        style: TextStyle(
                                          color: AppColors.textPrimaryOf(context),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _pickDate(isStart: false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceOf(context),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.borderOf(context),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.event_available_rounded,
                                    size: 16,
                                    color: AppColors.primaryPink,
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Prazo Final',
                                        style: TextStyle(
                                          color: AppColors.textMutedOf(context),
                                          fontSize: 10.5,
                                        ),
                                      ),
                                      Text(
                                        _formatDate(_endDate),
                                        style: TextStyle(
                                          color: AppColors.textPrimaryOf(context),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Tipo: Compartilhada vs Individual e Responsável
                    Text(
                      'TIPO E RESPONSÁVEL',
                      style: TextStyle(
                        color: AppColors.textMutedOf(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Text('Compartilhada (Casal)'),
                            selected: _isSharedType,
                            selectedColor: AppColors.primaryPink,
                            labelStyle: TextStyle(
                              color: _isSharedType
                                  ? Colors.white
                                  : AppColors.textPrimaryOf(context),
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                            onSelected: (_) {
                              setState(() {
                                _isSharedType = true;
                                _visibility = VisibilityScope.shared;
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ChoiceChip(
                            label: const Text('Individual'),
                            selected: !_isSharedType,
                            selectedColor: AppColors.primaryBlue,
                            labelStyle: TextStyle(
                              color: !_isSharedType
                                  ? Colors.white
                                  : AppColors.textPrimaryOf(context),
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                            onSelected: (_) {
                              setState(() {
                                _isSharedType = false;
                                if (_visibility == VisibilityScope.shared) {
                                  _visibility =
                                      VisibilityScope.individualTransparent;
                                }
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: Text('Resp.: ${partnerA.displayName}'),
                            selected: _responsibleUid == partnerA.uid,
                            selectedColor: AppColors.primaryBlue,
                            labelStyle: TextStyle(
                              color: _responsibleUid == partnerA.uid
                                  ? Colors.white
                                  : AppColors.textPrimaryOf(context),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) => setState(
                              () => _responsibleUid = partnerA.uid,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ChoiceChip(
                            label: Text('Resp.: ${partnerB.displayName}'),
                            selected: _responsibleUid == partnerB.uid,
                            selectedColor: AppColors.primaryPink,
                            labelStyle: TextStyle(
                              color: _responsibleUid == partnerB.uid
                                  ? Colors.white
                                  : AppColors.textPrimaryOf(context),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) => setState(
                              () => _responsibleUid = partnerB.uid,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Nível de Privacidade
                    Text(
                      'NÍVEL DE PRIVACIDADE',
                      style: TextStyle(
                        color: AppColors.textMutedOf(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: VisibilityScope.values.map((scope) {
                        final selected = _visibility == scope;
                        return ChoiceChip(
                          key: Key('goal_privacy_${scope.firestoreValue}'),
                          label: Text(scope.shortLabel),
                          selected: selected,
                          selectedColor: scope == VisibilityScope.shared
                              ? AppColors.primaryPink
                              : (scope == VisibilityScope.individualTransparent
                                  ? AppColors.primaryBlue
                                  : AppColors.textPrimaryOf(context)),
                          labelStyle: TextStyle(
                            color: selected
                                ? Colors.white
                                : AppColors.textPrimaryOf(context),
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                          onSelected: (_) {
                            setState(() {
                              _visibility = scope;
                              _isSharedType = scope == VisibilityScope.shared;
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),

                    // Cor de identificação visual
                    Text(
                      'COR DE IDENTIFICAÇÃO VISUAL',
                      style: TextStyle(
                        color: AppColors.textMutedOf(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      children: _paletteHexOptions.map((hex) {
                        final selected = _colorHex == hex;
                        final col = Color(
                          int.parse('FF${hex.replaceAll("#", "")}', radix: 16),
                        );
                        return GestureDetector(
                          onTap: () => setState(() => _colorHex = hex),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: col,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? AppColors.textPrimaryOf(context)
                                    : Colors.white,
                                width: selected ? 2.5 : 1.5,
                              ),
                            ),
                            child: selected
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),

                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const Key('goal_form_submit_button'),
                        onPressed: _isSaving ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryPink,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        icon: _isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline_rounded),
                        label: Text(
                          isEditing ? 'Salvar Alterações' : 'Criar Meta',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
