import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';

/// Item de checklist de bagagem / preparativos para viagens e passeios (Seção 7).
class TripChecklistItem {
  const TripChecklistItem({
    required this.id,
    required this.label,
    required this.isChecked,
    this.assignedUid,
  });

  final String id;
  final String label;
  final bool isChecked;
  final String? assignedUid;

  TripChecklistItem copyWith({
    String? id,
    String? label,
    bool? isChecked,
    String? assignedUid,
  }) {
    return TripChecklistItem(
      id: id ?? this.id,
      label: label ?? this.label,
      isChecked: isChecked ?? this.isChecked,
      assignedUid: assignedUid ?? this.assignedUid,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'label': label,
      'isChecked': isChecked,
      'assignedUid': assignedUid,
    };
  }

  factory TripChecklistItem.fromMap(Map<String, dynamic> map) {
    return TripChecklistItem(
      id: (map['id'] as String?) ?? 'chk',
      label: (map['label'] as String?) ?? 'Item',
      isChecked: map['isChecked'] == true,
      assignedUid: map['assignedUid'] as String?,
    );
  }
}

/// Modelo de Planejamento de Viagens e Passeios (Seção 7).
class TripPlanModel {
  const TripPlanModel({
    required this.id,
    required this.coupleId,
    required this.name,
    required this.destination,
    required this.departureDate,
    required this.returnDate,
    required this.plannedBudget,
    required this.notes,
    required this.checklist,
    required this.linkedTaskIds,
    required this.linkedEventIds,
    required this.ownerUid,
    required this.scope,
    required this.createdAt,
    required this.updatedAt,
    required this.updatedByUid,
  });

  final String id;
  final String coupleId;
  final String name;
  final String destination;
  final DateTime departureDate;
  final DateTime returnDate;
  final double plannedBudget;
  final String notes;
  final List<TripChecklistItem> checklist;
  final List<String> linkedTaskIds;
  final List<String> linkedEventIds;
  final String ownerUid;
  final VisibilityScope scope;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String updatedByUid;

  static const String _metaMarker = '||OSTR4:';

  int get totalDays {
    final start =
        DateTime(departureDate.year, departureDate.month, departureDate.day);
    final end = DateTime(returnDate.year, returnDate.month, returnDate.day);
    final diff = end.difference(start).inDays + 1;
    return diff < 1 ? 1 : diff;
  }

  double get checklistProgress {
    if (checklist.isEmpty) return 0;
    final checked = checklist.where((c) => c.isChecked).length;
    return (checked / checklist.length).clamp(0.0, 1.0);
  }

  TripPlanModel copyWith({
    String? id,
    String? coupleId,
    String? name,
    String? destination,
    DateTime? departureDate,
    DateTime? returnDate,
    double? plannedBudget,
    String? notes,
    List<TripChecklistItem>? checklist,
    List<String>? linkedTaskIds,
    List<String>? linkedEventIds,
    String? ownerUid,
    VisibilityScope? scope,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? updatedByUid,
  }) {
    return TripPlanModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      name: name ?? this.name,
      destination: destination ?? this.destination,
      departureDate: departureDate ?? this.departureDate,
      returnDate: returnDate ?? this.returnDate,
      plannedBudget: plannedBudget ?? this.plannedBudget,
      notes: notes ?? this.notes,
      checklist: checklist ?? this.checklist,
      linkedTaskIds: linkedTaskIds ?? this.linkedTaskIds,
      linkedEventIds: linkedEventIds ?? this.linkedEventIds,
      ownerUid: ownerUid ?? this.ownerUid,
      scope: scope ?? this.scope,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedByUid: updatedByUid ?? this.updatedByUid,
    );
  }

  String _encodeNotes() {
    final metaJson = jsonEncode({
      'destination': destination,
      'departureDate': departureDate.toIso8601String(),
      'returnDate': returnDate.toIso8601String(),
      'plannedBudget': plannedBudget,
      'notes': notes,
      'checklist': checklist.map((c) => c.toMap()).toList(),
      'linkedTaskIds': linkedTaskIds,
      'linkedEventIds': linkedEventIds,
    });
    return '$_metaMarker$metaJson';
  }

  Map<String, dynamic> toFirestoreCreateMap() {
    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': ownerUid,
      'title': name.trim(),
      'notes': _encodeNotes(),
      'eventType': 'trip_plan',
      'eventDate': Timestamp.fromDate(departureDate),
      'visibility': scope.firestoreValue,
      'createdBy': ownerUid,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toFirestoreUpdateMap() {
    return {
      'title': name.trim(),
      'notes': _encodeNotes(),
      'eventType': 'trip_plan',
      'eventDate': Timestamp.fromDate(departureDate),
      'visibility': scope.firestoreValue,
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  static bool isTripDoc(String docId, Map<String, dynamic> map) {
    final rawNotes = (map['notes'] as String?) ?? '';
    return docId.startsWith('trip_') || rawNotes.contains(_metaMarker);
  }

  factory TripPlanModel.fromFirestoreMap(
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
    final departureDate = meta['departureDate'] != null
        ? (DateTime.tryParse(meta['departureDate'] as String) ?? now)
        : parseTs(map['eventDate'] ?? map['dueDate'], now);
    final returnDate = meta['returnDate'] != null
        ? (DateTime.tryParse(meta['returnDate'] as String) ?? departureDate)
        : departureDate.add(const Duration(days: 2));

    final List<TripChecklistItem> items = [];
    final rawChecklist = meta['checklist'];
    if (rawChecklist is List) {
      for (final raw in rawChecklist) {
        if (raw is Map<String, dynamic>) {
          items.add(TripChecklistItem.fromMap(raw));
        } else if (raw is Map) {
          items.add(TripChecklistItem.fromMap(Map<String, dynamic>.from(raw)));
        }
      }
    }

    List<String> parseStrList(dynamic raw) {
      if (raw is List) return raw.map((e) => e.toString()).toList();
      return const [];
    }

    final ownerUid = (map['ownerUid'] as String?) ?? '';
    final visRaw = (map['visibility'] as String?) ?? (map['scope'] as String?);

    return TripPlanModel(
      id: documentId ?? (map['id'] as String?) ?? '',
      coupleId: (map['coupleId'] as String?) ?? '',
      name: (map['title'] as String?) ?? (map['name'] as String?) ?? 'Viagem',
      destination: (meta['destination'] as String?) ??
          (map['destination'] as String?) ??
          '',
      departureDate: departureDate,
      returnDate: returnDate,
      plannedBudget: (meta['plannedBudget'] as num?)?.toDouble() ??
          (map['plannedBudget'] as num?)?.toDouble() ??
          0.0,
      notes: (meta['notes'] as String?) ?? '',
      checklist: items,
      linkedTaskIds: parseStrList(meta['linkedTaskIds']),
      linkedEventIds: parseStrList(meta['linkedEventIds']),
      ownerUid: ownerUid,
      scope: VisibilityScope.fromFirestore(visRaw),
      createdAt: parseTs(map['createdAt'], now),
      updatedAt: parseTs(map['updatedAt'], now),
      updatedByUid: (map['updatedBy'] as String?) ??
          (map['updatedByUid'] as String?) ??
          ownerUid,
    );
  }
}
