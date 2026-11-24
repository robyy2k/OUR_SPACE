import '../../../couple_experience/data/models/special_date_model.dart';
import '../models/our_ai_message_model.dart';
import 'our_ai_workspace_bridge.dart';

/// Sugestão contextual proativa (não invasiva e sempre identificada como sugestão).
class OurAiProactiveSuggestion {
  const OurAiProactiveSuggestion({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.promptToAsk,
    required this.categoryLabel,
    this.isSuggestion = true,
  });

  final String id;
  final String title;
  final String subtitle;
  final String promptToAsk;
  final String categoryLabel;
  final bool isSuggestion;
}

/// Gera sugestões inteligentes e não invasivas com base EXCLUSIVA em dados reais
/// autorizados do aplicativo (Etapa 7).
///
/// Garantias:
/// - Nunca cria eventos ou mensagens automaticamente.
/// - Nunca vaza dados privados no contexto compartilhado.
/// - Pode ser desativada pelo usuário (`enabled == false`).
class OurAiProactiveSuggestionsService {
  const OurAiProactiveSuggestionsService();

  List<OurAiProactiveSuggestion> buildSuggestions({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required bool enabled,
    int maxItems = 4,
  }) {
    if (!enabled) return const [];

    final isShared = threadKind == OurAiThreadKind.shared;
    final items = <OurAiProactiveSuggestion>[];

    // 1. Data especial próxima (próximos 14 dias)
    final dates = bridge.specialDatesFn != null
        ? bridge.specialDatesFn!(forSharedContext: isShared)
        : const <SpecialDateModel>[];
    for (final d in dates) {
      final days = d.daysUntilNext(now: bridge.now);
      if (days >= 0 && days <= 14) {
        items.add(
          OurAiProactiveSuggestion(
            id: 'sug_date_${d.id}',
            title: 'Sugestão: ${d.title} em $days dia(s)',
            subtitle: 'Quer ideias de atividades para celebrar essa data?',
            promptToAsk:
                'Quais são nossas próximas datas especiais e ideias para comemorar ${d.title}?',
            categoryLabel: 'Data Especial',
          ),
        );
        break;
      }
    }

    // 2. Próxima folga em comum -> sugerir atividade compatível
    final avail = bridge.availabilityForMonth(
      DateTime(bridge.now.year, bridge.now.month, 1),
    );
    if (avail.nextCommonDayOff != null) {
      final d = avail.nextCommonDayOff!;
      final nextDayOff =
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      items.add(
        OurAiProactiveSuggestion(
          id: 'sug_dayoff_$nextDayOff',
          title: 'Sugestão para a folga ($nextDayOff)',
          subtitle: 'Vocês têm folga em comum. Quer planejar um encontro?',
          promptToAsk:
              'Planeje um encontro para nosso próximo dia de folga com orçamento de R\$ 100.',
          categoryLabel: 'Folga em Comum',
        ),
      );
    }

    // 3. Meta pendente próxima ou em andamento
    final pendingGoals = bridge.visibleGoals
        .where((g) => !g.isArchived && g.targetAmount > 0 && g.currentAmount < g.targetAmount)
        .toList();
    if (pendingGoals.isNotEmpty) {
      final top = pendingGoals.first;
      final pct = ((top.currentAmount / top.targetAmount) * 100).clamp(0, 100).round();
      items.add(
        OurAiProactiveSuggestion(
          id: 'sug_goal_${top.id}',
          title: 'Sugestão: acompanhar meta "${top.title}"',
          subtitle: 'Progresso atual: $pct%.',
          promptToAsk: 'Quais metas ainda estão pendentes?',
          categoryLabel: 'Metas',
        ),
      );
    }

    // 4. Lista compartilhada com itens pendentes
    for (final list in bridge.coupleSharedLists) {
      final pendingCount = list.items.where((i) => !i.isCompleted).length;
      if (pendingCount > 0) {
        items.add(
          OurAiProactiveSuggestion(
            id: 'sug_list_${list.id}',
            title: 'Sugestão: organizar "${list.title}"',
            subtitle: 'Há $pendingCount item(ns) pendente(s) nesta lista.',
            promptToAsk: 'O que ainda falta na lista de compras?',
            categoryLabel: 'Listas',
          ),
        );
        break;
      }
    }

    return List.unmodifiable(items.take(maxItems));
  }
}
