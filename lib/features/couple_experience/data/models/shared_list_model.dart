import 'package:cloud_firestore/cloud_firestore.dart';

/// Sugestões de categorias para Listas Compartilhadas do casal.
enum SharedListCategory {
  compras('compras', 'Compras'),
  mercado('mercado', 'Mercado'),
  casa('casa', 'Casa'),
  viagens('viagens', 'Viagens'),
  tarefas('tarefas', 'Tarefas'),
  personalizada('personalizada', 'Personalizada');

  const SharedListCategory(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  static SharedListCategory fromString(String? raw) {
    return SharedListCategory.values.firstWhere(
      (c) => c.firestoreValue == raw,
      orElse: () => SharedListCategory.personalizada,
    );
  }
}

/// Item de uma Lista Compartilhada (`/couples/{coupleId}/shared_lists/{listId}/items/{itemId}`).
class SharedListItemModel {
  const SharedListItemModel({
    required this.id,
    required this.listId,
    required this.title,
    this.quantity = '',
    this.notes = '',
    this.isCompleted = false,
    required this.addedByUid,
    required this.addedByName,
    this.completedByUid,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String listId;
  final String title;
  final String quantity;
  final String notes;
  final bool isCompleted;
  final String addedByUid;
  final String addedByName;
  final String? completedByUid;
  final DateTime createdAt;
  final DateTime updatedAt;

  SharedListItemModel copyWith({
    String? title,
    String? quantity,
    String? notes,
    bool? isCompleted,
    String? completedByUid,
    bool clearCompletedBy = false,
    DateTime? updatedAt,
  }) {
    return SharedListItemModel(
      id: id,
      listId: listId,
      title: title ?? this.title,
      quantity: quantity ?? this.quantity,
      notes: notes ?? this.notes,
      isCompleted: isCompleted ?? this.isCompleted,
      addedByUid: addedByUid,
      addedByName: addedByName,
      completedByUid:
          clearCompletedBy ? null : (completedByUid ?? this.completedByUid),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'listId': listId,
      'title': title.trim(),
      'quantity': quantity.trim(),
      'notes': notes.trim(),
      'isCompleted': isCompleted,
      'addedByUid': addedByUid,
      'addedByName': addedByName.trim(),
      'completedByUid': completedByUid,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory SharedListItemModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    return SharedListItemModel(
      id: data['id'] as String? ?? docId,
      listId: data['listId'] as String? ?? '',
      title: data['title'] as String? ?? 'Item',
      quantity: data['quantity'] as String? ?? '',
      notes: data['notes'] as String? ?? '',
      isCompleted: data['isCompleted'] as bool? ?? false,
      addedByUid: data['addedByUid'] as String? ?? '',
      addedByName: data['addedByName'] as String? ?? 'Integrante',
      completedByUid: data['completedByUid'] as String?,
      createdAt: _parseTs(data['createdAt']),
      updatedAt: _parseTs(data['updatedAt']),
    );
  }

  static DateTime _parseTs(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}

/// Lista Compartilhada do casal (`/couples/{coupleId}/shared_lists/{listId}`).
class SharedListModel {
  const SharedListModel({
    required this.id,
    required this.title,
    this.description = '',
    this.category = SharedListCategory.compras,
    required this.ownerUid,
    required this.createdBy,
    required this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
    this.items = const [],
  });

  final String id;
  final String title;
  final String description;
  final SharedListCategory category;
  final String ownerUid;
  final String createdBy;
  final String updatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<SharedListItemModel> items;

  int get totalCount => items.length;
  int get completedCount => items.where((i) => i.isCompleted).length;
  int get pendingCount => totalCount - completedCount;
  double get progress => totalCount == 0 ? 0.0 : completedCount / totalCount;

  SharedListModel copyWith({
    String? title,
    String? description,
    SharedListCategory? category,
    String? updatedBy,
    DateTime? updatedAt,
    List<SharedListItemModel>? items,
  }) {
    return SharedListModel(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      ownerUid: ownerUid,
      createdBy: createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      items: items ?? this.items,
    );
  }

  Map<String, dynamic> toFirestoreMap({String? coupleId}) {
    return {
      'id': id,
      if (coupleId != null && coupleId.trim().isNotEmpty)
        'coupleId': coupleId.trim(),
      'title': title.trim(),
      'description': description.trim(),
      'category': category.firestoreValue,
      'visibility': 'shared',
      'ownerUid': ownerUid,
      'createdBy': createdBy,
      'updatedBy': updatedBy,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory SharedListModel.fromFirestore(
    String docId,
    Map<String, dynamic> data, {
    List<SharedListItemModel> items = const [],
  }) {
    final createdAt = SharedListItemModel._parseTs(data['createdAt']);
    final updatedAt = SharedListItemModel._parseTs(data['updatedAt']);
    final ownerUid = data['ownerUid'] as String? ?? '';
    return SharedListModel(
      id: data['id'] as String? ?? docId,
      title: data['title'] as String? ?? 'Lista',
      description: data['description'] as String? ?? '',
      category: SharedListCategory.fromString(data['category'] as String?),
      ownerUid: ownerUid,
      createdBy: data['createdBy'] as String? ?? ownerUid,
      updatedBy: data['updatedBy'] as String? ?? ownerUid,
      createdAt: createdAt,
      updatedAt: updatedAt,
      items: items,
    );
  }
}
