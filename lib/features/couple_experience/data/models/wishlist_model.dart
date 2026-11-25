import 'package:cloud_firestore/cloud_firestore.dart';

/// Categorias oficiais da Wishlist do casal.
enum WishlistCategory {
  tecnologia('tecnologia', 'Tecnologia'),
  roupas('roupas', 'Roupas'),
  acessorios('acessorios', 'Acessórios'),
  experiencias('experiencias', 'Experiências'),
  viagens('viagens', 'Viagens'),
  casa('casa', 'Casa'),
  outros('outros', 'Outros');

  const WishlistCategory(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  static WishlistCategory fromString(String? raw) {
    return WishlistCategory.values.firstWhere(
      (c) => c.firestoreValue == raw,
      orElse: () => WishlistCategory.outros,
    );
  }
}

/// Prioridade de um desejo na Wishlist.
enum WishlistPriority {
  low('low', 'Baixa'),
  medium('medium', 'Média'),
  high('high', 'Alta');

  const WishlistPriority(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  static WishlistPriority fromString(String? raw) {
    return WishlistPriority.values.firstWhere(
      (p) => p.firestoreValue == raw,
      orElse: () => WishlistPriority.medium,
    );
  }
}

/// Estado visual seguro de reserva para o usuário logado.
/// NUNCA expõe o UID ou nome do reservante.
enum WishlistReservationDisplayState {
  available('Disponível'),
  reservedInSecret('Reservado em segredo'),
  myReservation('Minha reserva');

  const WishlistReservationDisplayState(this.label);

  final String label;
}

/// Desejo público na Wishlist (`/couples/{coupleId}/wishlist_items/{wishId}`).
///
/// SEGURANÇA E SIGILO:
/// Este documento é legível pelos dois parceiros e NUNCA armazena `reservedByUid`
/// nem qualquer dado identificável de quem reservou. Apenas o booleano `isReserved`.
class WishlistItemModel {
  const WishlistItemModel({
    required this.id,
    required this.title,
    this.description = '',
    this.category = WishlistCategory.outros,
    this.priority = WishlistPriority.medium,
    this.estimatedPrice,
    this.externalLink = '',
    this.imageUrl = '',
    this.photoBase64,
    this.isSharedWish = false,
    required this.ownerUid,
    required this.ownerName,
    this.isReserved = false,
    required this.createdBy,
    required this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String description;
  final WishlistCategory category;
  final WishlistPriority priority;
  final double? estimatedPrice;
  final String externalLink;
  final String imageUrl;

  /// Foto comprimida (<= 220 KB, maior lado <= 900px) em Base64, sincronizada
  /// entre os dois aparelhos pelo Firestore (plano Spark, sem Storage).
  final String? photoBase64;

  bool get hasSyncedPhoto => photoBase64 != null && photoBase64!.isNotEmpty;

  final bool isSharedWish;
  final String ownerUid;
  final String ownerName;

  /// Apenas booleano público — NUNCA contém UID ou nome do reservante.
  final bool isReserved;

  final String createdBy;
  final String updatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  WishlistItemModel copyWith({
    String? title,
    String? description,
    WishlistCategory? category,
    WishlistPriority? priority,
    double? estimatedPrice,
    bool clearEstimatedPrice = false,
    String? externalLink,
    String? imageUrl,
    String? photoBase64,
    bool clearPhotoBase64 = false,
    bool? isSharedWish,
    bool? isReserved,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return WishlistItemModel(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      estimatedPrice: clearEstimatedPrice
          ? null
          : (estimatedPrice ?? this.estimatedPrice),
      externalLink: externalLink ?? this.externalLink,
      imageUrl: imageUrl ?? this.imageUrl,
      photoBase64: clearPhotoBase64
          ? null
          : (photoBase64 ?? this.photoBase64),
      isSharedWish: isSharedWish ?? this.isSharedWish,
      ownerUid: ownerUid,
      ownerName: ownerName,
      isReserved: isReserved ?? this.isReserved,
      createdBy: createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static String? _parsePhotoBase64(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Map<String, dynamic> toFirestoreMap() {
    // Intencionalmente NÃO inclui nenhum campo de identidade do reservante.
    return {
      'id': id,
      'title': title.trim(),
      'description': description.trim(),
      'category': category.firestoreValue,
      'priority': priority.firestoreValue,
      'estimatedPrice': estimatedPrice,
      'externalLink': externalLink.trim(),
      'imageUrl': imageUrl.trim(),
      'photoBase64': hasSyncedPhoto ? photoBase64 : null,
      'isSharedWish': isSharedWish,
      'ownerUid': ownerUid,
      'ownerName': ownerName.trim(),
      'isReserved': isReserved,
      'createdBy': createdBy,
      'updatedBy': updatedBy,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory WishlistItemModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    final createdAt = _parseTs(data['createdAt']);
    final updatedAt = _parseTs(data['updatedAt']);
    final ownerUid = data['ownerUid'] as String? ?? '';
    final rawPrice = data['estimatedPrice'];
    final price = rawPrice is num ? rawPrice.toDouble() : null;

    return WishlistItemModel(
      id: data['id'] as String? ?? docId,
      title: data['title'] as String? ?? 'Desejo',
      description: data['description'] as String? ?? '',
      category: WishlistCategory.fromString(data['category'] as String?),
      priority: WishlistPriority.fromString(data['priority'] as String?),
      estimatedPrice: price,
      externalLink: data['externalLink'] as String? ?? '',
      imageUrl: data['imageUrl'] as String? ?? '',
      photoBase64: _parsePhotoBase64(data['photoBase64']),
      isSharedWish: data['isSharedWish'] as bool? ?? false,
      ownerUid: ownerUid,
      ownerName: data['ownerName'] as String? ?? 'Integrante',
      isReserved: data['isReserved'] as bool? ?? false,
      createdBy: data['createdBy'] as String? ?? ownerUid,
      updatedBy: data['updatedBy'] as String? ?? ownerUid,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  static DateTime _parseTs(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}

/// Documento privado de reserva secreta (`/couples/{coupleId}/wishlist_reservations/{wishId}`).
///
/// SEGURANÇA E SIGILO:
/// - Regra Firestore permite leitura/exclusão SOMENTE para `reservedByUid == request.auth.uid`.
/// - O dono do desejo (`wishOwnerUid`) NUNCA tem permissão de leitura neste documento.
/// - ID do documento = `wishId`, garantindo unicidade atômica via transação.
class WishlistSecretReservationModel {
  const WishlistSecretReservationModel({
    required this.wishId,
    required this.wishOwnerUid,
    required this.reservedByUid,
    required this.createdAt,
  });

  final String wishId;
  final String wishOwnerUid;
  final String reservedByUid;
  final DateTime createdAt;

  Map<String, dynamic> toFirestoreMap() {
    return {
      'wishId': wishId,
      'wishOwnerUid': wishOwnerUid,
      'reservedByUid': reservedByUid,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory WishlistSecretReservationModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    return WishlistSecretReservationModel(
      wishId: data['wishId'] as String? ?? docId,
      wishOwnerUid: data['wishOwnerUid'] as String? ?? '',
      reservedByUid: data['reservedByUid'] as String? ?? '',
      createdAt: WishlistItemModel._parseTs(data['createdAt']),
    );
  }
}
