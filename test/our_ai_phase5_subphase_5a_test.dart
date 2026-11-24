import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_attachment_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_attachment_native_channel.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_attachment_processor_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_spreadsheet_document_parser.dart';
import 'package:our_space/features/planning/data/models/work_shift_model.dart';
import 'package:our_space/features/planning/data/services/schedule_ocr_service.dart';

Uint8List _buildMinimalXlsx({
  required List<({String name, List<List<String>> rows})> sheets,
}) {
  final archive = Archive();

  void addXml(String path, String xml) {
    final bytes = utf8.encode(xml);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  final sheetOverrides = StringBuffer();
  final workbookSheets = StringBuffer();
  final workbookRels = StringBuffer();

  for (int i = 0; i < sheets.length; i++) {
    final idx = i + 1;
    final sheet = sheets[i];
    sheetOverrides.writeln(
      '<Override PartName="/xl/worksheets/sheet$idx.xml" '
      'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
    );
    workbookSheets.writeln(
      '<sheet name="${_xmlEscape(sheet.name)}" sheetId="$idx" r:id="rId$idx"/>',
    );
    workbookRels.writeln(
      '<Relationship Id="rId$idx" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
      'Target="worksheets/sheet$idx.xml"/>',
    );

    final sheetData = StringBuffer();
    for (int r = 0; r < sheet.rows.length; r++) {
      final rowIdx = r + 1;
      sheetData.write('<row r="$rowIdx">');
      final row = sheet.rows[r];
      for (int c = 0; c < row.length; c++) {
        final colRef = _excelColumnName(c) + rowIdx.toString();
        sheetData.write(
          '<c r="$colRef" t="inlineStr"><is><t>${_xmlEscape(row[c])}</t></is></c>',
        );
      }
      sheetData.writeln('</row>');
    }

    addXml(
      'xl/worksheets/sheet$idx.xml',
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetData>${sheetData.toString()}</sheetData>'
      '</worksheet>',
    );
  }

  addXml(
    '[Content_Types].xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
    '${sheetOverrides.toString()}'
    '</Types>',
  );

  addXml(
    '_rels/.rels',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
    '</Relationships>',
  );

  addXml(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
    '<sheets>${workbookSheets.toString()}</sheets>'
    '</workbook>',
  );

  addXml(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '${workbookRels.toString()}'
    '</Relationships>',
  );

  final encoded = ZipEncoder().encode(archive)!;
  return Uint8List.fromList(encoded);
}

Uint8List _buildMinimalOds({
  required List<({String name, List<List<String>> rows})> sheets,
}) {
  final archive = Archive();
  final mimeBytes = utf8.encode('application/vnd.oasis.opendocument.spreadsheet');
  archive.addFile(ArchiveFile('mimetype', mimeBytes.length, mimeBytes));

  final tables = StringBuffer();
  for (final sheet in sheets) {
    tables.write('<table:table table:name="${_xmlEscape(sheet.name)}">');
    for (final row in sheet.rows) {
      tables.write('<table:table-row>');
      for (final cell in row) {
        tables.write(
          '<table:table-cell office:value-type="string">'
          '<text:p>${_xmlEscape(cell)}</text:p>'
          '</table:table-cell>',
        );
      }
      tables.write('</table:table-row>');
    }
    tables.write('</table:table>');
  }

  final contentXml = utf8.encode(
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<office:document-content '
    'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
    'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" '
    'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0">'
    '<office:body><office:spreadsheet>${tables.toString()}</office:spreadsheet></office:body>'
    '</office:document-content>',
  );
  archive.addFile(ArchiveFile('content.xml', contentXml.length, contentXml));

  final encoded = ZipEncoder().encode(archive)!;
  return Uint8List.fromList(encoded);
}

Uint8List _buildMinimalDocx({
  required List<String> paragraphs,
  List<List<String>> tableRows = const [],
}) {
  final archive = Archive();
  final bodyBuf = StringBuffer();
  for (final p in paragraphs) {
    bodyBuf.writeln('<w:p><w:r><w:t>${_xmlEscape(p)}</w:t></w:r></w:p>');
  }
  if (tableRows.isNotEmpty) {
    bodyBuf.writeln('<w:tbl>');
    for (final row in tableRows) {
      bodyBuf.write('<w:tr>');
      for (final cell in row) {
        bodyBuf.write(
          '<w:tc><w:p><w:r><w:t>${_xmlEscape(cell)}</w:t></w:r></w:p></w:tc>',
        );
      }
      bodyBuf.writeln('</w:tr>');
    }
    bodyBuf.writeln('</w:tbl>');
  }

  final docBytes = utf8.encode(
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
    '<w:body>${bodyBuf.toString()}</w:body>'
    '</w:document>',
  );
  archive.addFile(ArchiveFile('word/document.xml', docBytes.length, docBytes));

  final encoded = ZipEncoder().encode(archive)!;
  return Uint8List.fromList(encoded);
}

String _excelColumnName(int zeroBased) {
  var n = zeroBased + 1;
  final sb = StringBuffer();
  while (n > 0) {
    final rem = (n - 1) % 26;
    sb.writeCharCode(65 + rem);
    n = (n - 1) ~/ 26;
  }
  return sb.toString().split('').reversed.join();
}

String _xmlEscape(String input) => input
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Subfase 5A — Anexos, OCR espacial, PDFs, Planilhas e Cache Privado', () {
    test(
      '1. Imagens de alta resolução e EXIF normalizado: boundingBox preservado e zero binário grande no Firestore',
      () async {
        final fakeSha = sha256.convert(utf8.encode('img-high-res')).toString();
        final largeGatewayB64 = base64Encode(List<int>.filled(120000, 7));
        final tinyThumbB64 = base64Encode(List<int>.filled(1800, 9));
        String? capturedSourceMode;

        final nativeChannel = OurAiAttachmentNativeChannel(
          invoker: (method, [args]) async {
            if (method == 'pickAttachmentFile') {
              capturedSourceMode = (args as Map)['mode'] as String?;
              return {
                'cancelled': false,
                'filePath': '/data/user/0/br.com.ourspace.our_space/files/our_ai_attachments/c1_individual/${fakeSha.substring(0, 12)}_escala_cam.jpg',
                'relativePath': 'c1_individual/${fakeSha.substring(0, 12)}_escala_cam.jpg',
                'fileName': 'escala_cam.jpg',
                'mimeType': 'image/jpeg',
                'byteSize': 2450120,
                'sha256': fakeSha,
                'kind': 'image',
              };
            }
            if (method == 'recognizeTextFromFilePath') {
              return {
                'cancelled': false,
                'rawText': '15/11/2026\n16/11/2026\n08:00 às 17:00\nFolga',
                'lines': ['15/11/2026', '16/11/2026', '08:00 às 17:00', 'Folga'],
                'imageWidth': 1600,
                'imageHeight': 1200,
                'engine': 'google_mlkit_text_recognition_on_device',
                'structuredLines': [
                  {
                    'text': '15/11/2026',
                    'left': 40,
                    'top': 100,
                    'right': 180,
                    'bottom': 130,
                    'elements': [
                      {'text': '15/11/2026', 'left': 40, 'top': 100, 'right': 180, 'bottom': 130},
                    ],
                  },
                  {
                    'text': '16/11/2026',
                    'left': 40,
                    'top': 160,
                    'right': 180,
                    'bottom': 190,
                    'elements': [
                      {'text': '16/11/2026', 'left': 40, 'top': 160, 'right': 180, 'bottom': 190},
                    ],
                  },
                  {
                    'text': '08:00 às 17:00',
                    'left': 340,
                    'top': 102,
                    'right': 520,
                    'bottom': 132,
                    'elements': [
                      {'text': '08:00', 'left': 340, 'top': 102, 'right': 400, 'bottom': 132},
                      {'text': 'às', 'left': 410, 'top': 102, 'right': 435, 'bottom': 132},
                      {'text': '17:00', 'left': 445, 'top': 102, 'right': 520, 'bottom': 132},
                    ],
                  },
                  {
                    'text': 'Folga',
                    'left': 340,
                    'top': 161,
                    'right': 420,
                    'bottom': 191,
                    'elements': [
                      {'text': 'Folga', 'left': 340, 'top': 161, 'right': 420, 'bottom': 191},
                    ],
                  },
                ],
              };
            }
            if (method == 'prepareImageForGateway') {
              return {
                'mimeType': 'image/jpeg',
                'base64Data': largeGatewayB64,
                'width': 1280,
                'height': 960,
                'jpegQuality': 80,
                'microThumbnailBase64': tinyThumbB64,
              };
            }
            return null;
          },
        );

        final processor = OurAiAttachmentProcessorService(
          nativeChannel: nativeChannel,
        );

        final bundle = await processor.pickAndProcessAttachment(
          source: OurAiAttachmentPickerSource.camera,
          coupleId: 'c1',
          threadKind: OurAiThreadKind.individual,
          includeMicroThumbnail: true,
          prepareGatewayImage: true,
        );

        expect(capturedSourceMode, 'camera');
        expect(bundle, isNotNull);
        expect(bundle!.attachment.kind, OurAiAttachmentKind.image);
        expect(bundle.attachment.imageWidth, 1600);
        expect(bundle.attachment.imageHeight, 1200);
        expect(bundle.attachment.sha256, fakeSha);
        expect(
          bundle.reconstructedLines,
          equals(['15/11/2026 | 08:00 às 17:00', '16/11/2026 | Folga']),
        );
        // Binário grande fica só em memória, NUNCA no JSON persistido no Firestore
        expect(bundle.inMemoryGatewayImageBase64, largeGatewayB64);
        final persistedJson = bundle.attachment.toFirestoreAttachmentJson();
        expect(utf8.encode(persistedJson).length, lessThanOrEqualTo(kOurAiMaxAttachmentJsonBytes));
        expect(persistedJson.contains(largeGatewayB64), isFalse);
      },
    );

    test(
      '2. Reconstrução espacial OCR preserva tabelas mesmo com múltiplas colunas e desalinhamento leve',
      () {
        final structuredLines = [
          const OcrStructuredLine(
            text: 'Data Integrante Turno',
            box: OcrBoundingBox(left: 20, top: 20, right: 500, bottom: 44),
            words: [
              OcrWordBox(text: 'Data', box: OcrBoundingBox(left: 20, top: 20, right: 70, bottom: 44)),
              OcrWordBox(text: 'Integrante', box: OcrBoundingBox(left: 190, top: 21, right: 310, bottom: 45)),
              OcrWordBox(text: 'Turno', box: OcrBoundingBox(left: 420, top: 20, right: 500, bottom: 44)),
            ],
          ),
          // Bloco vertical esquerdo (datas)
          const OcrStructuredLine(
            text: '20/11/2026',
            box: OcrBoundingBox(left: 20, top: 80, right: 120, bottom: 104),
            words: [
              OcrWordBox(text: '20/11/2026', box: OcrBoundingBox(left: 20, top: 80, right: 120, bottom: 104)),
            ],
          ),
          const OcrStructuredLine(
            text: '21/11/2026',
            box: OcrBoundingBox(left: 20, top: 130, right: 120, bottom: 154),
            words: [
              OcrWordBox(text: '21/11/2026', box: OcrBoundingBox(left: 20, top: 130, right: 120, bottom: 154)),
            ],
          ),
          // Bloco vertical do meio (nomes) fora de ordem top-to-bottom no rawText
          const OcrStructuredLine(
            text: 'Ana',
            box: OcrBoundingBox(left: 190, top: 83, right: 230, bottom: 107),
            words: [
              OcrWordBox(text: 'Ana', box: OcrBoundingBox(left: 190, top: 83, right: 230, bottom: 107)),
            ],
          ),
          const OcrStructuredLine(
            text: 'Bruno',
            box: OcrBoundingBox(left: 190, top: 128, right: 255, bottom: 152),
            words: [
              OcrWordBox(text: 'Bruno', box: OcrBoundingBox(left: 190, top: 128, right: 255, bottom: 152)),
            ],
          ),
          // Bloco vertical direito (horários/folgas)
          const OcrStructuredLine(
            text: '22:00 às 06:00 Plantão',
            box: OcrBoundingBox(left: 418, top: 82, right: 640, bottom: 106),
            words: [
              OcrWordBox(text: '22:00', box: OcrBoundingBox(left: 418, top: 82, right: 472, bottom: 106)),
              OcrWordBox(text: 'às', box: OcrBoundingBox(left: 480, top: 82, right: 500, bottom: 106)),
              OcrWordBox(text: '06:00', box: OcrBoundingBox(left: 508, top: 82, right: 562, bottom: 106)),
              OcrWordBox(text: 'Plantão', box: OcrBoundingBox(left: 572, top: 82, right: 640, bottom: 106)),
            ],
          ),
          const OcrStructuredLine(
            text: 'Folga',
            box: OcrBoundingBox(left: 418, top: 131, right: 470, bottom: 155),
            words: [
              OcrWordBox(text: 'Folga', box: OcrBoundingBox(left: 418, top: 131, right: 470, bottom: 155)),
            ],
          ),
        ];

        final reconstructed = ScheduleOcrSpatialReconstructor.reconstructLines(
          structuredLines,
        );
        expect(
          reconstructed,
          equals([
            'Data | Integrante | Turno',
            '20/11/2026 | Ana | 22:00 às 06:00 Plantão',
            '21/11/2026 | Bruno | Folga',
          ]),
        );
      },
    );

    test(
      '3. PDFs digitais/digitalizados respeitam limite de 6 páginas, texto <= 6.000 chars e JSON <= 32 KB',
      () async {
        final pdfSha = sha256.convert(utf8.encode('pdf-9-pages')).toString();
        int? requestedMaxPages;

        final nativeChannel = OurAiAttachmentNativeChannel(
          invoker: (method, [args]) async {
            if (method == 'pickAttachmentFile') {
              return {
                'cancelled': false,
                'filePath': '/data/local/escala_9_pags.pdf',
                'relativePath': 'c1_shared/${pdfSha.substring(0, 12)}_escala_9_pags.pdf',
                'fileName': 'escala_9_pags.pdf',
                'mimeType': 'application/pdf',
                'byteSize': 1024 * 800,
                'sha256': pdfSha,
                'kind': 'pdf',
              };
            }
            if (method == 'extractPdfWithOcr') {
              requestedMaxPages = (args as Map)['maxPages'] as int?;
              return {
                'totalPages': 9,
                'processedPages': 6,
                'truncated': true,
                'engine': 'android_pdf_renderer_mlkit',
                'pages': List.generate(6, (idx) {
                  final p = idx + 1;
                  final filler = List.filled(140, '08:00-17:00').join(' ');
                  return {
                    'pageNumber': p,
                    'rawText': 'Pagina $p $filler',
                    'imageWidth': 1200,
                    'imageHeight': 1600,
                    'structuredLines': [
                      {
                        'text': '1$p/11/2026 $filler',
                        'left': 20,
                        'top': 20,
                        'right': 1100,
                        'bottom': 45,
                        'elements': [
                          {'text': '1$p/11/2026', 'left': 20, 'top': 20, 'right': 140, 'bottom': 45},
                          {'text': filler, 'left': 220, 'top': 20, 'right': 1100, 'bottom': 45},
                        ],
                      },
                    ],
                  };
                }),
              };
            }
            return null;
          },
        );

        final processor = OurAiAttachmentProcessorService(
          nativeChannel: nativeChannel,
        );

        final bundle = await processor.pickAndProcessAttachment(
          source: OurAiAttachmentPickerSource.document,
          coupleId: 'c1',
          threadKind: OurAiThreadKind.shared,
        );

        expect(requestedMaxPages, kOurAiMaxPdfPages);
        expect(bundle, isNotNull);
        final att = bundle!.attachment;
        expect(att.kind, OurAiAttachmentKind.pdf);
        expect(att.pageCount, 9);
        expect(att.processedPages, 6);
        expect(att.truncated, isTrue);
        expect(att.extractedText.length, lessThanOrEqualTo(kOurAiMaxExtractedTextChars));
        final jsonStr = att.toFirestoreAttachmentJson();
        expect(utf8.encode(jsonStr).length, lessThanOrEqualTo(kOurAiMaxAttachmentJsonBytes));

        final restored = OurAiAttachmentModel.tryFromJsonString(jsonStr);
        expect(restored, isNotNull);
        expect(restored!.sha256, pdfSha);
        expect(restored.pageCount, 9);
        expect(restored.processedPages, 6);
      },
    );

    test(
      '4. PDF protegido por senha e PDF corrompido retornam erros claros tipados',
      () async {
        final pdfSha = sha256.convert(utf8.encode('pdf-locked')).toString();

        final lockedChannel = OurAiAttachmentNativeChannel(
          invoker: (method, [args]) async {
            if (method == 'extractPdfWithOcr') {
              throw PlatformException(
                code: 'PDF_PASSWORD_PROTECTED',
                message: 'Este PDF está protegido por senha.',
              );
            }
            return null;
          },
        );
        final lockedProcessor = OurAiAttachmentProcessorService(
          nativeChannel: lockedChannel,
        );

        await expectLater(
          () => lockedProcessor.processPickedFile(
            NativePickedAttachmentFile(
              filePath: '/tmp/locked.pdf',
              relativePath: 'c1_individual/locked.pdf',
              fileName: 'locked.pdf',
              mimeType: 'application/pdf',
              byteSize: 2048,
              sha256: pdfSha,
              kind: OurAiAttachmentKind.pdf,
            ),
          ),
          throwsA(
            isA<OurAiAttachmentException>().having(
              (e) => e.code,
              'code',
              'PDF_PASSWORD_PROTECTED',
            ),
          ),
        );

        final corruptChannel = OurAiAttachmentNativeChannel(
          invoker: (method, [args]) async {
            if (method == 'extractPdfWithOcr') {
              throw PlatformException(
                code: 'INVALID_OR_CORRUPTED_PDF',
                message: 'PDF corrompido.',
              );
            }
            return null;
          },
        );
        final corruptProcessor = OurAiAttachmentProcessorService(
          nativeChannel: corruptChannel,
        );

        await expectLater(
          () => corruptProcessor.processPickedFile(
            NativePickedAttachmentFile(
              filePath: '/tmp/broken.pdf',
              relativePath: 'c1_individual/broken.pdf',
              fileName: 'broken.pdf',
              mimeType: 'application/pdf',
              byteSize: 1024,
              sha256: pdfSha,
              kind: OurAiAttachmentKind.pdf,
            ),
          ),
          throwsA(
            isA<OurAiAttachmentException>().having(
              (e) => e.code,
              'code',
              'INVALID_OR_CORRUPTED_PDF',
            ),
          ),
        );
      },
    );

    test(
      '5. Arquivos acima de 10 MB são rejeitados antes do processamento em todas as camadas',
      () async {
        final overLimit = Uint8List(kOurAiMaxAttachmentBytes + 1);
        final fakeSha = sha256.convert(utf8.encode('over')).toString();

        expect(
          () => OurAiAttachmentModel.createValidated(
            id: 'att_over',
            fileName: 'gigante.pdf',
            mimeType: 'application/pdf',
            kind: OurAiAttachmentKind.pdf,
            byteSize: kOurAiMaxAttachmentBytes + 1,
            sha256: fakeSha,
            localCacheRelativePath: 'c1_individual/gigante.pdf',
            extractionStatus: OurAiAttachmentExtractionStatus.ready,
            extractionEngine: 'pdf',
            extractedText: 'texto',
            createdAt: DateTime(2026, 11, 11),
          ),
          throwsA(
            isA<OurAiAttachmentException>().having(
              (e) => e.code,
              'code',
              'FILE_TOO_LARGE',
            ),
          ),
        );

        const parser = OurAiSpreadsheetDocumentParser();
        expect(
          () => parser.parseBytesInBackground(
            bytes: overLimit,
            fileName: 'grande.txt',
          ),
          throwsA(
            isA<OurAiAttachmentException>().having(
              (e) => e.code,
              'code',
              'FILE_TOO_LARGE',
            ),
          ),
        );

        final processor = OurAiAttachmentProcessorService();
        await expectLater(
          () => processor.processBytesInPrivateCache(
            bytes: overLimit,
            fileName: 'grande.csv',
            mimeType: 'text/csv',
            coupleId: 'c1',
            threadKind: OurAiThreadKind.individual,
          ),
          throwsA(
            isA<OurAiAttachmentException>().having(
              (e) => e.code,
              'code',
              'FILE_TOO_LARGE',
            ),
          ),
        );
      },
    );

    test(
      '6. Planilhas XLSX, ODS e CSV: leitura em Isolate, respeito a 3 abas, 300 linhas e 20 colunas',
      () async {
        const parser = OurAiSpreadsheetDocumentParser();

        // XLSX com 4 abas, aba 1 com 320 linhas e 24 colunas
        final bigRows = <List<String>>[
          List.generate(24, (c) => 'Coluna_$c'),
          for (int r = 1; r <= 319; r++)
            List.generate(24, (c) => 'R${r}C$c'),
        ];
        final xlsxBytes = _buildMinimalXlsx(
          sheets: [
            (name: 'Escala_Nov', rows: bigRows),
            (name: 'Folgas', rows: [['Data', 'Status'], ['15/11/2026', 'Folga']]),
            (name: 'Turnos', rows: [['Dia', 'Horario'], ['16/11/2026', '08:00-17:00']]),
            (name: 'Aba_4_Ignorada', rows: [['Extra'], ['Nao_lida']]),
          ],
        );

        final parsedXlsx = await parser.parseBytesInBackground(
          bytes: xlsxBytes,
          fileName: 'escala_completa.xlsx',
        );
        expect(parsedXlsx.kind, OurAiAttachmentKind.spreadsheet);
        expect(parsedXlsx.sheetSummaries.length, 3);
        expect(parsedXlsx.sheetSummaries.first.processedRowCount, 300);
        expect(parsedXlsx.sheetSummaries.first.processedColumnCount, 20);
        expect(parsedXlsx.truncated, isTrue);
        expect(parsedXlsx.extractedText.contains('Aba_4_Ignorada'), isFalse);
        expect(parsedXlsx.extractedText.length, lessThanOrEqualTo(kOurAiMaxExtractedTextChars));

        // ODS com acentuação e valores reais
        final odsBytes = _buildMinimalOds(
          sheets: [
            (
              name: 'Gastos_Casal',
              rows: [
                ['Data', 'Descrição', 'Valor'],
                ['10/11/2026', 'Supermercado', '245.90'],
                ['11/11/2026', 'Farmácia', '58.00'],
              ],
            ),
          ],
        );
        final parsedOds = await parser.parseBytesInBackground(
          bytes: odsBytes,
          fileName: 'gastos.ods',
        );
        expect(parsedOds.kind, OurAiAttachmentKind.spreadsheet);
        expect(parsedOds.sheetSummaries.length, 1);
        expect(parsedOds.extractedText, contains('Supermercado | 245.90'));

        // CSV com ponto-e-vírgula, aspas escapadas e acentos
        final csvContent = 'Data;Integrante;Observação\n'
            '12/11/2026;Bruno;"Turno 08:00; intervalo 1h"\n'
            '13/11/2026;Ana;Folga remunerada';
        final parsedCsv = await parser.parseBytesInBackground(
          bytes: Uint8List.fromList(utf8.encode(csvContent)),
          fileName: 'escala.csv',
          mimeType: 'text/csv',
        );
        expect(parsedCsv.kind, OurAiAttachmentKind.spreadsheet);
        expect(parsedCsv.extractedText, contains('Turno 08:00; intervalo 1h'));
        expect(parsedCsv.extractedText, contains('13/11/2026 | Ana | Folga remunerada'));
      },
    );

    test(
      '7. Documentos DOCX (parágrafos + tabelas) e TXT (UTF-8 e Latin-1)',
      () async {
        const parser = OurAiSpreadsheetDocumentParser();

        final docxBytes = _buildMinimalDocx(
          paragraphs: [
            'Escala Mensal — Novembro 2026',
            'Observação: folgas confirmadas sujeitas à troca.',
          ],
          tableRows: [
            ['Dia', 'Horário', 'Tipo'],
            ['18/11/2026', '08:00 às 17:00', 'Trabalho'],
            ['19/11/2026', '-', 'Folga'],
          ],
        );
        final parsedDocx = await parser.parseBytesInBackground(
          bytes: docxBytes,
          fileName: 'escala.docx',
        );
        expect(parsedDocx.kind, OurAiAttachmentKind.document);
        expect(parsedDocx.extractedText, contains('Escala Mensal — Novembro 2026'));
        expect(parsedDocx.extractedText, contains('18/11/2026 | 08:00 às 17:00 | Trabalho'));
        expect(parsedDocx.extractedText, contains('19/11/2026 | - | Folga'));

        final txtBytes = Uint8List.fromList(
          latin1.encode('Anotações do mês\nDia 25/11/2026: Folga combinada'),
        );
        final parsedTxt = await parser.parseBytesInBackground(
          bytes: txtBytes,
          fileName: 'notas.txt',
          mimeType: 'text/plain',
        );
        expect(parsedTxt.kind, OurAiAttachmentKind.document);
        expect(parsedTxt.extractedText, contains('Anotações do mês'));
      },
    );

    test(
      '8. Arquivos inválidos, legados ou corrompidos falham de forma controlada e sem crash',
      () async {
        const parser = OurAiSpreadsheetDocumentParser();

        // XLSX com bytes aleatórios
        await expectLater(
          () => parser.parseBytesInBackground(
            bytes: Uint8List.fromList([1, 2, 3, 4, 5, 6]),
            fileName: 'corrompido.xlsx',
          ),
          throwsA(
            isA<OurAiAttachmentException>().having(
              (e) => e.code,
              'code',
              'CORRUPTED_OR_INVALID_FILE',
            ),
          ),
        );

        // XLS binário legado
        await expectLater(
          () => parser.parseBytesInBackground(
            bytes: Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]),
            fileName: 'antiga.xls',
          ),
          throwsA(
            isA<OurAiAttachmentException>().having(
              (e) => e.code,
              'code',
              'UNSUPPORTED_LEGACY_FORMAT',
            ),
          ),
        );

        // DOCX sem word/document.xml
        final emptyZip = ZipEncoder().encode(
          Archive()..addFile(ArchiveFile('readme.txt', 2, [65, 66])),
        )!;
        await expectLater(
          () => parser.parseBytesInBackground(
            bytes: Uint8List.fromList(emptyZip),
            fileName: 'sem_xml.docx',
          ),
          throwsA(
            isA<OurAiAttachmentException>().having(
              (e) => e.code,
              'code',
              'CORRUPTED_OR_INVALID_FILE',
            ),
          ),
        );

        // TXT com byte NUL binário disfarçado
        await expectLater(
          () => parser.parseBytesInBackground(
            bytes: Uint8List.fromList([72, 101, 0, 108, 111]),
            fileName: 'falso.txt',
          ),
          throwsA(
            isA<OurAiAttachmentException>().having(
              (e) => e.code,
              'code',
              'CORRUPTED_OR_INVALID_FILE',
            ),
          ),
        );

        // Modelo rejeita micro-miniatura acima do teto seguro (impede binários Base64 grandes no Firestore)
        expect(
          () => OurAiAttachmentModel.createValidated(
            id: 'att_bad_thumb',
            fileName: 'foto.jpg',
            mimeType: 'image/jpeg',
            kind: OurAiAttachmentKind.image,
            byteSize: 50000,
            sha256: sha256.convert(utf8.encode('x')).toString(),
            localCacheRelativePath: 'c1_individual/foto.jpg',
            extractionStatus: OurAiAttachmentExtractionStatus.ready,
            extractionEngine: 'mlkit',
            extractedText: 'ok',
            createdAt: DateTime(2026, 11, 11),
            microThumbnailBase64: List.filled(kOurAiMaxMicroThumbnailChars + 10, 'A').join(),
          ),
          throwsA(
            isA<OurAiAttachmentException>().having(
              (e) => e.code,
              'code',
              'BINARY_TOO_LARGE_FOR_FIRESTORE',
            ),
          ),
        );
      },
    );

    test(
      '9. Cache privado SHA-256 no dispositivo e limpeza APENAS quando não houver referências válidas',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('our_ai_cache_5a_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final csvBytes = Uint8List.fromList(
          utf8.encode('Dia;Turno\n14/11/2026;Folga\n'),
        );
        final expectedSha = sha256.convert(csvBytes).toString();
        List<String>? capturedKeepList;

        final mockChannel = OurAiAttachmentNativeChannel(
          invoker: (method, [args]) async {
            if (method == 'prunePrivateAttachmentCache') {
              capturedKeepList = ((args as Map)['keepRelativePaths'] as List<dynamic>)
                  .map((e) => e.toString())
                  .toList();
              return {'deletedCount': 1, 'freedBytes': 512};
            }
            return null;
          },
        );

        final processor = OurAiAttachmentProcessorService(
          nativeChannel: mockChannel,
        );

        final bundle = await processor.processBytesInPrivateCache(
          bytes: csvBytes,
          fileName: 'folgas.csv',
          mimeType: 'text/csv',
          coupleId: 'c1',
          threadKind: OurAiThreadKind.individual,
          cacheRootDirectory: tempDir,
          now: DateTime(2026, 11, 11),
        );

        expect(bundle.attachment.sha256, expectedSha);
        expect(bundle.localFilePath, isNotNull);
        expect(File(bundle.localFilePath!).existsSync(), isTrue);
        expect(await File(bundle.localFilePath!).readAsBytes(), equals(csvBytes));

        final now = DateTime(2026, 11, 11, 10, 0);
        final referencedMsg = OurAiMessageModel(
          id: 'm1',
          coupleId: 'c1',
          ownerUid: 'u1',
          visibility: VisibilityScope.privateScope,
          threadKind: OurAiThreadKind.individual,
          senderUid: 'u1',
          senderRole: OurAiSenderRole.partnerBlue,
          senderName: 'Bruno',
          text: 'Segue minha escala',
          attachmentJson: bundle.attachment.toFirestoreAttachmentJson(),
          createdBy: 'u1',
          createdAt: now,
          updatedBy: 'u1',
          updatedAt: now,
        );

        // Se uma thread ainda não terminou de carregar, NADA é apagado
        final blockedPrune = await processor.pruneUnusedCacheIfSafe(
          privateMessages: [referencedMsg],
          sharedMessages: const [],
          isPrivateThreadLoaded: true,
          isSharedThreadLoaded: false,
        );
        expect(blockedPrune.deletedCount, 0);
        expect(capturedKeepList, isNull);

        // Quando ambas estão carregadas, mantém exatamente todas as referências válidas
        final safePrune = await processor.pruneUnusedCacheIfSafe(
          privateMessages: [referencedMsg],
          sharedMessages: const [],
          isPrivateThreadLoaded: true,
          isSharedThreadLoaded: true,
        );
        expect(safePrune.deletedCount, 1);
        expect(
          capturedKeepList,
          contains(bundle.attachment.localCacheRelativePath),
        );
      },
    );

    test(
      '10. Compatibilidade preservada com ScheduleOcrService existente no módulo Planejamento',
      () async {
        final messenger = TestDefaultBinaryMessengerBinding
            .instance.defaultBinaryMessenger;
        const channel = MethodChannel(
          'br.com.ourspace.our_space/planning_native',
        );

        // A) Retorno clássico sem structuredLines
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'pickAndRecognizeScheduleImage') {
            return {
              'cancelled': false,
              'rawText': '15/11/2026 08:00 às 17:00 Trabalho\n16/11/2026 Folga',
              'lines': ['15/11/2026 08:00 às 17:00 Trabalho', '16/11/2026 Folga'],
              'imagePath': '/cache/foto.jpg',
            };
          }
          return true;
        });

        final ocrService = ScheduleOcrService();
        final legacyRes = await ocrService.pickAndRecognizeSchedule(
          fromCamera: true,
          referenceMonth: DateTime(2026, 11, 1),
        );
        expect(legacyRes, isNotNull);
        expect(legacyRes!.draftRows.length, 2);
        expect(legacyRes.draftRows.first.shiftType, WorkShiftType.work);
        expect(legacyRes.draftRows.last.shiftType, WorkShiftType.dayOff);

        // B) Retorno novo com structuredLines (boundingBox) também melhora Planejamento
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'pickAndRecognizeScheduleImage') {
            return {
              'cancelled': false,
              'rawText': '17/11/2026\n18/11/2026\n09:00 às 18:00\nFolga',
              'lines': ['17/11/2026', '18/11/2026', '09:00 às 18:00', 'Folga'],
              'imagePath': '/cache/tabela.jpg',
              'structuredLines': [
                {
                  'text': '17/11/2026',
                  'left': 20,
                  'top': 100,
                  'right': 120,
                  'bottom': 124,
                  'elements': [],
                },
                {
                  'text': '18/11/2026',
                  'left': 20,
                  'top': 150,
                  'right': 120,
                  'bottom': 174,
                  'elements': [],
                },
                {
                  'text': '09:00 às 18:00',
                  'left': 220,
                  'top': 102,
                  'right': 360,
                  'bottom': 126,
                  'elements': [],
                },
                {
                  'text': 'Folga',
                  'left': 220,
                  'top': 152,
                  'right': 280,
                  'bottom': 176,
                  'elements': [],
                },
              ],
            };
          }
          return true;
        });

        final spatialRes = await ocrService.pickAndRecognizeSchedule(
          fromCamera: false,
          referenceMonth: DateTime(2026, 11, 1),
        );
        expect(spatialRes, isNotNull);
        expect(spatialRes!.draftRows.length, 2);
        expect(spatialRes.draftRows[0].date, DateTime(2026, 11, 17));
        expect(spatialRes.draftRows[0].startTimeMinutes, 9 * 60);
        expect(spatialRes.draftRows[1].date, DateTime(2026, 11, 18));
        expect(spatialRes.draftRows[1].shiftType, WorkShiftType.dayOff);

        // Restaura handler padrão neutro
        messenger.setMockMethodCallHandler(channel, (_) async => true);
      },
    );
  });
}
