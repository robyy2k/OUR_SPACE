import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';

/// Recorrência de Eventos e Compromissos (Seção 3 da Etapa 4).
enum EventRecurrenceType {
  none(label: 'Sem recorrência'),
  daily(label: 'Diária'),
  weekly(label: 'Semanal'),
  monthly(label: 'Mensal'),
  custom(label: 'Personalizada');

  const EventRecurrenceType({required this.label});
  final String label;

  String get code => name;

  static EventRecurrenceType fromKey(String? key) {
    for (final r in values) {
      if (r.name == key) return r;
    }
    return EventRecurrenceType.none;
  }
}

/// Escopo de modificação ou exclusão de um evento recorrente (Seção 3).
enum RecurringEditScope {
  singleOccurrence(label: 'Somente esta ocorrência'),
  entireSeries(label: 'Toda a série recorrente');

  const RecurringEditScope({required this.label});
  final String label;
}

/// Categorias iniciais obrigatórias de Eventos (Seção 3).
class PlanningEventCategory {
  const PlanningEventCategory({
    required this.name,
    required this.icon,
    required this.colorHex,
  });

  final String name;
  final IconData icon;
  final String colorHex;

  Color get color {
    final cleaned = colorHex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final val = int.tryParse('FF$cleaned', radix: 16);
      if (val != null) return Color(val);
    }
    return AppColors.primaryPink;
  }

  static const List<PlanningEventCategory> defaultCategories = [
    PlanningEventCategory(
      name: 'Encontro',
      icon: Icons.favorite_rounded,
      colorHex: '#F078B5',
    ),
    PlanningEventCategory(
      name: 'Trabalho',
      icon: Icons.work_outline_rounded,
      colorHex: '#397BFA',
    ),
    PlanningEventCategory(
      name: 'Estudos',
      icon: Icons.school_outlined,
      colorHex: '#8E7CC3',
    ),
    PlanningEventCategory(
      name: 'Viagem',
      icon: Icons.flight_takeoff_rounded,
      colorHex: '#5C8DF6',
    ),
    PlanningEventCategory(
      name: 'Aniversário',
      icon: Icons.cake_rounded,
      colorHex: '#E57399',
    ),
    PlanningEventCategory(
      name: 'Consulta',
      icon: Icons.medical_services_outlined,
      colorHex: '#4DB6AC',
    ),
    PlanningEventCategory(
      name: 'Passeio',
      icon: Icons.park_outlined,
      colorHex: '#F4A261',
    ),
    PlanningEventCategory(
      name: 'Família',
      icon: Icons.home_rounded,
      colorHex: '#F078B5',
    ),
    PlanningEventCategory(
      name: 'Outros',
      icon: Icons.event_note_rounded,
      colorHex: '#397BFA',
    ),
  ];

  static PlanningEventCategory fromName(String? name) {
    for (final c in defaultCategories) {
      if (c.name.toLowerCase() == (name ?? '').trim().toLowerCase()) {
        return c;
      }
    }
    return defaultCategories.first;
  }
}

/// Modelo Completo de Evento / Compromisso do Casal (Etapa 4 - Seções 2 e 3).
class DetailedPlanningEventModel {
  const DetailedPlanningEventModel({
    required this.id,
    required this.coupleId,
    required this.title,
    required this.description,
    required this.eventDate,
    required this.startTimeMinutes,
    required this.endTimeMinutes,
    this.location = '',
    required this.category,
    required this.ownerUid,
    required this.responsibleUid,
    required this.responsibleName,
    required this.participantUids,
    this.reminderMinutesBefore = 60,
    this.recurrence = EventRecurrenceType.none,
    this.customIntervalDays = 7,
    this.excludedDateKeys = const [],
    this.parentSeriesId,
    this.isCancelled = false,
    required this.scope,
    required this.createdAt,
    required this.updatedAt,
    required this.updatedByUid,
  });

  final String id;
  final String coupleId;
  final String title;
  final String description;
  final DateTime eventDate;
  final int startTimeMinutes;
  final int endTimeMinutes;
  final String location;
  final String category;
  final String ownerUid;
  final String responsibleUid;
  final String responsibleName;
  final List<String> participantUids;
  final int reminderMinutesBefore;
  final EventRecurrenceType recurrence;
  final int customIntervalDays;
  final List<String> excludedDateKeys;
  final String? parentSeriesId;
  final bool isCancelled;
  final VisibilityScope scope;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String updatedByUid;

  static const String _metaMarker = '||OSP4:';

  bool get isRecurring => recurrence != EventRecurrenceType.none;

  String get dateKey => formatDayKey(eventDate);

  DateTime get startDateTime => DateTime(
        eventDate.year,
        eventDate.month,
        eventDate.day,
        (startTimeMinutes ~/ 60) % 24,
        startTimeMinutes % 60,
      );

  DateTime get endDateTime {
    final baseDay = endTimeMinutes < startTimeMinutes
        ? DateTime(eventDate.year, eventDate.month, eventDate.day)
            .add(const Duration(days: 1))
        : DateTime(eventDate.year, eventDate.month, eventDate.day);
    return DateTime(
      baseDay.year,
      baseDay.month,
      baseDay.day,
      (endTimeMinutes ~/ 60) % 24,
      endTimeMinutes % 60,
    );
  }

  String get timeRangeLabel =>
      '${formatMinutes(startTimeMinutes)} às ${formatMinutes(endTimeMinutes)}';

  static String formatDayKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatMinutes(int totalMinutes) {
    final clamped = totalMinutes.clamp(0, 1439);
    final h = (clamped ~/ 60) % 24;
    final m = clamped % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  /// Expande todas as ocorrências do evento dentro do intervalo `[rangeStart, rangeEnd]`,
  /// respeitando `excludedDateKeys` (para edição/exclusão de ocorrência única).
  List<DetailedPlanningEventModel> expandOccurrencesInRange(
    DateTime rangeStart,
    DateTime rangeEnd,
  ) {
    final startDay =
        DateTime(rangeStart.year, rangeStart.month, rangeStart.day);
    final endDay = DateTime(rangeEnd.year, rangeEnd.month, rangeEnd.day);
    final baseDay = DateTime(eventDate.year, eventDate.month, eventDate.day);

    if (recurrence == EventRecurrenceType.none) {
      final k = formatDayKey(baseDay);
      if (excludedDateKeys.contains(k)) return const [];
      if (baseDay.isBefore(startDay) || baseDay.isAfter(endDay)) {
        return const [];
      }
      return [this];
    }

    final List<DetailedPlanningEventModel> results = [];
    DateTime cursor = baseDay;
    int safety = 0;

    while (!cursor.isAfter(endDay) && safety < 400) {
      safety++;
      final k = formatDayKey(cursor);
      if (!cursor.isBefore(startDay) && !excludedDateKeys.contains(k)) {
        results.add(
          copyWith(
            eventDate: cursor,
            parentSeriesId: parentSeriesId ?? id,
          ),
        );
      }

      switch (recurrence) {
        case EventRecurrenceType.none:
          return results;
        case EventRecurrenceType.daily:
          cursor = cursor.add(const Duration(days: 1));
          break;
        case EventRecurrenceType.weekly:
          cursor = cursor.add(const Duration(days: 7));
          break;
        case EventRecurrenceType.monthly:
          cursor = DateTime(cursor.year, cursor.month + 1, cursor.day);
          break;
        case EventRecurrenceType.custom:
          final step = customIntervalDays.clamp(1, 365);
          cursor = cursor.add(Duration(days: step));
          break;
      }
    }

    return results;
  }

  DetailedPlanningEventModel copyWith({
    String? id,
    String? coupleId,
    String? title,
    String? description,
    DateTime? eventDate,
    int? startTimeMinutes,
    int? endTimeMinutes,
    String? location,
    String? category,
    String? ownerUid,
    String? responsibleUid,
    String? responsibleName,
    List<String>? participantUids,
    int? reminderMinutesBefore,
    EventRecurrenceType? recurrence,
    int? customIntervalDays,
    List<String>? excludedDateKeys,
    String? parentSeriesId,
    bool? isCancelled,
    VisibilityScope? scope,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? updatedByUid,
  }) {
    return DetailedPlanningEventModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      title: title ?? this.title,
      description: description ?? this.description,
      eventDate: eventDate ?? this.eventDate,
      startTimeMinutes: startTimeMinutes ?? this.startTimeMinutes,
      endTimeMinutes: endTimeMinutes ?? this.endTimeMinutes,
      location: location ?? this.location,
      category: category ?? this.category,
      ownerUid: ownerUid ?? this.ownerUid,
      responsibleUid: responsibleUid ?? this.responsibleUid,
      responsibleName: responsibleName ?? this.responsibleName,
      participantUids: participantUids ?? this.participantUids,
      reminderMinutesBefore:
          reminderMinutesBefore ?? this.reminderMinutesBefore,
      recurrence: recurrence ?? this.recurrence,
      customIntervalDays: customIntervalDays ?? this.customIntervalDays,
      excludedDateKeys: excludedDateKeys ?? this.excludedDateKeys,
      parentSeriesId: parentSeriesId ?? this.parentSeriesId,
      isCancelled: isCancelled ?? this.isCancelled,
      scope: scope ?? this.scope,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedByUid: updatedByUid ?? this.updatedByUid,
    );
  }

  String _encodeNotes() {
    final cleanDesc = description.replaceAll(_metaMarker, '').trim();
    final meta = jsonEncode({
      'desc': cleanDesc,
      'startMin': startTimeMinutes,
      'endMin': endTimeMinutes,
      'loc': location.trim(),
      'respUid': responsibleUid,
      'respName': responsibleName,
      'parts': participantUids,
      'rem': reminderMinutesBefore,
      'rec': recurrence.code,
      'cDays': customIntervalDays,
      'excl': excludedDateKeys,
      'parent': parentSeriesId,
      'canc': isCancelled,
    });
    return '$cleanDesc\n$_metaMarker$meta';
  }

  /// Mapa compatível com as regras de `create` de `/couples/{coupleId}/calendar_events/{eventId}`.
  Map<String, dynamic> toFirestoreCreateMap() {
    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': ownerUid,
      'title': title.trim(),
      'notes': _encodeNotes(),
      'eventType': category.trim(),
      'eventDate': Timestamp.fromDate(startDateTime),
      'visibility': scope.firestoreValue,
      'createdBy': ownerUid,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  /// Mapa compatível com as regras de `update` de `/couples/{coupleId}/calendar_events/{eventId}`.
  Map<String, dynamic> toFirestoreUpdateMap() {
    return {
      'title': title.trim(),
      'notes': _encodeNotes(),
      'eventType': category.trim(),
      'eventDate': Timestamp.fromDate(startDateTime),
      'visibility': scope.firestoreValue,
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toFirestoreMap() => toFirestoreCreateMap();

  static bool isRegularEventDoc(String docId, Map<String, dynamic> map) {
    final notes = (map['notes'] as String?) ?? '';
    if (docId.startsWith('shift_') || notes.contains('||OSW4:')) return false;
    if (docId.startsWith('tlist_') || notes.contains('||OSL4:')) return false;
    if (docId.startsWith('trip_') || notes.contains('||OSTR4:')) return false;
    if (docId.startsWith('tmeta_') || notes.contains('||OST4:')) return false;
    if (docId.startsWith('dofh_') || notes.contains('||OSDH5:')) return false;
    if (docId.startsWith('evalreq_') || notes.contains('||OSEQ5:')) return false;
    if (docId.startsWith('evalresp_') || notes.contains('||OSER5:')) return false;
    if (docId.startsWith('notif_') || notes.contains('||OSN5:')) return false;
    return true;
  }

  factory DetailedPlanningEventModel.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    final rawNotes = (map['notes'] as String?) ?? '';
    String description = rawNotes;
    Map<String, dynamic> meta = {};

    if (rawNotes.contains(_metaMarker)) {
      final idx = rawNotes.indexOf(_metaMarker);
      description = rawNotes.substring(0, idx).trim();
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
    final eventDt = parseTs(map['eventDate'], now);
    final ownerUid = (map['ownerUid'] as String?) ?? '';
    final visibilityRaw =
        (map['visibility'] as String?) ?? (map['scope'] as String?);

    final startMin = (meta['startMin'] as num?)?.toInt() ??
        (eventDt.hour * 60 + eventDt.minute);
    final endMin = (meta['endMin'] as num?)?.toInt() ??
        ((startMin + 60).clamp(0, 1439));

    List<String> parseStrList(dynamic raw, List<String> fallback) {
      if (raw is List) return raw.map((e) => e.toString()).toList();
      return fallback;
    }

    return DetailedPlanningEventModel(
      id: documentId ?? (map['id'] as String?) ?? '',
      coupleId: (map['coupleId'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Compromisso',
      description: (meta['desc'] as String?) ?? description,
      eventDate: DateTime(eventDt.year, eventDt.month, eventDt.day),
      startTimeMinutes: startMin,
      endTimeMinutes: endMin,
      location: (meta['loc'] as String?) ?? '',
      category: (map['eventType'] as String?) ?? 'Encontro',
      ownerUid: ownerUid,
      responsibleUid: (meta['respUid'] as String?) ?? ownerUid,
      responsibleName: (meta['respName'] as String?) ?? 'Integrante',
      participantUids: parseStrList(meta['parts'], [ownerUid]),
      reminderMinutesBefore: (meta['rem'] as num?)?.toInt() ?? 60,
      recurrence: EventRecurrenceType.fromKey(meta['rec'] as String?),
      customIntervalDays: (meta['cDays'] as num?)?.toInt() ?? 7,
      excludedDateKeys: parseStrList(meta['excl'], const []),
      parentSeriesId: meta['parent'] as String?,
      isCancelled: meta['canc'] == true,
      scope: VisibilityScope.fromFirestore(visibilityRaw),
      createdAt: parseTs(map['createdAt'], now),
      updatedAt: parseTs(map['updatedAt'], now),
      updatedByUid: (map['updatedBy'] as String?) ??
          (map['updatedByUid'] as String?) ??
          ownerUid,
    );
  }
}
