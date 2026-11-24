import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';

/// Registro histórico de alterações no Calendário de Folgas do Casal (Seção 2).
class DayOffChangeHistoryEntry {
  const DayOffChangeHistoryEntry({
    required this.id,
    required this.coupleId,
    required this.memberUid,
    required this.memberName,
    required this.actorUid,
    required this.actorName,
    required this.monthKey,
    required this.addedDateKeys,
    required this.removedDateKeys,
    required this.sourceType,
    required this.summary,
    required this.createdAt,
    this.scope = VisibilityScope.shared,
  });

  final String id;
  final String coupleId;
  final String memberUid;
  final String memberName;
  final String actorUid;
  final String actorName;
  final String monthKey; // YYYY-MM
  final List<String> addedDateKeys; // YYYY-MM-DD
  final List<String> removedDateKeys; // YYYY-MM-DD
  final String sourceType; // 'calendar' | 'text' | 'ai'
  final String summary;
  final DateTime createdAt;
  final VisibilityScope scope;

  static const String metaMarker = '||OSDH5:';

  static String formatMonthKey(DateTime month) {
    final m = month.month.toString().padLeft(2, '0');
    return '${month.year}-$m';
  }

  static bool isHistoryDoc(String docId, Map<String, dynamic> map) {
    final notes = (map['notes'] as String?) ?? '';
    return docId.startsWith('dofh_') || notes.contains(metaMarker);
  }

  String _encodeNotes() {
    final jsonPayload = jsonEncode({
      'memberUid': memberUid,
      'memberName': memberName,
      'actorUid': actorUid,
      'actorName': actorName,
      'monthKey': monthKey,
      'added': addedDateKeys,
      'removed': removedDateKeys,
      'source': sourceType,
      'summary': summary,
    });
    return '$summary\n$metaMarker$jsonPayload';
  }

  Map<String, dynamic> toFirestoreCreateMap() {
    final rawTitle = 'Folgas ($monthKey) • $memberName'.trim();
    final safeTitle =
        rawTitle.length > 118 ? rawTitle.substring(0, 118) : rawTitle;
    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': actorUid,
      'title': safeTitle,
      'notes': _encodeNotes(),
      'eventType': 'dayoff_history',
      'eventDate': Timestamp.fromDate(createdAt),
      'visibility': scope.firestoreValue,
      'createdBy': actorUid,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedBy': actorUid,
      'updatedAt': Timestamp.fromDate(createdAt),
    };
  }

  factory DayOffChangeHistoryEntry.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    final rawNotes = (map['notes'] as String?) ?? '';
    Map<String, dynamic> meta = {};
    if (rawNotes.contains(metaMarker)) {
      final idx = rawNotes.indexOf(metaMarker);
      final rawJson = rawNotes.substring(idx + metaMarker.length).trim();
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map<String, dynamic>) meta = decoded;
      } catch (_) {}
    }

    DateTime parseTs(dynamic raw, DateTime fallback) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is DateTime) return raw;
      if (raw is String) return DateTime.tryParse(raw) ?? fallback;
      return fallback;
    }

    List<String> parseList(dynamic raw) {
      if (raw is List) return raw.map((e) => e.toString()).toList();
      return const [];
    }

    final now = DateTime.now();
    return DayOffChangeHistoryEntry(
      id: documentId ?? (map['id'] as String?) ?? '',
      coupleId: (map['coupleId'] as String?) ?? '',
      memberUid: (meta['memberUid'] as String?) ?? '',
      memberName: (meta['memberName'] as String?) ?? 'Integrante',
      actorUid:
          (meta['actorUid'] as String?) ?? (map['ownerUid'] as String?) ?? '',
      actorName: (meta['actorName'] as String?) ?? 'Integrante',
      monthKey: (meta['monthKey'] as String?) ?? formatMonthKey(now),
      addedDateKeys: parseList(meta['added']),
      removedDateKeys: parseList(meta['removed']),
      sourceType: (meta['source'] as String?) ?? 'calendar',
      summary: (meta['summary'] as String?) ??
          (map['title'] as String?) ??
          'Atualização de folgas',
      createdAt: parseTs(map['createdAt'] ?? map['eventDate'], now),
      scope: VisibilityScope.fromFirestore(map['visibility'] as String?),
    );
  }
}
