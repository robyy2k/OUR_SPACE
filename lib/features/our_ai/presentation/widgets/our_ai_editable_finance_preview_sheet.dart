import 'package:flutter/material.dart';

import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/our_ai_message_model.dart';
import '../../data/models/our_ai_pending_action_model.dart';
import '../../data/services/our_ai_read_tools.dart';

/// Valores editados pelo usuário para atualizar uma prévia financeira pendente.
class OurAiEditedFinancePreviewData {
  const OurAiEditedFinancePreviewData({
    required this.isIncome,
    required this.title,
    required this.amount,
    required this.categoryName,
    required this.transactionDate,
    required this.visibility,
    required this.splitMode,
    required this.notes,
  });

  final bool isIncome;
  final String title;
  final double amount;
  final String categoryName;
  final DateTime transactionDate;
  final VisibilityScope visibility;
  final String splitMode;
  final String notes;
}

/// Abre um modal editável para ajustar valores, categoria, data e divisão de
/// uma prévia de despesa/receita proposta pela OUR AI antes de confirmar.
Future<OurAiEditedFinancePreviewData?> showOurAiEditableFinancePreviewSheet({
  required BuildContext context,
  required OurAiPendingActionModel action,
  required List<String> availableCategories,
}) {
  final params = action.parameters;
  final isIncome = params['isIncome'] == true;
  final initialTitle = (params['title'] as String?) ?? '';
  final initialAmount = ((params['amount'] as num?) ?? 0).toDouble();
  final initialCategory = (params['categoryName'] as String?) ?? 'Outros';
  final initialDate = DateTime.tryParse(
        (params['transactionDateIso'] as String?) ?? '',
      ) ??
      DateTime.now();
  final initialVisibility = VisibilityScope.fromFirestore(
    params['visibility'] as String?,
  );
  final initialSplit = (params['splitMode'] as String?) ?? 'equal_50_50';
  final initialNotes = (params['notes'] as String?) ?? '';

  final categories = <String>{
    if (availableCategories.isEmpty) ...[
      'Alimentação',
      'Transporte',
      'Moradia',
      'Saúde',
      'Lazer',
      'Assinaturas',
      'Compras',
      'Viagens',
      'Outros',
    ] else
      ...availableCategories,
    if (initialCategory.trim().isNotEmpty) initialCategory.trim(),
  }.toList();

  return showModalBottomSheet<OurAiEditedFinancePreviewData>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _EditableFinancePreviewSheetBody(
      isSharedThread: action.threadKind == OurAiThreadKind.shared,
      initialIsIncome: isIncome,
      initialTitle: initialTitle,
      initialAmount: initialAmount,
      initialCategory: initialCategory,
      initialDate: initialDate,
      initialVisibility: initialVisibility,
      initialSplitMode: initialSplit,
      initialNotes: initialNotes,
      categories: categories,
    ),
  );
}

class _EditableFinancePreviewSheetBody extends StatefulWidget {
  const _EditableFinancePreviewSheetBody({
    required this.isSharedThread,
    required this.initialIsIncome,
    required this.initialTitle,
    required this.initialAmount,
    required this.initialCategory,
    required this.initialDate,
    required this.initialVisibility,
    required this.initialSplitMode,
    required this.initialNotes,
    required this.categories,
  });

  final bool isSharedThread;
  final bool initialIsIncome;
  final String initialTitle;
  final double initialAmount;
  final String initialCategory;
  final DateTime initialDate;
  final VisibilityScope initialVisibility;
  final String initialSplitMode;
  final String initialNotes;
  final List<String> categories;

  @override
  State<_EditableFinancePreviewSheetBody> createState() =>
      _EditableFinancePreviewSheetBodyState();
}

class _EditableFinancePreviewSheetBodyState
    extends State<_EditableFinancePreviewSheetBody> {
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _notesController;
  late bool _isIncome;
  late String _category;
  late DateTime _selectedDate;
  late VisibilityScope _visibility;
  late String _splitMode;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _isIncome = widget.initialIsIncome;
    _category = widget.initialCategory;
    _selectedDate = widget.initialDate;
    _visibility = widget.isSharedThread
        ? VisibilityScope.shared
        : widget.initialVisibility;
    _splitMode = widget.initialSplitMode;
    _titleController = TextEditingController(text: widget.initialTitle);
    _amountController = TextEditingController(
      text: widget.initialAmount.toStringAsFixed(2).replaceAll('.', ','),
    );
    _notesController = TextEditingController(text: widget.initialNotes);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  void _submit() {
    final cleanTitle = _titleController.text.trim();
    final rawAmt = _amountController.text
        .trim()
        .replaceAll('R\$', '')
        .replaceAll(' ', '')
        .replaceAll('.', '')
        .replaceAll(',', '.');
    final parsedAmt = double.tryParse(rawAmt);

    if (cleanTitle.length < 2) {
      setState(() => _errorText = 'Informe uma descrição com pelo menos 2 letras.');
      return;
    }
    if (parsedAmt == null || parsedAmt <= 0) {
      setState(() => _errorText = 'Informe um valor válido maior que R\$ 0,00.');
      return;
    }

    Navigator.of(context).pop(
      OurAiEditedFinancePreviewData(
        isIncome: _isIncome,
        title: cleanTitle,
        amount: double.parse(parsedAmt.toStringAsFixed(2)),
        categoryName: _category,
        transactionDate: _selectedDate,
        visibility:
            widget.isSharedThread ? VisibilityScope.shared : _visibility,
        splitMode: _visibility == VisibilityScope.shared && !_isIncome
            ? _splitMode
            : 'single_responsible',
        notes: _notesController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Editar prévia financeira',
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Ajuste os dados extraídos antes de atualizar a prévia. Nada será gravado até você tocar em Confirmar.',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Despesa'),
                    selected: !_isIncome,
                    onSelected: (_) => setState(() => _isIncome = false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Receita'),
                    selected: _isIncome,
                    onSelected: (_) => setState(() => _isIncome = true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('our_ai_edit_finance_title'),
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Descrição / Estabelecimento',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('our_ai_edit_finance_amount'),
                    controller: _amountController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Valor (R\$)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Data',
                        border: OutlineInputBorder(),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_today_outlined, size: 16),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              OurAiReadTools.formatDateBr(_selectedDate),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: const ValueKey('our_ai_edit_finance_category'),
              isExpanded: true,
              initialValue: widget.categories.contains(_category)
                  ? _category
                  : widget.categories.first,
              decoration: const InputDecoration(
                labelText: 'Categoria',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final c in widget.categories)
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _category = val);
              },
            ),
            if (!widget.isSharedThread) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<VisibilityScope>(
                isExpanded: true,
                initialValue: _visibility,
                decoration: const InputDecoration(
                  labelText: 'Visibilidade',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: VisibilityScope.shared,
                    child: Text('Compartilhado (Casal)'),
                  ),
                  DropdownMenuItem(
                    value: VisibilityScope.privateScope,
                    child: Text('Privado (Somente você)'),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _visibility = val);
                },
              ),
            ],
            if (!_isIncome && _visibility == VisibilityScope.shared) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _splitMode,
                decoration: const InputDecoration(
                  labelText: 'Divisão da despesa',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'equal_50_50',
                    child: Text('Divisão 50/50 entre o casal'),
                  ),
                  DropdownMenuItem(
                    value: 'single_responsible',
                    child: Text('Responsável único (quem registrou)'),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _splitMode = val);
                },
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Observações',
                border: OutlineInputBorder(),
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: const TextStyle(
                  color: AppColors.alertCoral,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: const ValueKey('our_ai_edit_finance_submit'),
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryPink,
                  foregroundColor: AppColors.surfaceOf(context),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text(
                  'Atualizar prévia',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
