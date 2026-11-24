import 'package:flutter/services.dart';

import '../models/work_shift_model.dart';

/// Caixa delimitadora (coordenadas em pixels na imagem processada) vinda do ML Kit.
class OcrBoundingBox {
  const OcrBoundingBox({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final int left;
  final int top;
  final int right;
  final int bottom;

  int get width => (right - left).clamp(0, 100000);
  int get height => (bottom - top).clamp(0, 100000);
  double get centerX => (left + right) / 2.0;
  double get centerY => (top + bottom) / 2.0;

  factory OcrBoundingBox.fromMap(Map<dynamic, dynamic> map) {
    return OcrBoundingBox(
      left: (map['left'] as num?)?.toInt() ?? 0,
      top: (map['top'] as num?)?.toInt() ?? 0,
      right: (map['right'] as num?)?.toInt() ?? 0,
      bottom: (map['bottom'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'left': left,
        'top': top,
        'right': right,
        'bottom': bottom,
      };
}

/// Palavra individual reconhecida pelo ML Kit com posição espacial.
class OcrWordBox {
  const OcrWordBox({
    required this.text,
    required this.box,
  });

  final String text;
  final OcrBoundingBox box;

  factory OcrWordBox.fromMap(Map<dynamic, dynamic> map) {
    return OcrWordBox(
      text: ((map['text'] as String?) ?? '').trim(),
      box: OcrBoundingBox.fromMap(map),
    );
  }
}

/// Linha reconhecida pelo ML Kit preservando `boundingBox` e palavras (`elements`).
class OcrStructuredLine {
  const OcrStructuredLine({
    required this.text,
    required this.box,
    this.words = const [],
  });

  final String text;
  final OcrBoundingBox box;
  final List<OcrWordBox> words;

  factory OcrStructuredLine.fromMap(Map<dynamic, dynamic> map) {
    final rawElements = map['elements'];
    final words = <OcrWordBox>[];
    if (rawElements is List) {
      for (final el in rawElements) {
        if (el is Map) {
          final w = OcrWordBox.fromMap(el);
          if (w.text.isNotEmpty) words.add(w);
        }
      }
    }
    return OcrStructuredLine(
      text: ((map['text'] as String?) ?? '').trim(),
      box: OcrBoundingBox.fromMap(map),
      words: words,
    );
  }
}

/// Reconstrução espacial de linhas e colunas a partir das caixas delimitadoras
/// do Google ML Kit, evitando que tabelas sejam quebradas por blocos verticais.
class ScheduleOcrSpatialReconstructor {
  const ScheduleOcrSpatialReconstructor._();

  static List<String> reconstructLines(
    List<OcrStructuredLine> structuredLines, {
    String columnSeparator = ' | ',
  }) {
    final List<OcrWordBox> tokens = [];
    for (final line in structuredLines) {
      if (line.words.isNotEmpty) {
        for (final w in line.words) {
          if (w.text.trim().isNotEmpty) {
            tokens.add(w);
          }
        }
      } else if (line.text.trim().isNotEmpty) {
        tokens.add(OcrWordBox(text: line.text.trim(), box: line.box));
      }
    }

    if (tokens.isEmpty) {
      return structuredLines
          .map((l) => l.text.trim())
          .where((t) => t.isNotEmpty)
          .toList();
    }

    // Estima altura mediana de linha e largura média de caractere para agrupar
    // linhas horizontais e detectar separação entre colunas de tabela.
    final heights = tokens
        .map((t) => t.box.height)
        .where((h) => h > 0)
        .toList()
      ..sort();
    final double medianHeight =
        heights.isEmpty ? 24.0 : heights[heights.length ~/ 2].toDouble();

    final charWidths = <double>[];
    for (final t in tokens) {
      if (t.box.width > 0 && t.text.isNotEmpty) {
        charWidths.add(t.box.width / t.text.length);
      }
    }
    charWidths.sort();
    final double medianCharWidth = charWidths.isEmpty
        ? 10.0
        : charWidths[charWidths.length ~/ 2].clamp(4.0, 48.0);

    final double yTolerance =
        (medianHeight * 0.55).clamp(8.0, 48.0);
    final double columnGapThreshold =
        (medianCharWidth * 2.4).clamp(16.0, 96.0);

    final sortedByY = List<OcrWordBox>.from(tokens)
      ..sort((a, b) {
        final cy = a.box.centerY.compareTo(b.box.centerY);
        if (cy != 0) return cy;
        return a.box.left.compareTo(b.box.left);
      });

    final List<List<OcrWordBox>> rowClusters = [];
    final List<double> rowBaselines = [];

    for (final token in sortedByY) {
      int bestRowIdx = -1;
      double bestDiff = double.infinity;
      for (int i = 0; i < rowBaselines.length; i++) {
        final diff = (token.box.centerY - rowBaselines[i]).abs();
        if (diff <= yTolerance && diff < bestDiff) {
          bestDiff = diff;
          bestRowIdx = i;
        }
      }

      if (bestRowIdx < 0) {
        rowClusters.add([token]);
        rowBaselines.add(token.box.centerY);
      } else {
        final cluster = rowClusters[bestRowIdx];
        cluster.add(token);
        final sumY =
            cluster.fold<double>(0.0, (acc, item) => acc + item.box.centerY);
        rowBaselines[bestRowIdx] = sumY / cluster.length;
      }
    }

    final indexedRows = List.generate(rowClusters.length, (i) => i)
      ..sort((a, b) => rowBaselines[a].compareTo(rowBaselines[b]));

    final List<String> reconstructed = [];
    for (final idx in indexedRows) {
      final row = rowClusters[idx]
        ..sort((a, b) => a.box.left.compareTo(b.box.left));
      final buf = StringBuffer();
      OcrWordBox? prev;
      for (final token in row) {
        if (prev != null) {
          final gap = token.box.left - prev.box.right;
          if (gap >= columnGapThreshold && columnSeparator.isNotEmpty) {
            buf.write(columnSeparator);
          } else {
            buf.write(' ');
          }
        }
        buf.write(token.text);
        prev = token;
      }
      final lineStr = buf.toString().trim();
      if (lineStr.isNotEmpty) {
        reconstructed.add(lineStr);
      }
    }

    return reconstructed;
  }

  static String reconstructText(
    List<OcrStructuredLine> structuredLines, {
    String columnSeparator = ' | ',
  }) {
    return reconstructLines(
      structuredLines,
      columnSeparator: columnSeparator,
    ).join('\n');
  }
}

/// Linha preliminar extraída via OCR que DEVE passar por revisão manual
/// antes de ser persistida no Cloud Firestore (Seção 5.2 e Seção 10).
class OcrDraftShiftRow {
  const OcrDraftShiftRow({
    required this.id,
    this.date,
    this.startTimeMinutes,
    this.endTimeMinutes,
    this.breakDurationMinutes = 60,
    required this.shiftType,
    required this.rawLineText,
    required this.needsManualCorrection,
    this.validationWarning,
    this.isIncluded = true,
  });

  final String id;
  final DateTime? date;
  final int? startTimeMinutes;
  final int? endTimeMinutes;
  final int breakDurationMinutes;
  final WorkShiftType shiftType;
  final String rawLineText;
  final bool needsManualCorrection;
  final String? validationWarning;
  final bool isIncluded;

  /// Verifica se todos os campos obrigatórios desta linha estão válidos para salvar.
  bool get isReadyToSave {
    if (!isIncluded) return true;
    if (date == null) return false;
    if (shiftType.isWorking) {
      if (startTimeMinutes == null || endTimeMinutes == null) return false;
    }
    return true;
  }

  OcrDraftShiftRow copyWith({
    String? id,
    DateTime? date,
    int? startTimeMinutes,
    int? endTimeMinutes,
    int? breakDurationMinutes,
    WorkShiftType? shiftType,
    String? rawLineText,
    bool? needsManualCorrection,
    String? validationWarning,
    bool clearWarning = false,
    bool? isIncluded,
  }) {
    final nextDate = date ?? this.date;
    final nextType = shiftType ?? this.shiftType;
    final nextStart = startTimeMinutes ?? this.startTimeMinutes;
    final nextEnd = endTimeMinutes ?? this.endTimeMinutes;

    final bool stillIncomplete = nextDate == null ||
        (nextType.isWorking && (nextStart == null || nextEnd == null));

    return OcrDraftShiftRow(
      id: id ?? this.id,
      date: nextDate,
      startTimeMinutes: nextStart,
      endTimeMinutes: nextEnd,
      breakDurationMinutes: breakDurationMinutes ?? this.breakDurationMinutes,
      shiftType: nextType,
      rawLineText: rawLineText ?? this.rawLineText,
      needsManualCorrection:
          needsManualCorrection ?? stillIncomplete,
      validationWarning: clearWarning
          ? null
          : (stillIncomplete
              ? (validationWarning ?? this.validationWarning)
              : null),
      isIncluded: isIncluded ?? this.isIncluded,
    );
  }
}

/// Resultado consolidado do processamento OCR de uma imagem de escala (Seção 5.2).
class OcrExtractionResult {
  const OcrExtractionResult({
    required this.rawText,
    this.imagePath,
    required this.draftRows,
  });

  final String rawText;
  final String? imagePath;
  final List<OcrDraftShiftRow> draftRows;

  bool get hasWarnings =>
      draftRows.any((r) => r.isIncluded && (r.needsManualCorrection || !r.isReadyToSave));

  int get includedCount => draftRows.where((r) => r.isIncluded).length;
}

/// Analisador determinístico de texto OCR de escalas de trabalho (Seção 5.2).
/// Reconhece datas, horários de entrada/saída, intervalos, dias trabalhados e folgas,
/// e marca campos ilegíveis ou incompletos para correção manual obrigatória.
class ScheduleOcrParser {
  static final RegExp _fullDateRegex = RegExp(
    r'\b(\d{1,2})[/\-\.](\d{1,2})(?:[/\-\.](\d{2,4}))?\b',
  );

  static final RegExp _dayPrefixRegex = RegExp(
    r'^\s*(?:dia\s*)?(\d{1,2})\b(?:\s*[\-–—:]|\s+(?:seg|ter|qua|qui|sex|sab|sáb|dom))',
    caseSensitive: false,
  );

  static final RegExp _timeRegex = RegExp(
    r'\b([01]?\d|2[0-3])\s*(?::|h|H)\s*([0-5]\d)?\b',
  );

  static OcrExtractionResult parseScheduleText(
    String rawText, {
    String? imagePath,
    DateTime? referenceMonth,
  }) {
    final ref = referenceMonth ?? DateTime.now();
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final List<OcrDraftShiftRow> rows = [];
    int rowCounter = 0;

    for (final line in lines) {
      final lower = line.toLowerCase();

      // Ignora cabeçalhos genéricos de tabelas que não possuem números nem palavras de turno
      final hasDigits = RegExp(r'\d').hasMatch(line);
      final hasShiftKeyword = lower.contains('folga') ||
          lower.contains('dsr') ||
          lower.contains('férias') ||
          lower.contains('ferias') ||
          lower.contains('plantão') ||
          lower.contains('plantao') ||
          lower.contains('remoto') ||
          lower.contains('home office') ||
          lower.contains('trabalho') ||
          lower.contains('turno') ||
          lower.contains('escala');

      if (!hasDigits && !hasShiftKeyword) {
        continue;
      }

      // 1. Extrai data
      DateTime? parsedDate;
      final fullMatch = _fullDateRegex.firstMatch(line);
      if (fullMatch != null) {
        final d = int.tryParse(fullMatch.group(1) ?? '');
        final m = int.tryParse(fullMatch.group(2) ?? '');
        int? y = int.tryParse(fullMatch.group(3) ?? '');
        if (y != null && y < 100) {
          y += 2000;
        }
        final year = y ?? ref.year;
        if (d != null && m != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
          parsedDate = DateTime(year, m, d);
        }
      } else {
        final dayMatch = _dayPrefixRegex.firstMatch(line);
        if (dayMatch != null) {
          final d = int.tryParse(dayMatch.group(1) ?? '');
          if (d != null && d >= 1 && d <= 31) {
            parsedDate = DateTime(ref.year, ref.month, d);
          }
        }
      }

      // 2. Identifica tipo de turno
      WorkShiftType shiftType = WorkShiftType.work;
      if (lower.contains('folga') ||
          lower.contains('dsr') ||
          lower.contains('descanso') ||
          lower.contains('livre')) {
        shiftType = WorkShiftType.dayOff;
      } else if (lower.contains('férias') || lower.contains('ferias')) {
        shiftType = WorkShiftType.vacation;
      } else if (lower.contains('plantão') || lower.contains('plantao')) {
        shiftType = WorkShiftType.onCall;
      } else if (lower.contains('remoto') || lower.contains('home office')) {
        shiftType = WorkShiftType.remote;
      }

      // 3. Extrai horários (ignorando o trecho da data já encontrada)
      String lineWithoutDate = line;
      if (fullMatch != null) {
        lineWithoutDate = line.replaceFirst(fullMatch.group(0)!, ' ');
      }

      final timeMatches = _timeRegex.allMatches(lineWithoutDate).toList();
      final List<int> extractedMinutes = [];
      for (final tm in timeMatches) {
        final h = int.tryParse(tm.group(1) ?? '');
        final m = int.tryParse(tm.group(2) ?? '0') ?? 0;
        if (h != null && h >= 0 && h <= 23 && m >= 0 && m <= 59) {
          // Se não tinha ':' nem 'h' explícito, _timeRegex já exige ':' ou 'h'
          extractedMinutes.add(h * 60 + m);
        }
      }

      int? startMin;
      int? endMin;
      int breakMin = 60;

      if (extractedMinutes.length >= 4) {
        // Ex.: 08:00 12:00 13:00 17:00 (entrada, saída almoço, volta almoço, saída)
        startMin = extractedMinutes.first;
        endMin = extractedMinutes.last;
        final interval = extractedMinutes[2] - extractedMinutes[1];
        if (interval > 0 && interval <= 240) {
          breakMin = interval;
        }
      } else if (extractedMinutes.length >= 2) {
        startMin = extractedMinutes[0];
        endMin = extractedMinutes[1];
      } else if (extractedMinutes.length == 1) {
        startMin = extractedMinutes[0];
      }

      // Ignora linhas puramente numéricas sem data, sem horário e sem palavra-chave
      if (parsedDate == null && extractedMinutes.isEmpty && !hasShiftKeyword) {
        continue;
      }

      rowCounter++;
      bool needsCorrection = false;
      final List<String> warnings = [];

      if (parsedDate == null) {
        needsCorrection = true;
        warnings.add('Data ilegível ou ausente');
      }

      if (shiftType.isWorking) {
        if (startMin == null || endMin == null) {
          needsCorrection = true;
          warnings.add('Horário de entrada/saída incompleto');
        }
      } else {
        // Para Folga ou Férias, define horários neutros padrão
        startMin ??= 0;
        endMin ??= 0;
        breakMin = 0;
      }

      rows.add(
        OcrDraftShiftRow(
          id: 'ocr_row_$rowCounter',
          date: parsedDate,
          startTimeMinutes: startMin,
          endTimeMinutes: endMin,
          breakDurationMinutes: breakMin,
          shiftType: shiftType,
          rawLineText: line,
          needsManualCorrection: needsCorrection,
          validationWarning: warnings.isEmpty ? null : warnings.join(' • '),
        ),
      );
    }

    return OcrExtractionResult(
      rawText: rawText,
      imagePath: imagePath,
      draftRows: rows,
    );
  }
}

/// Serviço de OCR para importação de escalas de trabalho por foto/galeria (Seção 5.2).
/// Utiliza Google ML Kit Text Recognition nativo no Android via MethodChannel.
class ScheduleOcrService {
  static const MethodChannel _channel = MethodChannel(
    'br.com.ourspace.our_space/planning_native',
  );

  /// Abre a câmera ou galeria do dispositivo Android, executa o reconhecimento
  /// de texto local via Google ML Kit Text Recognition e retorna os rascunhos
  /// para a Tela de Revisão Manual.
  Future<OcrExtractionResult?> pickAndRecognizeSchedule({
    required bool fromCamera,
    DateTime? referenceMonth,
  }) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'pickAndRecognizeScheduleImage',
      {'source': fromCamera ? 'camera' : 'gallery'},
    );

    if (result == null || result['cancelled'] == true) {
      return null;
    }

    final structuredLines = _parseStructuredLines(result['structuredLines']);
    final rawText = structuredLines.isNotEmpty
        ? ScheduleOcrSpatialReconstructor.reconstructText(
            structuredLines,
            columnSeparator: ' ',
          )
        : ((result['rawText'] as String?) ?? '');
    final imagePath =
        (result['imagePath'] as String?) ?? (result['imageSource'] as String?);

    return ScheduleOcrParser.parseScheduleText(
      rawText,
      imagePath: imagePath,
      referenceMonth: referenceMonth,
    );
  }

  /// Executa OCR em um arquivo de imagem já existente no dispositivo.
  Future<OcrExtractionResult> recognizeFromFilePath(
    String filePath, {
    DateTime? referenceMonth,
  }) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'recognizeTextFromFilePath',
      {'filePath': filePath},
    );

    final structuredLines = _parseStructuredLines(result?['structuredLines']);
    final rawText = structuredLines.isNotEmpty
        ? ScheduleOcrSpatialReconstructor.reconstructText(
            structuredLines,
            columnSeparator: ' ',
          )
        : ((result?['rawText'] as String?) ?? '');
    return ScheduleOcrParser.parseScheduleText(
      rawText,
      imagePath: filePath,
      referenceMonth: referenceMonth,
    );
  }

  static List<OcrStructuredLine> _parseStructuredLines(dynamic rawList) {
    if (rawList is! List) return const [];
    final out = <OcrStructuredLine>[];
    for (final item in rawList) {
      if (item is Map) {
        final parsed = OcrStructuredLine.fromMap(item);
        if (parsed.text.isNotEmpty || parsed.words.isNotEmpty) {
          out.add(parsed);
        }
      }
    }
    return out;
  }

  /// Processa texto bruto extraído de escala (útil para revisão ou testes automatizados).
  OcrExtractionResult parseRawScheduleText(
    String rawText, {
    DateTime? referenceMonth,
  }) {
    return ScheduleOcrParser.parseScheduleText(
      rawText,
      referenceMonth: referenceMonth,
    );
  }
}
