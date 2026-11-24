import '../models/work_shift_model.dart';
import 'schedule_ocr_service.dart';

/// Tipo de entrada identificada pela interpretação estruturada de escalas.
enum InterpretedDayKind {
  dayOff(label: 'Folga'),
  work(label: 'Trabalho'),
  onCall(label: 'Plantão'),
  remote(label: 'Remoto'),
  vacation(label: 'Férias');

  const InterpretedDayKind({required this.label});
  final String label;

  WorkShiftType toWorkShiftType() {
    switch (this) {
      case InterpretedDayKind.dayOff:
        return WorkShiftType.dayOff;
      case InterpretedDayKind.work:
        return WorkShiftType.work;
      case InterpretedDayKind.onCall:
        return WorkShiftType.onCall;
      case InterpretedDayKind.remote:
        return WorkShiftType.remote;
      case InterpretedDayKind.vacation:
        return WorkShiftType.vacation;
    }
  }
}

/// Dia interpretado a partir de texto livre ou fotografia (para prévia e revisão manual).
class InterpretedScheduleDay {
  const InterpretedScheduleDay({
    required this.id,
    required this.date,
    required this.kind,
    this.startTimeMinutes,
    this.endTimeMinutes,
    this.hasExplicitHours = false,
    required this.rawFragment,
    this.needsReview = false,
    this.warning,
    this.isIncluded = true,
  });

  final String id;
  final DateTime? date;
  final InterpretedDayKind kind;
  final int? startTimeMinutes;
  final int? endTimeMinutes;
  final bool hasExplicitHours;
  final String rawFragment;
  final bool needsReview;
  final String? warning;
  final bool isIncluded;

  String? get dateKey =>
      date == null ? null : WorkShiftModel.formatDateKey(date!);

  InterpretedScheduleDay copyWith({
    String? id,
    DateTime? date,
    InterpretedDayKind? kind,
    int? startTimeMinutes,
    int? endTimeMinutes,
    bool? hasExplicitHours,
    String? rawFragment,
    bool? needsReview,
    String? warning,
    bool clearWarning = false,
    bool? isIncluded,
  }) {
    return InterpretedScheduleDay(
      id: id ?? this.id,
      date: date ?? this.date,
      kind: kind ?? this.kind,
      startTimeMinutes: startTimeMinutes ?? this.startTimeMinutes,
      endTimeMinutes: endTimeMinutes ?? this.endTimeMinutes,
      hasExplicitHours: hasExplicitHours ?? this.hasExplicitHours,
      rawFragment: rawFragment ?? this.rawFragment,
      needsReview: needsReview ?? this.needsReview,
      warning: clearWarning ? null : (warning ?? this.warning),
      isIncluded: isIncluded ?? this.isIncluded,
    );
  }
}

/// Requisição unificada preparada para a tela de folgas e futuramente para o OUR AI (Seção 6).
class ScheduleInterpretationRequest {
  const ScheduleInterpretationRequest({
    this.rawText,
    this.imageFilePath,
    required this.memberUid,
    required this.memberName,
    this.referenceMonth,
    this.referenceYear,
    this.explicitlyConfirmedMonthYear = false,
    this.now,
  });

  final String? rawText;
  final String? imageFilePath;
  final String memberUid;
  final String memberName;
  final int? referenceMonth;
  final int? referenceYear;
  final bool explicitlyConfirmedMonthYear;
  final DateTime? now;
}

/// Resultado estruturado da interpretação de escala por texto ou imagem (Seções 2 e 6).
class ScheduleInterpretationResult {
  const ScheduleInterpretationResult({
    required this.memberUid,
    required this.memberName,
    required this.sourceKind, // 'text' | 'image'
    required this.rawText,
    this.imagePath,
    required this.entries,
    this.resolvedMonth,
    this.resolvedYear,
    required this.isMonthAmbiguous,
    required this.isYearAmbiguous,
    this.clarificationPrompt,
    this.warnings = const [],
  });

  final String memberUid;
  final String memberName;
  final String sourceKind;
  final String rawText;
  final String? imagePath;
  final List<InterpretedScheduleDay> entries;
  final int? resolvedMonth;
  final int? resolvedYear;
  final bool isMonthAmbiguous;
  final bool isYearAmbiguous;
  final String? clarificationPrompt;
  final List<String> warnings;

  bool get needsClarification => isMonthAmbiguous || isYearAmbiguous;

  List<InterpretedScheduleDay> get includedEntries =>
      entries.where((e) => e.isIncluded && e.date != null).toList();

  List<DateTime> get extractedDayOffDates => includedEntries
      .where((e) =>
          e.kind == InterpretedDayKind.dayOff ||
          e.kind == InterpretedDayKind.vacation)
      .map((e) => e.date!)
      .toList()
    ..sort();

  List<DateTime> get extractedWorkDates => includedEntries
      .where((e) =>
          e.kind != InterpretedDayKind.dayOff &&
          e.kind != InterpretedDayKind.vacation)
      .map((e) => e.date!)
      .toList()
    ..sort();

  bool get isReadyToSave =>
      !needsClarification &&
      includedEntries.isNotEmpty &&
      !includedEntries.any((e) => e.needsReview);
}

/// Serviço reutilizável de interpretação de escalas e folgas (Seções 2 e 6).
/// Atende ao cadastro por texto no Calendário de Folgas e fica pronto para o OUR AI
/// interpretar tanto mensagens de texto quanto fotografias via Google ML Kit.
class ScheduleInterpretationService {
  ScheduleInterpretationService({ScheduleOcrService? ocrService})
      : _ocrService = ocrService ?? ScheduleOcrService();

  final ScheduleOcrService _ocrService;

  static const Map<String, int> _monthMap = {
    'janeiro': 1,
    'jan': 1,
    'fevereiro': 2,
    'fev': 2,
    'março': 3,
    'marco': 3,
    'mar': 3,
    'abril': 4,
    'abr': 4,
    'maio': 5,
    'mai': 5,
    'junho': 6,
    'jun': 6,
    'julho': 7,
    'jul': 7,
    'agosto': 8,
    'ago': 8,
    'setembro': 9,
    'set': 9,
    'outubro': 10,
    'out': 10,
    'novembro': 11,
    'nov': 11,
    'dezembro': 12,
    'dez': 12,
  };

  static const List<String> monthNamesPt = [
    'Janeiro',
    'Fevereiro',
    'Março',
    'Abril',
    'Maio',
    'Junho',
    'Julho',
    'Agosto',
    'Setembro',
    'Outubro',
    'Novembro',
    'Dezembro',
  ];

  static int daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  /// Interpreta uma escala ou lista de folgas descrita em texto livre em Português.
  ScheduleInterpretationResult interpretFromText(
    ScheduleInterpretationRequest request,
  ) {
    final now = request.now ?? DateTime.now();
    final raw = (request.rawText ?? '').trim();
    if (raw.isEmpty) {
      return ScheduleInterpretationResult(
        memberUid: request.memberUid,
        memberName: request.memberName,
        sourceKind: 'text',
        rawText: raw,
        entries: const [],
        resolvedMonth: request.referenceMonth,
        resolvedYear: request.referenceYear ?? now.year,
        isMonthAmbiguous: true,
        isYearAmbiguous: false,
        clarificationPrompt:
            'Digite os dias de folga ou a escala antes de interpretar.',
      );
    }

    // Remove acentos básicos em cópia normalizada mantendo dígitos e pontuações
    final lower = raw.toLowerCase();
    final List<String> warnings = [];

    // 1. Detecta anos explícitos (2020..2039) no texto
    final yearMatches = RegExp(r'\b(20[2-3]\d)\b')
        .allMatches(lower)
        .map((m) => int.parse(m.group(1)!))
        .toSet()
        .toList();

    int? detectedYear = yearMatches.length == 1 ? yearMatches.first : null;
    bool yearAmbiguous = false;
    if (yearMatches.length > 1) {
      yearAmbiguous = true;
      warnings.add(
        'Mais de um ano encontrado no texto (${yearMatches.join(", ")}). Confirme qual ano aplicar.',
      );
    }

    // 2. Detecta meses por nome em português no texto
    final monthPattern = RegExp(
      r'\b(janeiro|jan|fevereiro|fev|março|marco|mar|abril|abr|maio|mai|junho|jun|julho|jul|agosto|ago|setembro|set|outubro|out|novembro|nov|dezembro|dez)\b',
    );
    final Set<int> mentionedMonthNumbers = <int>{};
    for (final m in monthPattern.allMatches(lower)) {
      final token = m.group(1)!;
      final numMonth = _monthMap[token];
      if (numMonth != null) mentionedMonthNumbers.add(numMonth);
    }

    // 3. Detecta datas explícitas dd/mm ou dd/mm/yyyy
    final fullDateReg =
        RegExp(r'\b(\d{1,2})[/\-](\d{1,2})(?:[/\-](20[2-3]\d|\d{2}))?\b');
    final explicitDatesInText = <({DateTime? date, int? rawDay, int? rawMonth, int? rawYear, String frag, int start, int end})>[];

    for (final m in fullDateReg.allMatches(raw)) {
      final d = int.tryParse(m.group(1)!);
      final mo = int.tryParse(m.group(2)!);
      int? yr = m.group(3) != null ? int.tryParse(m.group(3)!) : null;
      if (yr != null && yr < 100) yr += 2000;
      if (d != null && mo != null && mo >= 1 && mo <= 12) {
        mentionedMonthNumbers.add(mo);
        if (yr != null && detectedYear == null && yearMatches.isEmpty) {
          detectedYear = yr;
        }
        explicitDatesInText.add((
          date: null,
          rawDay: d,
          rawMonth: mo,
          rawYear: yr,
          frag: m.group(0)!,
          start: m.start,
          end: m.end,
        ));
      }
    }

    // Resolve mês/ano padrão global caso o texto cite um único mês ou use referência
    int? resolvedMonth;
    bool monthAmbiguous = false;

    if (request.explicitlyConfirmedMonthYear && request.referenceMonth != null) {
      resolvedMonth = request.referenceMonth;
      monthAmbiguous = false;
      if (request.referenceYear != null) {
        yearAmbiguous = false;
      }
    } else if (mentionedMonthNumbers.length == 1) {
      resolvedMonth = mentionedMonthNumbers.first;
    } else if (mentionedMonthNumbers.length > 1 && explicitDatesInText.isEmpty) {
      monthAmbiguous = true;
      warnings.add('Mais de um mês citado no texto. Confirme o mês correto.');
    } else if (mentionedMonthNumbers.isEmpty) {
      resolvedMonth = request.referenceMonth;
      monthAmbiguous = true;
    } else {
      // Múltiplos dd/mm explícitos em meses diferentes: usa o primeiro como âncora visual
      resolvedMonth = mentionedMonthNumbers.first;
    }

    int? resolvedYear = detectedYear ?? request.referenceYear;
    if (resolvedYear == null) {
      if (resolvedMonth != null) {
        // Se mês citado já ficou mais de 2 meses atrás no ano atual, sugere próximo ano e pede confirmação
        if (resolvedMonth < now.month - 2) {
          resolvedYear = now.year + 1;
          if (!request.explicitlyConfirmedMonthYear) {
            yearAmbiguous = true;
          }
        } else {
          resolvedYear = now.year;
        }
      } else {
        resolvedYear = now.year;
        if (!request.explicitlyConfirmedMonthYear) {
          yearAmbiguous = true;
        }
      }
    } else if (detectedYear == null &&
        resolvedMonth != null &&
        !request.explicitlyConfirmedMonthYear &&
        request.referenceYear == null) {
      // Se mês citado ficou no passado distante relativo a `now`, pede esclarecimento de ano
      if (resolvedMonth < now.month - 2) {
        yearAmbiguous = true;
        resolvedYear = now.year + 1;
      }
    }

    // 4. Divide o texto em cláusulas para distinguir "trabalho nos dias..." vs "folgo nos dias..."
    final clauses = raw
        .split(RegExp(r'(?<=[.;\n])|(?=\b(?:folgo|folga|folgas|trabalho|trabalhando|plantão|plantao|remoto|férias|ferias)\b)',
            caseSensitive: false))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final Map<String, InterpretedScheduleDay> resultByDateKey = {};
    final List<InterpretedScheduleDay> unresolvedEntries = [];
    int seq = 0;

    InterpretedDayKind defaultClauseKind = InterpretedDayKind.dayOff;
    if (lower.contains('trabalho') &&
        !lower.contains('folga') &&
        !lower.contains('folgo')) {
      defaultClauseKind = InterpretedDayKind.work;
    }

    for (final clause in clauses) {
      final cl = clause.toLowerCase();
      InterpretedDayKind clauseKind = defaultClauseKind;
      if (cl.contains('folgo') ||
          cl.contains('folga') ||
          cl.contains('descanso') ||
          cl.contains('dsr') ||
          cl.contains('livre')) {
        clauseKind = InterpretedDayKind.dayOff;
      } else if (cl.contains('férias') || cl.contains('ferias')) {
        clauseKind = InterpretedDayKind.vacation;
      } else if (cl.contains('plantão') || cl.contains('plantao')) {
        clauseKind = InterpretedDayKind.onCall;
      } else if (cl.contains('remoto') || cl.contains('home office')) {
        clauseKind = InterpretedDayKind.remote;
      } else if (cl.contains('trabalho') ||
          cl.contains('trabalhando') ||
          cl.contains('turno')) {
        clauseKind = InterpretedDayKind.work;
      }

      // Atualiza o mês local se essa cláusula mencionar um mês específico
      int? clauseMonth = resolvedMonth;
      final clauseMonthMatch = monthPattern.firstMatch(cl);
      if (clauseMonthMatch != null) {
        clauseMonth = _monthMap[clauseMonthMatch.group(1)!] ?? clauseMonth;
      }

      // Verifica se há horário explícito nesta cláusula (ex: 08:00 às 17:00)
      final timeMatches =
          RegExp(r'\b([01]?\d|2[0-3])\s*(?::|h|H)\s*([0-5]\d)?\b')
              .allMatches(cl)
              .toList();
      int? startMin;
      int? endMin;
      bool hasHours = false;
      if (timeMatches.length >= 2) {
        final sh = int.parse(timeMatches[0].group(1)!);
        final sm = int.tryParse(timeMatches[0].group(2) ?? '0') ?? 0;
        final eh = int.parse(timeMatches[1].group(1)!);
        final em = int.tryParse(timeMatches[1].group(2) ?? '0') ?? 0;
        startMin = sh * 60 + sm;
        endMin = eh * 60 + em;
        hasHours = true;
      }

      // Remove horários e anos de 4 dígitos antes de extrair dias soltos
      String sanitized = clause
          .replaceAll(
              RegExp(r'\b([01]?\d|2[0-3])\s*(?::|h|H)\s*([0-5]\d)?\b'), ' ')
          .replaceAll(RegExp(r'\b20[2-3]\d\b'), ' ');

      // 4A. Datas explícitas dd/mm(/yyyy)? dentro da cláusula
      final explicitMatches = fullDateReg.allMatches(sanitized).toList();
      for (final em in explicitMatches) {
        final d = int.tryParse(em.group(1)!);
        final mo = int.tryParse(em.group(2)!);
        int? yr = em.group(3) != null ? int.tryParse(em.group(3)!) : null;
        if (yr != null && yr < 100) yr += 2000;
        final useYear = yr ?? resolvedYear;
        if (d != null && mo != null && mo >= 1 && mo <= 12) {
          final maxDays = daysInMonth(useYear, mo);
          if (d >= 1 && d <= maxDays) {
            final dt = DateTime(useYear, mo, d);
            final key = WorkShiftModel.formatDateKey(dt);
            seq++;
            resultByDateKey[key] = InterpretedScheduleDay(
              id: 'interp_$seq',
              date: dt,
              kind: clauseKind,
              startTimeMinutes: clauseKind == InterpretedDayKind.dayOff ||
                      clauseKind == InterpretedDayKind.vacation
                  ? 0
                  : (startMin ?? 8 * 60),
              endTimeMinutes: clauseKind == InterpretedDayKind.dayOff ||
                      clauseKind == InterpretedDayKind.vacation
                  ? 0
                  : (endMin ?? 17 * 60),
              hasExplicitHours: hasHours,
              rawFragment: clause,
            );
          } else {
            warnings.add('Dia inválido $d para o mês $mo.');
          }
        }
      }
      sanitized = sanitized.replaceAll(fullDateReg, ' ');

      // 4B. Intervalos dentro da cláusula (ex.: "10 a 14", "15-18", "20 até 22")
      final rangeReg = RegExp(
        r'\b(\d{1,2})\s*(?:a|até|ate|\-|–)\s*(\d{1,2})\b',
        caseSensitive: false,
      );
      for (final rm in rangeReg.allMatches(sanitized)) {
        final startDay = int.tryParse(rm.group(1)!);
        final endDay = int.tryParse(rm.group(2)!);
        if (startDay != null &&
            endDay != null &&
            startDay >= 1 &&
            endDay <= 31 &&
            endDay >= startDay &&
            (endDay - startDay) <= 31) {
          if (clauseMonth != null) {
            final maxDays = daysInMonth(resolvedYear, clauseMonth);
            for (int d = startDay; d <= endDay; d++) {
              if (d > maxDays) {
                warnings.add(
                  'Dia $d não existe em ${monthNamesPt[clauseMonth - 1]}/$resolvedYear.',
                );
                continue;
              }
              final dt = DateTime(resolvedYear, clauseMonth, d);
              final key = WorkShiftModel.formatDateKey(dt);
              seq++;
              resultByDateKey[key] = InterpretedScheduleDay(
                id: 'interp_$seq',
                date: dt,
                kind: clauseKind,
                startTimeMinutes: clauseKind == InterpretedDayKind.dayOff ||
                        clauseKind == InterpretedDayKind.vacation
                    ? 0
                    : (startMin ?? 8 * 60),
                endTimeMinutes: clauseKind == InterpretedDayKind.dayOff ||
                        clauseKind == InterpretedDayKind.vacation
                    ? 0
                    : (endMin ?? 17 * 60),
                hasExplicitHours: hasHours,
                rawFragment: clause,
              );
            }
          }
        }
      }
      sanitized = sanitized.replaceAll(rangeReg, ' ');

      // 4C. Números individuais de dias (ex.: "12, 15, 18, 22 e 25")
      final dayNums = RegExp(r'\b(\d{1,2})\b')
          .allMatches(sanitized)
          .map((m) => int.tryParse(m.group(1)!))
          .whereType<int>()
          .toList();

      for (final d in dayNums) {
        if (d < 1 || d > 31) {
          warnings.add('Número "$d" ignorado por não representar um dia do mês.');
          continue;
        }
        if (clauseMonth == null) {
          seq++;
          unresolvedEntries.add(
            InterpretedScheduleDay(
              id: 'interp_unres_$seq',
              date: null,
              kind: clauseKind,
              rawFragment: 'Dia $d ($clause)',
              needsReview: true,
              warning: 'Mês não identificado para o dia $d.',
            ),
          );
          continue;
        }

        final maxDays = daysInMonth(resolvedYear, clauseMonth);
        if (d > maxDays) {
          warnings.add(
            'Dia $d ignorado: ${monthNamesPt[clauseMonth - 1]}/$resolvedYear possui $maxDays dias.',
          );
          continue;
        }

        final dt = DateTime(resolvedYear, clauseMonth, d);
        final key = WorkShiftModel.formatDateKey(dt);
        seq++;
        resultByDateKey[key] = InterpretedScheduleDay(
          id: 'interp_$seq',
          date: dt,
          kind: clauseKind,
          startTimeMinutes: clauseKind == InterpretedDayKind.dayOff ||
                  clauseKind == InterpretedDayKind.vacation
              ? 0
              : (startMin ?? 8 * 60),
          endTimeMinutes: clauseKind == InterpretedDayKind.dayOff ||
                  clauseKind == InterpretedDayKind.vacation
              ? 0
              : (endMin ?? 17 * 60),
          hasExplicitHours: hasHours,
          rawFragment: clause,
        );
      }
    }

    final List<InterpretedScheduleDay> finalEntries = [
      ...resultByDateKey.values,
      ...unresolvedEntries,
    ]..sort((a, b) {
        if (a.date == null && b.date == null) return 0;
        if (a.date == null) return 1;
        if (b.date == null) return -1;
        return a.date!.compareTo(b.date!);
      });

    if (finalEntries.isEmpty) {
      monthAmbiguous = true;
      warnings.add(
        'Nenhuma data válida foi encontrada no texto. Ex.: "Estou de folga nos dias 12, 15 e 18 de novembro."',
      );
    }

    String? prompt;
    if (monthAmbiguous && yearAmbiguous) {
      prompt =
          'O mês e o ano estão ambíguos ou ausentes. Selecione o mês e ano corretos na prévia antes de salvar.';
    } else if (monthAmbiguous) {
      prompt =
          'Não foi possível identificar o mês com certeza no texto. Confirme o mês antes de salvar.';
    } else if (yearAmbiguous) {
      prompt =
          'O ano está ambíguo. Confirme qual ano deve ser aplicado na prévia antes de salvar.';
    }

    return ScheduleInterpretationResult(
      memberUid: request.memberUid,
      memberName: request.memberName,
      sourceKind: 'text',
      rawText: raw,
      entries: finalEntries,
      resolvedMonth: resolvedMonth,
      resolvedYear: resolvedYear,
      isMonthAmbiguous: monthAmbiguous,
      isYearAmbiguous: yearAmbiguous,
      clarificationPrompt: prompt,
      warnings: warnings,
    );
  }

  /// Serviço reutilizável para interpretar fotografias de escalas via ML Kit (para o OUR AI, Seção 6B).
  Future<ScheduleInterpretationResult> interpretFromImage(
    ScheduleInterpretationRequest request, {
    bool fromCamera = false,
  }) async {
    final refDate = DateTime(
      request.referenceYear ?? (request.now ?? DateTime.now()).year,
      request.referenceMonth ?? (request.now ?? DateTime.now()).month,
      1,
    );

    final ocrResult = request.imageFilePath != null &&
            request.imageFilePath!.trim().isNotEmpty
        ? await _ocrService.recognizeFromFilePath(
            request.imageFilePath!,
            referenceMonth: refDate,
          )
        : await _ocrService.pickAndRecognizeSchedule(
            fromCamera: fromCamera,
            referenceMonth: refDate,
          );

    if (ocrResult == null) {
      return ScheduleInterpretationResult(
        memberUid: request.memberUid,
        memberName: request.memberName,
        sourceKind: 'image',
        rawText: '',
        entries: const [],
        resolvedMonth: refDate.month,
        resolvedYear: refDate.year,
        isMonthAmbiguous: false,
        isYearAmbiguous: false,
        clarificationPrompt: 'Seleção de imagem cancelada.',
      );
    }

    return convertOcrExtractionToStructuredResult(
      ocrResult: ocrResult,
      memberUid: request.memberUid,
      memberName: request.memberName,
      referenceMonth: refDate.month,
      referenceYear: refDate.year,
    );
  }

  /// Converte rascunhos de OCR ML Kit para o formato unificado da UI / OUR AI.
  ScheduleInterpretationResult convertOcrExtractionToStructuredResult({
    required OcrExtractionResult ocrResult,
    required String memberUid,
    required String memberName,
    int? referenceMonth,
    int? referenceYear,
  }) {
    final List<InterpretedScheduleDay> list = [];
    final List<String> warnings = [];

    for (final row in ocrResult.draftRows) {
      InterpretedDayKind kind;
      switch (row.shiftType) {
        case WorkShiftType.dayOff:
          kind = InterpretedDayKind.dayOff;
          break;
        case WorkShiftType.vacation:
          kind = InterpretedDayKind.vacation;
          break;
        case WorkShiftType.onCall:
          kind = InterpretedDayKind.onCall;
          break;
        case WorkShiftType.remote:
          kind = InterpretedDayKind.remote;
          break;
        case WorkShiftType.work:
          kind = InterpretedDayKind.work;
          break;
      }

      if (row.validationWarning != null) {
        warnings.add(row.validationWarning!);
      }

      list.add(
        InterpretedScheduleDay(
          id: row.id,
          date: row.date,
          kind: kind,
          startTimeMinutes: row.startTimeMinutes,
          endTimeMinutes: row.endTimeMinutes,
          hasExplicitHours:
              kind != InterpretedDayKind.dayOff && row.startTimeMinutes != null,
          rawFragment: row.rawLineText,
          needsReview: row.needsManualCorrection,
          warning: row.validationWarning,
          isIncluded: row.isIncluded,
        ),
      );
    }

    final firstDated = list.where((e) => e.date != null).firstOrNull?.date;
    return ScheduleInterpretationResult(
      memberUid: memberUid,
      memberName: memberName,
      sourceKind: 'image',
      rawText: ocrResult.rawText,
      imagePath: ocrResult.imagePath,
      entries: list,
      resolvedMonth: firstDated?.month ?? referenceMonth,
      resolvedYear: firstDated?.year ?? referenceYear,
      isMonthAmbiguous: firstDated == null && referenceMonth == null,
      isYearAmbiguous: false,
      warnings: warnings,
    );
  }
}
