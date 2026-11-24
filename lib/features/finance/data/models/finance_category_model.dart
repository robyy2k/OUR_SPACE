import 'package:flutter/material.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';

/// Modelo de Categoria Financeira editável com ícone e cor suave.
class FinanceCategoryModel {
  const FinanceCategoryModel({
    required this.id,
    required this.coupleId,
    required this.name,
    required this.iconKey,
    required this.colorHex,
    required this.isDefault,
    required this.audit,
  });

  final String id;
  final String coupleId;
  final String name;
  final String iconKey;
  final String colorHex;
  final bool isDefault;
  final AuditMetadata audit;

  Color get color {
    final cleaned = colorHex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final val = int.tryParse('FF$cleaned', radix: 16);
      if (val != null) return Color(val);
    }
    return AppColors.primaryPink;
  }

  IconData get iconData => iconFromKey(iconKey);

  static IconData iconFromKey(String key) {
    return switch (key) {
      'restaurant' => Icons.restaurant_rounded,
      'directions_car' => Icons.directions_car_filled_rounded,
      'home' => Icons.home_work_rounded,
      'celebration' => Icons.celebration_rounded,
      'shopping_bag' => Icons.shopping_bag_rounded,
      'favorite' => Icons.favorite_rounded,
      'subscriptions' => Icons.subscriptions_rounded,
      'card_giftcard' => Icons.card_giftcard_rounded,
      'flight' => Icons.flight_takeoff_rounded,
      'savings' => Icons.savings_rounded,
      'work' => Icons.work_outline_rounded,
      'pets' => Icons.pets_rounded,
      'school' => Icons.school_rounded,
      _ => Icons.category_rounded,
    };
  }

  static const List<(String key, String label)> availableIcons = [
    ('restaurant', 'Alimentação'),
    ('directions_car', 'Transporte'),
    ('home', 'Moradia'),
    ('celebration', 'Lazer'),
    ('shopping_bag', 'Compras'),
    ('favorite', 'Saúde'),
    ('subscriptions', 'Assinaturas'),
    ('card_giftcard', 'Presentes'),
    ('flight', 'Viagens'),
    ('savings', 'Investimentos'),
    ('work', 'Trabalho'),
    ('pets', 'Pets'),
    ('school', 'Educação'),
    ('other', 'Outros'),
  ];

  static const List<(String hex, String label)> availableSoftColors = [
    ('#F078B5', 'Rosa Principal'),
    ('#397BFA', 'Azul Principal'),
    ('#E57399', 'Rosa Floral'),
    ('#5C8DF6', 'Azul Céu'),
    ('#8E7CC3', 'Lavanda Suave'),
    ('#4DB6AC', 'Verde Água Suave'),
    ('#F4A261', 'Pêssego Suave'),
    ('#7E8CE0', 'Índigo Pastel'),
  ];

  /// Sugestões iniciais obrigatórias da Etapa 2.
  static List<FinanceCategoryModel> defaultCategories({
    required String coupleId,
    required String ownerUid,
  }) {
    final now = DateTime.now();
    final audit = AuditMetadata(
      ownerUid: ownerUid,
      createdBy: ownerUid,
      updatedBy: ownerUid,
      createdAt: now,
      updatedAt: now,
      visibility: VisibilityScope.shared,
    );

    const seeds = [
      ('cat_alimentacao', 'Alimentação', 'restaurant', '#F078B5'),
      ('cat_transporte', 'Transporte', 'directions_car', '#397BFA'),
      ('cat_moradia', 'Moradia', 'home', '#8E7CC3'),
      ('cat_lazer', 'Lazer', 'celebration', '#E57399'),
      ('cat_compras', 'Compras', 'shopping_bag', '#5C8DF6'),
      ('cat_saude', 'Saúde', 'favorite', '#4DB6AC'),
      ('cat_assinaturas', 'Assinaturas', 'subscriptions', '#7E8CE0'),
      ('cat_presentes', 'Presentes', 'card_giftcard', '#F078B5'),
      ('cat_viagens', 'Viagens', 'flight', '#397BFA'),
      ('cat_outros', 'Outros', 'other', '#F4A261'),
    ];

    return seeds
        .map(
          (s) => FinanceCategoryModel(
            id: s.$1,
            coupleId: coupleId,
            name: s.$2,
            iconKey: s.$3,
            colorHex: s.$4,
            isDefault: true,
            audit: audit,
          ),
        )
        .toList();
  }

  FinanceCategoryModel copyWith({
    String? name,
    String? iconKey,
    String? colorHex,
    AuditMetadata? audit,
  }) {
    return FinanceCategoryModel(
      id: id,
      coupleId: coupleId,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      colorHex: colorHex ?? this.colorHex,
      isDefault: isDefault,
      audit: audit ?? this.audit,
    );
  }
}
