import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/scope_badge.dart';
import '../../data/models/detailed_goal_model.dart';
import '../../data/models/goal_contribution_model.dart';
import 'goal_form_sheet.dart';

/// Modal completo de acompanhamento da Meta, Aportes, Retiradas e Histórico
/// (Seções 3, 4 e 5 da Etapa 3).
class GoalDetailAndContributionsSheet extends StatefulWidget {
  const GoalDetailAndContributionsSheet({
    super.key,
    required this.controller,
    required this.goalId,
  });

  final CoupleWorkspaceController controller;
  final String goalId;

  static Future<void> show(
    BuildContext context, {
    required CoupleWorkspaceController controller,
    required String goalId,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GoalDetailAndContributionsSheet(
        controller: controller,
        goalId: goalId,
      ),
    );
  }

  @override
  State<GoalDetailAndContributionsSheet> createState() =>
      _GoalDetailAndContributionsSheetState();
}

class _GoalDetailAndContributionsSheetState
    extends State<GoalDetailAndContributionsSheet> {
  String? _feedbackError;

  DetailedGoalModel? _resolveCurrentGoal() {
    for (final g in widget.controller.visibleDetailedGoals) {
      if (g.id == widget.goalId) return g;
    }
    return null;
  }

  Color _statusColor(GoalVisualStatus status) {
    switch (status) {
      case GoalVisualStatus.completed:
        return AppColors.successMint;
      case GoalVisualStatus.nearTarget:
        return AppColors.primaryPink;
      case GoalVisualStatus.inProgress:
        return AppColors.primaryBlue;
      case GoalVisualStatus.overdue:
        return AppColors.alertCoral;
      case GoalVisualStatus.notStarted:
        return AppColors.textMutedOf(context);
    }
  }

  Future<void> _openContributionDialog({
    required DetailedGoalModel goal,
    required bool isWithdrawal,
    GoalContributionModel? existingContribution,
  }) async {
    final amountCtrl = TextEditingController(
      text: existingContribution != null
          ? existingContribution.amount.toStringAsFixed(2)
          : '',
    );
    final descCtrl = TextEditingController(
      text: existingContribution?.description ?? '',
    );
    var selectedAuthorUid =
        existingContribution?.authorUid ?? widget.controller.activeViewer.uid;
    var selectedDate = existingContribution?.operationDate ?? DateTime.now();
    var modeWithdrawal = existingContribution?.isWithdrawal ?? isWithdrawal;
    String? dialogError;

    final partnerA = widget.controller.bluePartnerProfile;
    final partnerB = widget.controller.pinkPartnerProfile;

    await showDialog<void>(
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
                existingContribution != null
                    ? 'Editar Operação da Meta'
                    : (modeWithdrawal
                        ? 'Registrar Retirada'
                        : 'Novo Aporte na Meta'),
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (dialogError != null) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.alertCoral.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          dialogError!,
                          style: const TextStyle(
                            color: AppColors.alertCoral,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Text('Aporte (+)'),
                            selected: !modeWithdrawal,
                            selectedColor: AppColors.successMint,
                            labelStyle: TextStyle(
                              color: !modeWithdrawal
                                  ? Colors.white
                                  : AppColors.textPrimaryOf(context),
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                            onSelected: (_) => setDialogState(
                              () => modeWithdrawal = false,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: const Text('Retirada (-)'),
                            selected: modeWithdrawal,
                            selectedColor: AppColors.alertCoral,
                            labelStyle: TextStyle(
                              color: modeWithdrawal
                                  ? Colors.white
                                  : AppColors.textPrimaryOf(context),
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                            onSelected: (_) => setDialogState(
                              () => modeWithdrawal = true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('contrib_amount_field'),
                      controller: amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Valor (R\$) *',
                        hintText: '500.00',
                        prefixIcon: Icon(Icons.attach_money_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('contrib_desc_field'),
                      controller: descCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Descrição',
                        hintText: 'Ex.: Depósito mensal, ajuste...',
                        prefixIcon: Icon(Icons.short_text_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Autor da operação',
                      style: TextStyle(
                        color: AppColors.textMutedOf(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(partnerA.displayName),
                          selected: selectedAuthorUid == partnerA.uid,
                          selectedColor: AppColors.primaryBlue,
                          labelStyle: TextStyle(
                            color: selectedAuthorUid == partnerA.uid
                                ? Colors.white
                                : AppColors.textPrimaryOf(context),
                            fontSize: 12,
                          ),
                          onSelected: (_) => setDialogState(
                            () => selectedAuthorUid = partnerA.uid,
                          ),
                        ),
                        ChoiceChip(
                          label: Text(partnerB.displayName),
                          selected: selectedAuthorUid == partnerB.uid,
                          selectedColor: AppColors.primaryPink,
                          labelStyle: TextStyle(
                            color: selectedAuthorUid == partnerB.uid
                                ? Colors.white
                                : AppColors.textPrimaryOf(context),
                            fontSize: 12,
                          ),
                          onSelected: (_) => setDialogState(
                            () => selectedAuthorUid = partnerB.uid,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2036),
                        );
                        if (picked != null) {
                          setDialogState(() => selectedDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_month_rounded, size: 16),
                      label: Text(
                        'Data: ${selectedDate.day.toString().padLeft(2, '0')}/${selectedDate.month.toString().padLeft(2, '0')}/${selectedDate.year}',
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
                  key: const Key('contrib_submit_button'),
                  onPressed: () async {
                    final parsed = double.tryParse(
                          amountCtrl.text.replaceAll(',', '.').trim(),
                        ) ??
                        0.0;
                    if (parsed <= 0) {
                      setDialogState(() {
                        dialogError = 'Informe um valor maior que zero.';
                      });
                      return;
                    }
                    try {
                      if (existingContribution == null) {
                        await widget.controller.addGoalContribution(
                          goalId: goal.id,
                          amount: parsed,
                          isWithdrawal: modeWithdrawal,
                          description: descCtrl.text.trim(),
                          operationDate: selectedDate,
                          authorUid: selectedAuthorUid,
                        );
                      } else {
                        await widget.controller.updateGoalContribution(
                          goalId: goal.id,
                          updatedContribution: existingContribution.copyWith(
                            amount: parsed,
                            isWithdrawal: modeWithdrawal,
                            description: descCtrl.text.trim().isEmpty
                                ? existingContribution.description
                                : descCtrl.text.trim(),
                            operationDate: selectedDate,
                            authorUid: selectedAuthorUid,
                            authorName: widget.controller
                                .resolveUserName(selectedAuthorUid),
                          ),
                        );
                      }
                      if (ctx.mounted) {
                        Navigator.of(ctx).pop();
                      }
                    } catch (e) {
                      setDialogState(() {
                        dialogError = e.toString();
                      });
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: modeWithdrawal
                        ? AppColors.alertCoral
                        : AppColors.primaryPink,
                  ),
                  child: const Text('Confirmar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDeleteGoal(DetailedGoalModel goal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceOf(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Excluir Meta?'),
        content: Text(
          'Deseja excluir permanentemente a meta "${goal.title}" e todo o seu histórico de aportes?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirm_delete_goal_button'),
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.alertCoral,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await widget.controller.deleteDetailedGoal(goal);
        if (mounted) {
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (mounted) {
          setState(() => _feedbackError = e.toString());
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final goal = _resolveCurrentGoal();
        if (goal == null) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.surfaceOf(context),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: const SafeArea(
              child: Text('Meta não encontrada ou removida.'),
            ),
          );
        }

        final status = goal.visualStatus();
        final statusCol = _statusColor(status);
        final preset = goal.coverPreset;
        final partnerA = widget.controller.bluePartnerProfile;
        final partnerB = widget.controller.pinkPartnerProfile;
        final contribA = goal.contributedByUid(partnerA.uid);
        final contribB = goal.contributedByUid(partnerB.uid);
        final canModify =
            goal.canUserModify(widget.controller.activeViewer.uid);
        final estimatedDate = goal.estimatedCompletionLabel();

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.92,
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
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Capa ilustrada da Meta
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                goal.accentColor.withValues(alpha: 0.18),
                                AppColors.badgePinkOf(context).withValues(alpha: 0.65),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: goal.accentColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceOf(context),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(
                                      preset.icon,
                                      color: goal.accentColor,
                                      size: 24,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 9,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: statusCol
                                                    .withValues(alpha: 0.16),
                                                borderRadius:
                                                    BorderRadius.circular(99),
                                              ),
                                              child: Text(
                                                status.label,
                                                style: TextStyle(
                                                  color: statusCol,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 9,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppColors.surfaceOf(context),
                                                borderRadius:
                                                    BorderRadius.circular(99),
                                              ),
                                              child: Text(
                                                goal.categoryName,
                                                style: TextStyle(
                                                  color: AppColors.textPrimaryOf(context),
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            ScopeBadge(
                                              scope: goal.audit.visibility,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          goal.title,
                                          style: TextStyle(
                                            color: AppColors.textPrimaryOf(context),
                                            fontSize: 19,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (goal.description.trim().isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Text(
                                  goal.description,
                                  style: TextStyle(
                                    color: AppColors.textSecondaryOf(context),
                                    fontSize: 12.5,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                              if (canModify) ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      key: const Key('detail_edit_goal_button'),
                                      onPressed: () {
                                        GoalFormSheet.show(
                                          context,
                                          controller: widget.controller,
                                          existingGoal: goal,
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 15,
                                      ),
                                      label: const Text('Editar'),
                                    ),
                                    OutlinedButton.icon(
                                      key: const Key(
                                        'detail_archive_goal_button',
                                      ),
                                      onPressed: () async {
                                        await widget.controller
                                            .toggleArchiveGoal(
                                          goal,
                                          archived: !goal.isArchived,
                                        );
                                      },
                                      icon: Icon(
                                        goal.isArchived
                                            ? Icons.unarchive_outlined
                                            : Icons.archive_outlined,
                                        size: 15,
                                      ),
                                      label: Text(
                                        goal.isArchived
                                            ? 'Reativar'
                                            : 'Arquivar',
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      key: const Key(
                                        'detail_delete_goal_button',
                                      ),
                                      onPressed: () => _confirmDeleteGoal(goal),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.alertCoral,
                                      ),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 15,
                                      ),
                                      label: const Text('Excluir'),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),

                        if (_feedbackError != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _feedbackError!,
                            style: const TextStyle(
                              color: AppColors.alertCoral,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],

                        const SizedBox(height: 16),

                        // Card de Acompanhamento e Progresso
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceOf(context),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: AppColors.borderOf(context)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'VALOR ACUMULADO',
                                        style: TextStyle(
                                          color: AppColors.textMutedOf(context),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'R\$ ${goal.currentAmount.toStringAsFixed(2)}',
                                        style: TextStyle(
                                          color: AppColors.textPrimaryOf(context),
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        'de R\$ ${goal.targetAmount.toStringAsFixed(2)} desejados',
                                        style: TextStyle(
                                          color: AppColors.textSecondaryOf(context),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      SizedBox(
                                        width: 62,
                                        height: 62,
                                        child: CircularProgressIndicator(
                                          value: goal.clampedProgress,
                                          strokeWidth: 6.5,
                                          backgroundColor: AppColors.badgePinkOf(context),
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                            goal.accentColor,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${goal.displayPercentage}%',
                                        style: TextStyle(
                                          color: AppColors.textPrimaryOf(context),
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: Container(
                                  height: 10,
                                  width: double.infinity,
                                  color: AppColors.badgePinkOf(context),
                                  alignment: Alignment.centerLeft,
                                  child: AnimatedFractionallySizedBox(
                                    duration: const Duration(milliseconds: 450),
                                    curve: Curves.easeOutCubic,
                                    widthFactor: goal.clampedProgress,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: goal.accentColor,
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 14,
                                runSpacing: 8,
                                children: [
                                  _MetricChip(
                                    icon: Icons.trending_up_rounded,
                                    label:
                                        'Faltam R\$ ${goal.remainingAmount.toStringAsFixed(2)}',
                                  ),
                                  _MetricChip(
                                    icon: Icons.schedule_rounded,
                                    label: goal.deadlineLabel,
                                  ),
                                  if (estimatedDate != null)
                                    _MetricChip(
                                      icon: Icons.auto_awesome_rounded,
                                      label: 'Previsão: $estimatedDate',
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 16),

                        // Contribuição de cada integrante
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceOf(context),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: AppColors.borderOf(context)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'CONTRIBUIÇÃO POR INTEGRANTE',
                                style: TextStyle(
                                  color: AppColors.textMutedOf(context),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: _PartnerContributionBox(
                                      name: partnerA.displayName,
                                      amount: contribA,
                                      total: goal.currentAmount,
                                      color: AppColors.primaryBlue,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _PartnerContributionBox(
                                      name: partnerB.displayName,
                                      amount: contribB,
                                      total: goal.currentAmount,
                                      color: AppColors.primaryPink,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        if (canModify) ...[
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  key: const Key('add_contribution_button'),
                                  onPressed: () => _openContributionDialog(
                                    goal: goal,
                                    isWithdrawal: false,
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.primaryPink,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 13,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.add_circle_outline_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Adicionar Aporte'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: const Key('add_withdrawal_button'),
                                  onPressed: () => _openContributionDialog(
                                    goal: goal,
                                    isWithdrawal: true,
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.alertCoral,
                                    side: const BorderSide(
                                      color: AppColors.alertCoral,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 13,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.remove_circle_outline_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Retirada'),
                                ),
                              ),
                            ],
                          ),
                        ],

                        const SizedBox(height: 20),
                        Text(
                          'HISTÓRICO DE APORTES (${goal.contributions.length})',
                          style: TextStyle(
                            color: AppColors.textMutedOf(context),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                        const SizedBox(height: 10),

                        if (goal.contributions.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceOf(context),
                              borderRadius: BorderRadius.circular(18),
                              border:
                                  Border.all(color: AppColors.borderOf(context)),
                            ),
                            child: Text(
                              goal.initialSavedAmount > 0
                                  ? 'Saldo inicial guardado: R\$ ${goal.initialSavedAmount.toStringAsFixed(2)}. Nenhum aporte avulso registrado ainda.'
                                  : 'Nenhum aporte registrado ainda nesta meta.',
                              style: TextStyle(
                                color: AppColors.textSecondaryOf(context),
                                fontSize: 12.5,
                              ),
                            ),
                          )
                        else
                          ...goal.contributions.map((contrib) {
                            final canEditContrib = canModify &&
                                (contrib.canUserModify(
                                      widget.controller.activeViewer.uid,
                                    ) ||
                                    goal.audit.ownerUid ==
                                        widget.controller.activeViewer.uid);

                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceOf(context),
                                borderRadius: BorderRadius.circular(18),
                                border:
                                    Border.all(color: AppColors.borderOf(context)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(9),
                                    decoration: BoxDecoration(
                                      color: (contrib.isWithdrawal
                                              ? AppColors.alertCoral
                                              : AppColors.successMint)
                                          .withValues(alpha: 0.14),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      contrib.isWithdrawal
                                          ? Icons.south_west_rounded
                                          : Icons.north_east_rounded,
                                      size: 16,
                                      color: contrib.isWithdrawal
                                          ? AppColors.alertCoral
                                          : AppColors.successMint,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          contrib.description,
                                          style: TextStyle(
                                            color: AppColors.textPrimaryOf(context),
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${contrib.authorName} • ${contrib.formattedDate}',
                                          style: TextStyle(
                                            color: AppColors.textMutedOf(context),
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '${contrib.isWithdrawal ? "-" : "+"} R\$ ${contrib.amount.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      color: contrib.isWithdrawal
                                          ? AppColors.alertCoral
                                          : AppColors.successMint,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  if (canEditContrib) ...[
                                    IconButton(
                                      tooltip: 'Editar aporte',
                                      onPressed: () => _openContributionDialog(
                                        goal: goal,
                                        isWithdrawal: contrib.isWithdrawal,
                                        existingContribution: contrib,
                                      ),
                                      icon: Icon(
                                        Icons.edit_outlined,
                                        size: 17,
                                        color: AppColors.textSecondaryOf(context),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Excluir aporte',
                                      onPressed: () async {
                                        try {
                                          await widget.controller
                                              .deleteGoalContribution(
                                            goalId: goal.id,
                                            contributionId: contrib.id,
                                          );
                                        } catch (e) {
                                          if (mounted) {
                                            setState(
                                              () => _feedbackError =
                                                  e.toString(),
                                            );
                                          }
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 17,
                                        color: AppColors.alertCoral,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.backgroundOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primaryPink),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PartnerContributionBox extends StatelessWidget {
  const _PartnerContributionBox({
    required this.name,
    required this.amount,
    required this.total,
    required this.color,
  });

  final String name;
  final double amount;
  final double total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final pct = total <= 0 ? 0 : ((amount / total) * 100).round().clamp(0, 100);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'R\$ ${amount.toStringAsFixed(2)}',
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
            ),
          ),
          Text(
            '$pct% do acumulado',
            style: TextStyle(
              color: AppColors.textSecondaryOf(context),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
