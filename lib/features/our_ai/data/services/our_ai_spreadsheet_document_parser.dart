import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:spreadsheet_decoder/spreadsheet_decoder.dart';
import 'package:xml/xml.dart';

import '../models/our_ai_attachment_model.dart';

class OurAiParsedDocumentResult {
  const OurAiParsedDocumentResult({
    required this.kind,
    required this.extractionEngine,
    required this.extractedText,
    required this.status,
    this.sheetSummaries = const [],
    this.truncated = false,
    this.truncationReason,
    this.warnings = const [],
  });

  final OurAiAttachmentKind kind;
  final String extractionEngine;
  final String extractedText;
  final OurAiAttachmentExtractionStatus status;
  final List<OurAiSpreadsheetSheetSummary> sheetSummaries;
  final bool truncated;
  final String? truncationReason;
  final List<String> warnings;
}

/// Parser puro em Dart para planilhas (`XLSX`, `ODS`, `CSV`, `TSV`) e documentos
/// de texto (`DOCX`, `TXT`), executado fora da thread principal via `Isolate.run`.
class OurAiSpreadsheetDocumentParser {
  const OurAiSpreadsheetDocumentParser();

  static const Set<String> supportedSpreadsheetExtensions = {
    'xlsx',
    'ods',
    'csv',
    'tsv',
  };

  static const Set<String> supportedDocumentExtensions = {
    'docx',
    'txt',
  };

  static bool isSupportedFileName(String fileName) {
    final ext = _extractExtension(fileName);
    return supportedSpreadsheetExtensions.contains(ext) ||
        supportedDocumentExtensions.contains(ext);
  }

  /// Executa a decodificação e extração pesada em Isolate isolado (fora da UI thread).
  Future<OurAiParsedDocumentResult> parseBytesInBackground({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) {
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

    return Isolate.run(
      () => parseBytesSync(
        bytes: bytes,
        fileName: fileName,
        mimeType: mimeType,
      ),
    );
  }

  /// Versão síncrona (segura para uso dentro de Isolates e testes unitários diretos).
  static OurAiParsedDocumentResult parseBytesSync({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) {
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

    final ext = _resolveExtension(fileName: fileName, mimeType: mimeType);
    switch (ext) {
      case 'xlsx':
      case 'ods':
        return _parseXlsxOrOds(bytes, ext);
      case 'csv':
        return _parseDelimitedText(bytes, isTsv: false);
      case 'tsv':
        return _parseDelimitedText(bytes, isTsv: true);
      case 'docx':
        return _parseDocx(bytes);
      case 'txt':
        return _parsePlainText(bytes);
      case 'xls':
      case 'doc':
        throw OurAiAttachmentException(
          code: 'UNSUPPORTED_LEGACY_FORMAT',
          message:
              'Arquivos legados ".$ext" não são suportados diretamente. Exporte ou salve como .xlsx, .docx ou .pdf.',
        );
      default:
        throw OurAiAttachmentException(
          code: 'UNSUPPORTED_FORMAT',
          message:
              'Formato de documento não suportado ($fileName). Use XLSX, ODS, CSV, TSV, DOCX ou TXT.',
        );
    }
  }

  static String _extractExtension(String fileName) {
    final clean = fileName.trim().toLowerCase();
    final dot = clean.lastIndexOf('.');
    if (dot < 0 || dot == clean.length - 1) return '';
    return clean.substring(dot + 1);
  }

  static String _resolveExtension({
    required String fileName,
    String? mimeType,
  }) {
    final ext = _extractExtension(fileName);
    if (ext.isNotEmpty) return ext;
    final mime = (mimeType ?? '').trim().toLowerCase();
    if (mime ==
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet') {
      return 'xlsx';
    }
    if (mime == 'application/vnd.oasis.opendocument.spreadsheet') {
      return 'ods';
    }
    if (mime == 'text/csv' || mime == 'text/comma-separated-values') {
      return 'csv';
    }
    if (mime == 'text/tab-separated-values') {
      return 'tsv';
    }
    if (mime ==
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document') {
      return 'docx';
    }
    if (mime == 'text/plain') {
      return 'txt';
    }
    return '';
  }

  static bool _hasOleCompoundHeader(Uint8List bytes) =>
      bytes.length >= 8 &&
      bytes[0] == 0xD0 &&
      bytes[1] == 0xCF &&
      bytes[2] == 0x11 &&
      bytes[3] == 0xE0;

  static bool _hasZipMagic(Uint8List bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B;

  static OurAiParsedDocumentResult _parseXlsxOrOds(Uint8List bytes, String ext) {
    if (_hasOleCompoundHeader(bytes)) {
      throw const OurAiAttachmentException(
        code: 'ENCRYPTED_OR_LEGACY_SPREADSHEET',
        message:
            'Planilha criptografada com senha ou em formato legado binário (.xls). Desbloqueie ou salve como .xlsx sem senha.',
      );
    }
    if (!_hasZipMagic(bytes)) {
      throw OurAiAttachmentException(
        code: 'CORRUPTED_OR_INVALID_FILE',
        message: 'A planilha .$ext está corrompida ou não é um arquivo OpenXML/ODF válido.',
      );
    }

    SpreadsheetDecoder decoder;
    try {
      decoder = SpreadsheetDecoder.decodeBytes(bytes);
    } catch (e) {
      throw OurAiAttachmentException(
        code: 'CORRUPTED_OR_INVALID_FILE',
        message: 'Não foi possível decodificar a planilha .$ext (arquivo inválido ou corrompido).',
      );
    }

    final tableNames = decoder.tables.keys.toList();
    if (tableNames.isEmpty) {
      throw const OurAiAttachmentException(
        code: 'EMPTY_SPREADSHEET',
        message: 'A planilha não contém abas legíveis.',
      );
    }

    final warnings = <String>[];
    bool truncated = false;
    final selectedNames = tableNames.take(kOurAiMaxSpreadsheetSheets).toList();
    if (tableNames.length > kOurAiMaxSpreadsheetSheets) {
      truncated = true;
      warnings.add(
        'Planilha possui ${tableNames.length} abas; leitura limitada às primeiras $kOurAiMaxSpreadsheetSheets abas.',
      );
    }

    final summaries = <OurAiSpreadsheetSheetSummary>[];
    final buffer = StringBuffer();

    for (final name in selectedNames) {
      final table = decoder.tables[name];
      if (table == null) continue;

      final totalRows = table.maxRows;
      final totalCols = table.maxCols;
      final rowsToRead = totalRows > kOurAiMaxSpreadsheetRowsPerSheet
          ? kOurAiMaxSpreadsheetRowsPerSheet
          : totalRows;
      final colsToRead = totalCols > kOurAiMaxSpreadsheetColumns
          ? kOurAiMaxSpreadsheetColumns
          : totalCols;

      final sheetTruncated = totalRows > kOurAiMaxSpreadsheetRowsPerSheet ||
          totalCols > kOurAiMaxSpreadsheetColumns;
      if (sheetTruncated) {
        truncated = true;
        warnings.add(
          'Aba "$name" truncada aos limites de $kOurAiMaxSpreadsheetRowsPerSheet linhas × $kOurAiMaxSpreadsheetColumns colunas.',
        );
      }

      buffer.writeln('[Aba: $name]');
      List<String> headers = const [];
      final sampleRows = <List<String>>[];

      for (int r = 0; r < rowsToRead; r++) {
        final rawRow = r < table.rows.length ? table.rows[r] : const [];
        final cells = <String>[];
        for (int c = 0; c < colsToRead; c++) {
          final rawVal = c < rawRow.length ? rawRow[c] : null;
          cells.add(_formatCellValue(rawVal));
        }
        // Remove células vazias à direita mantendo posição das colunas à esquerda
        while (cells.isNotEmpty && cells.last.isEmpty) {
          cells.removeLast();
        }
        if (cells.every((c) => c.isEmpty)) continue;

        if (headers.isEmpty) {
          headers = List<String>.from(cells);
        } else if (sampleRows.length < 15) {
          sampleRows.add(List<String>.from(cells));
        }

        if (buffer.length < kOurAiMaxExtractedTextChars) {
          buffer.writeln(cells.join(' | '));
        }
      }
      buffer.writeln();

      summaries.add(
        OurAiSpreadsheetSheetSummary(
          name: name,
          totalRowCount: totalRows,
          totalColumnCount: totalCols,
          processedRowCount: rowsToRead,
          processedColumnCount: colsToRead,
          truncated: sheetTruncated,
          headers: headers,
          sampleRows: sampleRows,
        ),
      );
    }

    var text = buffer.toString().trim();
    if (text.length > kOurAiMaxExtractedTextChars) {
      text = text.substring(0, kOurAiMaxExtractedTextChars);
      truncated = true;
    }

    return OurAiParsedDocumentResult(
      kind: OurAiAttachmentKind.spreadsheet,
      extractionEngine: 'dart_spreadsheet_decoder_$ext',
      extractedText: text,
      status: text.isEmpty
          ? OurAiAttachmentExtractionStatus.partial
          : OurAiAttachmentExtractionStatus.ready,
      sheetSummaries: summaries,
      truncated: truncated,
      truncationReason: warnings.isEmpty ? null : warnings.join(' '),
      warnings: warnings,
    );
  }

  static OurAiParsedDocumentResult _parseDelimitedText(
    Uint8List bytes, {
    required bool isTsv,
  }) {
    _assertNotBinaryBytes(bytes, label: isTsv ? 'TSV' : 'CSV');
    final decoded = _decodeTextSafely(bytes);
    final delimiter = isTsv ? '\t' : _detectCsvDelimiter(decoded);

    final allRows = _parseCsvRows(decoded, delimiter);
    if (allRows.isEmpty) {
      return OurAiParsedDocumentResult(
        kind: OurAiAttachmentKind.spreadsheet,
        extractionEngine: isTsv ? 'dart_tsv_parser' : 'dart_csv_parser',
        extractedText: '',
        status: OurAiAttachmentExtractionStatus.partial,
        warnings: const ['Nenhuma linha legível encontrada no arquivo delimitado.'],
      );
    }

    final warnings = <String>[];
    int maxTotalCols = 0;
    for (final r in allRows) {
      if (r.length > maxTotalCols) maxTotalCols = r.length;
    }

    final bool rowsTruncated = allRows.length > kOurAiMaxSpreadsheetRowsPerSheet;
    final bool colsTruncated = maxTotalCols > kOurAiMaxSpreadsheetColumns;
    final bool truncated = rowsTruncated || colsTruncated;
    if (truncated) {
      warnings.add(
        'Arquivo delimitado truncado aos limites de $kOurAiMaxSpreadsheetRowsPerSheet linhas × $kOurAiMaxSpreadsheetColumns colunas.',
      );
    }

    final cappedRows = allRows.take(kOurAiMaxSpreadsheetRowsPerSheet).toList();
    final buffer = StringBuffer();
    List<String> headers = const [];
    final sampleRows = <List<String>>[];

    for (final row in cappedRows) {
      final cells = row
          .take(kOurAiMaxSpreadsheetColumns)
          .map((c) => c.replaceAll(RegExp(r'\s+'), ' ').trim())
          .toList();
      while (cells.isNotEmpty && cells.last.isEmpty) {
        cells.removeLast();
      }
      if (cells.every((c) => c.isEmpty)) continue;

      if (headers.isEmpty) {
        headers = cells;
      } else if (sampleRows.length < 15) {
        sampleRows.add(cells);
      }

      if (buffer.length < kOurAiMaxExtractedTextChars) {
        buffer.writeln(cells.join(' | '));
      }
    }

    var text = buffer.toString().trim();
    bool textTruncated = false;
    if (text.length > kOurAiMaxExtractedTextChars) {
      text = text.substring(0, kOurAiMaxExtractedTextChars);
      textTruncated = true;
    }

    return OurAiParsedDocumentResult(
      kind: OurAiAttachmentKind.spreadsheet,
      extractionEngine: isTsv ? 'dart_tsv_parser' : 'dart_csv_parser',
      extractedText: text,
      status: text.isEmpty
          ? OurAiAttachmentExtractionStatus.partial
          : OurAiAttachmentExtractionStatus.ready,
      sheetSummaries: [
        OurAiSpreadsheetSheetSummary(
          name: isTsv ? 'TSV' : 'CSV',
          totalRowCount: allRows.length,
          totalColumnCount: maxTotalCols,
          processedRowCount: cappedRows.length,
          processedColumnCount: maxTotalCols.clamp(0, kOurAiMaxSpreadsheetColumns),
          truncated: truncated,
          headers: headers,
          sampleRows: sampleRows,
        ),
      ],
      truncated: truncated || textTruncated,
      truncationReason: warnings.isEmpty ? null : warnings.join(' '),
      warnings: warnings,
    );
  }

  static OurAiParsedDocumentResult _parseDocx(Uint8List bytes) {
    if (_hasOleCompoundHeader(bytes)) {
      throw const OurAiAttachmentException(
        code: 'ENCRYPTED_OR_LEGACY_DOC',
        message:
            'Documento protegido por senha ou em formato legado (.doc). Remova a senha ou salve como .docx/.pdf.',
      );
    }
    if (!_hasZipMagic(bytes)) {
      throw const OurAiAttachmentException(
        code: 'CORRUPTED_OR_INVALID_FILE',
        message: 'O arquivo .docx está corrompido ou não é um pacote Word válido.',
      );
    }

    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const OurAiAttachmentException(
        code: 'CORRUPTED_OR_INVALID_FILE',
        message: 'Falha ao descompactar o arquivo .docx (corrompido ou inválido).',
      );
    }

    ArchiveFile? documentXmlEntry;
    for (final file in archive) {
      if (file.isFile && file.name == 'word/document.xml') {
        documentXmlEntry = file;
        break;
      }
    }

    if (documentXmlEntry == null) {
      throw const OurAiAttachmentException(
        code: 'CORRUPTED_OR_INVALID_FILE',
        message: 'O arquivo .docx não possui conteúdo Word principal (word/document.xml).',
      );
    }

    XmlDocument xmlDoc;
    try {
      final xmlContent = utf8.decode(
        documentXmlEntry.content as List<int>,
        allowMalformed: true,
      );
      xmlDoc = XmlDocument.parse(xmlContent);
    } catch (_) {
      throw const OurAiAttachmentException(
        code: 'CORRUPTED_OR_INVALID_FILE',
        message: 'O XML interno do documento .docx está corrompido.',
      );
    }

    final body = xmlDoc.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'body')
        .firstOrNull;
    final outLines = <String>[];

    if (body != null) {
      for (final node in body.children.whereType<XmlElement>()) {
        final local = node.name.local;
        if (local == 'p') {
          final pText = _extractWordParagraphText(node);
          if (pText.isNotEmpty) outLines.add(pText);
        } else if (local == 'tbl') {
          for (final row
              in node.childElements.where((e) => e.name.local == 'tr')) {
            final rowCells = <String>[];
            for (final cell
                in row.childElements.where((e) => e.name.local == 'tc')) {
              final cellParagraphs = cell.descendants
                  .whereType<XmlElement>()
                  .where((e) => e.name.local == 'p')
                  .map(_extractWordParagraphText)
                  .where((t) => t.isNotEmpty)
                  .join(' ');
              rowCells.add(cellParagraphs.trim());
            }
            if (rowCells.any((c) => c.isNotEmpty)) {
              outLines.add(rowCells.join(' | '));
            }
          }
        }
      }
    }

    var text = outLines.join('\n').trim();
    bool truncated = false;
    final warnings = <String>[];
    if (text.length > kOurAiMaxExtractedTextChars) {
      text = text.substring(0, kOurAiMaxExtractedTextChars);
      truncated = true;
      warnings.add(
        'Documento truncado aos primeiros $kOurAiMaxExtractedTextChars caracteres.',
      );
    }

    return OurAiParsedDocumentResult(
      kind: OurAiAttachmentKind.document,
      extractionEngine: 'dart_docx_xml_parser',
      extractedText: text,
      status: text.isEmpty
          ? OurAiAttachmentExtractionStatus.partial
          : OurAiAttachmentExtractionStatus.ready,
      truncated: truncated,
      truncationReason: warnings.isEmpty ? null : warnings.first,
      warnings: warnings,
    );
  }

  static OurAiParsedDocumentResult _parsePlainText(Uint8List bytes) {
    _assertNotBinaryBytes(bytes, label: 'TXT');
    var text = _decodeTextSafely(bytes).replaceAll('\r\n', '\n').trim();
    bool truncated = false;
    final warnings = <String>[];
    if (text.length > kOurAiMaxExtractedTextChars) {
      text = text.substring(0, kOurAiMaxExtractedTextChars);
      truncated = true;
      warnings.add(
        'Arquivo TXT truncado aos primeiros $kOurAiMaxExtractedTextChars caracteres.',
      );
    }
    return OurAiParsedDocumentResult(
      kind: OurAiAttachmentKind.document,
      extractionEngine: 'dart_txt_utf8_parser',
      extractedText: text,
      status: text.isEmpty
          ? OurAiAttachmentExtractionStatus.partial
          : OurAiAttachmentExtractionStatus.ready,
      truncated: truncated,
      truncationReason: warnings.isEmpty ? null : warnings.first,
      warnings: warnings,
    );
  }

  static String _extractWordParagraphText(XmlElement pElement) {
    final buf = StringBuffer();
    for (final node in pElement.descendants.whereType<XmlElement>()) {
      final local = node.name.local;
      if (local == 't') {
        buf.write(node.innerText);
      } else if (local == 'tab') {
        buf.write(' ');
      } else if (local == 'br') {
        buf.write('\n');
      }
    }
    return buf.toString().replaceAll(RegExp(r'[ \t]+'), ' ').trim();
  }

  static String _formatCellValue(dynamic val) {
    if (val == null) return '';
    if (val is DateTime) {
      final d = val.day.toString().padLeft(2, '0');
      final m = val.month.toString().padLeft(2, '0');
      return '$d/$m/${val.year}';
    }
    final raw = val.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    return raw;
  }

  static void _assertNotBinaryBytes(Uint8List bytes, {required String label}) {
    final sampleLen = bytes.length < 512 ? bytes.length : 512;
    for (int i = 0; i < sampleLen; i++) {
      if (bytes[i] == 0) {
        throw OurAiAttachmentException(
          code: 'CORRUPTED_OR_INVALID_FILE',
          message:
              'O arquivo $label contém dados binários inválidos ou está corrompido.',
        );
      }
    }
  }

  static String _decodeTextSafely(Uint8List bytes) {
    var source = bytes;
    // Remove UTF-8 BOM se presente
    if (source.length >= 3 &&
        source[0] == 0xEF &&
        source[1] == 0xBB &&
        source[2] == 0xBF) {
      source = Uint8List.sublistView(source, 3);
    }
    try {
      return utf8.decode(source, allowMalformed: false);
    } on FormatException {
      return latin1.decode(source, allowInvalid: true);
    }
  }

  static String _detectCsvDelimiter(String text) {
    final sample = text.split(RegExp(r'\r?\n')).take(5).join('\n');
    int semicolons = 0;
    int commas = 0;
    int tabs = 0;
    bool inQuotes = false;
    for (int i = 0; i < sample.length; i++) {
      final ch = sample[i];
      if (ch == '"') {
        inQuotes = !inQuotes;
      } else if (!inQuotes) {
        if (ch == ';') semicolons++;
        if (ch == ',') commas++;
        if (ch == '\t') tabs++;
      }
    }
    if (tabs > semicolons && tabs > commas) return '\t';
    if (semicolons >= commas && semicolons > 0) return ';';
    return ',';
  }

  static List<List<String>> _parseCsvRows(String input, String delimiter) {
    final List<List<String>> rows = [];
    final List<String> currentRow = [];
    final StringBuffer currentCell = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            currentCell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentCell.write(ch);
        }
        continue;
      }

      if (ch == '"') {
        inQuotes = true;
      } else if (ch == delimiter) {
        currentRow.add(currentCell.toString());
        currentCell.clear();
      } else if (ch == '\r') {
        if (i + 1 < input.length && input[i + 1] == '\n') i++;
        currentRow.add(currentCell.toString());
        currentCell.clear();
        rows.add(List<String>.from(currentRow));
        currentRow.clear();
      } else if (ch == '\n') {
        currentRow.add(currentCell.toString());
        currentCell.clear();
        rows.add(List<String>.from(currentRow));
        currentRow.clear();
      } else {
        currentCell.write(ch);
      }
    }

    if (currentCell.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentCell.toString());
      rows.add(currentRow);
    }

    return rows;
  }
}
