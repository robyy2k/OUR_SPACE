import 'package:cloud_firestore/cloud_firestore.dart';

/// Informações compartilháveis do Guia do Parceiro (`/couples/{coupleId}/partner_guides/{ownerUid}`).
/// Controladas exclusivamente por [ownerUid]. Nunca contém anotações privadas.
class PartnerSharedGuideModel {
  const PartnerSharedGuideModel({
    required this.ownerUid,
    this.shirtSize = '',
    this.pantsSize = '',
    this.shoeSize = '',
    this.favoriteFood = '',
    this.favoriteDrink = '',
    this.favoriteCoffee = '',
    this.preferences = '',
    this.allergies = '',
    this.importantNotes = '',
    this.isSharedWithPartner = true,
    required this.updatedAt,
  });

  final String ownerUid;
  final String shirtSize;
  final String pantsSize;
  final String shoeSize;
  final String favoriteFood;
  final String favoriteDrink;
  final String favoriteCoffee;
  final String preferences;
  final String allergies;
  final String importantNotes;
  final bool isSharedWithPartner;
  final DateTime updatedAt;

  factory PartnerSharedGuideModel.empty(String ownerUid) {
    return PartnerSharedGuideModel(
      ownerUid: ownerUid,
      updatedAt: DateTime.now(),
    );
  }

  List<MapEntry<String, String>> get populatedEntries {
    final all = <MapEntry<String, String>>[
      MapEntry('Camiseta', shirtSize.trim()),
      MapEntry('Calça', pantsSize.trim()),
      MapEntry('Calçado', shoeSize.trim()),
      MapEntry('Comida favorita', favoriteFood.trim()),
      MapEntry('Bebida favorita', favoriteDrink.trim()),
      MapEntry('Café favorito', favoriteCoffee.trim()),
      MapEntry('Preferências', preferences.trim()),
      MapEntry('Alergias', allergies.trim()),
      MapEntry('Observações', importantNotes.trim()),
    ];
    return all.where((e) => e.value.isNotEmpty).toList(growable: false);
  }

  bool get isEmpty => populatedEntries.isEmpty;
  int get filledCount => populatedEntries.length;

  PartnerSharedGuideModel copyWith({
    String? shirtSize,
    String? pantsSize,
    String? shoeSize,
    String? favoriteFood,
    String? favoriteDrink,
    String? favoriteCoffee,
    String? preferences,
    String? allergies,
    String? importantNotes,
    bool? isSharedWithPartner,
    DateTime? updatedAt,
  }) {
    return PartnerSharedGuideModel(
      ownerUid: ownerUid,
      shirtSize: shirtSize ?? this.shirtSize,
      pantsSize: pantsSize ?? this.pantsSize,
      shoeSize: shoeSize ?? this.shoeSize,
      favoriteFood: favoriteFood ?? this.favoriteFood,
      favoriteDrink: favoriteDrink ?? this.favoriteDrink,
      favoriteCoffee: favoriteCoffee ?? this.favoriteCoffee,
      preferences: preferences ?? this.preferences,
      allergies: allergies ?? this.allergies,
      importantNotes: importantNotes ?? this.importantNotes,
      isSharedWithPartner: isSharedWithPartner ?? this.isSharedWithPartner,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'ownerUid': ownerUid,
      'shirtSize': shirtSize.trim(),
      'pantsSize': pantsSize.trim(),
      'shoeSize': shoeSize.trim(),
      'favoriteFood': favoriteFood.trim(),
      'favoriteDrink': favoriteDrink.trim(),
      'favoriteCoffee': favoriteCoffee.trim(),
      'preferences': preferences.trim(),
      'allergies': allergies.trim(),
      'importantNotes': importantNotes.trim(),
      'isSharedWithPartner': isSharedWithPartner,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory PartnerSharedGuideModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    final rawUpdated = data['updatedAt'];
    final updatedAt = rawUpdated is Timestamp
        ? rawUpdated.toDate()
        : (rawUpdated is String ? DateTime.tryParse(rawUpdated) : null) ??
            DateTime.now();

    return PartnerSharedGuideModel(
      ownerUid: data['ownerUid'] as String? ?? docId,
      shirtSize: data['shirtSize'] as String? ?? '',
      pantsSize: data['pantsSize'] as String? ?? '',
      shoeSize: data['shoeSize'] as String? ?? '',
      favoriteFood: data['favoriteFood'] as String? ?? '',
      favoriteDrink: data['favoriteDrink'] as String? ?? '',
      favoriteCoffee: data['favoriteCoffee'] as String? ?? '',
      preferences: data['preferences'] as String? ?? '',
      allergies: data['allergies'] as String? ?? '',
      importantNotes: data['importantNotes'] as String? ?? '',
      isSharedWithPartner: data['isSharedWithPartner'] as bool? ?? true,
      updatedAt: updatedAt,
    );
  }
}

/// Notas estritamente privadas do usuário (`/users/{uid}/preferences/partner_guide_private`).
/// Separadas fisicamente das informações compartilhadas; nunca acessíveis pelo parceiro.
class PartnerPrivateGuideNotesModel {
  const PartnerPrivateGuideNotesModel({
    required this.ownerUid,
    this.privateNotes = '',
    required this.updatedAt,
  });

  final String ownerUid;
  final String privateNotes;
  final DateTime updatedAt;

  factory PartnerPrivateGuideNotesModel.empty(String ownerUid) {
    return PartnerPrivateGuideNotesModel(
      ownerUid: ownerUid,
      updatedAt: DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'ownerUid': ownerUid,
      'privateNotes': privateNotes.trim(),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory PartnerPrivateGuideNotesModel.fromFirestore(
    String uid,
    Map<String, dynamic>? data,
  ) {
    if (data == null) return PartnerPrivateGuideNotesModel.empty(uid);
    final rawUpdated = data['updatedAt'];
    final updatedAt = rawUpdated is Timestamp
        ? rawUpdated.toDate()
        : (rawUpdated is String ? DateTime.tryParse(rawUpdated) : null) ??
            DateTime.now();
    return PartnerPrivateGuideNotesModel(
      ownerUid: data['ownerUid'] as String? ?? uid,
      privateNotes: data['privateNotes'] as String? ?? '',
      updatedAt: updatedAt,
    );
  }
}
