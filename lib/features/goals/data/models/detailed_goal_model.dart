import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import 'goal_contribution_model.dart';

/// Estados visuais oficiais de uma Meta (Seção 4 da Etapa 3).
/// Regra obrigatória: uma meta NUNCA é marcada como concluída por aproximação;
/// `completed` exige `currentAmount >= targetAmount`.
enum GoalVisualStatus {
  notStarted(label: 'Não iniciada'),
  inProgress(label: 'Em andamento'),
  nearTarget(label: 'Próxima do objetivo'),
  completed(label: 'Concluída'),
  overdue(label: 'Prazo vencido');

  const GoalVisualStatus({required this.label});
  final String label;
}

/// Capas ilustradas elegantes para as metas do OUR SPACE.
class GoalCoverPreset {
  const GoalCoverPreset({
    required this.key,
    required this.label,
    required this.icon,
    required this.primaryColorHex,
    required this.secondaryColorHex,
  });

  final String key;
  final String label;
  final IconData icon;
  final String primaryColorHex;
  final String secondaryColorHex;

  static const List<GoalCoverPreset> presets = [
    GoalCoverPreset(
      key: 'cover_travel',
      label: 'Viagem & Roteiro',
      icon: Icons.flight_takeoff_rounded,
      primaryColorHex: '#397BFA',
      secondaryColorHex: '#FCE8F0',
    ),
    GoalCoverPreset(
      key: 'cover_home',
      label: 'Lar & Conquista',
      icon: Icons.cottage_rounded,
      primaryColorHex: '#F078B5',
      secondaryColorHex: '#E7EEFF',
    ),
    GoalCoverPreset(
      key: 'cover_tech',
      label: 'Setup & Tecnologia',
      icon: Icons.devices_other_rounded,
      primaryColorHex: '#5C8DF6',
      secondaryColorHex: '#FCE8F0',
    ),
    GoalCoverPreset(
      key: 'cover_ring',
      label: 'Aliança & Celebração',
      icon: Icons.favorite_rounded,
      primaryColorHex: '#E57399',
      secondaryColorHex: '#FFF8FB',
    ),
    GoalCoverPreset(
      key: 'cover_reserve',
      label: 'Reserva & Segurança',
      icon: Icons.savings_rounded,
      primaryColorHex: '#4DB6AC',
      secondaryColorHex: '#E7EEFF',
    ),
    GoalCoverPreset(
      key: 'cover_study',
      label: 'Estudos & Carreira',
      icon: Icons.school_rounded,
      primaryColorHex: '#8E7CC3',
      secondaryColorHex: '#FCE8F0',
    ),
  ];

  static GoalCoverPreset fromKey(String? key) {
    for (final p in presets) {
      if (p.key == key) return p;
    }
    return presets.first;
  }
}

/// Modelo Completo de Meta do OUR SPACE (Etapa 3).
class DetailedGoalModel {
  const DetailedGoalModel({
    required this.id,
    required this.coupleId,
    required this.title,
    required this.description,
    required this.coverImageKey,
    required this.categoryName,
    required this.targetAmount,
    required this.initialSavedAmount,
    required this.currentAmount,
    required this.startDate,
    required this.endDate,
    required this.responsibleUid,
    required this.isSharedType,
    required this.colorHex,
    required this.isArchived,
    required this.contributions,
    required this.audit,
  });

  final String id;
  final String coupleId;
  final String title;
  final String description;
  final String coverImageKey;
  final String categoryName;
  final double targetAmount;
  final double initialSavedAmount;
  final double currentAmount;
  final DateTime startDate;
  final DateTime endDate;
  final String responsibleUid;
  final bool isSharedType; // true = compartilhada, false = individual
  final String colorHex;
  final bool isArchived;
  final List<GoalContributionModel> contributions;
  final AuditMetadata audit;

  Color get accentColor {
    final cleaned = colorHex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final val = int.tryParse('FF$cleaned', radix: 16);
      if (val != null) return Color(val);
    }
    return isSharedType ? AppColors.primaryPink : AppColors.primaryBlue;
  }

  GoalCoverPreset get coverPreset => GoalCoverPreset.fromKey(coverImageKey);

  /// Valor restante para atingir a meta.
  double get remainingAmount =>
      (targetAmount - currentAmount).clamp(0.0, double.infinity);

  /// Progresso exato em fração (pode superar 1.0 se o saldo ultrapassar o alvo).
  double get exactProgressRatio =>
      targetAmount <= 0 ? 0.0 : (currentAmount / targetAmount);

  /// Progresso limitado entre 0.0 e 1.0 para barras e anéis visuais.
  double get clampedProgress => exactProgressRatio.clamp(0.0, 1.0);

  /// Regra estrita da Seção 4:
  /// Nunca marca como concluída por aproximação! Só é concluída quando
  /// `currentAmount >= targetAmount`. Even 99.9% exibe 99%, nunca 100%.
  bool get isCompleted =>
      targetAmount > 0 && currentAmount >= targetAmount - 0.0001;

  int get displayPercentage {
    if (isCompleted) return 100;
    final raw = (clampedProgress * 100).floor();
    return raw.clamp(0, 99);
  }

  /// Verifica se o prazo final já venceu sem que a meta tenha sido concluída.
  bool isOverdue([DateTime? referenceNow]) {
    if (isCompleted) return false;
    final now = referenceNow ?? DateTime.now();
    final endOfDay =
        DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    return now.isAfter(endOfDay);
  }

  /// Estado visual oficial da meta (Seção 4).
  GoalVisualStatus visualStatus([DateTime? referenceNow]) {
    if (isCompleted) return GoalVisualStatus.completed;
    if (isOverdue(referenceNow)) return GoalVisualStatus.overdue;
    if (currentAmount <= 0.0001) return GoalVisualStatus.notStarted;
    if (exactProgressRatio >= 0.80) return GoalVisualStatus.nearTarget;
    return GoalVisualStatus.inProgress;
  }

  /// Dias restantes até o prazo final (negativo se vencido).
  int remainingDays([DateTime? referenceNow]) {
    final now = referenceNow ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(endDate.year, endDate.month, endDate.day);
    return targetDay.difference(today).inDays;
  }

  String get deadlineLabel {
    if (isCompleted) return 'Concluída!';
    final days = remainingDays();
    if (days < 0) {
      return 'Prazo vencido há ${days.abs()} dia(s) ($formattedEndDate)';
    }
    if (days == 0) {
      return 'Vence hoje ($formattedEndDate)';
    }
    return 'Faltam $days dias • $formattedEndDate';
  }

  String get formattedStartDate {
    final d = startDate.day.toString().padLeft(2, '0');
    final m = startDate.month.toString().padLeft(2, '0');
    final y = startDate.year;
    return '$d/$m/$y';
  }

  String get formattedEndDate {
    final d = endDate.day.toString().padLeft(2, '0');
    final m = endDate.month.toString().padLeft(2, '0');
    final y = endDate.year;
    return '$d/$m/$y';
  }

  /// Calcula a data estimada de conclusão quando há ritmo positivo de aportes.
  String? estimatedCompletionLabel([DateTime? referenceNow]) {
    if (isCompleted) return 'Objetivo já alcançado';
    if (currentAmount <= 0 || contributions.isEmpty) {
      return null;
    }
    final now = referenceNow ?? DateTime.now();
    final elapsedDays =
        now.difference(startDate).inDays.clamp(1, 36500);
    final dailyRate = currentAmount / elapsedDays;
    if (dailyRate <= 0) return null;
    final daysNeeded = (remainingAmount / dailyRate).ceil();
    if (daysNeeded > 3650) return null;
    final estimated = now.add(Duration(days: daysNeeded));
    final d = estimated.day.toString().padLeft(2, '0');
    final m = estimated.month.toString().padLeft(2, '0');
    final y = estimated.year;
    return '$d/$m/$y';
  }

  /// Calcula o total líquido contribuído por um integrante específico.
  double contributedByUid(String uid) {
    double sum = (responsibleUid == uid) ? initialSavedAmount : 0.0;
    for (final c in contributions) {
      if (c.authorUid == uid) {
        sum += c.signedAmount;
      }
    }
    return sum.clamp(0.0, double.infinity);
  }

  bool canUserRead(String userUid) {
    if (audit.visibility == VisibilityScope.shared ||
        audit.visibility == VisibilityScope.individualTransparent) {
      return true;
    }
    return audit.ownerUid == userUid;
  }

  bool canUserModify(String userUid) {
    if (audit.visibility == VisibilityScope.shared) {
      return true;
    }
    return audit.ownerUid == userUid;
  }

  DetailedGoalModel copyWith({
    String? title,
    String? description,
    String? coverImageKey,
    String? categoryName,
    double? targetAmount,
    double? initialSavedAmount,
    double? currentAmount,
    DateTime? startDate,
    DateTime? endDate,
    String? responsibleUid,
    bool? isSharedType,
    String? colorHex,
    bool? isArchived,
    List<GoalContributionModel>? contributions,
    AuditMetadata? audit,
  }) {
    return DetailedGoalModel(
      id: id,
      coupleId: coupleId,
      title: title ?? this.title,
      description: description ?? this.description,
      coverImageKey: coverImageKey ?? this.coverImageKey,
      categoryName: categoryName ?? this.categoryName,
      targetAmount: targetAmount ?? this.targetAmount,
      initialSavedAmount: initialSavedAmount ?? this.initialSavedAmount,
      currentAmount: currentAmount ?? this.currentAmount,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      responsibleUid: responsibleUid ?? this.responsibleUid,
      isSharedType: isSharedType ?? this.isSharedType,
      colorHex: colorHex ?? this.colorHex,
      isArchived: isArchived ?? this.isArchived,
      contributions: contributions ?? this.contributions,
      audit: audit ?? this.audit,
    );
  }

  String encodeSubtitleWithMetadata() {
    final meta = <String, dynamic>{
      'desc': description.trim(),
      'cov': coverImageKey,
      'cat': categoryName.trim(),
      'init': initialSavedAmount,
      'start': startDate.toIso8601String(),
      'end': endDate.toIso8601String(),
      'resp': responsibleUid,
      'shType': isSharedType,
      'col': colorHex,
      'arch': isArchived,
      'contribs': contributions.map((c) => c.toMap()).toList(),
    };
    return '${description.trim()}||OSG3:${jsonEncode(meta)}';
  }

  Map<String, dynamic> toFirestoreCreateMap() {
    final createdTs = Timestamp.fromDate(audit.createdAt);
    final updatedTs = Timestamp.fromDate(audit.updatedAt);
    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': audit.ownerUid,
      'title': title.trim(),
      'subtitle': encodeSubtitleWithMetadata(),
      'currentAmount': double.parse(currentAmount.toStringAsFixed(2)),
      'targetAmount': double.parse(targetAmount.toStringAsFixed(2)),
      'deadline': formattedEndDate,
      'visibility': audit.visibility.firestoreValue,
      'createdBy': audit.createdBy,
      'createdAt': createdTs,
      'updatedBy': audit.updatedBy,
      'updatedAt': updatedTs,
    };
  }

  Map<String, dynamic> toFirestoreUpdateMap() {
    return {
      'title': title.trim(),
      'subtitle': encodeSubtitleWithMetadata(),
      'currentAmount': double.parse(currentAmount.toStringAsFixed(2)),
      'targetAmount': double.parse(targetAmount.toStringAsFixed(2)),
      'deadline': formattedEndDate,
      'visibility': audit.visibility.firestoreValue,
      'updatedBy': audit.updatedBy,
      'updatedAt': Timestamp.fromDate(audit.updatedAt),
    };
  }

  factory DetailedGoalModel.fromFirestore(Map<String, dynamic> data) {
    final id = data['id'] as String? ?? '';
    final coupleId = data['coupleId'] as String? ?? '';
    final ownerUid = data['ownerUid'] as String? ?? '';
    final rawSubtitle = data['subtitle'] as String? ?? '';
    final currentAmount = (data['currentAmount'] as num?)?.toDouble() ?? 0.0;
    final targetAmount = (data['targetAmount'] as num?)?.toDouble() ?? 1000.0;
    final visibility = VisibilityScope.fromFirestore(
      data['visibility'] as String? ?? 'shared',
    );

    var description = rawSubtitle;
    var coverImageKey = 'cover_travel';
    var categoryName = 'Viagens';
    var initialSaved = 0.0;
    var startDate = _parseDate(data['createdAt']);
    var endDate = DateTime.now().add(const Duration(days: 180));
    var responsibleUid = ownerUid;
    var isSharedType = visibility == VisibilityScope.shared;
    var colorHex = isSharedType ? '#F078B5' : '#397BFA';
    var isArchived = false;
    var contributions = <GoalContributionModel>[];

    if (rawSubtitle.contains('||OSG3:')) {
      final parts = rawSubtitle.split('||OSG3:');
      description = parts.first.trim();
      try {
        final decoded = jsonDecode(parts.last) as Map<String, dynamic>;
        description = decoded['desc'] as String? ?? description;
        coverImageKey = decoded['cov'] as String? ?? coverImageKey;
        categoryName = decoded['cat'] as String? ?? categoryName;
        initialSaved = (decoded['init'] as num?)?.toDouble() ?? 0.0;
        if (decoded['start'] is String) {
          startDate = DateTime.tryParse(decoded['start'] as String) ?? startDate;
        }
        if (decoded['end'] is String) {
          endDate = DateTime.tryParse(decoded['end'] as String) ?? endDate;
        }
        responsibleUid = decoded['resp'] as String? ?? responsibleUid;
        isSharedType = decoded['shType'] as bool? ?? isSharedType;
        colorHex = decoded['col'] as String? ?? colorHex;
        isArchived = decoded['arch'] as bool? ?? false;
        if (decoded['contribs'] is List) {
          final rawList = decoded['contribs'] as List;
          contributions = rawList
              .whereType<Map<String, dynamic>>()
              .map(
                (m) => GoalContributionModel.fromMap(
                  m,
                  fallbackGoalId: id,
                  fallbackCoupleId: coupleId,
                  fallbackOwnerUid: ownerUid,
                ),
              )
              .toList()
            ..sort((a, b) => b.operationDate.compareTo(a.operationDate));
        }
      } catch (_) {
        // Fallback seguro
      }
    }

    return DetailedGoalModel(
      id: id,
      coupleId: coupleId,
      title: data['title'] as String? ?? 'Meta',
      description: description,
      coverImageKey: coverImageKey,
      categoryName: categoryName,
      targetAmount: targetAmount,
      initialSavedAmount: initialSaved,
      currentAmount: currentAmount,
      startDate: startDate,
      endDate: endDate,
      responsibleUid: responsibleUid,
      isSharedType: isSharedType,
      colorHex: colorHex,
      isArchived: isArchived,
      contributions: contributions,
      audit: AuditMetadata(
        ownerUid: ownerUid,
        createdBy: data['createdBy'] as String? ?? ownerUid,
        updatedBy: data['updatedBy'] as String? ?? ownerUid,
        createdAt: _parseDate(data['createdAt']),
        updatedAt: _parseDate(data['updatedAt']),
        visibility: visibility,
      ),
    );
  }

  static DateTime _parseDate(dynamic val) {
    if (val is Timestamp) return val.toDate();
    if (val is DateTime) return val;
    if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
    return DateTime.now();
  }
}
