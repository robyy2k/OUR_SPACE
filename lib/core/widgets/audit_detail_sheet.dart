import 'package:flutter/material.dart';
import '../models/audited_record.dart';
import '../models/couple_preview_state.dart';
import '../theme/app_colors.dart';
import 'scope_badge.dart';

/// Modal inferior claro e elegante com os metadados de auditoria (criador, última pessoa
/// que realizou alterações e escopo de visibilidade no Firestore).
void showAuditDetailSheet({
  required BuildContext context,
  required String title,
  required String subtitle,
  required AuditMetadata audit,
  required CoupleWorkspaceController controller,
}) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surfaceOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (context) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  ScopeBadge(scope: audit.visibility),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 13,
                ),
              ),
              const Divider(height: 28),
              _DetailLine(
                label: 'Proprietário (ownerUid)',
                value: controller.resolveUserName(audit.ownerUid),
                color: AppColors.textPrimaryOf(context),
              ),
              const SizedBox(height: 10),
              _DetailLine(
                label: 'Criado por (createdBy)',
                value: controller.resolveUserName(audit.createdBy),
                color: AppColors.primaryBlue,
              ),
              const SizedBox(height: 10),
              _DetailLine(
                label: 'Última alteração (updatedBy)',
                value: controller.resolveUserName(audit.updatedBy),
                color: AppColors.primaryPink,
              ),
              const SizedBox(height: 10),
              _DetailLine(
                label: 'Regra Firestore (visibility)',
                value: audit.visibility.firestoreValue,
                color: AppColors.textSecondaryOf(context),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryPink,
                    foregroundColor: AppColors.surfaceOf(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Fechar Inspeção'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.textSecondaryOf(context),
            fontSize: 12.5,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
