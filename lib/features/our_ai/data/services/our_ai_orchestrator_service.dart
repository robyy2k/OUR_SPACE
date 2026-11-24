import '../../../couple_experience/data/models/couple_activity_model.dart';
import '../models/our_ai_message_model.dart';
import '../models/our_ai_pending_action_model.dart';
import 'our_ai_personality_service.dart';
import 'our_ai_tool_dispatcher_service.dart';
import 'our_ai_unified_context_service.dart';
import 'our_ai_workspace_bridge.dart';

/// Estado de uma etapa na orquestração multi-ferramenta do OUR AI (Etapa 7).
enum OrchestrationStepStatus {
  completed,
  failed,
  skippedDuplicate,
  awaitingConfirmation,
}

class OurAiOrchestrationStep {
  const OurAiOrchestrationStep({
    required this.index,
    required this.toolName,
    required this.label,
    required this.status,
    required this.isParallelGroup,
    this.summary = '',
  });

  final int index;
  final String toolName;
  final String label;
  final OrchestrationStepStatus status;
  final bool isParallelGroup;
  final String summary;
}

class OurAiOrchestrationResult {
  const OurAiOrchestrationResult({
    required this.handled,
    required this.replyText,
    required this.steps,
    this.pendingAction,
    this.partialFailures = const [],
    this.auditEntry,
  });

  final bool handled;
  final String replyText;
  final List<OurAiOrchestrationStep> steps;
  final OurAiPendingActionModel? pendingAction;
  final List<String> partialFailures;
  final OurAiContextAuditEntry? auditEntry;

  bool get hasPendingConfirmation => pendingAction != null;
}

/// Motor de Orquestração de Ferramentas do OUR AI (Etapa 7).
///
/// Recursos:
/// - Identificação de intenção simples e composta (multi-módulo).
/// - Execução paralela (`Future.wait`) apenas para leituras independentes.
/// - Execução sequencial quando uma etapa depende da anterior.
/// - Proteção contra loops (`maxSteps = 6`, `maxToolCalls = 8`) e deduplicação de chamadas.
/// - Tratamento de falhas parciais com transparência.
/// - NUNCA executa escrita sem confirmação em duas etapas (`OurAiPendingActionModel`).
class OurAiOrchestratorService {
  OurAiOrchestratorService({
    OurAiToolDispatcherService? dispatcher,
    OurAiUnifiedContextService? contextService,
    OurAiPersonalityService? personalityService,
    this.maxSteps = 6,
    this.maxToolCalls = 8,
  })  : _dispatcher = dispatcher ?? OurAiToolDispatcherService(),
        _contextService = contextService ?? const OurAiUnifiedContextService(),
        _personality = personalityService ?? const OurAiPersonalityService();

  final OurAiToolDispatcherService _dispatcher;
  final OurAiUnifiedContextService _contextService;
  final OurAiPersonalityService _personality;
  final int maxSteps;
  final int maxToolCalls;

  /// Executa um plano de orquestração completo para uma mensagem do usuário.
  /// Retorna `handled: false` se a mensagem não for uma intenção orquestrável
  /// (delegando normalmente ao fluxo padrão do gateway).
  Future<OurAiOrchestrationResult> orchestrate({
    required String userMessage,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    Future<OurAiDispatchResult> Function(
      String toolName,
      Map<String, dynamic> args,
    )? customToolExecutorForTest,
  }) async {
    final trimmed = userMessage.trim();
    if (trimmed.isEmpty) {
      return const OurAiOrchestrationResult(
        handled: false,
        replyText: '',
        steps: [],
      );
    }

    final lower = trimmed.toLowerCase();
    final language = _personality.detectLanguage(trimmed);
    final executedSignatures = <String>{};
    final steps = <OurAiOrchestrationStep>[];
    final partialFailures = <String>[];

    Future<OurAiDispatchResult?> invokeTool({
      required String toolName,
      required Map<String, dynamic> args,
      required String label,
      required bool isParallel,
    }) async {
      if (steps.length >= maxToolCalls) {
        partialFailures.add('Limite de segurança de chamadas ($maxToolCalls) atingido.');
        return null;
      }
      final sig = '$toolName::${args.entries.map((e) => '${e.key}=${e.value}').join('&')}';
      if (executedSignatures.contains(sig)) {
        steps.add(
          OurAiOrchestrationStep(
            index: steps.length + 1,
            toolName: toolName,
            label: label,
            status: OrchestrationStepStatus.skippedDuplicate,
            isParallelGroup: isParallel,
            summary: 'Chamada duplicada evitada (idempotência).',
          ),
        );
        return null;
      }
      executedSignatures.add(sig);

      try {
        final res = customToolExecutorForTest != null
            ? await customToolExecutorForTest(toolName, args)
            : await _dispatcher.dispatchStructuredToolCall(
                toolName: toolName,
                rawArguments: args,
                bridge: bridge,
                threadKind: threadKind,
              );
        steps.add(
          OurAiOrchestrationStep(
            index: steps.length + 1,
            toolName: toolName,
            label: label,
            status: res.pendingAction != null
                ? OrchestrationStepStatus.awaitingConfirmation
                : OrchestrationStepStatus.completed,
            isParallelGroup: isParallel,
            summary: res.replyText.split('\n').first,
          ),
        );
        return res;
      } catch (e) {
        partialFailures.add('$label: falha parcial ao consultar.');
        steps.add(
          OurAiOrchestrationStep(
            index: steps.length + 1,
            toolName: toolName,
            label: label,
            status: OrchestrationStepStatus.failed,
            isParallelGroup: isParallel,
            summary: 'Falha parcial tratada com segurança.',
          ),
        );
        return null;
      }
    }

    // -------------------------------------------------------------------------
    // CASO A: Fluxo composto multi-etapa — "Planeje um encontro para nosso
    // próximo dia de folga com orçamento de R$ X"
    // -------------------------------------------------------------------------
    final isPlanDateWithBudget =
        RegExp(r'planej|agend|organiz|mont').hasMatch(lower) &&
            RegExp(r'encontro|passeio|date|sair').hasMatch(lower) &&
            (RegExp(r'folga|livre|or[çc]amento|r\$|\d+').hasMatch(lower));

    if (isPlanDateWithBudget) {
      final budgetMatch =
          RegExp(r'r\$\s*(\d+(?:[.,]\d+)?)|or[çc]amento\s*(?:de)?\s*(\d+(?:[.,]\d+)?)')
              .firstMatch(lower);
      final rawBudget = budgetMatch?.group(1) ?? budgetMatch?.group(2);
      final requestedBudget = rawBudget != null
          ? double.tryParse(rawBudget.replaceAll(',', '.'))
          : null;

      // Etapa 1 (PARALELA): 3 consultas independentes (disponibilidade + finanças + sugestões)
      final parallelResults = await Future.wait<OurAiDispatchResult?>([
        invokeTool(
          toolName: 'read_couple_availability',
          args: const {'range': 'next_30_days'},
          label: 'Consultar disponibilidade do casal',
          isParallel: true,
        ),
        invokeTool(
          toolName: 'read_finance_balances',
          args: const {},
          label: 'Consultar saldo e orçamento autorizado',
          isParallel: true,
        ),
        invokeTool(
          toolName: 'read_date_suggestions',
          args: {
            if (requestedBudget != null && requestedBudget <= 60)
              'costTier': 'low',
          },
          label: 'Consultar sugestões de encontros',
          isParallel: true,
        ),
      ]);

      final availRes = parallelResults[0];
      final finRes = parallelResults[1];

      // Seleciona ideia compatível com o orçamento (ou primeira sugestão genérica)
      final idea = _pickSuggestionForBudget(requestedBudget);
      final ctxSnapshot = _contextService.collectOnDemand(
        bridge: bridge,
        threadKind: threadKind,
        requestedDomains: {
          OurAiContextDomain.workShifts,
          OurAiContextDomain.finance,
          OurAiContextDomain.activities,
        },
      );

      // Etapa 2 (SEQUENCIAL): Prepara prévia assinada de confirmação em 2 etapas
      // (NUNCA executa a criação sem confirmação explícita do usuário!)
      final previewRes = await invokeTool(
        toolName: 'create_couple_activity',
        args: {
          'title': idea.name,
          'description':
              'Proposta baseada na consulta de disponibilidade e orçamento${requestedBudget != null ? ' (até R\$ ${requestedBudget.toStringAsFixed(2)})' : ''}.',
          'category': idea.category.firestoreValue,
          'estimatedDurationMinutes': idea.estimatedDurationMinutes,
          'estimatedCost': ?requestedBudget,
          'status': 'planejada',
        },
        label: 'Preparar prévia de atividade planejada (aguardando confirmação)',
        isParallel: false,
      );

      final facts = <String>[
        ?availRes?.replyText.split('\n').first,
        ?finRes?.replyText.split('\n').first,
      ];
      final suggestions = <String>[
        'Proposta de encontro (ideia genérica): "${idea.name}" (${idea.category.label}, ~${idea.estimatedDurationMinutes} min${requestedBudget != null ? ', orçamento alvo R\$ ${requestedBudget.toStringAsFixed(2)}' : ''}).',
      ];

      final reply = _personality.formatStructuredResponse(
        language: language,
        confirmedFacts: facts,
        suggestions: suggestions,
        limitations: partialFailures,
        nextStepPrompt:
            'Preparei a prévia da atividade abaixo. Nada foi salvo ainda — toque em Confirmar para criar ou em Cancelar.',
      );

      return OurAiOrchestrationResult(
        handled: true,
        replyText: reply,
        steps: List.unmodifiable(steps),
        pendingAction: previewRes?.pendingAction,
        partialFailures: List.unmodifiable(partialFailures),
        auditEntry: ctxSnapshot.auditEntry,
      );
    }

    // -------------------------------------------------------------------------
    // CASO B: Perguntas contextuais unificadas entre módulos (sob demanda)
    // -------------------------------------------------------------------------
    final requestedDomains = _contextService.detectRequestedDomains(trimmed);
    if (requestedDomains.isEmpty) {
      return const OurAiOrchestrationResult(
        handled: false,
        replyText: '',
        steps: [],
      );
    }

    final ctx = _contextService.collectOnDemand(
      bridge: bridge,
      threadKind: threadKind,
      requestedDomains: requestedDomains,
    );

    final facts = <String>[];
    final suggestions = <String>[];

    if (requestedDomains.contains(OurAiContextDomain.workShifts)) {
      final res = await invokeTool(
        toolName: 'read_couple_availability',
        args: const {'range': 'next_30_days'},
        label: 'Consultar próxima folga em comum',
        isParallel: true,
      );
      if (res != null) facts.add(res.replyText);
    }

    if (requestedDomains.contains(OurAiContextDomain.finance)) {
      final res = await invokeTool(
        toolName: 'read_finance_balances',
        args: const {},
        label: 'Consultar finanças autorizadas',
        isParallel: true,
      );
      if (res != null) facts.add(res.replyText);
    }

    if (requestedDomains.contains(OurAiContextDomain.specialDates)) {
      final data = ctx.factsByDomain[OurAiContextDomain.specialDates];
      final upcoming = (data?['upcoming'] as List<dynamic>?) ?? const [];
      if (upcoming.isEmpty) {
        facts.add('Nenhuma data especial cadastrada ainda.');
      } else {
        for (final d in upcoming.take(4)) {
          final m = d as Map<String, dynamic>;
          facts.add(
            '${m['title']} (${m['dateIso']} • ${m['category']} — faltam ${m['daysUntil']} dia(s))',
          );
        }
      }
      steps.add(
        OurAiOrchestrationStep(
          index: steps.length + 1,
          toolName: 'read_special_dates_context',
          label: 'Consultar datas especiais',
          status: OrchestrationStepStatus.completed,
          isParallelGroup: false,
          summary: '${upcoming.length} data(s) consultada(s).',
        ),
      );
    }

    if (requestedDomains.contains(OurAiContextDomain.sharedLists)) {
      final res = await invokeTool(
        toolName: 'read_couple_lists',
        args: const {'onlyPending': true},
        label: 'Consultar itens pendentes das listas',
        isParallel: true,
      );
      if (res != null) facts.add(res.replyText);
    }

    if (requestedDomains.contains(OurAiContextDomain.activities)) {
      final res = await invokeTool(
        toolName: 'read_couple_activities',
        args: const {},
        label: 'Consultar atividades do casal',
        isParallel: true,
      );
      if (res != null) facts.add(res.replyText);
    }

    if (requestedDomains.contains(OurAiContextDomain.goals)) {
      final res = await invokeTool(
        toolName: 'read_goals_list',
        args: const {},
        label: 'Consultar metas pendentes',
        isParallel: true,
      );
      if (res != null) facts.add(res.replyText);
    }

    if (requestedDomains.contains(OurAiContextDomain.daysTogether)) {
      final d = ctx.factsByDomain[OurAiContextDomain.daysTogether];
      if (d?['configured'] == true) {
        facts.add(
          'Vocês estão juntos há ${d?['daysTogether']} dia(s) (desde ${d?['startDateIso']}).',
        );
      } else {
        facts.add('A data de início do relacionamento ainda não foi configurada.');
      }
    }

    if (facts.isEmpty) {
      return const OurAiOrchestrationResult(
        handled: false,
        replyText: '',
        steps: [],
      );
    }

    final reply = _personality.formatStructuredResponse(
      language: language,
      confirmedFacts: facts,
      suggestions: suggestions,
      limitations: partialFailures,
    );

    return OurAiOrchestrationResult(
      handled: true,
      replyText: reply,
      steps: List.unmodifiable(steps),
      partialFailures: List.unmodifiable(partialFailures),
      auditEntry: ctx.auditEntry,
    );
  }

  DateSuggestionIdeaModel _pickSuggestionForBudget(double? budget) {
    if (budget != null && budget <= 30) {
      return DateSuggestionsCatalog.all.firstWhere(
        (s) => s.costTier == DateSuggestionCostTier.free,
        orElse: () => DateSuggestionsCatalog.all.first,
      );
    }
    if (budget != null && budget <= 120) {
      return DateSuggestionsCatalog.all.firstWhere(
        (s) => s.costTier == DateSuggestionCostTier.low,
        orElse: () => DateSuggestionsCatalog.all.first,
      );
    }
    return DateSuggestionsCatalog.all.first;
  }
}
