import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';

/// Tipo de escala/turno de trabalho (Seção 5.1).
enum WorkShiftType {
  work,
  dayOff,
  onCall,
  vacation,
  remote;

  String get code => name;

  String get label {
    switch (this) {
      case WorkShiftType.work:
        return 'Trabalho';
      case WorkShiftType.dayOff:
        return 'Folga';
      case WorkShiftType.onCall:
        return 'Plantão';
      case WorkShiftType.vacation:
        return 'Férias';
      case WorkShiftType.remote:
        return 'Remoto';
    }
  }

  bool get isWorking =>
      this == WorkShiftType.work ||
      this == WorkShiftType.onCall ||
      this == WorkShiftType.remote;

  bool get isOff =>
      this == WorkShiftType.dayOff || this == WorkShiftType.vacation;

  static WorkShiftType fromCode(String? code) {
    for (final t in WorkShiftType.values) {
      if (t.name == code) return t;
    }
    return WorkShiftType.work;
  }
}

/// Janela ocupada em minutos dentro de um dia específico `[0, 1440]`.
class ShiftMinuteWindow {
  const ShiftMinuteWindow({
    required this.startMinute,
    required this.endMinute,
    required this.shiftId,
    required this.shiftType,
    this.fromPreviousDayOvernight = false,
  });

  final int startMinute;
  final int endMinute;
  final String shiftId;
  final WorkShiftType shiftType;
  final bool fromPreviousDayOvernight;

  int get durationMinutes => (endMinute - startMinute).clamp(0, 1440);

  String get formattedRange =>
      '${WorkShiftModel.formatMinutes(startMinute)} - ${WorkShiftModel.formatMinutes(endMinute)}';
}

/// Modelo completo de Escala de Trabalho (Seção 5).
/// Suporta turnos diurnos e turnos que atravessam a meia-noite (`crossesMidnight`).
class WorkShiftModel {
  const WorkShiftModel({
    required this.id,
    required this.coupleId,
    required this.memberUid,
    required this.memberName,
    required this.date,
    required this.startTimeMinutes,
    required this.endTimeMinutes,
    required this.breakDurationMinutes,
    required this.shiftType,
    required this.notes,
    required this.scope,
    this.sourceType = 'manual',
    required this.createdAt,
    required this.updatedAt,
    required this.updatedByUid,
  });

  final String id;
  final String coupleId;
  final String memberUid;
  final String memberName;
  final DateTime date;
  final int startTimeMinutes;
  final int endTimeMinutes;
  final int breakDurationMinutes;
  final WorkShiftType shiftType;
  final String notes;
  final VisibilityScope scope;
  final String sourceType; // 'manual' | 'ocr'
  final DateTime createdAt;
  final DateTime updatedAt;
  final String updatedByUid;

  static const String _metaMarker = '||OSW4:';

  String get dateKey => formatDateKey(date);

  bool get crossesMidnight =>
      shiftType.isWorking && endTimeMinutes <= startTimeMinutes;

  bool get isWorkingShift => shiftType.isWorking;
  bool get isDayOffOrVacation => shiftType.isOff;

  /// Identifica registros criados pelo novo Calendário de Folgas / Texto / OUR AI
  /// versus registros legados com horário de entrada e saída.
  bool get isDayOffCalendarEntry =>
      sourceType == 'calendar_dayoff' ||
      sourceType == 'text_dayoff' ||
      sourceType == 'ai_dayoff';

  bool get isLegacyTimedShift => !isDayOffCalendarEntry && isWorkingShift;

  bool get hasExplicitWorkHours =>
      isWorkingShift && sourceType != 'text_work_all_day';

  DateTime get actualStartDateTime => DateTime(
        date.year,
        date.month,
        date.day,
        startTimeMinutes ~/ 60,
        startTimeMinutes % 60,
      );

  DateTime get actualEndDateTime {
    final baseDay = crossesMidnight
        ? DateTime(date.year, date.month, date.day).add(const Duration(days: 1))
        : DateTime(date.year, date.month, date.day);
    return DateTime(
      baseDay.year,
      baseDay.month,
      baseDay.day,
      endTimeMinutes ~/ 60,
      endTimeMinutes % 60,
    );
  }

  int get netWorkMinutes {
    if (!isWorkingShift) return 0;
    final gross = crossesMidnight
        ? (1440 - startTimeMinutes) + endTimeMinutes
        : (endTimeMinutes - startTimeMinutes);
    return (gross - breakDurationMinutes).clamp(0, 1440);
  }

  String get timeRangeLabel {
    if (isDayOffOrVacation) {
      return shiftType.label;
    }
    final base =
        '${formatMinutes(startTimeMinutes)} às ${formatMinutes(endTimeMinutes)}';
    return crossesMidnight ? '$base (+1d)' : base;
  }

  List<ShiftMinuteWindow> busyIntervalsForDate(DateTime targetDate) {
    if (!isWorkingShift) return const [];

    final targetDay = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final shiftDay = DateTime(date.year, date.month, date.day);

    if (shiftDay == targetDay) {
      if (crossesMidnight) {
        return [
          ShiftMinuteWindow(
            startMinute: startTimeMinutes.clamp(0, 1440),
            endMinute: 1440,
            shiftId: id,
            shiftType: shiftType,
          ),
        ];
      } else {
        return [
          ShiftMinuteWindow(
            startMinute: startTimeMinutes.clamp(0, 1440),
            endMinute: endTimeMinutes.clamp(0, 1440),
            shiftId: id,
            shiftType: shiftType,
          ),
        ];
      }
    }

    final nextDayAfterShift = shiftDay.add(const Duration(days: 1));
    if (crossesMidnight && nextDayAfterShift == targetDay && endTimeMinutes > 0) {
      return [
        ShiftMinuteWindow(
          startMinute: 0,
          endMinute: endTimeMinutes.clamp(0, 1440),
          shiftId: id,
          shiftType: shiftType,
          fromPreviousDayOvernight: true,
        ),
      ];
    }

    return const [];
  }

  WorkShiftModel copyWith({
    String? id,
    String? coupleId,
    String? memberUid,
    String? memberName,
    DateTime? date,
    int? startTimeMinutes,
    int? endTimeMinutes,
    int? breakDurationMinutes,
    WorkShiftType? shiftType,
    String? notes,
    VisibilityScope? scope,
    String? sourceType,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? updatedByUid,
  }) {
    return WorkShiftModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      memberUid: memberUid ?? this.memberUid,
      memberName: memberName ?? this.memberName,
      date: date ?? this.date,
      startTimeMinutes: startTimeMinutes ?? this.startTimeMinutes,
      endTimeMinutes: endTimeMinutes ?? this.endTimeMinutes,
      breakDurationMinutes: breakDurationMinutes ?? this.breakDurationMinutes,
      shiftType: shiftType ?? this.shiftType,
      notes: notes ?? this.notes,
      scope: scope ?? this.scope,
      sourceType: sourceType ?? this.sourceType,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedByUid: updatedByUid ?? this.updatedByUid,
    );
  }

  String _encodeNotes() {
    final metaJson = jsonEncode({
      'memberUid': memberUid,
      'memberName': memberName,
      'dateIso': DateTime(date.year, date.month, date.day).toIso8601String(),
      'startTimeMinutes': startTimeMinutes,
      'endTimeMinutes': endTimeMinutes,
      'breakDurationMinutes': breakDurationMinutes,
      'shiftType': shiftType.code,
      'notes': notes,
      'sourceType': sourceType,
    });
    return '$_metaMarker$metaJson';
  }

  String get _safeTitle {
    final raw = '${shiftType.label} • $memberName ($dateKey)'.trim();
    if (raw.isEmpty) return 'Escala ($dateKey)';
    return raw.length > 118 ? raw.substring(0, 118) : raw;
  }

  Map<String, dynamic> toFirestoreCreateMap({String? creatorUid}) {
    final owner = creatorUid ?? updatedByUid;
    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': owner,
      'title': _safeTitle,
      'notes': _encodeNotes(),
      'eventType': 'work_shift',
      'eventDate': Timestamp.fromDate(DateTime(date.year, date.month, date.day)),
      'visibility': scope.firestoreValue,
      'createdBy': owner,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toFirestoreUpdateMap() {
    return {
      'title': _safeTitle,
      'notes': _encodeNotes(),
      'eventType': 'work_shift',
      'eventDate': Timestamp.fromDate(DateTime(date.year, date.month, date.day)),
      'visibility': scope.firestoreValue,
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  static bool isWorkShiftDoc(String docId, Map<String, dynamic> map) {
    final rawNotes = (map['notes'] as String?) ?? '';
    return docId.startsWith('shift_') || rawNotes.contains(_metaMarker);
  }

  factory WorkShiftModel.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    final rawNotes = (map['notes'] as String?) ?? '';
    Map<String, dynamic> meta = {};
    if (rawNotes.contains(_metaMarker)) {
      final idx = rawNotes.indexOf(_metaMarker);
      final rawJson = rawNotes.substring(idx + _metaMarker.length).trim();
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map<String, dynamic>) {
          meta = decoded;
        }
      } catch (_) {}
    }

    DateTime parseTs(dynamic raw, DateTime fallback) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is DateTime) return raw;
      if (raw is String) return DateTime.tryParse(raw) ?? fallback;
      return fallback;
    }

    final now = DateTime.now();
    final date = meta['dateIso'] != null
        ? (DateTime.tryParse(meta['dateIso'] as String) ??
            parseTs(map['eventDate'] ?? map['dueDate'], now))
        : parseTs(map['eventDate'] ?? map['dueDate'] ?? map['date'], now);

    final ownerUid = (map['ownerUid'] as String?) ?? '';
    final memberUid = (meta['memberUid'] as String?) ??
        (map['memberUid'] as String?) ??
        ownerUid;
    final visRaw = (map['visibility'] as String?) ?? (map['scope'] as String?);

    return WorkShiftModel(
      id: documentId ?? (map['id'] as String?) ?? '',
      coupleId: (map['coupleId'] as String?) ?? '',
      memberUid: memberUid,
      memberName: (meta['memberName'] as String?) ??
          (map['memberName'] as String?) ??
          'Integrante',
      date: DateTime(date.year, date.month, date.day),
      startTimeMinutes: (meta['startTimeMinutes'] as num?)?.toInt() ??
          (map['startTimeMinutes'] as num?)?.toInt() ??
          8 * 60,
      endTimeMinutes: (meta['endTimeMinutes'] as num?)?.toInt() ??
          (map['endTimeMinutes'] as num?)?.toInt() ??
          17 * 60,
      breakDurationMinutes: (meta['breakDurationMinutes'] as num?)?.toInt() ??
          (map['breakDurationMinutes'] as num?)?.toInt() ??
          60,
      shiftType: WorkShiftType.fromCode(
        (meta['shiftType'] as String?) ?? (map['shiftType'] as String?),
      ),
      notes: (meta['notes'] as String?) ?? '',
      scope: VisibilityScope.fromFirestore(visRaw),
      sourceType: (meta['sourceType'] as String?) ??
          (map['sourceType'] as String?) ??
          'manual',
      createdAt: parseTs(map['createdAt'], now),
      updatedAt: parseTs(map['updatedAt'], now),
      updatedByUid: (map['updatedBy'] as String?) ??
          (map['updatedByUid'] as String?) ??
          ownerUid,
    );
  }

  static String formatDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatMinutes(int totalMinutes) {
    final clamped = totalMinutes.clamp(0, 1440);
    final h = (clamped ~/ 60) % 24;
    final m = clamped % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }
}
