import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../../planning/data/services/schedule_ocr_service.dart';
import '../models/our_ai_attachment_model.dart';
import '../models/our_ai_message_model.dart';
import 'our_ai_attachment_native_channel.dart';
import 'our_ai_spreadsheet_document_parser.dart';

/// Resultado completo do processamento local de um anexo antes de qualquer
/// persistência no Firestore ou envio ao Gateway.
class OurAiProcessedAttachmentBundle {
  const OurAiProcessedAttachmentBundle({
    required this.attachment,
    this.localFilePath,
    this.reconstructedLines = const [],
    this.structuredLines = const [],
    this.inMemoryGatewayImageBase64,
    this.inMemoryGatewayImageMime,
  });

  /// Modelo validado (<= 32 KB em JSON, texto <= 6.000 chars, sem binários grandes).
  final OurAiAttachmentModel attachment;

  /// Caminho absoluto privado no dispositivo (nunca enviado ao Firestore).
  final String? localFilePath;

  /// Linhas reconstruídas espacialmente (úteis para parser de escalas/tabelas na Fase 5B).
  final List<String> reconstructedLines;
  final List<OcrStructuredLine> structuredLines;

  /// Base64 comprimido mantido exclusivamente em memória para envio pontual ao Gateway.
  final String? inMemoryGatewayImageBase64;
  final String? inMemoryGatewayImageMime;
}

/// Serviço orquestrador da Subfase 5A para aquisição e extração 100% local de anexos:
/// - Fotos (câmera full-res com FileProvider / galeria SAF) via ML Kit com `boundingBox`.
/// - PDFs (até 6 páginas) via `PdfRenderer` + ML Kit, com liberação imediata de bitmaps.
/// - Planilhas e documentos (`XLSX`, `ODS`, `CSV`, `TSV`, `DOCX`, `TXT`) em Isolate.
/// - Cache privado identificado por SHA-256 e limpeza segura baseada em referências.
class OurAiAttachmentProcessorService {
  OurAiAttachmentProcessorService({
    OurAiAttachmentNativeChannel? nativeChannel,
    OurAiSpreadsheetDocumentParser? documentParser,
    Future<Uint8List> Function(String filePath)? readFileBytesFn,
  })  : _nativeChannel = nativeChannel ?? OurAiAttachmentNativeChannel(),
        _documentParser =
            documentParser ?? const OurAiSpreadsheetDocumentParser(),
        _readFileBytes =
            readFileBytesFn ?? ((path) => File(path).readAsBytes());

  final OurAiAttachmentNativeChannel _nativeChannel;
  final OurAiSpreadsheetDocumentParser _documentParser;
  final Future<Uint8List> Function(String filePath) _readFileBytes;

  static String buildStorageSubdir({
    required String coupleId,
    required OurAiThreadKind threadKind,
  }) {
    final safeCouple = coupleId
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final effectiveCouple = safeCouple.isEmpty ? 'demo' : safeCouple;
    return '${effectiveCouple}_${threadKind.firestoreValue}';
  }

  /// Seleciona arquivo pelo canal nativo Android (Câmera full-res, Galeria ou SAF)
  /// e executa toda a extração localmente dentro dos limites seguros.
  Future<OurAiProcessedAttachmentBundle?> pickAndProcessAttachment({
    required OurAiAttachmentPickerSource source,
    required String coupleId,
    required OurAiThreadKind threadKind,
    bool includeMicroThumbnail = true,
    bool prepareGatewayImage = false,
    DateTime? now,
  }) async {
    final picked = await _nativeChannel.pickAttachmentFile(
      source: source,
      storageSubdir: buildStorageSubdir(
        coupleId: coupleId,
        threadKind: threadKind,
      ),
    );
    if (picked == null) return null;

    return processPickedFile(
      picked,
      includeMicroThumbnail: includeMicroThumbnail,
      prepareGatewayImage: prepareGatewayImage,
      now: now,
    );
  }

  /// Processa um arquivo já copiado para o cache privado do dispositivo.
  Future<OurAiProcessedAttachmentBundle> processPickedFile(
    NativePickedAttachmentFile picked, {
    bool includeMicroThumbnail = true,
    bool prepareGatewayImage = false,
    DateTime? now,
  }) async {
    if (picked.byteSize <= 0 || picked.byteSize > kOurAiMaxAttachmentBytes) {
      throw const OurAiAttachmentException(
        code: 'FILE_TOO_LARGE',
        message: 'O anexo excede o limite inicial de 10 MB.',
      );
    }

    final timestamp = now ?? DateTime.now();
    switch (picked.kind) {
      case OurAiAttachmentKind.image:
        return _processImageFile(
          picked,
          includeMicroThumbnail: includeMicroThumbnail,
          prepareGatewayImage: prepareGatewayImage,
          now: timestamp,
        );
      case OurAiAttachmentKind.pdf:
        return _processPdfFile(picked, now: timestamp);
      case OurAiAttachmentKind.spreadsheet:
      case OurAiAttachmentKind.document:
        return _processStructuredFile(picked, now: timestamp);
    }
  }

  Future<OurAiProcessedAttachmentBundle> _processImageFile(
    NativePickedAttachmentFile picked, {
    required bool includeMicroThumbnail,
    required bool prepareGatewayImage,
    required DateTime now,
  }) async {
    final ocr = await _nativeChannel.recognizeImageWithSpatialOcr(
      picked.filePath,
    );

    final reconstructedLines = ocr.structuredLines.isNotEmpty
        ? ScheduleOcrSpatialReconstructor.reconstructLines(
            ocr.structuredLines,
            columnSeparator: ' | ',
          )
        : ocr.lines
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();

    final fullExtractedText = reconstructedLines.isNotEmpty
        ? reconstructedLines.join('\n')
        : ocr.rawText.trim();

    String? microThumb;
    String? gatewayImageB64;
    String? gatewayImageMime;
    final warnings = <String>[];

    if (includeMicroThumbnail || prepareGatewayImage) {
      try {
        final prepared = await _nativeChannel.prepareImageForGateway(
          picked.filePath,
          includeMicroThumbnail: includeMicroThumbnail,
        );
        if (includeMicroThumbnail) {
          microThumb = prepared.microThumbnailBase64;
        }
        if (prepareGatewayImage && prepared.base64Data.isNotEmpty) {
          gatewayImageB64 = prepared.base64Data;
          gatewayImageMime = prepared.mimeType;
        }
      } catch (_) {
        warnings.add(
          'Não foi possível gerar miniatura compacta; o texto extraído foi preservado.',
        );
      }
    }

    if (fullExtractedText.isEmpty) {
      warnings.add('Nenhum texto legível foi detectado na imagem.');
    }

    final status = fullExtractedText.isEmpty
        ? OurAiAttachmentExtractionStatus.partial
        : OurAiAttachmentExtractionStatus.ready;

    final model = OurAiAttachmentModel.createValidated(
      id: 'att_${picked.sha256.substring(0, 12)}_${now.millisecondsSinceEpoch}',
      fileName: picked.fileName,
      mimeType: picked.mimeType,
      kind: OurAiAttachmentKind.image,
      byteSize: picked.byteSize,
      sha256: picked.sha256,
      localCacheRelativePath: picked.relativePath,
      extractionStatus: status,
      extractionEngine: ocr.engine,
      extractedText: fullExtractedText,
      createdAt: now,
      spatialLineCount: reconstructedLines.length,
      imageWidth: ocr.imageWidth > 0 ? ocr.imageWidth : null,
      imageHeight: ocr.imageHeight > 0 ? ocr.imageHeight : null,
      warnings: warnings,
      microThumbnailBase64: microThumb,
    );

    return OurAiProcessedAttachmentBundle(
      attachment: model,
      localFilePath: picked.filePath,
      reconstructedLines: reconstructedLines,
      structuredLines: ocr.structuredLines,
      inMemoryGatewayImageBase64: gatewayImageB64,
      inMemoryGatewayImageMime: gatewayImageMime,
    );
  }

  Future<OurAiProcessedAttachmentBundle> _processPdfFile(
    NativePickedAttachmentFile picked, {
    required DateTime now,
  }) async {
    final pdf = await _nativeChannel.extractPdfWithOcr(
      picked.filePath,
      maxPages: kOurAiMaxPdfPages,
    );

    final warnings = <String>[];
    if (pdf.truncated) {
      warnings.add(
        'PDF possui ${pdf.totalPages} páginas; análise inicial limitada às primeiras ${pdf.processedPages} páginas.',
      );
    }

    final allLines = <String>[];
    final allStructuredLines = <OcrStructuredLine>[];
    final textBuffer = StringBuffer();

    for (final page in pdf.pages) {
      final pageLines = page.structuredLines.isNotEmpty
          ? ScheduleOcrSpatialReconstructor.reconstructLines(
              page.structuredLines,
              columnSeparator: ' | ',
            )
          : page.rawText
              .split(RegExp(r'\r?\n'))
              .map((l) => l.trim())
              .where((l) => l.isNotEmpty)
              .toList();

      allLines.addAll(pageLines);
      allStructuredLines.addAll(page.structuredLines);

      if (pageLines.isNotEmpty &&
          textBuffer.length < kOurAiMaxExtractedTextChars) {
        if (pdf.pages.length > 1) {
          textBuffer.writeln('[Página ${page.pageNumber}]');
        }
        textBuffer.writeln(pageLines.join('\n'));
      }
    }

    final extractedText = textBuffer.toString().trim();
    if (extractedText.isEmpty) {
      warnings.add('Nenhum texto legível foi encontrado nas páginas analisadas do PDF.');
    }

    final model = OurAiAttachmentModel.createValidated(
      id: 'att_${picked.sha256.substring(0, 12)}_${now.millisecondsSinceEpoch}',
      fileName: picked.fileName,
      mimeType: picked.mimeType,
      kind: OurAiAttachmentKind.pdf,
      byteSize: picked.byteSize,
      sha256: picked.sha256,
      localCacheRelativePath: picked.relativePath,
      extractionStatus: extractedText.isEmpty
          ? OurAiAttachmentExtractionStatus.partial
          : OurAiAttachmentExtractionStatus.ready,
      extractionEngine: pdf.engine,
      extractedText: extractedText,
      createdAt: now,
      pageCount: pdf.totalPages,
      processedPages: pdf.processedPages,
      truncated: pdf.truncated,
      truncationReason: pdf.truncated
          ? 'Limitado inicialmente às primeiras $kOurAiMaxPdfPages páginas.'
          : null,
      spatialLineCount: allLines.length,
      warnings: warnings,
    );

    return OurAiProcessedAttachmentBundle(
      attachment: model,
      localFilePath: picked.filePath,
      reconstructedLines: allLines,
      structuredLines: allStructuredLines,
    );
  }

  Future<OurAiProcessedAttachmentBundle> _processStructuredFile(
    NativePickedAttachmentFile picked, {
    required DateTime now,
  }) async {
    final bytes = await _readFileBytes(picked.filePath);
    if (bytes.isEmpty) {
      throw const OurAiAttachmentException(
        code: 'EMPTY_FILE',
        message: 'O arquivo selecionado está vazio.',
      );
    }
    if (bytes.length > kOurAiMaxAttachmentBytes) {
      throw const OurAiAttachmentException(
        code: 'FILE_TOO_LARGE',
        message: 'O arquivo excede o limite inicial de 10 MB.',
      );
    }

    final parsed = await _documentParser.parseBytesInBackground(
      bytes: bytes,
      fileName: picked.fileName,
      mimeType: picked.mimeType,
    );

    final model = OurAiAttachmentModel.createValidated(
      id: 'att_${picked.sha256.substring(0, 12)}_${now.millisecondsSinceEpoch}',
      fileName: picked.fileName,
      mimeType: picked.mimeType,
      kind: parsed.kind,
      byteSize: picked.byteSize,
      sha256: picked.sha256,
      localCacheRelativePath: picked.relativePath,
      extractionStatus: parsed.status,
      extractionEngine: parsed.extractionEngine,
      extractedText: parsed.extractedText,
      createdAt: now,
      sheetSummaries: parsed.sheetSummaries,
      truncated: parsed.truncated,
      truncationReason: parsed.truncationReason,
      warnings: parsed.warnings,
    );

    return OurAiProcessedAttachmentBundle(
      attachment: model,
      localFilePath: picked.filePath,
      reconstructedLines: parsed.extractedText
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList(),
    );
  }

  /// Processa bytes diretamente em memória/diretório privado (planilhas e docs),
  /// calculando SHA-256 e persistindo somente o arquivo original em cache local privado.
  Future<OurAiProcessedAttachmentBundle> processBytesInPrivateCache({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    required String coupleId,
    required OurAiThreadKind threadKind,
    Directory? cacheRootDirectory,
    DateTime? now,
  }) async {
    if (bytes.isEmpty) {
      throw const OurAiAttachmentException(
        code: 'EMPTY_FILE',
        message: 'O arquivo está vazio.',
      );
    }
    if (bytes.length > kOurAiMaxAttachmentBytes) {
      throw const OurAiAttachmentException(
        code: 'FILE_TOO_LARGE',
        message: 'O arquivo excede o limite inicial de 10 MB.',
      );
    }

    final digest = sha256.convert(bytes).toString();
    final subdir = buildStorageSubdir(
      coupleId: coupleId,
      threadKind: threadKind,
    );
    final safeName = fileName
        .trim()
        .replaceAll(RegExp(r'[/\\:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ');
    final cachedFileName =
        '${digest.substring(0, 12)}_${safeName.isEmpty ? 'anexo' : safeName}';
    final relPath = '$subdir/$cachedFileName';

    String? savedPath;
    if (cacheRootDirectory != null) {
      final targetDir = Directory(
        '${cacheRootDirectory.path}${Platform.pathSeparator}$subdir',
      );
      await targetDir.create(recursive: true);
      final targetFile = File(
        '${targetDir.path}${Platform.pathSeparator}$cachedFileName',
      );
      await targetFile.writeAsBytes(bytes, flush: true);
      savedPath = targetFile.path;
    }

    final timestamp = now ?? DateTime.now();
    final parsed = await _documentParser.parseBytesInBackground(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
    );

    final model = OurAiAttachmentModel.createValidated(
      id: 'att_${digest.substring(0, 12)}_${timestamp.millisecondsSinceEpoch}',
      fileName: fileName,
      mimeType: mimeType,
      kind: parsed.kind,
      byteSize: bytes.length,
      sha256: digest,
      localCacheRelativePath: relPath,
      extractionStatus: parsed.status,
      extractionEngine: parsed.extractionEngine,
      extractedText: parsed.extractedText,
      createdAt: timestamp,
      sheetSummaries: parsed.sheetSummaries,
      truncated: parsed.truncated,
      truncationReason: parsed.truncationReason,
      warnings: parsed.warnings,
    );

    return OurAiProcessedAttachmentBundle(
      attachment: model,
      localFilePath: savedPath,
      reconstructedLines: parsed.extractedText
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList(),
    );
  }

  /// Coleta todas as referências válidas de cache presentes em mensagens da OUR AI.
  static Set<String> collectValidReferencedCachePaths(
    Iterable<OurAiMessageModel> messages,
  ) {
    final refs = <String>{};
    for (final msg in messages) {
      final parsed = OurAiAttachmentModel.tryFromJsonString(msg.attachmentJson);
      if (parsed != null && parsed.localCacheRelativePath.trim().isNotEmpty) {
        refs.add(parsed.localCacheRelativePath.trim().replaceAll('\\', '/'));
      }
    }
    return refs;
  }

  /// Executa limpeza segura do cache privado SOMENTE quando ambos os históricos
  /// (Individual e Compartilhado) estiverem carregados e verificando todas as
  /// referências válidas antes de remover qualquer arquivo local.
  Future<NativeCachePruneReport> pruneUnusedCacheIfSafe({
    required List<OurAiMessageModel> privateMessages,
    required List<OurAiMessageModel> sharedMessages,
    required bool isPrivateThreadLoaded,
    required bool isSharedThreadLoaded,
  }) async {
    if (!isPrivateThreadLoaded || !isSharedThreadLoaded) {
      return const NativeCachePruneReport(deletedCount: 0, freedBytes: 0);
    }

    final validRefs = <String>{
      ...collectValidReferencedCachePaths(privateMessages),
      ...collectValidReferencedCachePaths(sharedMessages),
    };

    return _nativeChannel.prunePrivateAttachmentCache(
      keepRelativePaths: validRefs.toList(),
    );
  }
}
