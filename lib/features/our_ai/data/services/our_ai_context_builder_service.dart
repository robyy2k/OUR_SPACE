import '../../../../core/models/visibility_scope.dart';
import '../../../finance/data/models/finance_transaction_model.dart';
import '../../../goals/data/models/detailed_goal_model.dart';
import '../../../planning/data/models/planning_event_model.dart';
import '../../../planning/data/models/planning_task_model.dart';
import '../../../planning/data/models/trip_plan_model.dart';
import '../../../planning/data/services/couple_routine_status_service.dart';
import '../../../planning/data/services/schedule_comparison_service.dart';
import '../models/our_ai_attachment_model.dart';
import '../models/our_ai_memory_model.dart';
import '../models/our_ai_message_model.dart';
import '../models/our_ai_thread_summary_model.dart';
import '../repositories/our_ai_gateway_repository.dart';

/// Construtor de contexto autorizado para requisições à OUR AI.
///
/// Regras obrigatórias de privacidade aplicadas antes do envio ao gateway:
/// 1. Chat Compartilhado (`shared`):
///    - Inclui APENAS registros compartilhados (`shared` / `individualTransparent`),
///      memórias compartilhadas, resumo compartilhado e mensagens compartilhadas.
///    - NUNCA inclui dados ou memórias privadas de nenhum integrante.
/// 2. Chat Individual (`individual`):
///    - Inclui memórias e dados privados pertencentes EXCLUSIVAMENTE ao `viewerUid`,
///      além de dados e memórias compartilhadas do casal.
///    - NUNCA inclui dados ou memórias privadas do parceiro.
class OurAiContextBuilderService {
  const OurAiContextBuilderService();

  static const int maxHistoryTurns = 16;
  static const int maxCombinedHistoryChars = 18000;
  static const int maxContextMemories = 15;

  OurAiGatewayContextPayload buildContext({
    required OurAiThreadKind threadKind,
    required String coupleName,
    required String viewerUid,
    required String viewerName,
    required bool viewerIsBlueTheme,
    required List<OurAiMemoryModel> privateMemories,
    required List<OurAiMemoryModel> sharedMemories,
    OurAiThreadSummaryModel? threadSummary,
    List<FinanceTransactionModel> visibleTransactions = const [],
    List<DetailedGoalModel> visibleGoals = const [],
    List<DetailedPlanningEventModel> visibleEvents = const [],
    List<DetailedTaskModel> visibleTasks = const [],
    List<TripPlanModel> visibleTrips = const [],
    NextEncounterSummary? nextSharedEncounter,
    CoupleAvailabilityReport? availabilityReport,
    double sharedBalance = 0.0,
    double? viewerIndividualBalance,
    List<OurAiAttachmentModel> recentAttachments = const [],
  }) {
    final isSharedThread = threadKind == OurAiThreadKind.shared;

    // 1. Filtra memórias estritamente pelo modo e dono
    final authorizedMemories = <OurAiGatewayMemoryItem>[];
    if (!isSharedThread) {
      for (final mem in privateMemories) {
        if (mem.isPrivate && mem.ownerUid == viewerUid) {
          authorizedMemories.add(
            OurAiGatewayMemoryItem(
              visibility: 'private',
              category: mem.category.firestoreValue,
              content: mem.content,
            ),
          );
        }
      }
    }
    for (final mem in sharedMemories) {
      if (mem.isShared) {
        authorizedMemories.add(
          OurAiGatewayMemoryItem(
            visibility: 'shared',
            category: mem.category.firestoreValue,
            content: mem.content,
          ),
        );
      }
    }

    // 2. Filtra finanças sem jamais vazar transações privadas no chat compartilhado
    final scopedTransactions = visibleTransactions.where((tx) {
      final vis = tx.audit.visibility;
      if (isSharedThread) {
        return vis == VisibilityScope.shared ||
            vis == VisibilityScope.individualTransparent;
      }
      return vis != VisibilityScope.privateScope ||
          tx.audit.ownerUid == viewerUid;
    }).toList();

    final now = DateTime.now();
    double monthlyIncome = 0.0;
    double monthlyExpense = 0.0;
    final categoryTotals = <String, double>{};
    for (final tx in scopedTransactions) {
      if (tx.transactionDate.year == now.year &&
          tx.transactionDate.month == now.month) {
        if (tx.isIncome) {
          monthlyIncome += tx.amount;
        } else {
          monthlyExpense += tx.amount;
          final cat = tx.categoryName.trim().isEmpty
              ? 'Outros'
              : tx.categoryName.trim();
          categoryTotals[cat] = (categoryTotals[cat] ?? 0.0) + tx.amount;
        }
      }
    }
    final topCategoryEntries = categoryTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedRecentTxs = List<FinanceTransactionModel>.from(scopedTransactions)
      ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));

    // 3. Filtra metas sem jamais expor metas privadas no chat compartilhado
    final scopedGoals = visibleGoals.where((g) {
      if (g.isArchived) return false;
      final vis = g.audit.visibility;
      if (isSharedThread) {
        return vis == VisibilityScope.shared ||
            vis == VisibilityScope.individualTransparent;
      }
      return vis != VisibilityScope.privateScope ||
          g.audit.ownerUid == viewerUid;
    }).toList();

    final double topGoalProgress = scopedGoals.isEmpty ||
            scopedGoals.first.targetAmount <= 0
        ? 0.0
        : (scopedGoals.first.currentAmount / scopedGoals.first.targetAmount)
            .clamp(0.0, 1.0);
    final topGoalSummary = scopedGoals.isEmpty
        ? null
        : '${scopedGoals.first.title} (${(topGoalProgress * 100).round()}%)';

    // 4. Filtra planejamento (eventos, tarefas e viagens)
    final scopedEvents = visibleEvents.where((ev) {
      if (ev.isCancelled) return false;
      if (isSharedThread) {
        return ev.scope == VisibilityScope.shared ||
            ev.scope == VisibilityScope.individualTransparent;
      }
      return ev.scope != VisibilityScope.privateScope ||
          ev.ownerUid == viewerUid;
    }).toList();

    final scopedTasks = visibleTasks.where((t) {
      if (isSharedThread) {
        return t.scope == VisibilityScope.shared ||
            t.scope == VisibilityScope.individualTransparent;
      }
      return t.scope != VisibilityScope.privateScope || t.ownerUid == viewerUid;
    }).toList();

    final pendingTasks = scopedTasks.where((t) => !t.isCompleted).toList();

    final scopedTrips = visibleTrips.where((t) {
      if (isSharedThread) {
        return t.scope == VisibilityScope.shared ||
            t.scope == VisibilityScope.individualTransparent;
      }
      return t.scope != VisibilityScope.privateScope || t.ownerUid == viewerUid;
    }).toList();

    // 5. Resumo seguro de próxima folga em comum e próximo encontro
    String? nextCommonDayOffLabel;
    final nextCommonDay = availabilityReport?.nextCommonDayOff;
    if (nextCommonDay != null) {
      nextCommonDayOffLabel =
          '${nextCommonDay.day.toString().padLeft(2, '0')}/${nextCommonDay.month.toString().padLeft(2, '0')}';
    }

    String? nextEncounterLabel;
    if (nextSharedEncounter != null) {
      final ev = nextSharedEncounter.event;
      final d = ev.eventDate;
      nextEncounterLabel =
          '${ev.title} (${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')})';
    }

    final financeMap = <String, dynamic>{
      'sharedBalance': double.parse(sharedBalance.toStringAsFixed(2)),
      'monthlyIncomeTotal': double.parse(monthlyIncome.toStringAsFixed(2)),
      'monthlyExpenseTotal': double.parse(monthlyExpense.toStringAsFixed(2)),
      'visibleTransactionCount': scopedTransactions.length,
      if (topCategoryEntries.isNotEmpty)
        'topExpenseCategoriesThisMonth': topCategoryEntries
            .take(5)
            .map(
              (e) => {
                'category': e.key,
                'total': double.parse(e.value.toStringAsFixed(2)),
              },
            )
            .toList(),
      if (sortedRecentTxs.isNotEmpty)
        'recentTransactions': sortedRecentTxs.take(5).map((tx) {
          final d = tx.transactionDate;
          final dateStr =
              '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
          final cleanTitle = tx.title.trim();
          return {
            'title': cleanTitle.length <= 48
                ? cleanTitle
                : cleanTitle.substring(0, 48),
            'type': tx.isIncome ? 'income' : 'expense',
            'category': tx.categoryName,
            'amount': double.parse(tx.amount.toStringAsFixed(2)),
            'date': dateStr,
          };
        }).toList(),
    };
    if (!isSharedThread && viewerIndividualBalance != null) {
      financeMap['individualBalance'] =
          double.parse(viewerIndividualBalance.toStringAsFixed(2));
    }

    final safeAttachments = <Map<String, dynamic>>[];
    for (var i = 0; i < recentAttachments.length && i < 3; i++) {
      final att = recentAttachments[i];
      final snippet = att.extractedText.trim();
      final maxLen = i == 0 ? 2800 : 900;
      safeAttachments.add(<String, dynamic>{
        'id': att.id,
        'fileName': att.fileName,
        'kind': att.kind.name,
        'byteSize': att.byteSize,
        if (att.pageCount != null) 'pageCount': att.pageCount,
        if (att.processedPages != null) 'processedPages': att.processedPages,
        if (att.sheetSummaries.isNotEmpty)
          'sheets': att.sheetSummaries.map((s) => s.name).toList(),
        if (snippet.isNotEmpty)
          'extractedTextSnippet':
              snippet.length <= maxLen ? snippet : snippet.substring(0, maxLen),
      });
    }

    final upcomingEventsPreview = scopedEvents.take(5).map((ev) {
      final d = ev.eventDate;
      return {
        'title': ev.title.length <= 48 ? ev.title : ev.title.substring(0, 48),
        'date':
            '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}',
        'time': ev.timeRangeLabel,
        'category': ev.category,
      };
    }).toList();

    final pendingTasksPreview = pendingTasks.take(5).map((t) {
      return {
        'title': t.title.length <= 48 ? t.title : t.title.substring(0, 48),
        'priority': t.priority.label,
      };
    }).toList();

    final moduleSnapshot = <String, dynamic>{
      'finance': financeMap,
      'goals': {
        'activeCount': scopedGoals.length,
        'topGoalSummary': ?topGoalSummary,
        if (scopedGoals.isNotEmpty)
          'items': scopedGoals.take(5).map((g) {
            return {
              'title':
                  g.title.length <= 48 ? g.title : g.title.substring(0, 48),
              'currentAmount': double.parse(g.currentAmount.toStringAsFixed(2)),
              'targetAmount': double.parse(g.targetAmount.toStringAsFixed(2)),
              'percent': g.displayPercentage,
              'isCoupleGoal': g.isSharedType,
            };
          }).toList(),
      },
      'planning': {
        'upcomingEventsCount': scopedEvents.length,
        'pendingTasksCount': pendingTasks.length,
        'plannedTripsCount': scopedTrips.length,
        'nextCommonDayOffLabel': ?nextCommonDayOffLabel,
        'nextEncounterLabel': ?nextEncounterLabel,
        if (upcomingEventsPreview.isNotEmpty)
          'upcomingEvents': upcomingEventsPreview,
        if (pendingTasksPreview.isNotEmpty)
          'pendingTasks': pendingTasksPreview,
        if (scopedTrips.isNotEmpty)
          'plannedTrips': scopedTrips
              .take(3)
              .map((t) => {'name': t.name, 'destination': t.destination})
              .toList(),
      },
      if (safeAttachments.isNotEmpty) 'recentAttachments': safeAttachments,
    };

    // Resumo rolante somente se corresponder ao escopo exato da thread
    String? safeSummaryText;
    if (threadSummary != null &&
        threadSummary.threadKind == threadKind &&
        (!isSharedThread || threadSummary.visibility == VisibilityScope.shared) &&
        threadSummary.summaryText.trim().isNotEmpty) {
      safeSummaryText = threadSummary.summaryText.trim();
    }

    return OurAiGatewayContextPayload(
      coupleName: coupleName.trim().isEmpty ? 'Nosso Espaço' : coupleName.trim(),
      partnerName:
          viewerName.trim().isEmpty ? 'Integrante' : viewerName.trim(),
      partnerTheme: viewerIsBlueTheme ? 'blue' : 'pink',
      privacyScopeNote: isSharedThread
          ? 'Chat Compartilhado do casal: apenas dados e memórias compartilhadas autorizadas.'
          : 'Chat Individual privado de $viewerName: inclui memórias privadas próprias + contexto compartilhado.',
      includedVisibilityScopes: isSharedThread
          ? const ['shared', 'individual_transparent']
          : const ['private', 'shared', 'individual_transparent'],
      summaryText: safeSummaryText,
      memories: authorizedMemories.take(maxContextMemories).toList(),
      moduleSnapshot: moduleSnapshot,
    );
  }

  /// Extrai somente os anexos autorizados pertencentes à thread especificada.
  ///
  /// Nunca expõe anexos do Chat Individual no Chat Compartilhado nem do outro parceiro.
  static List<OurAiAttachmentModel> extractAuthorizedRecentAttachments({
    required List<OurAiMessageModel> messages,
    required OurAiThreadKind threadKind,
    required String viewerUid,
    int maxAttachments = 3,
  }) {
    final result = <OurAiAttachmentModel>[];
    final seenIds = <String>{};
    for (final m in messages.reversed) {
      if (m.threadKind != threadKind) continue;
      if (threadKind == OurAiThreadKind.individual) {
        if (m.visibility != VisibilityScope.privateScope) continue;
        if (m.ownerUid != viewerUid) continue;
        if (!m.isFromAi && m.senderUid != viewerUid) continue;
      } else {
        if (m.visibility != VisibilityScope.shared) continue;
      }

      final att = OurAiAttachmentModel.tryFromJsonString(m.attachmentJson);
      if (att == null) continue;
      final key = att.id.isNotEmpty ? att.id : '${att.fileName}|${att.sha256}';
      if (!seenIds.add(key)) continue;
      result.add(att);
      if (result.length >= maxAttachments) break;
    }
    return result;
  }

  List<OurAiGatewayHistoryTurn> buildHistoryTurns({
    required List<OurAiMessageModel> messages,
    required OurAiThreadKind threadKind,
    required String viewerUid,
    String? excludeMessageId,
  }) {
    final filtered = messages.where((m) {
      if (excludeMessageId != null && m.id == excludeMessageId) return false;
      if (m.threadKind != threadKind) return false;
      if (threadKind == OurAiThreadKind.individual) {
        // Trava: no chat individual, o autor humano só pode ser o próprio viewerUid
        if (!m.isFromAi && m.senderUid != viewerUid) return false;
        if (m.ownerUid != viewerUid) return false;
      }
      return m.text.trim().isNotEmpty ||
          OurAiAttachmentModel.tryFromJsonString(m.attachmentJson) != null;
    }).toList();

    final recent = filtered.length > maxHistoryTurns
        ? filtered.sublist(filtered.length - maxHistoryTurns)
        : filtered;

    // Garante respeito estrito ao teto de caracteres do gateway
    final reversedSelected = <OurAiGatewayHistoryTurn>[];
    var totalChars = 0;
    for (final msg in recent.reversed) {
      final att = OurAiAttachmentModel.tryFromJsonString(msg.attachmentJson);
      var turnText = msg.text.trim();
      if (att != null) {
        final rawSnippet = att.extractedText.trim().replaceAll('\n', ' ');
        final snippet = rawSnippet.length <= 360
            ? rawSnippet
            : '${rawSnippet.substring(0, 360)}...';
        final attSummary = snippet.isEmpty
            ? '[Anexo: ${att.fileName} (${att.kind.label}, ${att.formattedByteSize})]'
            : '[Anexo: ${att.fileName} (${att.kind.label}) | Trecho: $snippet]';
        turnText = turnText.isEmpty ? attSummary : '$turnText\n$attSummary';
      }
      if (turnText.isEmpty) continue;
      if (totalChars + turnText.length > maxCombinedHistoryChars) break;
      totalChars += turnText.length;
      reversedSelected.add(
        OurAiGatewayHistoryTurn(
          role: msg.isFromAi ? 'assistant' : 'user',
          senderUid: msg.senderUid,
          senderName: msg.senderName,
          partnerTheme: msg.senderRole.gatewayTheme,
          text: turnText,
        ),
      );
    }

    return reversedSelected.reversed.toList();
  }
}
