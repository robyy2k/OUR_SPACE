import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/models/our_ai_attachment_model.dart';
import '../../data/models/our_ai_message_model.dart';
import '../../data/models/our_ai_pending_action_model.dart';
import 'our_ai_attachment_card.dart';
import 'our_ai_pending_action_card.dart';

/// Balão de mensagem da OUR AI com diferenciação visual clara entre:
/// - Integrante Azul
/// - Integrante Rosa
/// - Assistente OUR AI (com selo de modo simulado quando aplicável)
class OurAiMessageBubble extends StatelessWidget {
  const OurAiMessageBubble({
    super.key,
    required this.message,
    required this.currentViewerUid,
    this.isSharedThread = false,
    this.isRetryableError = false,
    this.onRetry,
    this.isActionBusy,
    this.onConfirmAction,
    this.onCancelAction,
    this.onEditAction,
    this.now,
  });

  final OurAiMessageModel message;
  final String currentViewerUid;
  final bool isSharedThread;
  final bool isRetryableError;
  final VoidCallback? onRetry;
  final bool Function(String actionId)? isActionBusy;
  final ValueChanged<OurAiMessageModel>? onConfirmAction;
  final ValueChanged<OurAiMessageModel>? onCancelAction;
  final ValueChanged<OurAiMessageModel>? onEditAction;
  final DateTime? now;

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final isAi = message.isFromAi;
    final isMine = !isAi && message.senderUid == currentViewerUid;

    final Color bubbleBg = isAi
        ? AppColors.surfaceOf(context)
        : (message.isBluePartner ? AppColors.badgeBlueOf(context) : AppColors.badgePinkOf(context));

    final Color accentColor = isAi
        ? AppColors.primaryPink
        : (message.isBluePartner
            ? AppColors.primaryBlue
            : AppColors.primaryPink);

    final Alignment alignment =
        isMine ? Alignment.centerRight : Alignment.centerLeft;

    final BorderRadius radius = BorderRadius.only(
      topLeft: const Radius.circular(20),
      topRight: const Radius.circular(20),
      bottomLeft: Radius.circular(isMine ? 20 : 6),
      bottomRight: Radius.circular(isMine ? 6 : 20),
    );

    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82 > 340
              ? 340
              : MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          decoration: BoxDecoration(
            color: bubbleBg,
            boxShadow: AppColors.softCardShadow,
            borderRadius: radius,
            border: Border.all(
              color: accentColor.withValues(alpha: isAi ? 0.24 : 0.30),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isAi ? Icons.auto_awesome_rounded : Icons.person_rounded,
                    size: 13.5,
                    color: accentColor,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      isAi
                          ? 'OUR AI'
                          : (isMine
                              ? '${message.senderName} (Você)'
                              : message.senderName),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatTime(message.createdAt),
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (isAi) ...[
                const SizedBox(height: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: message.isSimulatedResponse
                        ? AppColors.backgroundOf(context)
                        : AppColors.badgeBlueOf(context).withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: message.isSimulatedResponse
                          ? AppColors.borderOf(context)
                          : AppColors.primaryBlue.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Text(
                    message.isSimulatedResponse
                        ? 'Simulado • ${message.tokenUsage?.model ?? 'gpt-6-luna'}'
                        : (message.tokenUsage?.model ?? 'gpt-6-luna'),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TextStyle(
                      color: message.isSimulatedResponse
                          ? AppColors.textSecondaryOf(context)
                          : AppColors.primaryBlue,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              if (!isAi && isSharedThread && message.aiRequested) ...[
                const SizedBox(height: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceOf(context).withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 10,
                        color: accentColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Chamou a OUR AI',
                        style: TextStyle(
                          color: accentColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 7),
              Text(
                message.text,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 13.5,
                  height: 1.42,
                ),
              ),
              if (message.attachmentJson != null) ...[
                Builder(
                  builder: (_) {
                    final parsedAttachment =
                        OurAiAttachmentModel.tryFromJsonString(
                      message.attachmentJson,
                    );
                    if (parsedAttachment == null) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: OurAiAttachmentCard(
                        attachment: parsedAttachment,
                        isSentByCurrentViewer:
                            !isAi && message.senderUid == currentViewerUid,
                        senderName: message.senderName,
                        isSharedThread: isSharedThread,
                      ),
                    );
                  },
                ),
              ],
              if (message.pendingActionJson != null) ...[
                Builder(
                  builder: (_) {
                    final pending = OurAiPendingActionModel.tryFromJsonString(
                      message.pendingActionJson,
                    );
                    if (pending == null) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: OurAiPendingActionCard(
                        message: message,
                        action: pending,
                        currentViewerUid: currentViewerUid,
                        now: now,
                        isBusy: isActionBusy?.call(pending.actionId) ?? false,
                        onConfirm: onConfirmAction == null
                            ? null
                            : () => onConfirmAction!(message),
                        onCancel: onCancelAction == null
                            ? null
                            : () => onCancelAction!(message),
                        onEdit: onEditAction == null
                            ? null
                            : () => onEditAction!(message),
                      ),
                    );
                  },
                ),
              ],
              if (isRetryableError && onRetry != null) ...[
                const SizedBox(height: 10),
                InkWell(
                  onTap: onRetry,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceOf(context),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppColors.alertCoral.withValues(alpha: 0.5),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.refresh_rounded,
                          size: 14,
                          color: AppColors.alertCoral,
                        ),
                        SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'Tentar chamar OUR AI novamente',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.alertCoral,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
