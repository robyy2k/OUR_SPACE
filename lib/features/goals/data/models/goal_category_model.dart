import 'package:flutter/material.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';

/// Modelo de Categoria de Meta (9 categorias iniciais + personalizadas).
class GoalCategoryModel {
  const GoalCategoryModel({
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

  Color get displayColor => color;

  IconData get iconData => iconFromKey(iconKey);

  static IconData iconFromKey(String key) {
    return switch (key) {
      'flight' => Icons.flight_takeoff_rounded,
      'devices' => Icons.devices_other_rounded,
      'home' => Icons.cottage_rounded,
      'gift' => Icons.card_giftcard_rounded,
      'savings' => Icons.savings_rounded,
      'experience' => Icons.auto_awesome_rounded,
      'study' => Icons.school_rounded,
      'project' => Icons.rocket_launch_rounded,
      'heart' => Icons.favorite_rounded,
      _ => Icons.flag_rounded,
    };
  }

  static const List<(String key, String label)> availableIcons = [
    ('flight', 'Viagens'),
    ('devices', 'Eletrônicos'),
    ('home', 'Casa'),
    ('gift', 'Presentes'),
    ('savings', 'Reserva financeira'),
    ('experience', 'Experiências'),
    ('study', 'Estudos'),
    ('project', 'Projetos'),
    ('heart', 'Casal'),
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
  ];

  /// 9 categorias iniciais obrigatórias da Etapa 3.
  static List<GoalCategoryModel> defaultCategories({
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
      ('gcat_viagens', 'Viagens', 'flight', '#397BFA'),
      ('gcat_eletronicos', 'Eletrônicos', 'devices', '#5C8DF6'),
      ('gcat_casa', 'Casa', 'home', '#F078B5'),
      ('gcat_presentes', 'Presentes', 'gift', '#E57399'),
      ('gcat_reserva', 'Reserva financeira', 'savings', '#4DB6AC'),
      ('gcat_experiencias', 'Experiências', 'experience', '#8E7CC3'),
      ('gcat_estudos', 'Estudos', 'study', '#397BFA'),
      ('gcat_projetos', 'Projetos', 'project', '#F4A261'),
      ('gcat_outros', 'Outros', 'other', '#F078B5'),
    ];

    return seeds
        .map(
          (s) => GoalCategoryModel(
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
}
