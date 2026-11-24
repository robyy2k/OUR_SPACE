import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';

/// Prioridade de uma tarefa do casal (Seção 4).
enum TaskPriority {
  low,
  medium,
  high,
  urgent;

  String get code => name;

  String get label {
    switch (this) {
      case TaskPriority.low:
        return 'Baixa';
      case TaskPriority.medium:
        return 'Média';
      case TaskPriority.high:
        return 'Alta';
      case TaskPriority.urgent:
        return 'Urgente';
    }
  }

  static TaskPriority fromCode(String? code) {
    for (final p in TaskPriority.values) {
      if (p.name == code) return p;
    }
    return TaskPriority.medium;
  }
}

/// Status operacional de uma tarefa (Seção 4).
enum TaskWorkflowStatus {
  pending,
  inProgress,
  completed;

  String get code => name;

  String get label {
    switch (this) {
      case TaskWorkflowStatus.pending:
        return 'Pendente';
      case TaskWorkflowStatus.inProgress:
        return 'Em andamento';
      case TaskWorkflowStatus.completed:
        return 'Concluída';
    }
  }

  static TaskWorkflowStatus fromCode(String? code) {
    for (final s in TaskWorkflowStatus.values) {
      if (s.name == code) return s;
    }
    return TaskWorkflowStatus.pending;
  }
}

/// Entrada no histórico de alterações de uma tarefa (Seção 4).
class TaskChangeLogEntry {
  const TaskChangeLogEntry({
    required this.id,
    required this.actorUid,
    required this.actorName,
    required this.actionLabel,
    required this.timestamp,
  });

  final String id;
  final String actorUid;
  final String actorName;
  final String actionLabel;
  final DateTime timestamp;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'actorUid': actorUid,
      'actorName': actorName,
      'actionLabel': actionLabel,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory TaskChangeLogEntry.fromMap(Map<String, dynamic> map) {
    return TaskChangeLogEntry(
      id: (map['id'] as String?) ?? 'log',
      actorUid: (map['actorUid'] as String?) ?? '',
      actorName: (map['actorName'] as String?) ?? 'Integrante',
      actionLabel: (map['actionLabel'] as String?) ?? 'Atualizou a tarefa',
      timestamp: DateTime.tryParse((map['timestamp'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

/// Lista personalizada de tarefas compartilhadas (ex.: compras, enxoval, casa, pendências).
class SharedTaskListModel {
  const SharedTaskListModel({
    required this.id,
    required this.coupleId,
    required this.name,
    required this.description,
    required this.colorHex,
    required this.ownerUid,
    required this.scope,
    required this.createdAt,
    required this.updatedAt,
    required this.updatedByUid,
  });

  final String id;
  final String coupleId;
  final String name;
  final String description;
  final String colorHex;
  final String ownerUid;
  final VisibilityScope scope;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String updatedByUid;

  static const String _metaMarker = '||OSL4:';

  SharedTaskListModel copyWith({
    String? id,
    String? coupleId,
    String? name,
    String? description,
    String? colorHex,
    String? ownerUid,
    VisibilityScope? scope,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? updatedByUid,
  }) {
    return SharedTaskListModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      name: name ?? this.name,
      description: description ?? this.description,
      colorHex: colorHex ?? this.colorHex,
      ownerUid: ownerUid ?? this.ownerUid,
      scope: scope ?? this.scope,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedByUid: updatedByUid ?? this.updatedByUid,
    );
  }

  String _encodeNotes() {
    final meta = jsonEncode({
      'description': description,
      'colorHex': colorHex,
    });
    return '$_metaMarker$meta';
  }

  Map<String, dynamic> toFirestoreCreateMap() {
    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': ownerUid,
      'title': name.trim(),
      'notes': _encodeNotes(),
      'eventType': 'task_list',
      'eventDate': Timestamp.fromDate(createdAt),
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
      'eventType': 'task_list',
      'eventDate': Timestamp.fromDate(createdAt),
      'visibility': scope.firestoreValue,
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  static bool isTaskListDoc(String docId, Map<String, dynamic> map) {
    final notes = (map['notes'] as String?) ?? '';
    return docId.startsWith('tlist_') || notes.contains(_metaMarker);
  }

  factory SharedTaskListModel.fromFirestoreMap(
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
    final visRaw = (map['visibility'] as String?) ?? (map['scope'] as String?);
    final ownerUid = (map['ownerUid'] as String?) ?? '';
    return SharedTaskListModel(
      id: documentId ?? (map['id'] as String?) ?? '',
      coupleId: (map['coupleId'] as String?) ?? '',
      name: (map['title'] as String?) ?? (map['name'] as String?) ?? 'Lista',
      description: (meta['description'] as String?) ??
          (map['description'] as String?) ??
          '',
      colorHex: (meta['colorHex'] as String?) ??
          (map['colorHex'] as String?) ??
          '#F078B5',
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

/// Modelo completo de Tarefa da Etapa 4 (Seção 4).
class DetailedTaskModel {
  const DetailedTaskModel({
    required this.id,
    required this.coupleId,
    required this.title,
    required this.description,
    required this.ownerUid,
    required this.ownerName,
    required this.assignedToUid,
    required this.assignedToName,
    this.dueDate,
    required this.priority,
    required this.category,
    this.listId,
    this.listName,
    required this.status,
    this.completedAt,
    required this.scope,
    required this.changeLog,
    required this.createdAt,
    required this.updatedAt,
    required this.updatedByUid,
  });

  final String id;
  final String coupleId;
  final String title;
  final String description;
  final String ownerUid;
  final String ownerName;
  final String assignedToUid;
  final String assignedToName;
  final DateTime? dueDate;
  final TaskPriority priority;
  final String category;
  final String? listId;
  final String? listName;
  final TaskWorkflowStatus status;
  final DateTime? completedAt;
  final VisibilityScope scope;
  final List<TaskChangeLogEntry> changeLog;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String updatedByUid;

  static const String _metaMarker = '||OST4:';

  static const List<String> defaultTaskCategories = [
    'Casa & Rotina',
    'Compras',
    'Enxoval',
    'Contas & Documentos',
    'Viagem',
    'Saúde',
    'Outros',
  ];

  bool get isCompleted => status == TaskWorkflowStatus.completed;

  bool isOverdue(DateTime now) {
    if (isCompleted || dueDate == null) return false;
    final todayDay = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
    return dueDay.isBefore(todayDay);
  }

  bool isDueSoon(DateTime now, {int days = 2}) {
    if (isCompleted || dueDate == null) return false;
    final todayDay = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
    final diff = dueDay.difference(todayDay).inDays;
    return diff >= 0 && diff <= days;
  }

  DetailedTaskModel copyWith({
    String? id,
    String? coupleId,
    String? title,
    String? description,
    String? ownerUid,
    String? ownerName,
    String? assignedToUid,
    String? assignedToName,
    DateTime? dueDate,
    bool clearDueDate = false,
    TaskPriority? priority,
    String? category,
    String? listId,
    String? listName,
    bool clearList = false,
    TaskWorkflowStatus? status,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    VisibilityScope? scope,
    List<TaskChangeLogEntry>? changeLog,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? updatedByUid,
  }) {
    return DetailedTaskModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      title: title ?? this.title,
      description: description ?? this.description,
      ownerUid: ownerUid ?? this.ownerUid,
      ownerName: ownerName ?? this.ownerName,
      assignedToUid: assignedToUid ?? this.assignedToUid,
      assignedToName: assignedToName ?? this.assignedToName,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      priority: priority ?? this.priority,
      category: category ?? this.category,
      listId: clearList ? null : (listId ?? this.listId),
      listName: clearList ? null : (listName ?? this.listName),
      status: status ?? this.status,
      completedAt:
          clearCompletedAt ? null : (completedAt ?? this.completedAt),
      scope: scope ?? this.scope,
      changeLog: changeLog ?? this.changeLog,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedByUid: updatedByUid ?? this.updatedByUid,
    );
  }

  /// Documento principal em `/couples/{coupleId}/tasks/{taskId}` compatível com as regras de produção.
  Map<String, dynamic> toFirestoreTaskCreateMap() {
    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': ownerUid,
      'title': title.trim().length > 140
          ? title.trim().substring(0, 140)
          : title.trim(),
      'isCompleted': isCompleted,
      'dueDate': dueDate != null ? Timestamp.fromDate(dueDate!) : null,
      'visibility': scope.firestoreValue,
      'createdBy': ownerUid,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toFirestoreTaskUpdateMap() {
    return {
      'title': title.trim().length > 140
          ? title.trim().substring(0, 140)
          : title.trim(),
      'isCompleted': isCompleted,
      'dueDate': dueDate != null ? Timestamp.fromDate(dueDate!) : null,
      'visibility': scope.firestoreValue,
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  String encodeMetadataNotes() {
    final metaJson = jsonEncode({
      'taskId': id,
      'description': description,
      'ownerName': ownerName,
      'assignedToUid': assignedToUid,
      'assignedToName': assignedToName,
      'priority': priority.code,
      'category': category,
      'listId': listId,
      'listName': listName,
      'status': status.code,
      'completedAt': completedAt?.toIso8601String(),
      'changeLog': changeLog.map((e) => e.toMap()).toList(),
    });
    return '$_metaMarker$metaJson';
  }

  static bool isTaskMetaDoc(String docId, Map<String, dynamic> map) {
    final notes = (map['notes'] as String?) ?? '';
    return docId.startsWith('tmeta_') || notes.contains(_metaMarker);
  }

  factory DetailedTaskModel.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
    Map<String, dynamic>? metaEventDoc,
  }) {
    final rawNotes =
        (metaEventDoc?['notes'] as String?) ?? (map['notes'] as String?) ?? '';
    String description = '';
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

    DateTime? parseOptTs(dynamic raw) {
      if (raw == null) return null;
      if (raw is Timestamp) return raw.toDate();
      if (raw is DateTime) return raw;
      if (raw is String) return DateTime.tryParse(raw);
      return null;
    }

    final now = DateTime.now();
    final bool rawCompleted = map['isCompleted'] == true;
    final status = meta['status'] != null
        ? TaskWorkflowStatus.fromCode(meta['status'] as String?)
        : (rawCompleted
            ? TaskWorkflowStatus.completed
            : TaskWorkflowStatus.pending);

    final rawLogs = meta['changeLog'];
    final List<TaskChangeLogEntry> logs = [];
    if (rawLogs is List) {
      for (final item in rawLogs) {
        if (item is Map<String, dynamic>) {
          logs.add(TaskChangeLogEntry.fromMap(item));
        } else if (item is Map) {
          logs.add(TaskChangeLogEntry.fromMap(Map<String, dynamic>.from(item)));
        }
      }
    }

    final ownerUid = (map['ownerUid'] as String?) ?? '';
    final assignedToUid = (meta['assignedToUid'] as String?) ??
        (map['assignedToUid'] as String?) ??
        ownerUid;
    final visRaw = (map['visibility'] as String?) ?? (map['scope'] as String?);

    return DetailedTaskModel(
      id: documentId ?? (map['id'] as String?) ?? '',
      coupleId: (map['coupleId'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Tarefa',
      description: (meta['description'] as String?) ?? description,
      ownerUid: ownerUid,
      ownerName: (meta['ownerName'] as String?) ?? 'Integrante',
      assignedToUid: assignedToUid,
      assignedToName: (meta['assignedToName'] as String?) ?? 'Integrante',
      dueDate: parseOptTs(map['dueDate']),
      priority: TaskPriority.fromCode(meta['priority'] as String?),
      category: (meta['category'] as String?) ?? 'Casa & Rotina',
      listId: meta['listId'] as String?,
      listName: meta['listName'] as String?,
      status: status,
      completedAt: parseOptTs(meta['completedAt']),
      scope: VisibilityScope.fromFirestore(visRaw),
      changeLog: logs,
      createdAt: parseOptTs(map['createdAt']) ?? now,
      updatedAt: parseOptTs(map['updatedAt']) ?? now,
      updatedByUid: (map['updatedBy'] as String?) ??
          (map['updatedByUid'] as String?) ??
          ownerUid,
    );
  }
}
