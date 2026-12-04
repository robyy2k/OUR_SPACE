/// Item privado do Cofre de Dicas de Presente (`/users/{uid}/private_gift_vault/{itemId}`).
/// 100% invisível para o parceiro — apenas o próprio usuário pode ler e escrever.
class PrivateGiftVaultItem {
  const PrivateGiftVaultItem({
    required this.id,
    required this.title,
    required this.category,
    this.notes = '',
    this.estimatedPrice,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String category;
  final String notes;
  final double? estimatedPrice;
  final DateTime updatedAt;

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'title': title.trim(),
      'category': category.trim(),
      'notes': notes.trim(),
      if (estimatedPrice != null) 'estimatedPrice': estimatedPrice,
      'updatedAt': updatedAt,
    };
  }

  factory PrivateGiftVaultItem.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    final rawUpdated = data['updatedAt'];
    DateTime updatedAt;
    if (rawUpdated is DateTime) {
      updatedAt = rawUpdated;
    } else if (rawUpdated is String) {
      updatedAt = DateTime.tryParse(rawUpdated) ?? DateTime.now();
    } else {
      try {
        // Timestamp do Cloud Firestore
        updatedAt = (rawUpdated as dynamic).toDate() as DateTime;
      } catch (_) {
        updatedAt = DateTime.now();
      }
    }

    return PrivateGiftVaultItem(
      id: (data['id'] as String?) ?? id,
      title: (data['title'] as String?) ?? '',
      category: (data['category'] as String?) ?? 'Outro',
      notes: (data['notes'] as String?) ?? '',
      estimatedPrice: (data['estimatedPrice'] as num?)?.toDouble(),
      updatedAt: updatedAt,
    );
  }
}
