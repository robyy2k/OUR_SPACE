import '../../../../core/models/visibility_scope.dart';
import '../../../couple_experience/data/models/couple_activity_model.dart';
import '../../../couple_experience/data/models/couple_memory_model.dart';
import '../../../couple_experience/data/models/shared_list_model.dart';
import '../../../couple_experience/data/models/special_date_model.dart';
import '../../../couple_experience/data/models/wishlist_model.dart';
import '../../../planning/data/services/schedule_comparison_service.dart';
import '../models/our_ai_message_model.dart';
import 'our_ai_personality_service.dart';
import 'our_ai_workspace_bridge.dart';

/// Domínios de dados do aplicativo que podem ser recuperados sob demanda.
enum OurAiContextDomain {
  finance,
  goals,
  planning,
  workShifts,
  specialDates,
  daysTogether,
  partnerGuide,
  sharedLists,
  wishlist,
  memories,
  timeline,
  activities,
  coupleChat,
}

/// Registro mínimo de auditoria sem conteúdo sensível.
class OurAiContextAuditEntry {
  const OurAiContextAuditEntry({
    required this.timestamp,
    required this.actorUid,
    required this.threadKind,
    required this.domainsAccessed,
    required this.redactedPrivateCount,
  });

  final DateTime timestamp;
  final String actorUid;
  final OurAiThreadKind threadKind;
  final Set<OurAiContextDomain> domainsAccessed;
  final int redactedPrivateCount;
}

/// Snapshot de contexto unificado, autorizado e sanitizado sob demanda.
class OurAiUnifiedContextSnapshot {
  const OurAiUnifiedContextSnapshot({
    required this.threadKind,
    required this.domainsLoaded,
    required this.factsByDomain,
    required this.auditEntry,
  });

  final OurAiThreadKind threadKind;
  final Set<OurAiContextDomain> domainsLoaded;
  final Map<OurAiContextDomain, Map<String, dynamic>> factsByDomain;
  final OurAiContextAuditEntry auditEntry;
}

/// Camada de contexto unificado sob demanda do OUR AI (Etapa 7).
///
/// Regras obrigatórias de segurança:
/// - As permissões são aplicadas ANTES de qualquer dado chegar à IA ou ao gateway.
/// - No chat compartilhado (`OurAiThreadKind.shared`), NUNCA expõe:
///   memórias privadas, notas privadas do Guia do Parceiro, reservas secretas
///   (identidade de quem reservou), finanças individuais privadas (`privateScope`)
///   ou metas/eventos privados.
/// - Recupera apenas os domínios relevantes para a pergunta (sob demanda).
class OurAiUnifiedContextService {
  const OurAiUnifiedContextService();

  /// Identifica quais módulos precisam ser consultados para a mensagem atual.
  Set<OurAiContextDomain> detectRequestedDomains(String message) {
    final q = message.toLowerCase();
    final domains = <OurAiContextDomain>{};

    if (RegExp(r'dinheiro|saldo|gast|or[çc]amento|dispon[ií]vel|finan|r\$|budget|money')
        .hasMatch(q)) {
      domains.add(OurAiContextDomain.finance);
    }
    if (RegExp(r'meta|objetivo|sonho|pendente|progresso|goal').hasMatch(q)) {
      domains.add(OurAiContextDomain.goals);
    }
    if (RegExp(r'agenda|evento|compromisso|planej|encontro|date|viagem')
        .hasMatch(q)) {
      domains.add(OurAiContextDomain.planning);
    }
    if (RegExp(r'folga|escala|turno|trabalh|livre|disponibilidade|day off')
        .hasMatch(q)) {
      domains.add(OurAiContextDomain.workShifts);
      domains.add(OurAiContextDomain.planning);
    }
    if (RegExp(r'datas?\s+especia(?:l|is)|anivers[áa]rio|marco|comemora').hasMatch(q)) {
      domains.add(OurAiContextDomain.specialDates);
    }
    if (RegExp(r'dias juntos|quanto tempo|namoro|casamento|juntos').hasMatch(q)) {
      domains.add(OurAiContextDomain.daysTogether);
    }
    if (RegExp(r'guia|gosta|alergia|tamanho|prefer[êe]ncia do parceiro')
        .hasMatch(q)) {
      domains.add(OurAiContextDomain.partnerGuide);
    }
    if (RegExp(r'lista|compra|mercado|falta comprar|item').hasMatch(q)) {
      domains.add(OurAiContextDomain.sharedLists);
    }
    if (RegExp(r'wishlist|desejo|presente|reserv').hasMatch(q)) {
      domains.add(OurAiContextDomain.wishlist);
    }
    if (RegExp(r'mem[óo]ria|lembran[çc]a|recorda').hasMatch(q)) {
      domains.add(OurAiContextDomain.memories);
    }
    if (RegExp(r'linha do tempo|hist[óo]ria do casal|timeline').hasMatch(q)) {
      domains.add(OurAiContextDomain.timeline);
    }
    if (RegExp(r'atividade|experi[êe]ncia|passeio|encontro|sugest|roleta|fazer')
        .hasMatch(q)) {
      domains.add(OurAiContextDomain.activities);
    }
    if (RegExp(r'chat do casal|conversa|mensagem|falamos').hasMatch(q)) {
      domains.add(OurAiContextDomain.coupleChat);
    }

    return domains;
  }

  /// Coleta sob demanda apenas os domínios solicitados, aplicando filtros estritos
  /// de permissão e sanitização antes de retornar.
  OurAiUnifiedContextSnapshot collectOnDemand({
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required Set<OurAiContextDomain> requestedDomains,
  }) {
    final isShared = threadKind == OurAiThreadKind.shared;
    final facts = <OurAiContextDomain, Map<String, dynamic>>{};
    int redactedPrivate = 0;

    bool canReadScope(VisibilityScope scope, String ownerUid) {
      if (isShared) {
        final allowed = scope == VisibilityScope.shared ||
            scope == VisibilityScope.individualTransparent;
        if (!allowed) redactedPrivate++;
        return allowed;
      }
      final allowed =
          scope != VisibilityScope.privateScope || ownerUid == bridge.viewerUid;
      if (!allowed) redactedPrivate++;
      return allowed;
    }

    if (requestedDomains.contains(OurAiContextDomain.finance)) {
      final allowedTxs = bridge.visibleTransactions
          .where((t) => canReadScope(t.audit.visibility, t.audit.ownerUid))
          .toList();
      double income = 0;
      double expense = 0;
      for (final tx in allowedTxs) {
        if (tx.monthKey == bridge.selectedFinanceMonthKey) {
          if (tx.isIncome) {
            income += tx.amount;
          } else {
            expense += tx.amount;
          }
        }
      }
      final budget = bridge.budgetForMonth(bridge.selectedFinanceMonthKey);
      facts[OurAiContextDomain.finance] = {
        'monthKey': bridge.selectedFinanceMonthKey,
        'monthlyIncome': income,
        'monthlyExpense': expense,
        'monthlyBalance': income - expense,
        'budgetTotal': budget?.overallMonthlyLimit,
        'scope': isShared ? 'shared_only' : 'viewer_plus_shared',
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.goals)) {
      final goals = bridge.visibleGoals
          .where((g) => !g.isArchived && canReadScope(g.audit.visibility, g.audit.ownerUid))
          .toList();
      final pending = goals
          .where((g) => g.targetAmount <= 0 || g.currentAmount < g.targetAmount)
          .toList();
      facts[OurAiContextDomain.goals] = {
        'totalCount': goals.length,
        'pendingCount': pending.length,
        'pendingTitles': pending.take(6).map((g) => g.title).toList(),
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.planning) ||
        requestedDomains.contains(OurAiContextDomain.workShifts)) {
      final report = bridge.availabilityForMonth(
        DateTime(bridge.now.year, bridge.now.month, 1),
      );
      final commonDays = report.monthDaysComparison
          .where((d) => d.comparisonType == DayWorkComparisonType.bothDayOff)
          .take(5)
          .map((d) => d.dateKey)
          .toList();
      facts[OurAiContextDomain.workShifts] = {
        'commonDaysOffCount': report.totalSharedDaysOffInMonth,
        'nextCommonDaysOff': commonDays,
      };
      final events = bridge.visibleEvents
          .where((e) => !e.isCancelled && canReadScope(e.scope, e.ownerUid))
          .toList();
      facts[OurAiContextDomain.planning] = {
        'upcomingEventsCount': events.length,
        'nextEventTitle': events.isNotEmpty ? events.first.title : null,
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.specialDates)) {
      final dates = bridge.specialDatesFn != null
          ? bridge.specialDatesFn!(forSharedContext: isShared)
          : const <SpecialDateModel>[];
      facts[OurAiContextDomain.specialDates] = {
        'count': dates.length,
        'upcoming': dates
            .take(5)
            .map(
              (d) => {
                'title': d.title,
                'dateIso': d.dateIso,
                'category': d.category.label,
                'daysUntil': d.daysUntilNext(now: bridge.now),
              },
            )
            .toList(),
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.daysTogether)) {
      final summary = bridge.daysTogetherSummaryFn?.call();
      facts[OurAiContextDomain.daysTogether] = {
        'configured': summary != null,
        'daysTogether': summary?.daysTogether,
        'startDateIso': summary != null
            ? CivilDateUtils.formatIso(summary.startDate)
            : null,
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.partnerGuide)) {
      // NUNCA carrega notas privadas do Guia do Parceiro. Apenas campos compartilhados.
      final sharedGuide = bridge.partnerSharedGuideFn?.call();
      facts[OurAiContextDomain.partnerGuide] = {
        'available': sharedGuide != null && sharedGuide.isSharedWithPartner,
        'favoriteFood': sharedGuide?.favoriteFood ?? '',
        'preferences': sharedGuide?.preferences ?? '',
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.sharedLists)) {
      final lists = bridge.coupleSharedLists;
      final pendingSummary = <Map<String, dynamic>>[];
      for (final SharedListModel l in lists) {
        final pending = l.items.where((i) => !i.isCompleted).toList();
        pendingSummary.add({
          'title': l.title,
          'pendingCount': pending.length,
          'pendingItems': pending.take(8).map((i) => i.title).toList(),
        });
      }
      facts[OurAiContextDomain.sharedLists] = {
        'listCount': lists.length,
        'lists': pendingSummary,
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.wishlist)) {
      // Proteção absoluta de reservas secretas: NUNCA inclui quem reservou!
      final items = bridge.coupleWishlistItems;
      facts[OurAiContextDomain.wishlist] = {
        'count': items.length,
        'items': items
            .take(8)
            .map(
              (WishlistItemModel w) => {
                'title': w.title,
                'isReserved': w.isReserved,
                'isSharedWish': w.isSharedWish,
              },
            )
            .toList(),
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.memories)) {
      final mems = bridge.coupleMemoriesFn != null
          ? bridge.coupleMemoriesFn!(forSharedContext: isShared)
          : const <CoupleMemoryModel>[];
      facts[OurAiContextDomain.memories] = {
        'count': mems.length,
        'recentTitles': mems.take(5).map((m) => m.title).toList(),
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.timeline)) {
      final entries = bridge.relationshipTimelineFn != null
          ? bridge.relationshipTimelineFn!(
              newestFirst: true,
              forSharedContext: isShared,
            )
          : const <RelationshipTimelineEntry>[];
      facts[OurAiContextDomain.timeline] = {
        'count': entries.length,
        'recent': entries.take(5).map((e) => '${e.dateIso}: ${e.title}').toList(),
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.activities)) {
      final acts = bridge.coupleActivitiesFn != null
          ? bridge.coupleActivitiesFn!(forSharedContext: isShared)
          : const <CoupleActivityModel>[];
      final planned =
          acts.where((a) => a.status == CoupleActivityStatus.planned).toList();
      facts[OurAiContextDomain.activities] = {
        'totalCount': acts.length,
        'plannedCount': planned.length,
        'planned': planned
            .take(6)
            .map(
              (a) => {
                'id': a.id,
                'title': a.title,
                'plannedDateIso': a.plannedDateIso,
                'estimatedCost': a.estimatedCost,
              },
            )
            .toList(),
      };
    }

    if (requestedDomains.contains(OurAiContextDomain.coupleChat)) {
      final recentTexts = bridge.recentCoupleChatSnippetsFn?.call() ?? const [];
      facts[OurAiContextDomain.coupleChat] = {
        'count': recentTexts.length,
        'snippets': recentTexts
            .take(5)
            .map((t) => OurAiPersonalityService.sanitizeContextSnippet(t, maxChars: 120))
            .toList(),
      };
    }

    return OurAiUnifiedContextSnapshot(
      threadKind: threadKind,
      domainsLoaded: Set.unmodifiable(facts.keys.toSet()),
      factsByDomain: Map.unmodifiable(facts),
      auditEntry: OurAiContextAuditEntry(
        timestamp: bridge.now,
        actorUid: bridge.viewerUid,
        threadKind: threadKind,
        domainsAccessed: Set.unmodifiable(facts.keys.toSet()),
        redactedPrivateCount: redactedPrivate,
      ),
    );
  }
}
