import 'dart:convert';

import 'our_ai_message_model.dart';

/// Limites rígidos da Fase 5A para proteger memória RAM dos aparelhos Android,
/// cota do Cloud Firestore no plano Spark e largura de banda em tempo real.
const int kOurAiMaxAttachmentBytes = 10 * 1024 * 1024; // 10 MB
const int kOurAiMaxPdfPages = 6;
const int kOurAiMaxSpreadsheetSheets = 3;
const int kOurAiMaxSpreadsheetRowsPerSheet = 300;
const int kOurAiMaxSpreadsheetColumns = 20;
const int kOurAiMaxExtractedTextChars = 6000;
const int kOurAiMaxAttachmentJsonBytes = 32 * 1024; // 32 KB UTF-8
const int kOurAiMaxMicroThumbnailChars = 15000;

/// Exceção tipada para erros de seleção, formato, senha, corrupção ou limite
/// durante o processamento local de anexos da OUR AI.
class OurAiAttachmentException implements Exception {
  const OurAiAttachmentException({
    required this.code,
    required this.message,
  });

  final String code;
  final String message;

  @override
  String toString() => message;
}

enum OurAiAttachmentKind {
  image(firestoreValue: 'image', label: 'Imagem'),
  pdf(firestoreValue: 'pdf', label: 'PDF'),
  spreadsheet(firestoreValue: 'spreadsheet', label: 'Planilha'),
  document(firestoreValue: 'document', label: 'Documento');

  const OurAiAttachmentKind({
    required this.firestoreValue,
    required this.label,
  });

  final String firestoreValue;
  final String label;

  static OurAiAttachmentKind fromString(String? value) {
    final clean = (value ?? '').trim().toLowerCase();
    for (final k in OurAiAttachmentKind.values) {
      if (k.firestoreValue == clean) return k;
    }
    return OurAiAttachmentKind.document;
  }
}

enum OurAiAttachmentExtractionStatus {
  ready('ready'),
  partial('partial'),
  failed('failed');

  const OurAiAttachmentExtractionStatus(this.firestoreValue);
  final String firestoreValue;

  static OurAiAttachmentExtractionStatus fromString(String? value) {
    for (final s in OurAiAttachmentExtractionStatus.values) {
      if (s.firestoreValue == value) return s;
    }
    return OurAiAttachmentExtractionStatus.ready;
  }
}

/// Metadado compacto de cada aba extraída de uma planilha (`XLSX`, `ODS`, `CSV`, `TSV`).
class OurAiSpreadsheetSheetSummary {
  const OurAiSpreadsheetSheetSummary({
    required this.name,
    required this.totalRowCount,
    required this.totalColumnCount,
    required this.processedRowCount,
    required this.processedColumnCount,
    this.truncated = false,
    this.headers = const [],
    this.sampleRows = const [],
  });

  final String name;
  final int totalRowCount;
  final int totalColumnCount;
  final int processedRowCount;
  final int processedColumnCount;
  final bool truncated;
  final List<String> headers;
  final List<List<String>> sampleRows;

  Map<String, dynamic> toJson({int maxSampleRows = 12}) {
    String clipCell(String v) {
      final clean = v.replaceAll(RegExp(r'\s+'), ' ').trim();
      return clean.length > 80 ? '${clean.substring(0, 79)}…' : clean;
    }

    return {
      'name': name.length > 60 ? name.substring(0, 60) : name,
      'totalRowCount': totalRowCount,
      'totalColumnCount': totalColumnCount,
      'processedRowCount': processedRowCount,
      'processedColumnCount': processedColumnCount,
      'truncated': truncated,
      'headers': headers.take(kOurAiMaxSpreadsheetColumns).map(clipCell).toList(),
      'sampleRows': sampleRows
          .take(maxSampleRows)
          .map((row) =>
              row.take(kOurAiMaxSpreadsheetColumns).map(clipCell).toList())
          .toList(),
    };
  }

  factory OurAiSpreadsheetSheetSummary.fromJson(Map<String, dynamic> json) {
    final rawHeaders = (json['headers'] as List<dynamic>?) ?? const [];
    final rawSamples = (json['sampleRows'] as List<dynamic>?) ?? const [];
    return OurAiSpreadsheetSheetSummary(
      name: (json['name'] as String?) ?? 'Planilha',
      totalRowCount: (json['totalRowCount'] as num?)?.toInt() ?? 0,
      totalColumnCount: (json['totalColumnCount'] as num?)?.toInt() ?? 0,
      processedRowCount: (json['processedRowCount'] as num?)?.toInt() ?? 0,
      processedColumnCount: (json['processedColumnCount'] as num?)?.toInt() ?? 0,
      truncated: (json['truncated'] as bool?) ?? false,
      headers: rawHeaders.map((e) => e.toString()).toList(),
      sampleRows: rawSamples
          .whereType<List<dynamic>>()
          .map((r) => r.map((c) => c.toString()).toList())
          .toList(),
    );
  }
}

/// Modelo oficial do anexo multimodal da OUR AI (Fase 5A).
///
/// Armazena no Firestore APENAS metadados, referência local SHA-256,
/// texto extraído (<= 6.000 caracteres) e opcionalmente uma micro-miniatura
/// ultracompacta (`<= 15.000` caracteres base64), mantendo `attachmentJson`
/// estritamente <= 32 KB UTF-8 e sem nunca persistir binários grandes no Firestore.
class OurAiAttachmentModel {
  OurAiAttachmentModel({
    required this.id,
    required this.fileName,
    required this.mimeType,
    required this.kind,
    required this.byteSize,
    required this.sha256,
    required this.localCacheRelativePath,
    required this.extractionStatus,
    required this.extractionEngine,
    required this.extractedText,
    required this.createdAt,
    this.pageCount,
    this.processedPages,
    this.truncated = false,
    this.truncationReason,
    this.spatialLineCount = 0,
    this.imageWidth,
    this.imageHeight,
    this.sheetSummaries = const [],
    this.warnings = const [],
    this.microThumbnailBase64,
  });

  final String id;
  final String fileName;
  final String mimeType;
  final OurAiAttachmentKind kind;
  final int byteSize;
  final String sha256;
  final String localCacheRelativePath;
  final OurAiAttachmentExtractionStatus extractionStatus;
  final String extractionEngine;
  final String extractedText;
  final DateTime createdAt;

  final int? pageCount;
  final int? processedPages;
  final bool truncated;
  final String? truncationReason;
  final int spatialLineCount;
  final int? imageWidth;
  final int? imageHeight;
  final List<OurAiSpreadsheetSheetSummary> sheetSummaries;
  final List<String> warnings;
  final String? microThumbnailBase64;

  String get formattedByteSize {
    if (byteSize < 1024) return '$byteSize B';
    if (byteSize < 1024 * 1024) {
      return '${(byteSize / 1024).toStringAsFixed(1)} KB';
    }
    return '${(byteSize / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static final RegExp _sha256Regex = RegExp(r'^[a-fA-F0-9]{64}$');

  /// Cria uma instância validando estritamente limites de tamanho, SHA-256,
  /// ausência de binários Base64 grandes e limite de 6.000 caracteres / 32 KB.
  factory OurAiAttachmentModel.createValidated({
    required String id,
    required String fileName,
    required String mimeType,
    required OurAiAttachmentKind kind,
    required int byteSize,
    required String sha256,
    required String localCacheRelativePath,
    required OurAiAttachmentExtractionStatus extractionStatus,
    required String extractionEngine,
    required String extractedText,
    required DateTime createdAt,
    int? pageCount,
    int? processedPages,
    bool truncated = false,
    String? truncationReason,
    int spatialLineCount = 0,
    int? imageWidth,
    int? imageHeight,
    List<OurAiSpreadsheetSheetSummary> sheetSummaries = const [],
    List<String> warnings = const [],
    String? microThumbnailBase64,
  }) {
    if (byteSize <= 0 || byteSize > kOurAiMaxAttachmentBytes) {
      throw const OurAiAttachmentException(
        code: 'FILE_TOO_LARGE',
        message: 'O anexo deve ter entre 1 byte e 10 MB.',
      );
    }

    final cleanSha = sha256.trim().toLowerCase();
    if (!_sha256Regex.hasMatch(cleanSha)) {
      throw const OurAiAttachmentException(
        code: 'INVALID_SHA256',
        message: 'Identificação SHA-256 inválida para o anexo.',
      );
    }

    final cleanThumb = microThumbnailBase64?.trim();
    if (cleanThumb != null &&
        cleanThumb.length > kOurAiMaxMicroThumbnailChars) {
      throw const OurAiAttachmentException(
        code: 'BINARY_TOO_LARGE_FOR_FIRESTORE',
        message:
            'Miniatura excedeu o limite seguro; binários grandes não podem ser salvos no Firestore.',
      );
    }

    final safeFileName = _sanitizeFileName(fileName);
    final safeRelPath = _sanitizeRelativePath(localCacheRelativePath);
    if (safeRelPath.isEmpty) {
      throw const OurAiAttachmentException(
        code: 'INVALID_CACHE_PATH',
        message: 'Referência local privada do anexo inválida.',
      );
    }

    final normalizedExtracted = extractedText.replaceAll('\r\n', '\n').trim();
    final bool textTruncated =
        normalizedExtracted.length > kOurAiMaxExtractedTextChars;
    final cappedText = textTruncated
        ? normalizedExtracted.substring(0, kOurAiMaxExtractedTextChars)
        : normalizedExtracted;

    final effectiveTruncated = truncated || textTruncated;
    final effectiveReason = truncationReason ??
        (textTruncated
            ? 'Texto extraído limitado a $kOurAiMaxExtractedTextChars caracteres para sincronização leve.'
            : null);

    final effectiveWarnings = <String>[
      ...warnings,
      if (textTruncated &&
          !warnings.any((w) => w.contains('$kOurAiMaxExtractedTextChars')))
        'Texto extraído truncado em $kOurAiMaxExtractedTextChars caracteres.',
    ];

    final effectiveProcessedPages = processedPages?.clamp(0, kOurAiMaxPdfPages);

    final model = OurAiAttachmentModel(
      id: id.trim().isEmpty ? 'att_${cleanSha.substring(0, 12)}' : id.trim(),
      fileName: safeFileName,
      mimeType: mimeType.trim().isEmpty
          ? 'application/octet-stream'
          : mimeType.trim(),
      kind: kind,
      byteSize: byteSize,
      sha256: cleanSha,
      localCacheRelativePath: safeRelPath,
      extractionStatus: extractionStatus,
      extractionEngine: extractionEngine.trim(),
      extractedText: cappedText,
      createdAt: createdAt,
      pageCount: pageCount,
      processedPages: effectiveProcessedPages,
      truncated: effectiveTruncated,
      truncationReason: effectiveReason,
      spatialLineCount: spatialLineCount,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      sheetSummaries: sheetSummaries.take(kOurAiMaxSpreadsheetSheets).toList(),
      warnings: effectiveWarnings.take(8).toList(),
      microThumbnailBase64:
          (cleanThumb == null || cleanThumb.isEmpty) ? null : cleanThumb,
    );

    // Garante serialização <= 32 KB já na validação inicial
    model.toFirestoreAttachmentJson();
    return model;
  }

  static String _sanitizeFileName(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return 'anexo';
    return cleaned.length > 100 ? cleaned.substring(0, 100) : cleaned;
  }

  static String _sanitizeRelativePath(String raw) {
    final cleaned = raw.trim().replaceAll('\\', '/');
    if (cleaned.contains('..')) return '';
    return cleaned.length > 220 ? cleaned.substring(0, 220) : cleaned;
  }

  Map<String, dynamic> toJson({
    int? maxExtractedChars,
    int maxSampleRowsPerSheet = 10,
    bool includeThumbnail = true,
  }) {
    final capChars = (maxExtractedChars ?? kOurAiMaxExtractedTextChars)
        .clamp(0, kOurAiMaxExtractedTextChars);
    final clippedText = extractedText.length > capChars
        ? extractedText.substring(0, capChars)
        : extractedText;

    return {
      'v': 1,
      'id': id,
      'fileName': fileName,
      'mimeType': mimeType,
      'kind': kind.firestoreValue,
      'byteSize': byteSize,
      'sha256': sha256,
      'localRelPath': localCacheRelativePath,
      'status': extractionStatus.firestoreValue,
      'engine': extractionEngine,
      'extractedText': clippedText,
      'createdAtIso': createdAt.toIso8601String(),
      if (pageCount != null) 'pageCount': pageCount,
      if (processedPages != null) 'processedPages': processedPages,
      if (truncated) 'truncated': true,
      if (truncationReason != null && truncationReason!.isNotEmpty)
        'truncationReason': truncationReason,
      if (spatialLineCount > 0) 'spatialLineCount': spatialLineCount,
      if (imageWidth != null) 'imageWidth': imageWidth,
      if (imageHeight != null) 'imageHeight': imageHeight,
      if (sheetSummaries.isNotEmpty)
        'sheets': sheetSummaries
            .take(kOurAiMaxSpreadsheetSheets)
            .map((s) => s.toJson(maxSampleRows: maxSampleRowsPerSheet))
            .toList(),
      if (warnings.isNotEmpty) 'warnings': warnings.take(8).toList(),
      if (includeThumbnail &&
          microThumbnailBase64 != null &&
          microThumbnailBase64!.length <= kOurAiMaxMicroThumbnailChars)
        'microThumb': microThumbnailBase64,
    };
  }

  /// Serializa garantindo estritamente teto de **32 KB UTF-8** para persistência em
  /// `ai_private_messages.attachmentJson` ou `ai_shared_messages.attachmentJson`.
  String toFirestoreAttachmentJson() {
    var encoded = jsonEncode(toJson());
    if (utf8.encode(encoded).length <= kOurAiMaxAttachmentJsonBytes) {
      return encoded;
    }

    // 1. Reduz amostras das planilhas antes de sacrificar texto principal
    encoded = jsonEncode(toJson(maxSampleRowsPerSheet: 3));
    if (utf8.encode(encoded).length <= kOurAiMaxAttachmentJsonBytes) {
      return encoded;
    }

    // 2. Reduz progressivamente `extractedText` preservando UTF-8 válido
    for (final textBudget in const [4000, 2500, 1200, 400, 0]) {
      encoded = jsonEncode(
        toJson(
          maxExtractedChars: textBudget,
          maxSampleRowsPerSheet: 2,
          includeThumbnail: true,
        ),
      );
      if (utf8.encode(encoded).length <= kOurAiMaxAttachmentJsonBytes) {
        return encoded;
      }
    }

    // 3. Em último caso, remove a micro-miniatura para manter metadados <= 32 KB
    encoded = jsonEncode(
      toJson(
        maxExtractedChars: 2000,
        maxSampleRowsPerSheet: 2,
        includeThumbnail: false,
      ),
    );
    final finalSize = utf8.encode(encoded).length;
    if (finalSize > kOurAiMaxAttachmentJsonBytes) {
      throw OurAiAttachmentException(
        code: 'ATTACHMENT_JSON_TOO_LARGE',
        message:
            'Metadados do anexo excederam o teto de 32 KB ($finalSize bytes).',
      );
    }
    return encoded;
  }

  static OurAiAttachmentModel? tryFromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    if (utf8.encode(raw).length > kOurAiMaxAttachmentJsonBytes) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final sha = ((decoded['sha256'] as String?) ?? '').trim().toLowerCase();
      final byteSize = (decoded['byteSize'] as num?)?.toInt() ?? 0;
      if (!_sha256Regex.hasMatch(sha) ||
          byteSize <= 0 ||
          byteSize > kOurAiMaxAttachmentBytes) {
        return null;
      }
      final rawThumb = decoded['microThumb'] as String?;
      if (rawThumb != null && rawThumb.length > kOurAiMaxMicroThumbnailChars) {
        return null;
      }

      final rawSheets = (decoded['sheets'] as List<dynamic>?) ?? const [];
      final rawWarnings = (decoded['warnings'] as List<dynamic>?) ?? const [];
      final rawText = (decoded['extractedText'] as String?) ?? '';
      final safeText = rawText.length > kOurAiMaxExtractedTextChars
          ? rawText.substring(0, kOurAiMaxExtractedTextChars)
          : rawText;

      return OurAiAttachmentModel(
        id: (decoded['id'] as String?) ?? 'att_${sha.substring(0, 12)}',
        fileName: (decoded['fileName'] as String?) ?? 'anexo',
        mimeType: (decoded['mimeType'] as String?) ?? 'application/octet-stream',
        kind: OurAiAttachmentKind.fromString(decoded['kind'] as String?),
        byteSize: byteSize,
        sha256: sha,
        localCacheRelativePath: (decoded['localRelPath'] as String?) ?? '',
        extractionStatus:
            OurAiAttachmentExtractionStatus.fromString(decoded['status'] as String?),
        extractionEngine: (decoded['engine'] as String?) ?? '',
        extractedText: safeText,
        createdAt: parseOurAiDateTime(decoded['createdAtIso']),
        pageCount: (decoded['pageCount'] as num?)?.toInt(),
        processedPages: (decoded['processedPages'] as num?)?.toInt(),
        truncated: (decoded['truncated'] as bool?) ?? false,
        truncationReason: decoded['truncationReason'] as String?,
        spatialLineCount: (decoded['spatialLineCount'] as num?)?.toInt() ?? 0,
        imageWidth: (decoded['imageWidth'] as num?)?.toInt(),
        imageHeight: (decoded['imageHeight'] as num?)?.toInt(),
        sheetSummaries: rawSheets
            .whereType<Map<String, dynamic>>()
            .map(OurAiSpreadsheetSheetSummary.fromJson)
            .toList(),
        warnings: rawWarnings.map((e) => e.toString()).toList(),
        microThumbnailBase64: rawThumb,
      );
    } catch (_) {
      return null;
    }
  }
}
