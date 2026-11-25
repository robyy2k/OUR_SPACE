import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/models/our_ai_attachment_model.dart';
import '../../data/services/our_ai_attachment_native_channel.dart';
import '../../data/services/our_ai_attachment_processor_service.dart';

/// Barra de prévia pré-envio e indicador de processamento local de anexo.
class OurAiAttachmentPreviewBar extends StatelessWidget {
  const OurAiAttachmentPreviewBar({
    super.key,
    required this.isProcessing,
    this.processingSource,
    this.bundle,
    this.onRemove,
  });

  final bool isProcessing;
  final OurAiAttachmentPickerSource? processingSource;
  final OurAiProcessedAttachmentBundle? bundle;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    if (!isProcessing && bundle == null) {
      return const SizedBox.shrink();
    }

    if (isProcessing) {
      final label = switch (processingSource) {
        OurAiAttachmentPickerSource.camera =>
          'Processando foto capturada e extraindo texto localmente...',
        OurAiAttachmentPickerSource.gallery =>
          'Preparando imagem e lendo texto no dispositivo...',
        OurAiAttachmentPickerSource.document =>
          'Lendo arquivo localmente no dispositivo...',
        null => 'Processando anexo localmente...',
      };
      return Container(
        key: const ValueKey('our_ai_attachment_processing_bar'),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.badgeBlueOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primaryBlue,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final att = bundle!.attachment;
    final metaParts = <String>[
      att.kind.label,
      att.formattedByteSize,
      if (att.pageCount != null && att.pageCount! > 0)
        '${att.processedPages ?? att.pageCount}/${att.pageCount} pág.',
      if (att.sheetSummaries.isNotEmpty) '${att.sheetSummaries.length} aba(s)',
    ];
    final hasText = att.extractedText.trim().isNotEmpty;

    return Container(
      key: const ValueKey('our_ai_attachment_preview_bar'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.backgroundOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primaryPink.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          _buildLeadingThumb(context, att),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  att.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${metaParts.join(' • ')} • ${hasText ? 'Texto extraído pronto' : 'Sem texto OCR'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('our_ai_remove_pending_attachment'),
            onPressed: onRemove,
            tooltip: 'Remover anexo',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: AppColors.textSecondaryOf(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeadingThumb(BuildContext context, OurAiAttachmentModel att) {
    final decoded = _tryDecodeThumb(att.microThumbnailBase64);
    if (decoded != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          decoded,
          width: 40,
          height: 40,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _iconBadge(context, att.kind),
        ),
      );
    }
    return _iconBadge(context, att.kind);
  }

  Widget _iconBadge(BuildContext context, OurAiAttachmentKind kind) {
    final icon = switch (kind) {
      OurAiAttachmentKind.image => Icons.image_rounded,
      OurAiAttachmentKind.pdf => Icons.picture_as_pdf_rounded,
      OurAiAttachmentKind.spreadsheet => Icons.table_chart_rounded,
      OurAiAttachmentKind.document => Icons.description_rounded,
    };
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Icon(icon, size: 20, color: AppColors.primaryBlue),
    );
  }

  static Uint8List? _tryDecodeThumb(String? b64) {
    if (b64 == null || b64.trim().isEmpty) return null;
    try {
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }
}
