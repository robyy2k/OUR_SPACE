import 'package:cloud_firestore/cloud_firestore.dart';

import 'special_date_model.dart';

/// Responsável pela tarefa do casal: Parceiro Azul, Parceiro Rosa ou Ambos.
enum CoupleTaskAssigneeType {
  blue('blue', 'Parceiro Azul'),
  pink('pink', 'Parceiro Rosa'),
  both('both', 'Ambos');

  const CoupleTaskAssigneeType(this.firestoreValue, this.defaultLabel);

  final String firestoreValue;
  final String defaultLabel;

  static CoupleTaskAssigneeType fromString(String? raw) {
    return CoupleTaskAssigneeType.values.firstWhere(
      (a) => a.firestoreValue == raw,
      orElse: () => CoupleTaskAssigneeType.both,
    );
  }
}

/// Modelo de Tarefa do Casal (`/couples/{coupleId}/couple_tasks/{taskId}`).
///
/// Representa o To-Do compartilhado com:
/// - **o que fazer** ([title] e [notes]),
/// - **quem faz o quê** ([assigneeType] = `'blue'` | `'pink'` | `'both'` e [assigneeUid]),
/// - **até quando** ([dueDateIso] no formato `YYYY-MM-DD`),
/// - **status de conclusão em tempo real** ([isCompleted], [completedByUid], [completedAt]).
class CoupleTaskModel {
  const CoupleTaskModel({
    required this.id,
    required this.coupleId,
    required this.title,
    this.notes = '',
    this.assigneeType = CoupleTaskAssigneeType.both,
    this.assigneeUid,
    this.dueDateIso,
    this.isCompleted = false,
    this.completedByUid,
    this.completedAt,
    required this.createdByUid,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String coupleId;
  final String title;
  final String notes;
  final CoupleTaskAssigneeType assigneeType;
  final String? assigneeUid;
  final String? dueDateIso; // YYYY-MM-DD
  final bool isCompleted;
  final String? completedByUid;
  final DateTime? completedAt;
  final String createdByUid;
  final DateTime createdAt;
  final DateTime updatedAt;

  DateTime? get dueCivilDate => CivilDateUtils.parseIso(dueDateIso);

  /// Verdadeiro quando a tarefa está pendente e a data civil de prazo é anterior a hoje.
  bool isOverdue({DateTime? now}) {
    if (isCompleted) return false;
    final due = dueCivilDate;
    if (due == null) return false;
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    return due.isBefore(today);
  }

  /// Verdadeiro quando a tarefa vence exatamente hoje (data civil).
  bool isDueToday({DateTime? now}) {
    final due = dueCivilDate;
    if (due == null) return false;
    final ref = now ?? DateTime.now();
    return due.year == ref.year &&
        due.month == ref.month &&
        due.day == ref.day;
  }

  /// Retorna o rótulo curto de prazo ("Até DD/MM" ou "Até DD/MM/AAAA").
  String? dueBadgeLabel({DateTime? now}) {
    final due = dueCivilDate;
    if (due == null) return null;
    final ref = now ?? DateTime.now();
    final dd = due.day.toString().padLeft(2, '0');
    final mm = due.month.toString().padLeft(2, '0');
    if (isDueToday(now: ref)) {
      return 'Hoje ($dd/$mm)';
    }
    if (due.year != ref.year) {
      return 'Até $dd/$mm/${due.year}';
    }
    return 'Até $dd/$mm';
  }

  /// Retorna o nome real do responsável conforme os parceiros Azul e Rosa.
  String assigneeDisplayName({
    required String bluePartnerName,
    required String pinkPartnerName,
  }) {
    switch (assigneeType) {
      case CoupleTaskAssigneeType.blue:
        return bluePartnerName.trim().isEmpty ? 'Parceiro 1' : bluePartnerName.trim();
      case CoupleTaskAssigneeType.pink:
        return pinkPartnerName.trim().isEmpty ? 'Parceiro 2' : pinkPartnerName.trim();
      case CoupleTaskAssigneeType.both:
        return 'Ambos';
    }
  }

  CoupleTaskModel copyWith({
    String? coupleId,
    String? title,
    String? notes,
    CoupleTaskAssigneeType? assigneeType,
    String? assigneeUid,
    bool clearAssigneeUid = false,
    String? dueDateIso,
    bool clearDueDate = false,
    bool? isCompleted,
    String? completedByUid,
    bool clearCompletedBy = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? updatedAt,
  }) {
    return CoupleTaskModel(
      id: id,
      coupleId: coupleId ?? this.coupleId,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      assigneeType: assigneeType ?? this.assigneeType,
      assigneeUid: clearAssigneeUid ? null : (assigneeUid ?? this.assigneeUid),
      dueDateIso: clearDueDate ? null : (dueDateIso ?? this.dueDateIso),
      isCompleted: isCompleted ?? this.isCompleted,
      completedByUid:
          clearCompletedBy ? null : (completedByUid ?? this.completedByUid),
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      createdByUid: createdByUid,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static String _clampLen(String value, int maxLen) {
    final trimmed = value.trim();
    if (trimmed.length <= maxLen) return trimmed;
    return trimmed.substring(0, maxLen);
  }

  Map<String, dynamic> toFirestoreMap({String? coupleIdOverride}) {
    final effectiveCoupleId =
        (coupleIdOverride != null && coupleIdOverride.trim().isNotEmpty)
            ? coupleIdOverride.trim()
            : coupleId.trim();
    final normalizedDue =
        (dueDateIso != null && dueDateIso!.trim().isNotEmpty)
            ? dueDateIso!.trim()
            : null;
    final normalizedAssigneeUid =
        (assigneeUid != null && assigneeUid!.trim().isNotEmpty)
            ? assigneeUid!.trim()
            : null;
    final normalizedCompletedBy =
        (completedByUid != null && completedByUid!.trim().isNotEmpty)
            ? completedByUid!.trim()
            : null;

    return {
      'id': id,
      'coupleId': effectiveCoupleId,
      'title': _clampLen(title, 160),
      'notes': _clampLen(notes, 600),
      'assigneeType': assigneeType.firestoreValue,
      'assigneeUid': normalizedAssigneeUid,
      'dueDateIso': normalizedDue,
      'isCompleted': isCompleted,
      'completedByUid': isCompleted ? normalizedCompletedBy : null,
      'completedAt': (isCompleted && completedAt != null)
          ? Timestamp.fromDate(completedAt!)
          : null,
      'createdByUid': createdByUid,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory CoupleTaskModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    final createdAt = _parseTs(data['createdAt']) ?? DateTime.now();
    final updatedAt = _parseTs(data['updatedAt']) ?? createdAt;
    final completedAt = _parseTs(data['completedAt']);
    final rawDue = (data['dueDateIso'] as String?)?.trim();
    final rawAssigneeUid = (data['assigneeUid'] as String?)?.trim();
    final rawCompletedBy = (data['completedByUid'] as String?)?.trim();

    return CoupleTaskModel(
      id: data['id'] as String? ?? docId,
      coupleId: data['coupleId'] as String? ?? '',
      title: data['title'] as String? ?? 'Tarefa',
      notes: data['notes'] as String? ?? '',
      assigneeType:
          CoupleTaskAssigneeType.fromString(data['assigneeType'] as String?),
      assigneeUid:
          (rawAssigneeUid != null && rawAssigneeUid.isNotEmpty)
              ? rawAssigneeUid
              : null,
      dueDateIso: (rawDue != null && rawDue.isNotEmpty) ? rawDue : null,
      isCompleted: data['isCompleted'] as bool? ?? false,
      completedByUid:
          (rawCompletedBy != null && rawCompletedBy.isNotEmpty)
              ? rawCompletedBy
              : null,
      completedAt: completedAt,
      createdByUid: data['createdByUid'] as String? ?? '',
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  static DateTime? _parseTs(dynamic raw) {
    if (raw == null) return null;
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }
}
