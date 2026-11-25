import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/models/our_ai_attachment_model.dart';

/// Cartão visual de anexo sincronizado em mensagens do chat Individual ou Compartilhado.
///
/// Distingue honestamente arquivo salvo apenas no cache local de quem enviou versus
/// metadados e texto extraído sincronizados com o parceiro (sem Firebase Storage e sem
/// botões falsos de download).
class OurAiAttachmentCard extends StatelessWidget {
  const OurAiAttachmentCard({
    super.key,
    required this.attachment,
    required this.isSentByCurrentViewer,
    required this.senderName,
    required this.isSharedThread,
  });

  final OurAiAttachmentModel attachment;
  final bool isSentByCurrentViewer;
  final String senderName;
  final bool isSharedThread;

  @override
  Widget build(BuildContext context) {
    final thumbBytes = _tryDecodeThumb(attachment.microThumbnailBase64);
    final hasExtractedText = attachment.extractedText.trim().isNotEmpty;
    final metaParts = <String>[
      attachment.kind.label,
      attachment.formattedByteSize,
      if (attachment.pageCount != null && attachment.pageCount! > 0)
        '${attachment.processedPages ?? attachment.pageCount}/${attachment.pageCount} pág.',
      if (attachment.sheetSummaries.isNotEmpty)
        '${attachment.sheetSummaries.length} aba(s)',
    ];

    final syncLabel = isSentByCurrentViewer
        ? 'Original salvo localmente neste aparelho'
        : isSharedThread
            ? 'Metadados e conteúdo extraído sincronizados (original fica no aparelho de $senderName)'
            : 'Anexo armazenado localmente';

    return Container(
      key: ValueKey('our_ai_attachment_card_${attachment.id}'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.backgroundOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (thumbBytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    thumbBytes,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _kindIconBox(context, attachment.kind),
                  ),
                )
              else
                _kindIconBox(context, attachment.kind),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      attachment.fileName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      metaParts.join(' • '),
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
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.surfaceOf(context),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.borderOf(context)),
            ),
            child: Row(
              children: [
                Icon(
                  isSentByCurrentViewer
                      ? Icons.smartphone_rounded
                      : Icons.sync_alt_rounded,
                  size: 13,
                  color: AppColors.textSecondaryOf(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    syncLabel,
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (attachment.truncated && attachment.truncationReason != null) ...[
            const SizedBox(height: 6),
            Text(
              attachment.truncationReason!,
              style: const TextStyle(
                color: AppColors.warningAmber,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (hasExtractedText || thumbBytes != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('our_ai_attachment_inspect_${attachment.id}'),
                onPressed: () => _showDetailsSheet(context, thumbBytes),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryBlue,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: Icon(
                  hasExtractedText
                      ? Icons.article_outlined
                      : Icons.visibility_outlined,
                  size: 15,
                ),
                label: Text(
                  hasExtractedText
                      ? 'Ver conteúdo extraído'
                      : 'Ver prévia sincronizada',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kindIconBox(BuildContext context, OurAiAttachmentKind kind) {
    final icon = switch (kind) {
      OurAiAttachmentKind.image => Icons.image_rounded,
      OurAiAttachmentKind.pdf => Icons.picture_as_pdf_rounded,
      OurAiAttachmentKind.spreadsheet => Icons.table_chart_rounded,
      OurAiAttachmentKind.document => Icons.description_rounded,
    };
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Icon(icon, size: 22, color: AppColors.primaryBlue),
    );
  }

  void _showDetailsSheet(BuildContext context, Uint8List? thumbBytes) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          attachment.fileName,
                          style: TextStyle(
                            color: AppColors.textPrimaryOf(context),
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  Text(
                    '${attachment.kind.label} • ${attachment.formattedByteSize} • Motor: ${attachment.extractionEngine}',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (thumbBytes != null) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(
                        thumbBytes,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ],
                  if (attachment.sheetSummaries.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Abas identificadas',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final sheet in attachment.sheetSummaries)
                      Text(
                        '• ${sheet.name}: ${sheet.totalRowCount} linha(s) × ${sheet.totalColumnCount} coluna(s)',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 12,
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Conteúdo extraído localmente',
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: SelectableText(
                      attachment.extractedText.trim().isEmpty
                          ? 'Nenhum texto legível extraído deste anexo.'
                          : attachment.extractedText,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
