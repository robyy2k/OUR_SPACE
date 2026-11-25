import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/scope_badge.dart';
import '../../data/models/finance_transaction_model.dart';
import 'finance_transaction_form_sheet.dart';

/// Abre a folha detalhada da movimentação financeira com divisão de despesas,
/// metadados de auditoria (`createdBy`, `createdAt`, `updatedBy`, `updatedAt`,
/// `coupleId`, `visibility`) e ações de Edição e Exclusão com confirmação.
Future<void> showFinanceTransactionDetailSheet({
  required BuildContext context,
  required FinanceTransactionModel transaction,
  required CoupleWorkspaceController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      final canModify =
          transaction.canUserModify(controller.activeViewer.uid);
      final bluePartner = controller.bluePartnerProfile;
      final pinkPartner = controller.pinkPartnerProfile;
      final split = transaction.split;

      String fmt(double v) =>
          'R\$ ${v.abs().toStringAsFixed(2).replaceAll('.', ',')}';

      return Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceOf(context),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: transaction.isIncome
                          ? AppColors.badgeBlueOf(context)
                          : AppColors.badgePinkOf(context),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      transaction.isIncome
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      color: transaction.isIncome
                          ? AppColors.primaryBlue
                          : AppColors.primaryPink,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          transaction.title,
                          style: TextStyle(
                            color: AppColors.textPrimaryOf(context),
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${transaction.categoryName} • ${transaction.formattedDate}',
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${transaction.isIncome ? '+' : '-'} ${fmt(transaction.amount)}',
                    style: TextStyle(
                      color: transaction.isIncome
                          ? AppColors.primaryBlue
                          : AppColors.primaryPink,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ScopeBadge(scope: transaction.audit.visibility),
              const Divider(height: 24),

              _DetailInfoRow(
                label: 'Responsável',
                value: controller.resolveUserName(transaction.responsibleUid),
              ),
              if (transaction.isIncome)
                _DetailInfoRow(
                  label: 'Origem da Receita',
                  value: transaction.incomeSource,
                )
              else ...[
                _DetailInfoRow(
                  label: 'Forma de Pagamento',
                  value: transaction.paymentMethod,
                ),
                if (transaction.formattedDueDate != null)
                  _DetailInfoRow(
                    label: 'Vencimento',
                    value: transaction.formattedDueDate!,
                  ),
              ],
              if (transaction.notes.isNotEmpty)
                _DetailInfoRow(
                  label: 'Observações',
                  value: transaction.notes,
                ),

              if (!transaction.isIncome && split != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.backgroundOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.borderOf(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Divisão da Despesa • ${split.mode.label}',
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _DetailInfoRow(
                        label: '${bluePartner.displayName} (Deve / Já Pagou)',
                        value:
                            '${fmt(split.partnerAShareAmount)} / ${fmt(split.partnerAPaidAmount)}'
                            '${split.partnerARemainingToPay > 0 ? " (Falta ${fmt(split.partnerARemainingToPay)})" : ""}',
                      ),
                      _DetailInfoRow(
                        label: '${pinkPartner.displayName} (Deve / Já Pagou)',
                        value:
                            '${fmt(split.partnerBShareAmount)} / ${fmt(split.partnerBPaidAmount)}'
                            '${split.partnerBRemainingToPay > 0 ? " (Falta ${fmt(split.partnerBRemainingToPay)})" : ""}',
                      ),
                    ],
                  ),
                ),
              ],

              const Divider(height: 24),
              Text(
                'Auditoria & Segurança Firestore',
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              _DetailInfoRow(
                label: 'Proprietário (ownerUid)',
                value: controller.resolveUserName(transaction.audit.ownerUid),
              ),
              _DetailInfoRow(
                label: 'Criado por (createdBy)',
                value: controller.resolveUserName(transaction.audit.createdBy),
              ),
              _DetailInfoRow(
                label: 'Última edição (updatedBy)',
                value: controller.resolveUserName(transaction.audit.updatedBy),
              ),
              _DetailInfoRow(
                label: 'Espaço do Casal (coupleId)',
                value: transaction.coupleId,
              ),

              if (canModify) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('detail_edit_tx_button'),
                        onPressed: () {
                          Navigator.of(sheetCtx).pop();
                          showFinanceTransactionFormSheet(
                            context: context,
                            controller: controller,
                            existingTransaction: transaction,
                          );
                        },
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('Editar'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('detail_delete_tx_button'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryPink,
                          foregroundColor: AppColors.surfaceOf(context),
                        ),
                        onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: sheetCtx,
                            builder: (dlgCtx) => AlertDialog(
                              title: const Text('Confirmar Exclusão'),
                              content: Text(
                                'Deseja realmente excluir "${transaction.title}"?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dlgCtx).pop(false),
                                  child: const Text('Cancelar'),
                                ),
                                FilledButton(
                                  key: const ValueKey('confirm_delete_tx_btn'),
                                  onPressed: () =>
                                      Navigator.of(dlgCtx).pop(true),
                                  child: const Text('Excluir'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true) {
                            await controller
                                .deleteDetailedTransaction(transaction);
                            if (sheetCtx.mounted) {
                              Navigator.of(sheetCtx).pop();
                            }
                          }
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 17),
                        label: const Text('Excluir'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _DetailInfoRow extends StatelessWidget {
  const _DetailInfoRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
