import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/scope_badge.dart';
import '../../data/models/finance_transaction_model.dart';

/// Abre o formulário completo e validado para Cadastrar ou Editar uma
/// Receita ou Despesa (Etapa 2).
Future<void> showFinanceTransactionFormSheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
  bool initialIsIncome = false,
  FinanceTransactionModel? existingTransaction,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FinanceTransactionFormSheet(
      controller: controller,
      initialIsIncome: existingTransaction?.isIncome ?? initialIsIncome,
      existing: existingTransaction,
    ),
  );
}

class _FinanceTransactionFormSheet extends StatefulWidget {
  const _FinanceTransactionFormSheet({
    required this.controller,
    required this.initialIsIncome,
    this.existing,
  });

  final CoupleWorkspaceController controller;
  final bool initialIsIncome;
  final FinanceTransactionModel? existing;

  @override
  State<_FinanceTransactionFormSheet> createState() =>
      _FinanceTransactionFormSheetState();
}

class _FinanceTransactionFormSheetState
    extends State<_FinanceTransactionFormSheet> {
  late bool _isIncome = widget.initialIsIncome;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _incomeSourceCtrl;
  late final TextEditingController _customPartnerAPercentCtrl;
  late final TextEditingController _customPartnerAAmountCtrl;
  late final TextEditingController _customPartnerBAmountCtrl;
  late final TextEditingController _paidByPartnerACtrl;
  late final TextEditingController _paidByPartnerBCtrl;

  late String _selectedCategory;
  late DateTime _selectedDate;
  DateTime? _selectedDueDate;
  late String _responsibleUid;
  late String _paymentMethod;
  late VisibilityScope _visibility;
  late ExpenseSplitMode _splitMode;
  bool _customUsePercentage = true;
  bool _syncPaidWithShare = true;
  String? _validationError;

  static const List<String> _paymentMethods = [
    'PIX',
    'Cartão de Crédito',
    'Cartão de Débito',
    'Dinheiro',
    'Boleto',
    'Transferência',
  ];

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    final cats = widget.controller.financeCategories;
    final defaultCat = cats.isNotEmpty ? cats.first.name : 'Alimentação';

    _titleCtrl = TextEditingController(text: ex?.title ?? '');
    _amountCtrl = TextEditingController(
      text: ex != null ? ex.amount.toStringAsFixed(2) : '',
    );
    _notesCtrl = TextEditingController(text: ex?.notes ?? '');
    _incomeSourceCtrl = TextEditingController(
      text: ex?.incomeSource ?? 'Salário / Renda',
    );

    _selectedCategory = ex?.categoryName ?? defaultCat;
    _selectedDate = ex?.transactionDate ?? DateTime.now();
    _selectedDueDate = ex?.dueDate;
    _responsibleUid =
        ex?.responsibleUid ?? widget.controller.activeViewer.uid;
    _paymentMethod = _paymentMethods.contains(ex?.paymentMethod)
        ? ex!.paymentMethod
        : 'PIX';
    _visibility = ex?.audit.visibility ?? VisibilityScope.shared;

    final existingSplit = ex?.split;
    _splitMode = existingSplit?.mode ?? ExpenseSplitMode.equal5050;
    _customPartnerAPercentCtrl = TextEditingController(text: '60');
    _customPartnerAAmountCtrl = TextEditingController(
      text: existingSplit != null
          ? existingSplit.partnerAShareAmount.toStringAsFixed(2)
          : '',
    );
    _customPartnerBAmountCtrl = TextEditingController(
      text: existingSplit != null
          ? existingSplit.partnerBShareAmount.toStringAsFixed(2)
          : '',
    );
    _paidByPartnerACtrl = TextEditingController(
      text: existingSplit != null
          ? existingSplit.partnerAPaidAmount.toStringAsFixed(2)
          : '',
    );
    _paidByPartnerBCtrl = TextEditingController(
      text: existingSplit != null
          ? existingSplit.partnerBPaidAmount.toStringAsFixed(2)
          : '',
    );
    if (existingSplit != null) {
      _syncPaidWithShare = false;
      _customUsePercentage = false;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    _incomeSourceCtrl.dispose();
    _customPartnerAPercentCtrl.dispose();
    _customPartnerAAmountCtrl.dispose();
    _customPartnerBAmountCtrl.dispose();
    _paidByPartnerACtrl.dispose();
    _paidByPartnerBCtrl.dispose();
    super.dispose();
  }

  double _parseNum(String raw) =>
      double.tryParse(raw.trim().replaceAll(',', '.')) ?? 0.0;

  ExpenseSplitBreakdown _buildSplit(double totalAmount) {
    final pAUid = widget.controller.bluePartnerProfile.uid;
    final pBUid = widget.controller.pinkPartnerProfile.uid;

    late ExpenseSplitBreakdown base;
    if (_splitMode == ExpenseSplitMode.equal5050) {
      base = ExpenseSplitBreakdown.equal5050(
        totalAmount: totalAmount,
        partnerAUid: pAUid,
        partnerBUid: pBUid,
      );
    } else if (_splitMode == ExpenseSplitMode.singleResponsible) {
      base = ExpenseSplitBreakdown.singleResponsible(
        totalAmount: totalAmount,
        responsibleUid: _responsibleUid,
        partnerAUid: pAUid,
        partnerBUid: pBUid,
      );
    } else {
      if (_customUsePercentage) {
        final pctA = _parseNum(_customPartnerAPercentCtrl.text);
        base = ExpenseSplitBreakdown.customByPercentage(
          totalAmount: totalAmount,
          partnerAUid: pAUid,
          partnerBUid: pBUid,
          partnerAPercent: pctA,
        );
      } else {
        final shareA = _parseNum(_customPartnerAAmountCtrl.text);
        final shareB = _customPartnerBAmountCtrl.text.trim().isEmpty
            ? (totalAmount - shareA).clamp(0.0, double.infinity)
            : _parseNum(_customPartnerBAmountCtrl.text);
        base = ExpenseSplitBreakdown.customByAmounts(
          partnerAUid: pAUid,
          partnerBUid: pBUid,
          partnerAShareAmount: shareA,
          partnerBShareAmount: shareB,
        );
      }
    }

    if (_syncPaidWithShare) {
      return base;
    }

    final paidA = _paidByPartnerACtrl.text.trim().isEmpty
        ? base.partnerAShareAmount
        : _parseNum(_paidByPartnerACtrl.text);
    final paidB = _paidByPartnerBCtrl.text.trim().isEmpty
        ? base.partnerBShareAmount
        : _parseNum(_paidByPartnerBCtrl.text);

    return ExpenseSplitBreakdown(
      mode: base.mode,
      partnerAUid: base.partnerAUid,
      partnerBUid: base.partnerBUid,
      partnerAShareAmount: base.partnerAShareAmount,
      partnerBShareAmount: base.partnerBShareAmount,
      partnerAPaidAmount: paidA,
      partnerBPaidAmount: paidB,
    );
  }

  Future<void> _pickDate({required bool isDueDate}) async {
    final initial = isDueDate
        ? (_selectedDueDate ?? _selectedDate)
        : _selectedDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2023),
      lastDate: DateTime(2032),
    );
    if (picked == null) return;
    setState(() {
      if (isDueDate) {
        _selectedDueDate = picked;
      } else {
        _selectedDate = picked;
      }
    });
  }

  Future<void> _handleSave() async {
    final title = _titleCtrl.text.trim();
    final amount = _parseNum(_amountCtrl.text);

    if (title.length < 2) {
      setState(() {
        _validationError = 'Informe uma descrição com pelo menos 2 caracteres.';
      });
      return;
    }
    if (amount <= 0) {
      setState(() {
        _validationError = 'Informe um valor numérico maior que zero.';
      });
      return;
    }

    final split = _isIncome ? null : _buildSplit(amount);
    if (split != null &&
        _splitMode == ExpenseSplitMode.custom &&
        !_customUsePercentage) {
      final sumShares = split.partnerAShareAmount + split.partnerBShareAmount;
      if ((sumShares - amount).abs() > 0.05) {
        setState(() {
          _validationError =
              'Na divisão personalizada por valor, a soma das partes deve ser igual ao valor total.';
        });
        return;
      }
    }

    try {
      if (widget.existing == null) {
        await widget.controller.createDetailedTransaction(
          title: title,
          amount: amount,
          isIncome: _isIncome,
          categoryName: _selectedCategory,
          visibility: _visibility,
          transactionDate: _selectedDate,
          responsibleUid: _responsibleUid,
          notes: _notesCtrl.text,
          incomeSource: _incomeSourceCtrl.text,
          paymentMethod: _paymentMethod,
          dueDate: _selectedDueDate,
          split: split,
        );
      } else {
        final updated = widget.existing!.copyWith(
          title: title,
          amount: amount,
          isIncome: _isIncome,
          categoryName: _selectedCategory,
          transactionDate: _selectedDate,
          responsibleUid: _responsibleUid,
          notes: _notesCtrl.text.trim(),
          incomeSource: _incomeSourceCtrl.text.trim(),
          paymentMethod: _paymentMethod,
          dueDate: _selectedDueDate,
          clearDueDate: _selectedDueDate == null,
          split: split,
          audit: widget.existing!.audit.copyWithUpdate(
            updatedBy: widget.controller.activeViewer.uid,
            updatedAt: DateTime.now(),
            newVisibility: _visibility,
          ),
        );
        await widget.controller.updateDetailedTransaction(updated);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() {
        _validationError = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bluePartner = widget.controller.bluePartnerProfile;
    final pinkPartner = widget.controller.pinkPartnerProfile;
    final categories = widget.controller.financeCategories;
    final categoryNames = {
      for (final c in categories) c.name,
      _selectedCategory,
    }.toList();

    final previewAmount = _parseNum(_amountCtrl.text);
    final previewSplit = !_isIncome && previewAmount > 0
        ? _buildSplit(previewAmount)
        : null;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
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
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderOf(context),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  Text(
                    widget.existing != null
                        ? 'Editar Movimentação'
                        : (_isIncome ? 'Nova Receita' : 'Nova Despesa'),
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Despesa')),
                      ButtonSegment(value: true, label: Text('Receita')),
                    ],
                    selected: {_isIncome},
                    onSelectionChanged: (s) =>
                        setState(() => _isIncome = s.first),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            if (_validationError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppColors.badgePinkOf(context),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _validationError!,
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),

            // Descrição e Valor
            TextField(
              key: const ValueKey('tx_form_title_field'),
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: _isIncome
                    ? 'Descrição da Receita'
                    : 'Descrição da Despesa',
                prefixIcon: const Icon(Icons.description_outlined),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('tx_form_amount_field'),
                    controller: _amountCtrl,
                    onChanged: (_) => setState(() {}),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Valor (R\$)',
                      prefixIcon: Icon(Icons.attach_money_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _selectedCategory,
                    decoration: const InputDecoration(
                      labelText: 'Categoria',
                    ),
                    items: categoryNames
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(
                              c,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedCategory = val);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Datas (Data de recebimento / compra e Vencimento para despesas)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(isDueDate: false),
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(
                      '${_isIncome ? "Recebimento" : "Compra"}: '
                      '${_selectedDate.day.toString().padLeft(2, '0')}/'
                      '${_selectedDate.month.toString().padLeft(2, '0')}/'
                      '${_selectedDate.year}',
                      style: const TextStyle(fontSize: 11.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (!_isIncome) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(isDueDate: true),
                      icon: const Icon(Icons.event_rounded, size: 16),
                      label: Text(
                        _selectedDueDate == null
                            ? 'Vencimento (opc.)'
                            : 'Venc.: ${_selectedDueDate!.day.toString().padLeft(2, '0')}/'
                                '${_selectedDueDate!.month.toString().padLeft(2, '0')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),

            // Responsável e Origem (Receita) ou Forma de Pagamento (Despesa)
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: (_responsibleUid == bluePartner.uid ||
                            _responsibleUid == pinkPartner.uid)
                        ? _responsibleUid
                        : bluePartner.uid,
                    decoration: InputDecoration(
                      labelText: _isIncome
                          ? 'Responsável pelo recebimento'
                          : 'Responsável pelo pagamento',
                    ),
                    items: [
                      DropdownMenuItem(
                        value: bluePartner.uid,
                        child: Text(
                          bluePartner.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: pinkPartner.uid,
                        child: Text(
                          pinkPartner.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _responsibleUid = val);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _isIncome
                      ? TextField(
                          controller: _incomeSourceCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Origem da Receita',
                          ),
                        )
                      : DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _paymentMethod,
                          decoration: const InputDecoration(
                            labelText: 'Forma de Pagamento',
                          ),
                          items: _paymentMethods
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m,
                                  child: Text(
                                    m,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _paymentMethod = val);
                            }
                          },
                        ),
                ),
              ],
            ),

            // Divisão de Despesas (50/50, Personalizada, Responsável Único)
            if (!_isIncome) ...[
              const SizedBox(height: 14),
              Text(
                'Divisão da Despesa entre o Casal:',
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ExpenseSplitMode.values.map((mode) {
                  final selected = _splitMode == mode;
                  return ChoiceChip(
                    key: ValueKey('split_mode_${mode.firestoreValue}'),
                    label: Text(mode.label),
                    selected: selected,
                    onSelected: (_) => setState(() => _splitMode = mode),
                    selectedColor: AppColors.badgePinkOf(context),
                  );
                }).toList(),
              ),
              if (_splitMode == ExpenseSplitMode.custom) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Checkbox(
                      value: _customUsePercentage,
                      onChanged: (v) =>
                          setState(() => _customUsePercentage = v ?? true),
                    ),
                    const Text(
                      'Definir por percentual (%)',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ],
                ),
                if (_customUsePercentage)
                  TextField(
                    key: const ValueKey('custom_split_percent_field'),
                    controller: _customPartnerAPercentCtrl,
                    onChanged: (_) => setState(() {}),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText:
                          'Percentual de ${bluePartner.displayName} (%) — restante para ${pinkPartner.displayName}',
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('custom_split_amount_a_field'),
                          controller: _customPartnerAAmountCtrl,
                          onChanged: (_) => setState(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Parte ${bluePartner.displayName} (R\$)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('custom_split_amount_b_field'),
                          controller: _customPartnerBAmountCtrl,
                          onChanged: (_) => setState(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Parte ${pinkPartner.displayName} (R\$)',
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Switch(
                    value: _syncPaidWithShare,
                    onChanged: (v) => setState(() => _syncPaidWithShare = v),
                  ),
                  const Expanded(
                    child: Text(
                      'Marcar cotas como já integralmente pagas',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              if (!_syncPaidWithShare)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _paidByPartnerACtrl,
                        onChanged: (_) => setState(() {}),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Já pago por ${bluePartner.displayName}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _paidByPartnerBCtrl,
                        onChanged: (_) => setState(() {}),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Já pago por ${pinkPartner.displayName}',
                        ),
                      ),
                    ),
                  ],
                ),
              if (previewSplit != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.backgroundOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.borderOf(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${bluePartner.displayName}: deve R\$ ${previewSplit.partnerAShareAmount.toStringAsFixed(2)} • '
                        'já pagou R\$ ${previewSplit.partnerAPaidAmount.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${pinkPartner.displayName}: deve R\$ ${previewSplit.partnerBShareAmount.toStringAsFixed(2)} • '
                        'já pagou R\$ ${previewSplit.partnerBPaidAmount.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],

            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('tx_form_notes_field'),
              controller: _notesCtrl,
              decoration: const InputDecoration(
                labelText: 'Observações (opcional)',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),

            const SizedBox(height: 12),
            Text(
              'Nível de Privacidade:',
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
              children: VisibilityScope.values.map((scope) {
                final selected = _visibility == scope;
                return InkWell(
                  key: ValueKey('tx_form_scope_${scope.firestoreValue}'),
                  onTap: () => setState(() => _visibility = scope),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected
                            ? AppColors.primaryPink
                            : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: ScopeBadge(scope: scope),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('tx_form_save_button'),
                onPressed: _handleSave,
                style: FilledButton.styleFrom(
                  backgroundColor:
                      _isIncome ? AppColors.primaryBlue : AppColors.primaryPink,
                  foregroundColor: AppColors.surfaceOf(context),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  widget.existing != null
                      ? 'Salvar Alterações'
                      : (_isIncome ? 'Salvar Receita' : 'Salvar Despesa'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
