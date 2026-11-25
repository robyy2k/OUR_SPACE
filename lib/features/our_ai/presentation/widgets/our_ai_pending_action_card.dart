import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/models/our_ai_message_model.dart';
import '../../data/models/our_ai_pending_action_model.dart';

/// Cartão de prévia estruturada da OUR AI (Fase 4).
///
/// Exibe todos os parâmetros da operação antes de qualquer gravação,
/// destaca exclusões com aviso explícito, impede confirmação após expiração
/// e oferece botões claros de **Confirmar** e **Cancelar**.
class OurAiPendingActionCard extends StatelessWidget {
  const OurAiPendingActionCard({
    super.key,
    required this.message,
    required this.action,
    required this.currentViewerUid,
    this.isBusy = false,
    this.onConfirm,
    this.onCancel,
    this.onEdit,
    this.now,
  });

  final OurAiMessageModel message;
  final OurAiPendingActionModel action;
  final String currentViewerUid;
  final bool isBusy;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;
  final VoidCallback? onEdit;
  final DateTime? now;

  String _formatHourMinute(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStatus = message.actionStatus ?? action.status;
    final currentNow = now ?? DateTime.now();
    final isExpired =
        effectiveStatus == OurAiActionStatus.pending && action.isExpired(currentNow);
    final isTampered = !action.verifyDigest();
    final isRequester = action.requestedByUid == currentViewerUid;

    final Color borderColor;
    final Color badgeBg;
    final Color badgeFg;
    final IconData statusIcon;
    final String statusLabel;

    if (effectiveStatus == OurAiActionStatus.confirmed) {
      borderColor = AppColors.successMint.withValues(alpha: 0.45);
      badgeBg = AppColors.successMint.withValues(alpha: 0.14);
      badgeFg = AppColors.successMint;
      statusIcon = Icons.check_circle_outline_rounded;
      statusLabel = 'Confirmada e salva';
    } else if (effectiveStatus == OurAiActionStatus.cancelled) {
      borderColor = AppColors.borderOf(context);
      badgeBg = AppColors.backgroundOf(context);
      badgeFg = AppColors.textSecondaryOf(context);
      statusIcon = Icons.cancel_outlined;
      statusLabel = 'Cancelada';
    } else if (effectiveStatus == OurAiActionStatus.failed ||
        isExpired ||
        isTampered) {
      borderColor = AppColors.alertCoral.withValues(alpha: 0.5);
      badgeBg = AppColors.alertCoral.withValues(alpha: 0.12);
      badgeFg = AppColors.alertCoral;
      statusIcon = Icons.error_outline_rounded;
      statusLabel = isTampered
          ? 'Bloqueada'
          : (isExpired ? 'Prévia expirada' : 'Falha na operação');
    } else if (action.isDestructive) {
      borderColor = AppColors.alertCoral.withValues(alpha: 0.55);
      badgeBg = AppColors.alertCoral.withValues(alpha: 0.12);
      badgeFg = AppColors.alertCoral;
      statusIcon = Icons.warning_amber_rounded;
      statusLabel = 'Confirmação de exclusão';
    } else {
      borderColor = AppColors.primaryPink.withValues(alpha: 0.35);
      badgeBg = AppColors.badgePinkOf(context);
      badgeFg = AppColors.primaryPink;
      statusIcon = Icons.fact_check_outlined;
      statusLabel = 'Aguardando confirmação';
    }

    final bool canAct = effectiveStatus == OurAiActionStatus.pending &&
        !isExpired &&
        !isTampered &&
        isRequester &&
        !isBusy;

    return Container(
      key: ValueKey('our_ai_pending_action_card_${action.actionId}'),
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.backgroundOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 13, color: badgeFg),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        statusLabel,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: badgeFg,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                action.module.label,
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            action.title,
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (action.summary.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              action.summary,
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
          if (action.isDestructive) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.alertCoral.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.alertCoral.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.delete_forever_rounded,
                    size: 16,
                    color: AppColors.alertCoral,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      action.destructiveWarning ??
                          'Esta operação é permanente (${action.targetRecordLabel ?? 'registro selecionado'}).',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 11.8,
                        fontWeight: FontWeight.w600,
                        height: 1.32,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (action.details.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.surfaceOf(context),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: AppColors.borderOf(context)),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < action.details.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 11,
                        thickness: 0.7,
                        color: AppColors.borderOf(context),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 92,
                          child: Text(
                            action.details[i].label,
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 11.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            action.details[i].value,
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (effectiveStatus == OurAiActionStatus.pending) ...[
            const SizedBox(height: 10),
            if (isTampered)
              const Text(
                'Prévia bloqueada porque os parâmetros foram alterados após a geração.',
                style: TextStyle(
                  color: AppColors.alertCoral,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              )
            else if (isExpired)
              const Text(
                'Esta prévia expirou. Envie a solicitação novamente para gerar uma prévia atualizada.',
                style: TextStyle(
                  color: AppColors.alertCoral,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              )
            else ...[
              Text(
                isRequester
                    ? 'Solicitado por ${action.requestedByName} • Válido até ${_formatHourMinute(action.expiresAt)}'
                    : 'Somente ${action.requestedByName} pode confirmar ou cancelar esta prévia.',
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (canAct &&
                  onEdit != null &&
                  (action.toolName == 'create_finance_expense' ||
                      action.toolName == 'create_finance_income')) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: ValueKey('our_ai_action_edit_${action.actionId}'),
                    onPressed: onEdit,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primaryBlue,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 14),
                    label: const Text(
                      'Editar valores / categoria',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: ValueKey('our_ai_action_cancel_${action.actionId}'),
                      onPressed: canAct ? onCancel : null,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textSecondaryOf(context),
                        side: BorderSide(color: AppColors.borderOf(context)),
                        backgroundColor: AppColors.surfaceOf(context),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Cancelar',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: ElevatedButton(
                      key:
                          ValueKey('our_ai_action_confirm_${action.actionId}'),
                      onPressed: canAct ? onConfirm : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: action.isDestructive
                            ? AppColors.alertCoral
                            : AppColors.primaryPink,
                        foregroundColor: AppColors.surfaceOf(context),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: isBusy
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.surfaceOf(context),
                              ),
                            )
                          : Text(
                              action.isDestructive
                                  ? 'Confirmar exclusão'
                                  : 'Confirmar',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ] else if (effectiveStatus == OurAiActionStatus.confirmed &&
              (action.executionResultMessage ?? '').isNotEmpty) ...[
            const SizedBox(height: 9),
            Text(
              action.executionResultMessage!,
              style: const TextStyle(
                color: AppColors.successMint,
                fontSize: 11.8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ] else if (effectiveStatus == OurAiActionStatus.cancelled) ...[
            const SizedBox(height: 9),
            Text(
              action.executionResultMessage ??
                  'Operação cancelada. Nenhuma alteração foi aplicada.',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
              ),
            ),
          ] else if (effectiveStatus == OurAiActionStatus.failed &&
              (action.errorMessage ?? '').isNotEmpty) ...[
            const SizedBox(height: 9),
            Text(
              action.errorMessage!,
              style: const TextStyle(
                color: AppColors.alertCoral,
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
