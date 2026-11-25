import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';
import 'special_date_model.dart';

/// Categorias oficiais de Experiências e Atividades do Casal (Etapa 5).
enum CoupleActivityCategory {
  romanticDates('encontros_romanticos', 'Encontros românticos'),
  gastronomy('gastronomia', 'Gastronomia'),
  outings('passeios', 'Passeios'),
  trips('viagens', 'Viagens'),
  moviesAndSeries('filmes_e_series', 'Filmes e séries'),
  games('jogos', 'Jogos'),
  homeActivities('atividades_em_casa', 'Atividades em casa'),
  adventure('aventura', 'Aventura'),
  others('outros', 'Outros');

  const CoupleActivityCategory(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  static CoupleActivityCategory fromString(String? raw) {
    return CoupleActivityCategory.values.firstWhere(
      (c) => c.firestoreValue == raw,
      orElse: () => CoupleActivityCategory.others,
    );
  }
}

/// Status do ciclo de vida de uma atividade do casal.
enum CoupleActivityStatus {
  idea('ideia', 'Ideia'),
  planned('planejada', 'Planejada'),
  inProgress('em_andamento', 'Em andamento'),
  completed('concluida', 'Concluída');

  const CoupleActivityStatus(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  static CoupleActivityStatus fromString(String? raw) {
    return CoupleActivityStatus.values.firstWhere(
      (s) => s.firestoreValue == raw,
      orElse: () => CoupleActivityStatus.idea,
    );
  }
}

/// Prioridade da atividade.
enum CoupleActivityPriority {
  low('low', 'Baixa'),
  medium('medium', 'Média'),
  high('high', 'Alta');

  const CoupleActivityPriority(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  static CoupleActivityPriority fromString(String? raw) {
    return CoupleActivityPriority.values.firstWhere(
      (p) => p.firestoreValue == raw,
      orElse: () => CoupleActivityPriority.medium,
    );
  }
}

/// Modelo de Atividade do Casal (`/couples/{coupleId}/couple_activities/{id}`).
class CoupleActivityModel {
  const CoupleActivityModel({
    required this.id,
    required this.title,
    this.description = '',
    this.category = CoupleActivityCategory.romanticDates,
    this.imageUrl = '',
    this.estimatedDurationMinutes = 90,
    this.estimatedCost,
    this.location = '',
    this.plannedDateIso,
    this.linkedCalendarEventId,
    this.priority = CoupleActivityPriority.medium,
    this.status = CoupleActivityStatus.idea,
    required this.suggestedByUid,
    required this.suggestedByName,
    this.completedAt,
    required this.audit,
  });

  final String id;
  final String title;
  final String description;
  final CoupleActivityCategory category;
  final String imageUrl;
  final int estimatedDurationMinutes;
  final double? estimatedCost;
  final String location;
  final String? plannedDateIso; // YYYY-MM-DD (data civil)
  final String? linkedCalendarEventId;
  final CoupleActivityPriority priority;
  final CoupleActivityStatus status;
  final String suggestedByUid;
  final String suggestedByName;
  final DateTime? completedAt;
  final AuditMetadata audit;

  DateTime? get plannedCivilDate => CivilDateUtils.parseIso(plannedDateIso);
  bool get isCompleted => status == CoupleActivityStatus.completed;

  String get durationLabel {
    if (estimatedDurationMinutes < 60) return '${estimatedDurationMinutes}min';
    final h = estimatedDurationMinutes ~/ 60;
    final m = estimatedDurationMinutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}min';
  }

  CoupleActivityModel copyWith({
    String? title,
    String? description,
    CoupleActivityCategory? category,
    String? imageUrl,
    int? estimatedDurationMinutes,
    double? estimatedCost,
    bool clearEstimatedCost = false,
    String? location,
    String? plannedDateIso,
    bool clearPlannedDate = false,
    String? linkedCalendarEventId,
    bool clearLinkedCalendarEvent = false,
    CoupleActivityPriority? priority,
    CoupleActivityStatus? status,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    AuditMetadata? audit,
  }) {
    return CoupleActivityModel(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      imageUrl: imageUrl ?? this.imageUrl,
      estimatedDurationMinutes:
          estimatedDurationMinutes ?? this.estimatedDurationMinutes,
      estimatedCost:
          clearEstimatedCost ? null : (estimatedCost ?? this.estimatedCost),
      location: location ?? this.location,
      plannedDateIso:
          clearPlannedDate ? null : (plannedDateIso ?? this.plannedDateIso),
      linkedCalendarEventId: clearLinkedCalendarEvent
          ? null
          : (linkedCalendarEventId ?? this.linkedCalendarEventId),
      priority: priority ?? this.priority,
      status: status ?? this.status,
      suggestedByUid: suggestedByUid,
      suggestedByName: suggestedByName,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      audit: audit ?? this.audit,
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
      'imageUrl': imageUrl.trim(),
      'estimatedDurationMinutes': estimatedDurationMinutes,
      'estimatedCost': estimatedCost,
      'location': location.trim(),
      'plannedDateIso': plannedDateIso,
      'linkedCalendarEventId': linkedCalendarEventId,
      'priority': priority.firestoreValue,
      'status': status.firestoreValue,
      'suggestedByUid': suggestedByUid,
      'suggestedByName': suggestedByName.trim(),
      'completedAt':
          completedAt != null ? Timestamp.fromDate(completedAt!) : null,
      'visibility': audit.visibility.firestoreValue,
      'ownerUid': audit.ownerUid,
      'createdBy': audit.createdBy,
      'updatedBy': audit.updatedBy,
      'createdAt': Timestamp.fromDate(audit.createdAt),
      'updatedAt': Timestamp.fromDate(audit.updatedAt),
    };
  }

  factory CoupleActivityModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    final createdAt = _parseTs(data['createdAt']);
    final updatedAt = _parseTs(data['updatedAt']);
    final ownerUid = data['ownerUid'] as String? ?? '';
    final createdBy = data['createdBy'] as String? ?? ownerUid;
    final updatedBy = data['updatedBy'] as String? ?? createdBy;
    final rawCost = data['estimatedCost'];

    return CoupleActivityModel(
      id: data['id'] as String? ?? docId,
      title: data['title'] as String? ?? 'Atividade',
      description: data['description'] as String? ?? '',
      category: CoupleActivityCategory.fromString(data['category'] as String?),
      imageUrl: data['imageUrl'] as String? ?? '',
      estimatedDurationMinutes:
          (data['estimatedDurationMinutes'] as num?)?.toInt() ?? 90,
      estimatedCost: rawCost is num ? rawCost.toDouble() : null,
      location: data['location'] as String? ?? '',
      plannedDateIso: data['plannedDateIso'] as String?,
      linkedCalendarEventId: data['linkedCalendarEventId'] as String?,
      priority: CoupleActivityPriority.fromString(data['priority'] as String?),
      status: CoupleActivityStatus.fromString(data['status'] as String?),
      suggestedByUid: data['suggestedByUid'] as String? ?? createdBy,
      suggestedByName: data['suggestedByName'] as String? ?? 'Integrante',
      completedAt: data['completedAt'] != null
          ? _parseTs(data['completedAt'])
          : null,
      audit: AuditMetadata(
        ownerUid: ownerUid,
        createdBy: createdBy,
        updatedBy: updatedBy,
        createdAt: createdAt,
        updatedAt: updatedAt,
        visibility: VisibilityScope.fromFirestoreValue(
          data['visibility'] as String?,
        ),
      ),
    );
  }

  static DateTime _parseTs(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}

// =============================================================================
// BIBLIOTECA DE SUGESTÕES DE ENCONTROS (IDEIAS GENÉRICAS, SEM LOCAIS/PREÇOS INVENTADOS)
// =============================================================================

enum DateSuggestionEnvironment {
  home('Em casa'),
  outdoor('Externo'),
  any('Qualquer');

  const DateSuggestionEnvironment(this.label);
  final String label;
}

enum DateSuggestionCostTier {
  free('Gratuito'),
  low('Baixo'),
  medium('Moderado'),
  high('Especial');

  const DateSuggestionCostTier(this.label);
  final String label;
}

enum DateSuggestionPlanningLevel {
  spontaneous('Espontâneo'),
  light('Planejamento leve'),
  planned('Planejado');

  const DateSuggestionPlanningLevel(this.label);
  final String label;
}

class DateSuggestionIdeaModel {
  const DateSuggestionIdeaModel({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.estimatedDurationMinutes,
    required this.costTier,
    required this.environment,
    required this.planningLevel,
  });

  final String id;
  final String name;
  final String description;
  final CoupleActivityCategory category;
  final int estimatedDurationMinutes;
  final DateSuggestionCostTier costTier;
  final DateSuggestionEnvironment environment;
  final DateSuggestionPlanningLevel planningLevel;

  String get durationLabel {
    if (estimatedDurationMinutes < 60) return '${estimatedDurationMinutes}min';
    final h = estimatedDurationMinutes ~/ 60;
    final m = estimatedDurationMinutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}min';
  }
}

/// Biblioteca local de ideias genéricas de encontros do OUR SPACE.
abstract final class DateSuggestionsCatalog {
  static const List<DateSuggestionIdeaModel> all = [
    DateSuggestionIdeaModel(
      id: 'idea_cinema_em_casa',
      name: 'Sessão de cinema temática em casa',
      description:
          'Ideia genérica: escolham dois filmes de um tema em comum, preparem pipoca e montem um cantinho confortável.',
      category: CoupleActivityCategory.moviesAndSeries,
      estimatedDurationMinutes: 150,
      costTier: DateSuggestionCostTier.free,
      environment: DateSuggestionEnvironment.home,
      planningLevel: DateSuggestionPlanningLevel.spontaneous,
    ),
    DateSuggestionIdeaModel(
      id: 'idea_jantar_a_quatro_maos',
      name: 'Noite de receita nova a quatro mãos',
      description:
          'Ideia genérica: escolham uma receita que nunca fizeram e cozinhem juntos ouvindo uma playlist do casal.',
      category: CoupleActivityCategory.gastronomy,
      estimatedDurationMinutes: 120,
      costTier: DateSuggestionCostTier.low,
      environment: DateSuggestionEnvironment.home,
      planningLevel: DateSuggestionPlanningLevel.light,
    ),
    DateSuggestionIdeaModel(
      id: 'idea_piquenique_parque',
      name: 'Piquenique ao ar livre',
      description:
          'Ideia genérica: levem lanches simples, uma toalha e aproveitem o fim de tarde em um parque ou praça.',
      category: CoupleActivityCategory.outings,
      estimatedDurationMinutes: 120,
      costTier: DateSuggestionCostTier.low,
      environment: DateSuggestionEnvironment.outdoor,
      planningLevel: DateSuggestionPlanningLevel.light,
    ),
    DateSuggestionIdeaModel(
      id: 'idea_noite_jogos',
      name: 'Torneio de jogos de tabuleiro ou cartas',
      description:
          'Ideia genérica: separem jogos de tabuleiro, cartas ou videogame cooperativo com um prêmio simbólico.',
      category: CoupleActivityCategory.games,
      estimatedDurationMinutes: 120,
      costTier: DateSuggestionCostTier.free,
      environment: DateSuggestionEnvironment.home,
      planningLevel: DateSuggestionPlanningLevel.spontaneous,
    ),
    DateSuggestionIdeaModel(
      id: 'idea_caminhada_por_do_sol',
      name: 'Caminhada para ver o pôr do sol',
      description:
          'Ideia genérica: saiam sem pressa no fim da tarde para conversar e assistir ao pôr do sol em um ponto aberto.',
      category: CoupleActivityCategory.romanticDates,
      estimatedDurationMinutes: 75,
      costTier: DateSuggestionCostTier.free,
      environment: DateSuggestionEnvironment.outdoor,
      planningLevel: DateSuggestionPlanningLevel.spontaneous,
    ),
    DateSuggestionIdeaModel(
      id: 'idea_cafe_da_manha_especial',
      name: 'Café da manhã especial sem pressa',
      description:
          'Ideia genérica: reservem uma manhã de folga para montar uma mesa caprichada ou conhecer uma cafeteria.',
      category: CoupleActivityCategory.gastronomy,
      estimatedDurationMinutes: 90,
      costTier: DateSuggestionCostTier.low,
      environment: DateSuggestionEnvironment.any,
      planningLevel: DateSuggestionPlanningLevel.light,
    ),
    DateSuggestionIdeaModel(
      id: 'idea_trilha_natureza',
      name: 'Trilha leve em contato com a natureza',
      description:
          'Ideia genérica: escolham uma trilha segura próxima da cidade para desconectar e tirar fotos juntos.',
      category: CoupleActivityCategory.adventure,
      estimatedDurationMinutes: 180,
      costTier: DateSuggestionCostTier.low,
      environment: DateSuggestionEnvironment.outdoor,
      planningLevel: DateSuggestionPlanningLevel.planned,
    ),
    DateSuggestionIdeaModel(
      id: 'idea_bate_volta',
      name: 'Bate-volta para cidade vizinha',
      description:
          'Ideia genérica: planejem um passeio de um dia para explorar um destino próximo no próximo dia de folga em comum.',
      category: CoupleActivityCategory.trips,
      estimatedDurationMinutes: 360,
      costTier: DateSuggestionCostTier.medium,
      environment: DateSuggestionEnvironment.outdoor,
      planningLevel: DateSuggestionPlanningLevel.planned,
    ),
    DateSuggestionIdeaModel(
      id: 'idea_spa_em_casa',
      name: 'Noite relaxante de autocuidado em casa',
      description:
          'Ideia genérica: música calma, luz baixa, chá ou bebida favorita e uma pausa sem telas para recarregar.',
      category: CoupleActivityCategory.homeActivities,
      estimatedDurationMinutes: 90,
      costTier: DateSuggestionCostTier.free,
      environment: DateSuggestionEnvironment.home,
      planningLevel: DateSuggestionPlanningLevel.spontaneous,
    ),
    DateSuggestionIdeaModel(
      id: 'idea_jantar_romantico',
      name: 'Jantar romântico comemorativo',
      description:
          'Ideia genérica: reservem uma noite especial para celebrar uma conquista ou data importante do casal.',
      category: CoupleActivityCategory.romanticDates,
      estimatedDurationMinutes: 120,
      costTier: DateSuggestionCostTier.high,
      environment: DateSuggestionEnvironment.any,
      planningLevel: DateSuggestionPlanningLevel.planned,
    ),
  ];

  static DateSuggestionIdeaModel? findById(String id) {
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }
}

// =============================================================================
// ROLETA DE DECISÕES (100% LOCAL, SEM CHAMADAS À IA)
// =============================================================================

class RouletteOption {
  const RouletteOption({
    required this.id,
    required this.label,
    this.activity,
    this.isCustom = false,
  });

  final String id;
  final String label;
  final CoupleActivityModel? activity;
  final bool isCustom;
}

abstract final class DecisionRouletteEngine {
  static List<RouletteOption> buildPool({
    required List<CoupleActivityModel> activities,
    CoupleActivityCategory? categoryFilter,
    double? maxBudget,
    bool includeCompleted = false,
    List<String> customOptions = const [],
  }) {
    final pool = <RouletteOption>[];

    for (final act in activities) {
      if (!includeCompleted && act.isCompleted) continue;
      if (categoryFilter != null && act.category != categoryFilter) continue;
      if (maxBudget != null &&
          act.estimatedCost != null &&
          act.estimatedCost! > maxBudget) {
        continue;
      }
      pool.add(
        RouletteOption(
          id: 'act_${act.id}',
          label: act.title,
          activity: act,
        ),
      );
    }

    for (int i = 0; i < customOptions.length; i++) {
      final trimmed = customOptions[i].trim();
      if (trimmed.isNotEmpty) {
        pool.add(
          RouletteOption(
            id: 'custom_$i',
            label: trimmed,
            isCustom: true,
          ),
        );
      }
    }

    return List.unmodifiable(pool);
  }

  /// Sorteio 100% local (sem chamadas à IA).
  static RouletteOption? spin({
    required List<RouletteOption> pool,
    math.Random? random,
  }) {
    if (pool.isEmpty) return null;
    final rng = random ?? math.Random();
    return pool[rng.nextInt(pool.length)];
  }
}
