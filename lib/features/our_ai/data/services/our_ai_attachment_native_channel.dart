import 'package:flutter/services.dart';

import '../../../planning/data/services/schedule_ocr_service.dart';
import '../models/our_ai_attachment_model.dart';

typedef OurAiNativeMethodInvoker = Future<dynamic> Function(
  String method, [
  dynamic arguments,
]);

enum OurAiAttachmentPickerSource {
  camera('camera'),
  gallery('gallery'),
  document('document');

  const OurAiAttachmentPickerSource(this.nativeMode);
  final String nativeMode;
}

class NativePickedAttachmentFile {
  const NativePickedAttachmentFile({
    required this.filePath,
    required this.relativePath,
    required this.fileName,
    required this.mimeType,
    required this.byteSize,
    required this.sha256,
    required this.kind,
  });

  final String filePath;
  final String relativePath;
  final String fileName;
  final String mimeType;
  final int byteSize;
  final String sha256;
  final OurAiAttachmentKind kind;
}

class NativeSpatialOcrResult {
  const NativeSpatialOcrResult({
    required this.rawText,
    required this.lines,
    required this.structuredLines,
    required this.imageWidth,
    required this.imageHeight,
    required this.imagePath,
    required this.engine,
  });

  final String rawText;
  final List<String> lines;
  final List<OcrStructuredLine> structuredLines;
  final int imageWidth;
  final int imageHeight;
  final String imagePath;
  final String engine;
}

class NativePdfOcrPageResult {
  const NativePdfOcrPageResult({
    required this.pageNumber,
    required this.rawText,
    required this.structuredLines,
    required this.imageWidth,
    required this.imageHeight,
  });

  final int pageNumber;
  final String rawText;
  final List<OcrStructuredLine> structuredLines;
  final int imageWidth;
  final int imageHeight;
}

class NativePdfOcrResult {
  const NativePdfOcrResult({
    required this.totalPages,
    required this.processedPages,
    required this.truncated,
    required this.pages,
    required this.engine,
  });

  final int totalPages;
  final int processedPages;
  final bool truncated;
  final List<NativePdfOcrPageResult> pages;
  final String engine;
}

class NativePreparedGatewayImage {
  const NativePreparedGatewayImage({
    required this.mimeType,
    required this.base64Data,
    required this.width,
    required this.height,
    required this.jpegQuality,
    this.microThumbnailBase64,
  });

  final String mimeType;
  final String base64Data;
  final int width;
  final int height;
  final int jpegQuality;
  final String? microThumbnailBase64;
}

class NativeCachedAttachmentEntry {
  const NativeCachedAttachmentEntry({
    required this.relativePath,
    required this.filePath,
    required this.byteSize,
    required this.lastModifiedMs,
  });

  final String relativePath;
  final String filePath;
  final int byteSize;
  final int lastModifiedMs;
}

class NativeCachePruneReport {
  const NativeCachePruneReport({
    required this.deletedCount,
    required this.freedBytes,
  });

  final int deletedCount;
  final int freedBytes;
}

/// Ponte Flutter <-> Android nativo (SAF, FileProvider full-res, PdfRenderer,
/// ML Kit com `boundingBox`, compressão segura e cache privado).
class OurAiAttachmentNativeChannel {
  OurAiAttachmentNativeChannel({
    OurAiNativeMethodInvoker? invoker,
  }) : _invoke = invoker ?? _defaultInvoke;

  static const MethodChannel _channel = MethodChannel(
    'br.com.ourspace.our_space/planning_native',
  );

  static Future<dynamic> _defaultInvoke(String method, [dynamic arguments]) {
    return _channel.invokeMethod<dynamic>(method, arguments);
  }

  final OurAiNativeMethodInvoker _invoke;

  Future<NativePickedAttachmentFile?> pickAttachmentFile({
    required OurAiAttachmentPickerSource source,
    required String storageSubdir,
    List<String>? allowedMimeTypes,
  }) async {
    try {
      final raw = await _invoke('pickAttachmentFile', {
        'mode': source.nativeMode,
        'storageSubdir': storageSubdir,
        'allowedMimeTypes': ?allowedMimeTypes,
      });
      if (raw is! Map) return null;
      if (raw['cancelled'] == true) return null;

      final byteSize = (raw['byteSize'] as num?)?.toInt() ?? 0;
      if (byteSize <= 0 || byteSize > kOurAiMaxAttachmentBytes) {
        throw const OurAiAttachmentException(
          code: 'FILE_TOO_LARGE',
          message: 'O arquivo excede o limite inicial de 10 MB.',
        );
      }

      final filePath = (raw['filePath'] as String?) ?? '';
      final relPath = (raw['relativePath'] as String?) ?? '';
      final sha256 = (raw['sha256'] as String?) ?? '';
      if (filePath.isEmpty || relPath.isEmpty || sha256.length != 64) {
        throw const OurAiAttachmentException(
          code: 'NATIVE_STORAGE_ERROR',
          message: 'Não foi possível validar o armazenamento privado do arquivo.',
        );
      }

      return NativePickedAttachmentFile(
        filePath: filePath,
        relativePath: relPath,
        fileName: (raw['fileName'] as String?) ?? 'anexo',
        mimeType:
            (raw['mimeType'] as String?) ?? 'application/octet-stream',
        byteSize: byteSize,
        sha256: sha256,
        kind: OurAiAttachmentKind.fromString(raw['kind'] as String?),
      );
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  Future<NativeSpatialOcrResult> recognizeImageWithSpatialOcr(
    String filePath,
  ) async {
    try {
      final raw = await _invoke('recognizeTextFromFilePath', {
        'filePath': filePath,
      });
      if (raw is! Map) {
        throw const OurAiAttachmentException(
          code: 'OCR_EMPTY_RESPONSE',
          message: 'O reconhecedor local não retornou dados.',
        );
      }
      return _parseSpatialOcrMap(raw, fallbackPath: filePath);
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  Future<NativePdfOcrResult> extractPdfWithOcr(
    String filePath, {
    int maxPages = kOurAiMaxPdfPages,
  }) async {
    final safeMax = maxPages.clamp(1, kOurAiMaxPdfPages);
    try {
      final raw = await _invoke('extractPdfWithOcr', {
        'filePath': filePath,
        'maxPages': safeMax,
      });
      if (raw is! Map) {
        throw const OurAiAttachmentException(
          code: 'INVALID_OR_CORRUPTED_PDF',
          message: 'O leitor de PDF não retornou conteúdo válido.',
        );
      }

      final totalPages = (raw['totalPages'] as num?)?.toInt() ?? 0;
      final processedPages = (raw['processedPages'] as num?)?.toInt() ?? 0;
      final truncated = (raw['truncated'] as bool?) ??
          (totalPages > processedPages);
      final rawPages = (raw['pages'] as List<dynamic>?) ?? const [];

      final pages = <NativePdfOcrPageResult>[];
      for (int i = 0; i < rawPages.length; i++) {
        final item = rawPages[i];
        if (item is! Map) continue;
        final parsed = _parseSpatialOcrMap(item, fallbackPath: filePath);
        pages.add(
          NativePdfOcrPageResult(
            pageNumber: (item['pageNumber'] as num?)?.toInt() ?? (i + 1),
            rawText: parsed.rawText,
            structuredLines: parsed.structuredLines,
            imageWidth: parsed.imageWidth,
            imageHeight: parsed.imageHeight,
          ),
        );
      }

      return NativePdfOcrResult(
        totalPages: totalPages,
        processedPages: processedPages.clamp(0, kOurAiMaxPdfPages),
        truncated: truncated,
        pages: pages,
        engine:
            (raw['engine'] as String?) ?? 'android_pdf_renderer_mlkit',
      );
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  Future<NativePreparedGatewayImage> prepareImageForGateway(
    String filePath, {
    int maxDimension = 1280,
    int jpegQuality = 80,
    int maxBase64Chars = 1000000,
    bool includeMicroThumbnail = true,
  }) async {
    try {
      final raw = await _invoke('prepareImageForGateway', {
        'filePath': filePath,
        'maxDimension': maxDimension,
        'jpegQuality': jpegQuality,
        'maxBase64Chars': maxBase64Chars,
        'includeMicroThumbnail': includeMicroThumbnail,
      });
      if (raw is! Map) {
        throw const OurAiAttachmentException(
          code: 'IMAGE_PREP_FAILED',
          message: 'Falha ao preparar imagem comprimida.',
        );
      }
      final thumb = raw['microThumbnailBase64'] as String?;
      return NativePreparedGatewayImage(
        mimeType: (raw['mimeType'] as String?) ?? 'image/jpeg',
        base64Data: (raw['base64Data'] as String?) ?? '',
        width: (raw['width'] as num?)?.toInt() ?? 0,
        height: (raw['height'] as num?)?.toInt() ?? 0,
        jpegQuality: (raw['jpegQuality'] as num?)?.toInt() ?? jpegQuality,
        microThumbnailBase64: (thumb != null &&
                thumb.length <= kOurAiMaxMicroThumbnailChars)
            ? thumb
            : null,
      );
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  Future<List<NativeCachedAttachmentEntry>> listPrivateCachedAttachments() async {
    try {
      final raw = await _invoke('listPrivateCachedAttachments');
      if (raw is! Map) return const [];
      final list = (raw['files'] as List<dynamic>?) ?? const [];
      return list
          .whereType<Map>()
          .map(
            (m) => NativeCachedAttachmentEntry(
              relativePath: (m['relativePath'] as String?) ?? '',
              filePath: (m['filePath'] as String?) ?? '',
              byteSize: (m['byteSize'] as num?)?.toInt() ?? 0,
              lastModifiedMs: (m['lastModifiedMs'] as num?)?.toInt() ?? 0,
            ),
          )
          .where((e) => e.relativePath.isNotEmpty)
          .toList();
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  Future<NativeCachePruneReport> prunePrivateAttachmentCache({
    required List<String> keepRelativePaths,
  }) async {
    try {
      final raw = await _invoke('prunePrivateAttachmentCache', {
        'keepRelativePaths': keepRelativePaths,
      });
      if (raw is! Map) {
        return const NativeCachePruneReport(deletedCount: 0, freedBytes: 0);
      }
      return NativeCachePruneReport(
        deletedCount: (raw['deletedCount'] as num?)?.toInt() ?? 0,
        freedBytes: (raw['freedBytes'] as num?)?.toInt() ?? 0,
      );
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  Future<bool> deletePrivateCachedAttachment(String relativePath) async {
    try {
      final raw = await _invoke('deletePrivateCachedAttachment', {
        'relativePath': relativePath,
      });
      return raw == true;
    } on PlatformException {
      return false;
    }
  }

  NativeSpatialOcrResult _parseSpatialOcrMap(
    Map<dynamic, dynamic> raw, {
    required String fallbackPath,
  }) {
    final rawLines = (raw['lines'] as List<dynamic>?) ?? const [];
    final rawStructured =
        (raw['structuredLines'] as List<dynamic>?) ?? const [];
    final structured = <OcrStructuredLine>[];
    for (final item in rawStructured) {
      if (item is Map) {
        final s = OcrStructuredLine.fromMap(item);
        if (s.text.isNotEmpty || s.words.isNotEmpty) {
          structured.add(s);
        }
      }
    }
    return NativeSpatialOcrResult(
      rawText: (raw['rawText'] as String?) ?? '',
      lines: rawLines.map((e) => e.toString()).toList(),
      structuredLines: structured,
      imageWidth: (raw['imageWidth'] as num?)?.toInt() ?? 0,
      imageHeight: (raw['imageHeight'] as num?)?.toInt() ?? 0,
      imagePath: (raw['imagePath'] as String?) ??
          (raw['imageSource'] as String?) ??
          fallbackPath,
      engine: (raw['engine'] as String?) ??
          'google_mlkit_text_recognition_on_device',
    );
  }

  OurAiAttachmentException _mapPlatformException(PlatformException e) {
    final code = e.code.isEmpty ? 'NATIVE_PLATFORM_ERROR' : e.code;
    final msg = (e.message != null && e.message!.trim().isNotEmpty)
        ? e.message!.trim()
        : 'Falha ao processar arquivo localmente ($code).';
    return OurAiAttachmentException(code: code, message: msg);
  }
}
