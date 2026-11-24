import '../models/planning_event_model.dart';
import '../models/work_shift_model.dart';

/// Classificação da rotina do casal em um dia específico (Seção 5.3).
enum DayWorkComparisonType {
  bothDayOff,
  onlyPartnerAWorking,
  onlyPartnerBWorking,
  bothWorking,
  insufficientData;

  String get label {
    switch (this) {
      case DayWorkComparisonType.bothDayOff:
        return 'Folga em comum';
      case DayWorkComparisonType.onlyPartnerAWorking:
        return 'Apenas Integrante 1 trabalha';
      case DayWorkComparisonType.onlyPartnerBWorking:
        return 'Apenas Integrante 2 trabalha';
      case DayWorkComparisonType.bothWorking:
        return 'Ambos trabalham';
      case DayWorkComparisonType.insufficientData:
        return 'Escala não informada';
    }
  }
}

/// Janela de horário em minutos `[0..1440]` dentro de um dia.
class TimeIntervalWindow {
  const TimeIntervalWindow({
    required this.startMinute,
    required this.endMinute,
    this.label = '',
  });

  final int startMinute;
  final int endMinute;
  final String label;

  int get durationMinutes => (endMinute - startMinute).clamp(0, 1440);

  String get formattedRange =>
      '${WorkShiftModel.formatMinutes(startMinute)} às ${WorkShiftModel.formatMinutes(endMinute)}';
}

/// Sugestão de janela livre conjunta para encontro do casal (Seção 5.3 e 5.4).
class AvailableDateWindow {
  const AvailableDateWindow({
    required this.date,
    required this.window,
    required this.isFullCommonDayOff,
  });

  final DateTime date;
  final TimeIntervalWindow window;
  final bool isFullCommonDayOff;

  int get durationMinutes => window.durationMinutes;

  DateTime get startDateTime => DateTime(
        date.year,
        date.month,
        date.day,
        window.startMinute ~/ 60,
        window.startMinute % 60,
      );
}

/// Comparação completa da disponibilidade do casal em um único dia (Seção 5.3).
class DayComparisonSlot {
  const DayComparisonSlot({
    required this.date,
    required this.comparisonType,
    required this.partnerAShifts,
    required this.partnerBShifts,
    required this.partnerABusyWindows,
    required this.partnerBBusyWindows,
    required this.overlappingWorkWindows,
    required this.commonFreeWindows,
    required this.eventsOnDay,
    required this.hasOvernightCarryover,
  });

  final DateTime date;
  final DayWorkComparisonType comparisonType;
  final List<WorkShiftModel> partnerAShifts;
  final List<WorkShiftModel> partnerBShifts;
  final List<TimeIntervalWindow> partnerABusyWindows;
  final List<TimeIntervalWindow> partnerBBusyWindows;
  final List<TimeIntervalWindow> overlappingWorkWindows;
  final List<TimeIntervalWindow> commonFreeWindows;
  final List<DetailedPlanningEventModel> eventsOnDay;
  final bool hasOvernightCarryover;

  bool get isCommonDayOff =>
      comparisonType == DayWorkComparisonType.bothDayOff;

  String get dateKey => WorkShiftModel.formatDateKey(date);
}

/// Relatório consolidado do Painel de Disponibilidade do Casal (Seção 5.4).
class CoupleAvailabilityReport {
  const CoupleAvailabilityReport({
    required this.hasSufficientData,
    required this.partnerAHasSchedules,
    required this.partnerBHasSchedules,
    this.missingScheduleMessage,
    required this.monthDaysComparison,
    required this.upcomingDaysComparison,
    required this.totalSharedDaysOffInMonth,
    this.nextCommonDayOff,
    this.daysUntilNextCommonDayOff,
    this.nextAvailableDateSlot,
    this.hoursUntilNextAvailableDateSlot,
    required this.partnerAMonthlyWorkDays,
    required this.partnerAMonthlyOffDays,
    required this.partnerBMonthlyWorkDays,
    required this.partnerBMonthlyOffDays,
  });

  final bool hasSufficientData;
  final bool partnerAHasSchedules;
  final bool partnerBHasSchedules;
  final String? missingScheduleMessage;
  final List<DayComparisonSlot> monthDaysComparison;
  final List<DayComparisonSlot> upcomingDaysComparison;
  final int totalSharedDaysOffInMonth;
  final DateTime? nextCommonDayOff;
  final int? daysUntilNextCommonDayOff;
  final AvailableDateWindow? nextAvailableDateSlot;
  final int? hoursUntilNextAvailableDateSlot;
  final int partnerAMonthlyWorkDays;
  final int partnerAMonthlyOffDays;
  final int partnerBMonthlyWorkDays;
  final int partnerBMonthlyOffDays;
}

/// Motor de comparação automática das escalas dos dois integrantes (Seção 5.3 e Seção 10).
/// Regras:
/// - Considera turnos que atravessam a meia-noite (`busyIntervalsForDate`).
/// - Considera eventos já agendados no calendário.
/// - NUNCA marca um integrante como disponível durante horário de trabalho.
/// - Quando não houver dados suficientes, informa claramente que é necessário cadastrar escalas.
class ScheduleComparisonService {
  const ScheduleComparisonService();

  /// Compara um único dia [targetDate] para os integrantes [partnerAUid] e [partnerBUid].
  DayComparisonSlot compareDay({
    required DateTime targetDate,
    required String partnerAUid,
    required String partnerBUid,
    required List<WorkShiftModel> allShifts,
    required List<DetailedPlanningEventModel> expandedEvents,
  }) {
    final day = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final dayKey = WorkShiftModel.formatDateKey(day);

    // Escalas cadastradas diretamente para este dia
    final directAShifts = allShifts
        .where((s) => s.memberUid == partnerAUid && s.dateKey == dayKey)
        .toList();
    final directBShifts = allShifts
        .where((s) => s.memberUid == partnerBUid && s.dateKey == dayKey)
        .toList();

    // Janelas de trabalho ocupadas neste dia (incluindo turnos noturnos iniciados na véspera)
    final List<ShiftMinuteWindow> rawABusy = [];
    final List<ShiftMinuteWindow> rawBBusy = [];

    for (final s in allShifts) {
      if (s.memberUid == partnerAUid) {
        rawABusy.addAll(s.busyIntervalsForDate(day));
      } else if (s.memberUid == partnerBUid) {
        rawBBusy.addAll(s.busyIntervalsForDate(day));
      }
    }

    final bool hasOvernightCarryover =
        rawABusy.any((w) => w.fromPreviousDayOvernight) ||
            rawBBusy.any((w) => w.fromPreviousDayOvernight);

    final partnerAWorkWindows = _mergeIntervals(
      rawABusy
          .map((w) => TimeIntervalWindow(
                startMinute: w.startMinute,
                endMinute: w.endMinute,
                label: w.shiftType.label,
              ))
          .toList(),
    );

    final partnerBWorkWindows = _mergeIntervals(
      rawBBusy
          .map((w) => TimeIntervalWindow(
                startMinute: w.startMinute,
                endMinute: w.endMinute,
                label: w.shiftType.label,
              ))
          .toList(),
    );

    final bool aHasAnyRecordForDay =
        directAShifts.isNotEmpty || partnerAWorkWindows.isNotEmpty;
    final bool bHasAnyRecordForDay =
        directBShifts.isNotEmpty || partnerBWorkWindows.isNotEmpty;

    final bool aIsWorking = partnerAWorkWindows.isNotEmpty;
    final bool bIsWorking = partnerBWorkWindows.isNotEmpty;

    final bool aExplicitDayOff =
        !aIsWorking && directAShifts.any((s) => s.isDayOffOrVacation);
    final bool bExplicitDayOff =
        !bIsWorking && directBShifts.any((s) => s.isDayOffOrVacation);

    DayWorkComparisonType comparisonType;
    if (!aHasAnyRecordForDay || !bHasAnyRecordForDay) {
      if (aIsWorking && !bIsWorking) {
        comparisonType = DayWorkComparisonType.onlyPartnerAWorking;
      } else if (!aIsWorking && bIsWorking) {
        comparisonType = DayWorkComparisonType.onlyPartnerBWorking;
      } else if (aIsWorking && bIsWorking) {
        comparisonType = DayWorkComparisonType.bothWorking;
      } else {
        comparisonType = DayWorkComparisonType.insufficientData;
      }
    } else if (aIsWorking && bIsWorking) {
      comparisonType = DayWorkComparisonType.bothWorking;
    } else if (aIsWorking && !bIsWorking) {
      comparisonType = DayWorkComparisonType.onlyPartnerAWorking;
    } else if (!aIsWorking && bIsWorking) {
      comparisonType = DayWorkComparisonType.onlyPartnerBWorking;
    } else if (aExplicitDayOff && bExplicitDayOff) {
      comparisonType = DayWorkComparisonType.bothDayOff;
    } else {
      comparisonType = DayWorkComparisonType.insufficientData;
    }

    // Horários de trabalho coincidentes (interseção entre A e B)
    final overlappingWork = _intersectIntervalLists(
      partnerAWorkWindows,
      partnerBWorkWindows,
    );

    // Eventos não cancelados agendados neste dia
    final eventsOnDay = expandedEvents
        .where((e) => !e.isCancelled && e.dateKey == dayKey)
        .toList();

    // Para calcular janelas livres comuns (entre 08:00 e 23:00), só calculamos se
    // AMBOS os integrantes possuírem registro de escala (trabalho ou folga) para o dia.
    List<TimeIntervalWindow> commonFree = const [];
    if (aHasAnyRecordForDay && bHasAnyRecordForDay) {
      final List<TimeIntervalWindow> allBusy = [
        ...partnerAWorkWindows,
        ...partnerBWorkWindows,
        for (final ev in eventsOnDay)
          TimeIntervalWindow(
            startMinute: ev.startTimeMinutes.clamp(0, 1440),
            endMinute: ev.endTimeMinutes > ev.startTimeMinutes
                ? ev.endTimeMinutes.clamp(0, 1440)
                : 1440,
            label: ev.title,
          ),
      ];

      // Janela útil de convivência diária: 08:00 (480) às 22:30 (1350)
      commonFree = _computeFreeIntervals(
        busyIntervals: _mergeIntervals(allBusy),
        dayWindowStart: 8 * 60,
        dayWindowEnd: 22 * 60 + 30,
        minDurationMinutes: 90,
      );
    }

    return DayComparisonSlot(
      date: day,
      comparisonType: comparisonType,
      partnerAShifts: directAShifts,
      partnerBShifts: directBShifts,
      partnerABusyWindows: partnerAWorkWindows,
      partnerBBusyWindows: partnerBWorkWindows,
      overlappingWorkWindows: overlappingWork,
      commonFreeWindows: commonFree,
      eventsOnDay: eventsOnDay,
      hasOvernightCarryover: hasOvernightCarryover,
    );
  }

  /// Gera o relatório completo de disponibilidade do casal para o mês selecionado
  /// e para os próximos 30 dias a partir de [referenceNow].
  CoupleAvailabilityReport generateReport({
    required DateTime referenceNow,
    required DateTime selectedMonth,
    required String partnerAUid,
    required String partnerAName,
    required String partnerBUid,
    required String partnerBName,
    required List<WorkShiftModel> allShifts,
    required List<DetailedPlanningEventModel> allEvents,
  }) {
    final bool hasPartnerB = partnerBUid.trim().isNotEmpty;
    final partnerAShifts =
        allShifts.where((s) => s.memberUid == partnerAUid).toList();
    final partnerBShifts = hasPartnerB
        ? allShifts.where((s) => s.memberUid == partnerBUid).toList()
        : const <WorkShiftModel>[];

    final bool partnerAHasSchedules = partnerAShifts.isNotEmpty;
    final bool partnerBHasSchedules = partnerBShifts.isNotEmpty;
    final bool hasSufficientData =
        hasPartnerB && partnerAHasSchedules && partnerBHasSchedules;

    String? missingMessage;
    if (!hasPartnerB) {
      missingMessage =
          'Vincule o segundo integrante ao espaço do casal para comparar escalas e identificar folgas em comum.';
    } else if (!partnerAHasSchedules && !partnerBHasSchedules) {
      missingMessage =
          'Nenhuma escala cadastrada ainda. Cadastre ou importe a escala de $partnerAName e $partnerBName para identificar folgas em comum.';
    } else if (!partnerAHasSchedules) {
      missingMessage =
          'Falta cadastrar a escala de $partnerAName para calcular as folgas e janelas livres em comum.';
    } else if (!partnerBHasSchedules) {
      missingMessage =
          'Falta cadastrar a escala de $partnerBName para calcular as folgas e janelas livres em comum.';
    }

    final monthStart = DateTime(selectedMonth.year, selectedMonth.month, 1);
    final monthEnd = DateTime(selectedMonth.year, selectedMonth.month + 1, 0);

    final today = DateTime(
      referenceNow.year,
      referenceNow.month,
      referenceNow.day,
    );
    final upcomingEnd = today.add(const Duration(days: 30));

    final rangeStart = monthStart.isBefore(today) ? monthStart : today;
    final rangeEnd = monthEnd.isAfter(upcomingEnd) ? monthEnd : upcomingEnd;

    final List<DetailedPlanningEventModel> expandedEvents = [];
    for (final ev in allEvents) {
      expandedEvents.addAll(ev.expandOccurrencesInRange(rangeStart, rangeEnd));
    }

    // 1. Comparação de todos os dias do mês selecionado
    final List<DayComparisonSlot> monthSlots = [];
    int aWorkDays = 0;
    int aOffDays = 0;
    int bWorkDays = 0;
    int bOffDays = 0;

    for (int d = 1; d <= monthEnd.day; d++) {
      final date = DateTime(selectedMonth.year, selectedMonth.month, d);
      final slot = compareDay(
        targetDate: date,
        partnerAUid: partnerAUid,
        partnerBUid: partnerBUid,
        allShifts: allShifts,
        expandedEvents: expandedEvents,
      );
      monthSlots.add(slot);

      if (slot.partnerABusyWindows.isNotEmpty) {
        aWorkDays++;
      } else if (slot.partnerAShifts.any((s) => s.isDayOffOrVacation)) {
        aOffDays++;
      }

      if (slot.partnerBBusyWindows.isNotEmpty) {
        bWorkDays++;
      } else if (slot.partnerBShifts.any((s) => s.isDayOffOrVacation)) {
        bOffDays++;
      }
    }

    final int totalSharedDaysOffInMonth = monthSlots
        .where((s) => s.comparisonType == DayWorkComparisonType.bothDayOff)
        .length;

    // 2. Próximos 30 dias a partir de hoje para achar próxima folga em comum e próximo horário livre
    final List<DayComparisonSlot> upcomingSlots = [];
    DateTime? nextCommonDayOff;
    int? daysUntilNextCommonDayOff;
    AvailableDateWindow? nextAvailableSlot;
    int? hoursUntilNextAvailableSlot;

    for (int offset = 0; offset <= 30; offset++) {
      final date = today.add(Duration(days: offset));
      final slot = compareDay(
        targetDate: date,
        partnerAUid: partnerAUid,
        partnerBUid: partnerBUid,
        allShifts: allShifts,
        expandedEvents: expandedEvents,
      );
      upcomingSlots.add(slot);

      if (hasSufficientData) {
        if (nextCommonDayOff == null && slot.isCommonDayOff) {
          nextCommonDayOff = date;
          daysUntilNextCommonDayOff = offset;
        }

        if (nextAvailableSlot == null && slot.commonFreeWindows.isNotEmpty) {
          for (final w in slot.commonFreeWindows) {
            final slotStart = DateTime(
              date.year,
              date.month,
              date.day,
              w.startMinute ~/ 60,
              w.startMinute % 60,
            );
            final slotEnd = DateTime(
              date.year,
              date.month,
              date.day,
              w.endMinute ~/ 60,
              w.endMinute % 60,
            );
            if (slotEnd.isAfter(referenceNow.add(const Duration(minutes: 60)))) {
              final effectiveStart = slotStart.isBefore(referenceNow)
                  ? ((referenceNow.hour * 60 + referenceNow.minute + 15)
                      .clamp(w.startMinute, w.endMinute))
                  : w.startMinute;
              if (w.endMinute - effectiveStart >= 90) {
                final adjustedWindow = TimeIntervalWindow(
                  startMinute: effectiveStart,
                  endMinute: w.endMinute,
                  label: slot.isCommonDayOff
                      ? 'Folga em comum'
                      : 'Janela livre conjunta',
                );
                nextAvailableSlot = AvailableDateWindow(
                  date: date,
                  window: adjustedWindow,
                  isFullCommonDayOff: slot.isCommonDayOff,
                );
                final diffHours = nextAvailableSlot.startDateTime
                    .difference(referenceNow)
                    .inHours;
                hoursUntilNextAvailableSlot = diffHours < 0 ? 0 : diffHours;
                break;
              }
            }
          }
        }
      }
    }

    return CoupleAvailabilityReport(
      hasSufficientData: hasSufficientData,
      partnerAHasSchedules: partnerAHasSchedules,
      partnerBHasSchedules: partnerBHasSchedules,
      missingScheduleMessage: missingMessage,
      monthDaysComparison: monthSlots,
      upcomingDaysComparison: upcomingSlots,
      totalSharedDaysOffInMonth: totalSharedDaysOffInMonth,
      nextCommonDayOff: nextCommonDayOff,
      daysUntilNextCommonDayOff: daysUntilNextCommonDayOff,
      nextAvailableDateSlot: nextAvailableSlot,
      hoursUntilNextAvailableDateSlot: hoursUntilNextAvailableSlot,
      partnerAMonthlyWorkDays: aWorkDays,
      partnerAMonthlyOffDays: aOffDays,
      partnerBMonthlyWorkDays: bWorkDays,
      partnerBMonthlyOffDays: bOffDays,
    );
  }

  List<TimeIntervalWindow> _mergeIntervals(List<TimeIntervalWindow> intervals) {
    if (intervals.isEmpty) return const [];
    final sorted = List<TimeIntervalWindow>.from(intervals)
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));

    final List<TimeIntervalWindow> merged = [sorted.first];
    for (int i = 1; i < sorted.length; i++) {
      final current = sorted[i];
      final last = merged.last;
      if (current.startMinute <= last.endMinute) {
        final newEnd =
            current.endMinute > last.endMinute ? current.endMinute : last.endMinute;
        merged[merged.length - 1] = TimeIntervalWindow(
          startMinute: last.startMinute,
          endMinute: newEnd,
          label: last.label,
        );
      } else {
        merged.add(current);
      }
    }
    return merged;
  }

  List<TimeIntervalWindow> _intersectIntervalLists(
    List<TimeIntervalWindow> listA,
    List<TimeIntervalWindow> listB,
  ) {
    final List<TimeIntervalWindow> result = [];
    for (final a in listA) {
      for (final b in listB) {
        final start =
            a.startMinute > b.startMinute ? a.startMinute : b.startMinute;
        final end = a.endMinute < b.endMinute ? a.endMinute : b.endMinute;
        if (end > start) {
          result.add(
            TimeIntervalWindow(
              startMinute: start,
              endMinute: end,
              label: 'Trabalho simultâneo',
            ),
          );
        }
      }
    }
    return _mergeIntervals(result);
  }

  List<TimeIntervalWindow> _computeFreeIntervals({
    required List<TimeIntervalWindow> busyIntervals,
    required int dayWindowStart,
    required int dayWindowEnd,
    required int minDurationMinutes,
  }) {
    final List<TimeIntervalWindow> free = [];
    int cursor = dayWindowStart;

    for (final busy in busyIntervals) {
      if (busy.endMinute <= cursor) continue;
      if (busy.startMinute >= dayWindowEnd) break;

      if (busy.startMinute > cursor) {
        final endFree =
            busy.startMinute < dayWindowEnd ? busy.startMinute : dayWindowEnd;
        if (endFree - cursor >= minDurationMinutes) {
          free.add(
            TimeIntervalWindow(
              startMinute: cursor,
              endMinute: endFree,
              label: 'Horário livre do casal',
            ),
          );
        }
      }
      if (busy.endMinute > cursor) {
        cursor = busy.endMinute;
      }
      if (cursor >= dayWindowEnd) break;
    }

    if (cursor < dayWindowEnd && (dayWindowEnd - cursor) >= minDurationMinutes) {
      free.add(
        TimeIntervalWindow(
          startMinute: cursor,
          endMinute: dayWindowEnd,
          label: 'Horário livre do casal',
        ),
      );
    }

    return free;
  }
}
