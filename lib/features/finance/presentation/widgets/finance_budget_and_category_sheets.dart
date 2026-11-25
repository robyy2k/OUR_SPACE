import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/finance_category_model.dart';

/// Abre o modal para criar ou editar uma Categoria Financeira com ícone e cor suave.
Future<void> showFinanceCategoryFormSheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
  FinanceCategoryModel? existingCategory,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FinanceCategoryFormSheet(
      controller: controller,
      existing: existingCategory,
    ),
  );
}

class _FinanceCategoryFormSheet extends StatefulWidget {
  const _FinanceCategoryFormSheet({
    required this.controller,
    this.existing,
  });

  final CoupleWorkspaceController controller;
  final FinanceCategoryModel? existing;

  @override
  State<_FinanceCategoryFormSheet> createState() =>
      _FinanceCategoryFormSheetState();
}

class _FinanceCategoryFormSheetState extends State<_FinanceCategoryFormSheet> {
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.existing?.name ?? '');
  late String _selectedIconKey = widget.existing?.iconKey ?? 'restaurant';
  late String _selectedColorHex = widget.existing?.colorHex ?? '#F078B5';
  String? _errorText;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.length < 2) {
      setState(() {
        _errorText = 'Informe um nome com pelo menos 2 caracteres.';
      });
      return;
    }
    try {
      await widget.controller.saveFinanceCategory(
        existingId: widget.existing?.id,
        name: name,
        iconKey: _selectedIconKey,
        colorHex: _selectedColorHex,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _errorText = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.existing == null ? 'Nova Categoria' : 'Editar Categoria',
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            if (_errorText != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _errorText!,
                  style: const TextStyle(
                    color: AppColors.primaryPink,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            TextField(
              key: const ValueKey('cat_form_name_field'),
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nome da Categoria',
                prefixIcon: Icon(Icons.label_outline_rounded),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Ícone Suave:',
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: FinanceCategoryModel.availableIcons.map((item) {
                final selected = _selectedIconKey == item.$1;
                return ChoiceChip(
                  avatar: Icon(
                    FinanceCategoryModel.iconFromKey(item.$1),
                    size: 16,
                    color: selected
                        ? AppColors.primaryPink
                        : AppColors.textSecondaryOf(context),
                  ),
                  label: Text(item.$2),
                  selected: selected,
                  onSelected: (_) =>
                      setState(() => _selectedIconKey = item.$1),
                  selectedColor: AppColors.badgePinkOf(context),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text(
              'Cor Pastel / Floral:',
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: FinanceCategoryModel.availableSoftColors.map((item) {
                final selected = _selectedColorHex == item.$1;
                return ChoiceChip(
                  label: Text(item.$2),
                  selected: selected,
                  onSelected: (_) =>
                      setState(() => _selectedColorHex = item.$1),
                  selectedColor: AppColors.badgeBlueOf(context),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('cat_form_save_button'),
                onPressed: _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryPink,
                  foregroundColor: AppColors.surfaceOf(context),
                ),
                child: const Text('Salvar Categoria'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Abre o modal para configurar o Orçamento Mensal Geral e os Limites por Categoria.
Future<void> showFinanceBudgetFormSheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FinanceBudgetFormSheet(controller: controller),
  );
}

class _FinanceBudgetFormSheet extends StatefulWidget {
  const _FinanceBudgetFormSheet({required this.controller});

  final CoupleWorkspaceController controller;

  @override
  State<_FinanceBudgetFormSheet> createState() =>
      _FinanceBudgetFormSheetState();
}

class _FinanceBudgetFormSheetState extends State<_FinanceBudgetFormSheet> {
  late final TextEditingController _overallCtrl;
  late final Map<String, TextEditingController> _catCtrls;

  @override
  void initState() {
    super.initState();
    final budget = widget.controller.currentMonthlyBudget;
    _overallCtrl = TextEditingController(
      text: budget != null && budget.overallMonthlyLimit > 0
          ? budget.overallMonthlyLimit.toStringAsFixed(0)
          : '4000',
    );
    _catCtrls = {};
    for (final cat in widget.controller.financeCategories) {
      final limit = budget?.categoryLimits[cat.name] ?? 0.0;
      _catCtrls[cat.name] = TextEditingController(
        text: limit > 0 ? limit.toStringAsFixed(0) : '',
      );
    }
  }

  @override
  void dispose() {
    _overallCtrl.dispose();
    for (final c in _catCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  double _parseNum(String raw) =>
      double.tryParse(raw.trim().replaceAll(',', '.')) ?? 0.0;

  Future<void> _saveBudget() async {
    final overall = _parseNum(_overallCtrl.text);
    final limits = <String, double>{};
    for (final entry in _catCtrls.entries) {
      final val = _parseNum(entry.value.text);
      if (val > 0) {
        limits[entry.key] = val;
      }
    }
    await widget.controller.saveMonthlyBudget(
      overallMonthlyLimit: overall,
      categoryLimits: limits,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Orçamento Mensal (${widget.controller.selectedFinanceMonthKey})',
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('budget_overall_limit_field'),
              controller: _overallCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Orçamento Mensal Geral do Casal (R\$)',
                prefixIcon: Icon(Icons.savings_outlined),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Limites Planejados por Categoria (R\$):',
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ..._catCtrls.entries.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  key: ValueKey('budget_cat_${entry.key}'),
                  controller: entry.value,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Limite para ${entry.key} (R\$)',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('budget_save_button'),
                onPressed: _saveBudget,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: AppColors.surfaceOf(context),
                ),
                child: const Text('Salvar Orçamento'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
