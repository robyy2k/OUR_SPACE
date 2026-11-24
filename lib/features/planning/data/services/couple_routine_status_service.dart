import '../models/planning_event_model.dart';
import '../models/work_shift_model.dart';

/// Estados possíveis dos cards visuais de status na Tela Inicial (Seção 3).
enum PartnerAvailabilityState {
  inDate(label: 'Em encontro'),
  working(label: 'Trabalhando'),
  free(label: 'Livre'),
  noScheduleData(label: 'Sem escala cadastrada');

  const PartnerAvailabilityState({required this.label});
  final String label;
}

/// Snapshot completo exibido em cada card de status (Integrante Azul e Integrante Rosa).
class PartnerStatusSnapshot {
  const PartnerStatusSnapshot({
    required this.memberUid,
    required this.memberName,
    required this.isBlueTheme,
    required this.state,
    required this.statusDetail,
    this.activeEncounter,
    this.nextCommitment,
    this.nextDayOff,
  });

  final String memberUid;
  final String memberName;
  final bool isBlueTheme;
  final PartnerAvailabilityState state;
  final String statusDetail;
  final DetailedPlanningEventModel? activeEncounter;
  final DetailedPlanningEventModel? nextCommitment;
  final DateTime? nextDayOff;

  bool get isInDate => state == PartnerAvailabilityState.inDate;
}

/// Resumo calculado para a seção e medalhão do Próximo Encontro Compartilhado (Seção 4).
class NextEncounterSummary {
  const NextEncounterSummary({
    required this.event,
    required this.isInProgress,
    required this.daysRemaining,
    required this.countdownHeadline,
    required this.countdownSubtitle,
  });

  final DetailedPlanningEventModel event;
  final bool isInProgress;
  final int daysRemaining;
  final String countdownHeadline; // Ex.: "É amanhã!", "Faltam 3 dias.", "Encontro em andamento."
  final String countdownSubtitle;
}

/// Consolidação completa de Status em Tempo Real e Encontros do Casal (Seções 3, 4 e 5).
class CoupleRoutineStatusSnapshot {
  const CoupleRoutineStatusSnapshot({
    required this.calculatedAt,
    required this.blueStatus,
    required this.pinkStatus,
    this.nextEncounter,
    required this.recentlyEndedEncounters,
  });

  final DateTime calculatedAt;
  final PartnerStatusSnapshot blueStatus;
  final PartnerStatusSnapshot pinkStatus;
  final NextEncounterSummary? nextEncounter;
  final List<DetailedPlanningEventModel> recentlyEndedEncounters;
}

/// Serviço determinístico para cálculo de Status em Tempo Real, Contagem Regressiva de Encontros
/// e Detecção de Encontros Encerrados para Avaliação (Seções 3, 4 e 5).
/// Utiliza sempre o fuso horário local do aparelho (`toLocal()`).
class CoupleRoutineStatusService {
  const CoupleRoutineStatusService();

  static String formatShortDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  /// Verifica se um evento é especificamente um encontro compartilhado da categoria "Encontro".
  static bool isSharedEncounterEvent(DetailedPlanningEventModel ev) {
    return !ev.isCancelled &&
        ev.scope.firestoreValue == 'shared' &&
        ev.category.trim().toLowerCase() == 'encontro';
  }

  /// Calcula o snapshot completo de status do casal para o instante local [referenceNow].
  CoupleRoutineStatusSnapshot buildSnapshot({
    required DateTime referenceNow,
    required String partnerAUid,
    required String partnerAName,
    required String partnerBUid,
    required String partnerBName,
    required List<WorkShiftModel> allShifts,
    required List<DetailedPlanningEventModel> visibleEvents,
  }) {
    final now = referenceNow.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final horizonUpcoming = today.add(const Duration(days: 365));
    final pastWindowStart = today.subtract(const Duration(days: 90));

    // Expande compromissos visíveis na janela relevante (ontem..+365d para próximos encontros)
    final List<DetailedPlanningEventModel> upcomingExpanded = [];
    final List<DetailedPlanningEventModel> recentExpanded = [];
    for (final ev in visibleEvents) {
      if (ev.isCancelled) continue;
      upcomingExpanded.addAll(ev.expandOccurrencesInRange(yesterday, horizonUpcoming));
      if (isSharedEncounterEvent(ev)) {
        recentExpanded.addAll(ev.expandOccurrencesInRange(pastWindowStart, today));
      }
    }
    upcomingExpanded.sort((a, b) => a.startDateTime.compareTo(b.startDateTime));

    // 1. Encontra encontros ativos ou futuros (categoria específica "Encontro")
    final activeOrUpcomingEncounters = upcomingExpanded
        .where((ev) => isSharedEncounterEvent(ev) && ev.endDateTime.isAfter(now))
        .toList()
      ..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));

    final activeEncounter = activeOrUpcomingEncounters
        .where(
          (ev) =>
              !ev.startDateTime.isAfter(now) &&
              ev.endDateTime.isAfter(now) &&
              _bothPartnersParticipate(ev, partnerAUid, partnerBUid),
        )
        .firstOrNull;

    final nextEncounterModel = activeOrUpcomingEncounters.firstOrNull;
    final NextEncounterSummary? nextEncounterSummary = nextEncounterModel != null
        ? _buildEncounterSummary(nextEncounterModel, now)
        : null;

    // 2. Encontros compartilhados já encerrados (para fluxo "Como foi nosso encontro?")
    final Map<String, DetailedPlanningEventModel> endedByKey = {};
    for (final occ in recentExpanded) {
      if (!isSharedEncounterEvent(occ)) continue;
      if (!occ.endDateTime.isAfter(now)) {
        endedByKey['${occ.parentSeriesId ?? occ.id}_${occ.dateKey}'] = occ;
      }
    }
    final recentlyEndedEncounters = endedByKey.values.toList()
      ..sort((a, b) => b.endDateTime.compareTo(a.endDateTime));

    // 3. Status individual para o Integrante Azul e o Integrante Rosa
    final blueStatus = _evaluatePartnerStatus(
      now: now,
      memberUid: partnerAUid,
      memberName: partnerAName,
      isBlueTheme: true,
      activeEncounter: activeEncounter,
      allShifts: allShifts,
      expandedEvents: upcomingExpanded,
    );

    final pinkStatus = _evaluatePartnerStatus(
      now: now,
      memberUid: partnerBUid,
      memberName: partnerBName,
      isBlueTheme: false,
      activeEncounter: activeEncounter,
      allShifts: allShifts,
      expandedEvents: upcomingExpanded,
    );

    return CoupleRoutineStatusSnapshot(
      calculatedAt: now,
      blueStatus: blueStatus,
      pinkStatus: pinkStatus,
      nextEncounter: nextEncounterSummary,
      recentlyEndedEncounters: recentlyEndedEncounters,
    );
  }

  bool _bothPartnersParticipate(
    DetailedPlanningEventModel ev,
    String partnerAUid,
    String partnerBUid,
  ) {
    if (partnerAUid.startsWith('pending_') || partnerBUid.startsWith('pending_')) {
      return false;
    }
    if (ev.participantUids.isEmpty) {
      return ev.scope.firestoreValue == 'shared';
    }
    final hasA = ev.participantUids.contains(partnerAUid);
    final hasB = ev.participantUids.contains(partnerBUid);
    return (hasA && hasB) || ev.participantUids.length >= 2;
  }

  PartnerStatusSnapshot _evaluatePartnerStatus({
    required DateTime now,
    required String memberUid,
    required String memberName,
    required bool isBlueTheme,
    required DetailedPlanningEventModel? activeEncounter,
    required List<WorkShiftModel> allShifts,
    required List<DetailedPlanningEventModel> expandedEvents,
  }) {
    final bool isPendingPartner =
        memberUid.isEmpty || memberUid.startsWith('pending_');
    final today = DateTime(now.year, now.month, now.day);
    final int nowMinute = now.hour * 60 + now.minute;

    // Próximo compromisso visível para este integrante
    DetailedPlanningEventModel? nextCommitment;
    for (final ev in expandedEvents) {
      if (ev.isCancelled || !ev.endDateTime.isAfter(now)) continue;
      final appliesToMember = ev.scope.firestoreValue == 'shared' ||
          ev.ownerUid == memberUid ||
          ev.responsibleUid == memberUid ||
          ev.participantUids.contains(memberUid);
      if (appliesToMember) {
        nextCommitment = ev;
        break;
      }
    }

    // Filtra escalas/folgas pertencentes ao integrante
    final memberShifts = isPendingPartner
        ? const <WorkShiftModel>[]
        : (allShifts.where((s) => s.memberUid == memberUid).toList()
          ..sort((a, b) => a.date.compareTo(b.date)));

    // Próxima folga marcada a partir de hoje
    DateTime? nextDayOff;
    for (final s in memberShifts) {
      if (s.isDayOffOrVacation && !s.date.isBefore(today)) {
        nextDayOff = s.date;
        break;
      }
    }

    // Regra 1: EM ENCONTRO quando ambos estão em evento "Encontro" ativo agora
    if (activeEncounter != null && !isPendingPartner) {
      return PartnerStatusSnapshot(
        memberUid: memberUid,
        memberName: memberName,
        isBlueTheme: isBlueTheme,
        state: PartnerAvailabilityState.inDate,
        statusDetail:
            '${activeEncounter.title} • até ${DetailedPlanningEventModel.formatMinutes(activeEncounter.endTimeMinutes)}',
        activeEncounter: activeEncounter,
        nextCommitment: nextCommitment,
        nextDayOff: nextDayOff,
      );
    }

    // Regra 2: Sem dados suficientes -> "Sem escala cadastrada" (nunca inventa status!)
    if (isPendingPartner || memberShifts.isEmpty) {
      return PartnerStatusSnapshot(
        memberUid: memberUid,
        memberName: memberName,
        isBlueTheme: isBlueTheme,
        state: PartnerAvailabilityState.noScheduleData,
        statusDetail: isPendingPartner
            ? 'Aguardando vinculação do parceiro'
            : 'Nenhuma folga ou escala cadastrada',
        nextCommitment: nextCommitment,
        nextDayOff: nextDayOff,
      );
    }

    // Regra 3: Verifica se há turno de trabalho ativo neste horário (incluindo virada de meia-noite)
    ShiftMinuteWindow? activeWorkWindow;
    for (final s in memberShifts) {
      final intervals = s.busyIntervalsForDate(today);
      for (final w in intervals) {
        if (nowMinute >= w.startMinute && nowMinute < w.endMinute) {
          activeWorkWindow = w;
          break;
        }
      }
      if (activeWorkWindow != null) break;
    }

    if (activeWorkWindow != null) {
      return PartnerStatusSnapshot(
        memberUid: memberUid,
        memberName: memberName,
        isBlueTheme: isBlueTheme,
        state: PartnerAvailabilityState.working,
        statusDetail:
            '${activeWorkWindow.shiftType.label} • ${WorkShiftModel.formatMinutes(activeWorkWindow.startMinute)} às ${WorkShiftModel.formatMinutes(activeWorkWindow.endMinute)}',
        nextCommitment: nextCommitment,
        nextDayOff: nextDayOff,
      );
    }

    // Regra 4: LIVRE (dia marcado como folga OR fora de turno de trabalho ativo agora)
    final todayKey = WorkShiftModel.formatDateKey(today);
    final todayShifts =
        memberShifts.where((s) => s.dateKey == todayKey).toList();
    final bool isExplicitDayOff =
        todayShifts.any((s) => s.isDayOffOrVacation);

    String detail;
    if (isExplicitDayOff) {
      detail = 'Dia de folga marcado no calendário';
    } else if (todayShifts.any((s) => s.isWorkingShift)) {
      final workShift = todayShifts.firstWhere((s) => s.isWorkingShift);
      detail = 'Fora do horário do turno (${workShift.timeRangeLabel})';
    } else {
      detail = 'Sem turno de trabalho ativo agora';
    }

    return PartnerStatusSnapshot(
      memberUid: memberUid,
      memberName: memberName,
      isBlueTheme: isBlueTheme,
      state: PartnerAvailabilityState.free,
      statusDetail: detail,
      nextCommitment: nextCommitment,
      nextDayOff: nextDayOff,
    );
  }

  NextEncounterSummary _buildEncounterSummary(
    DetailedPlanningEventModel occ,
    DateTime now,
  ) {
    final start = occ.startDateTime;
    final end = occ.endDateTime;
    final today = DateTime(now.year, now.month, now.day);
    final startDay = DateTime(start.year, start.month, start.day);
    final int daysDiff = startDay.difference(today).inDays;

    if (!start.isAfter(now) && end.isAfter(now)) {
      return NextEncounterSummary(
        event: occ,
        isInProgress: true,
        daysRemaining: 0,
        countdownHeadline: 'Encontro em andamento.',
        countdownSubtitle:
            'Agora até ${DetailedPlanningEventModel.formatMinutes(occ.endTimeMinutes)}${occ.location.isNotEmpty ? " • ${occ.location}" : ""}',
      );
    }

    if (daysDiff <= 0) {
      final mins = start.difference(now).inMinutes.clamp(1, 1440);
      final String timePhrase;
      if (mins < 60) {
        timePhrase = 'Começa em $mins min.';
      } else {
        final hrs = (mins / 60).round().clamp(1, 24);
        timePhrase = hrs == 1 ? 'Começa em 1 hora.' : 'Começa em $hrs horas.';
      }
      return NextEncounterSummary(
        event: occ,
        isInProgress: false,
        daysRemaining: 0,
        countdownHeadline: 'Hoje é dia de encontro!',
        countdownSubtitle:
            '$timePhrase • ${occ.timeRangeLabel}${occ.location.isNotEmpty ? " • ${occ.location}" : ""}',
      );
    }

    if (daysDiff == 1) {
      return NextEncounterSummary(
        event: occ,
        isInProgress: false,
        daysRemaining: 1,
        countdownHeadline: 'É amanhã!',
        countdownSubtitle:
            '${formatShortDate(occ.eventDate)} • ${occ.timeRangeLabel}${occ.location.isNotEmpty ? " • ${occ.location}" : ""}',
      );
    }

    return NextEncounterSummary(
      event: occ,
      isInProgress: false,
      daysRemaining: daysDiff,
      countdownHeadline: 'Faltam $daysDiff dias.',
      countdownSubtitle:
          '${formatShortDate(occ.eventDate)} • ${occ.timeRangeLabel}${occ.location.isNotEmpty ? " • ${occ.location}" : ""}',
    );
  }
}
