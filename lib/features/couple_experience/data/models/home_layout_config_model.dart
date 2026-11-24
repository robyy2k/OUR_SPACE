import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Largura preferencial de um cartão na grade modular da Home.
enum HomeCardWidth {
  full('Inteira'),
  half('Meia');

  const HomeCardWidth(this.label);

  final String label;
}

/// Identificadores estáveis dos cartões modulares da Home do OUR SPACE.
enum HomeCardId {
  financeSummary('finance_summary'),
  planningDayOff('planning_day_off'),
  specialDates('special_dates'),
  partnerGuide('partner_guide'),
  sharedLists('shared_lists'),
  wishlist('wishlist'),
  memories('memories'),
  experiences('experiences'),
  goalsProgress('goals_progress'),
  upcomingEvents('upcoming_events'),
  recentActivities('recent_activities');

  const HomeCardId(this.id);

  final String id;

  static HomeCardId? fromId(String raw) {
    for (final value in HomeCardId.values) {
      if (value.id == raw) return value;
    }
    return null;
  }
}

/// Definição declarativa de um cartão da Home (inspirado no padrão modular).
class HomeCardDefinition {
  const HomeCardDefinition({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.width,
    required this.destinationLabel,
    required this.icon,
  });

  final HomeCardId id;
  final String title;
  final String subtitle;
  final HomeCardWidth width;
  final String destinationLabel;
  final IconData icon;
}

/// Catálogo oficial dos 7 cartões modulares da Home na Etapa 2.
abstract final class HomeCardRegistry {
  static const List<HomeCardDefinition> all = [
    HomeCardDefinition(
      id: HomeCardId.financeSummary,
      title: 'Resumo financeiro',
      subtitle: 'Saldo compartilhado e individuais do casal',
      width: HomeCardWidth.full,
      destinationLabel: 'Aba Finanças',
      icon: Icons.account_balance_wallet_rounded,
    ),
    HomeCardDefinition(
      id: HomeCardId.planningDayOff,
      title: 'Próxima folga e planejamento',
      subtitle: 'Folgas em comum, rotina e semana do casal',
      width: HomeCardWidth.full,
      destinationLabel: 'Aba Planejamento',
      icon: Icons.event_available_rounded,
    ),
    HomeCardDefinition(
      id: HomeCardId.specialDates,
      title: 'Datas especiais',
      subtitle: 'Contagem regressiva de marcos e aniversários',
      width: HomeCardWidth.half,
      destinationLabel: 'Marcos & Datas',
      icon: Icons.cake_rounded,
    ),
    HomeCardDefinition(
      id: HomeCardId.partnerGuide,
      title: 'Guia do Parceiro',
      subtitle: 'Tamanhos, gostos, café e observações',
      width: HomeCardWidth.half,
      destinationLabel: 'Guia do Parceiro',
      icon: Icons.favorite_border_rounded,
    ),
    HomeCardDefinition(
      id: HomeCardId.sharedLists,
      title: 'Listas Compartilhadas',
      subtitle: 'Compras, mercado, casa, viagens e tarefas',
      width: HomeCardWidth.half,
      destinationLabel: 'Listas do Casal',
      icon: Icons.checklist_rounded,
    ),
    HomeCardDefinition(
      id: HomeCardId.wishlist,
      title: 'Wishlist do Casal',
      subtitle: 'Desejos e presentes com reserva secreta',
      width: HomeCardWidth.half,
      destinationLabel: 'Wishlist',
      icon: Icons.card_giftcard_rounded,
    ),
    HomeCardDefinition(
      id: HomeCardId.memories,
      title: 'Memórias & Linha do Tempo',
      subtitle: 'Momentos marcantes, fotos locais e história do casal',
      width: HomeCardWidth.full,
      destinationLabel: 'Memórias',
      icon: Icons.auto_stories_rounded,
    ),
    HomeCardDefinition(
      id: HomeCardId.experiences,
      title: 'Experiências & Atividades',
      subtitle: 'Atividades, roleta de decisões e ideias de encontros',
      width: HomeCardWidth.full,
      destinationLabel: 'Experiências',
      icon: Icons.explore_rounded,
    ),
    HomeCardDefinition(
      id: HomeCardId.goalsProgress,
      title: 'Metas em andamento',
      subtitle: 'Progresso conjunto e acumulado do casal',
      width: HomeCardWidth.full,
      destinationLabel: 'Aba Metas',
      icon: Icons.flag_rounded,
    ),
    HomeCardDefinition(
      id: HomeCardId.upcomingEvents,
      title: 'Próximos compromissos',
      subtitle: 'Encontros e agenda compartilhada',
      width: HomeCardWidth.full,
      destinationLabel: 'Aba Planejamento',
      icon: Icons.calendar_month_rounded,
    ),
    HomeCardDefinition(
      id: HomeCardId.recentActivities,
      title: 'Atividades recentes',
      subtitle: 'Histórico auditável de alterações do casal',
      width: HomeCardWidth.full,
      destinationLabel: 'Detalhes de Auditoria',
      icon: Icons.history_rounded,
    ),
  ];

  static HomeCardDefinition byId(HomeCardId id) {
    return all.firstWhere((item) => item.id == id);
  }
}

/// Estado configurável de ordem, visibilidade e largura dos cartões da Home.
class HomeLayoutConfig {
  const HomeLayoutConfig({
    required this.orderedIds,
    required this.hiddenIds,
    this.widthOverrides = const <HomeCardId, HomeCardWidth>{},
    required this.updatedAt,
  });

  final List<HomeCardId> orderedIds;
  final Set<HomeCardId> hiddenIds;
  final Map<HomeCardId, HomeCardWidth> widthOverrides;
  final DateTime updatedAt;

  factory HomeLayoutConfig.defaults() {
    return HomeLayoutConfig(
      orderedIds: HomeCardRegistry.all.map((d) => d.id).toList(growable: false),
      hiddenIds: const <HomeCardId>{},
      widthOverrides: const <HomeCardId, HomeCardWidth>{},
      updatedAt: DateTime.now(),
    );
  }

  bool isVisible(HomeCardId id) => !hiddenIds.contains(id);

  HomeCardWidth widthFor(HomeCardId id) =>
      widthOverrides[id] ?? HomeCardRegistry.byId(id).width;

  List<HomeCardDefinition> get visibleDefinitions {
    return orderedIds
        .where(isVisible)
        .map(HomeCardRegistry.byId)
        .toList(growable: false);
  }

  List<HomeCardDefinition> get allOrderedDefinitions {
    return orderedIds.map(HomeCardRegistry.byId).toList(growable: false);
  }

  HomeLayoutConfig toggleVisibility(HomeCardId id) {
    final nextHidden = Set<HomeCardId>.from(hiddenIds);
    if (nextHidden.contains(id)) {
      nextHidden.remove(id);
    } else {
      nextHidden.add(id);
    }
    return HomeLayoutConfig(
      orderedIds: orderedIds,
      hiddenIds: nextHidden,
      widthOverrides: widthOverrides,
      updatedAt: DateTime.now(),
    );
  }

  HomeLayoutConfig toggleWidth(HomeCardId id) {
    final current = widthFor(id);
    final nextWidth = current == HomeCardWidth.full
        ? HomeCardWidth.half
        : HomeCardWidth.full;
    final nextOverrides = Map<HomeCardId, HomeCardWidth>.from(widthOverrides)
      ..[id] = nextWidth;
    return HomeLayoutConfig(
      orderedIds: orderedIds,
      hiddenIds: hiddenIds,
      widthOverrides: nextOverrides,
      updatedAt: DateTime.now(),
    );
  }

  HomeLayoutConfig moveUp(HomeCardId id) {
    final idx = orderedIds.indexOf(id);
    if (idx <= 0) return this;
    final next = List<HomeCardId>.from(orderedIds);
    final item = next.removeAt(idx);
    next.insert(idx - 1, item);
    return HomeLayoutConfig(
      orderedIds: next,
      hiddenIds: hiddenIds,
      widthOverrides: widthOverrides,
      updatedAt: DateTime.now(),
    );
  }

  HomeLayoutConfig moveDown(HomeCardId id) {
    final idx = orderedIds.indexOf(id);
    if (idx < 0 || idx >= orderedIds.length - 1) return this;
    final next = List<HomeCardId>.from(orderedIds);
    final item = next.removeAt(idx);
    next.insert(idx + 1, item);
    return HomeLayoutConfig(
      orderedIds: next,
      hiddenIds: hiddenIds,
      widthOverrides: widthOverrides,
      updatedAt: DateTime.now(),
    );
  }

  HomeLayoutConfig reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= orderedIds.length) return this;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target < 0 || target >= orderedIds.length) return this;
    final next = List<HomeCardId>.from(orderedIds);
    final item = next.removeAt(oldIndex);
    next.insert(target, item);
    return HomeLayoutConfig(
      orderedIds: next,
      hiddenIds: hiddenIds,
      widthOverrides: widthOverrides,
      updatedAt: DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'cardOrder': orderedIds.map((e) => e.id).toList(growable: false),
      'hiddenCardIds': hiddenIds.map((e) => e.id).toList(growable: false),
      'widthOverrides': {
        for (final entry in widthOverrides.entries)
          entry.key.id: entry.value.name,
      },
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory HomeLayoutConfig.fromFirestore(Map<String, dynamic>? data) {
    if (data == null) return HomeLayoutConfig.defaults();
    final rawOrder = List<String>.from(data['cardOrder'] as List? ?? const []);
    final rawHidden =
        List<String>.from(data['hiddenCardIds'] as List? ?? const []);

    final parsedOrder = <HomeCardId>[];
    for (final raw in rawOrder) {
      final id = HomeCardId.fromId(raw);
      if (id != null && !parsedOrder.contains(id)) {
        parsedOrder.add(id);
      }
    }
    for (final def in HomeCardRegistry.all) {
      if (!parsedOrder.contains(def.id)) {
        parsedOrder.add(def.id);
      }
    }

    final parsedHidden = <HomeCardId>{};
    for (final raw in rawHidden) {
      final id = HomeCardId.fromId(raw);
      if (id != null) parsedHidden.add(id);
    }

    final parsedWidths = <HomeCardId, HomeCardWidth>{};
    final rawWidths = data['widthOverrides'];
    if (rawWidths is Map) {
      rawWidths.forEach((k, v) {
        if (k is String && v is String) {
          final id = HomeCardId.fromId(k);
          if (id != null) {
            parsedWidths[id] =
                v == 'half' ? HomeCardWidth.half : HomeCardWidth.full;
          }
        }
      });
    }

    final rawUpdated = data['updatedAt'];
    final updatedAt = rawUpdated is Timestamp
        ? rawUpdated.toDate()
        : (rawUpdated is String ? DateTime.tryParse(rawUpdated) : null) ??
            DateTime.now();

    return HomeLayoutConfig(
      orderedIds: parsedOrder,
      hiddenIds: parsedHidden,
      widthOverrides: parsedWidths,
      updatedAt: updatedAt,
    );
  }
}
