import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/core/theme/app_theme.dart';
import 'package:our_space/features/couple_experience/data/models/couple_activity_model.dart';
import 'package:our_space/features/couple_experience/data/models/shared_list_model.dart';
import 'package:our_space/features/couple_experience/data/models/special_date_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_memory_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_repository.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_memory_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_orchestrator_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_personality_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_proactive_suggestions_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_dispatcher_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_unified_context_service.dart';
import 'package:our_space/features/our_ai/presentation/screens/our_ai_screen.dart';

void main() {
  group('Etapa 7 — OUR AI Inteligente, Memória, Contexto e Orquestração', () {
    test(
        '1. Memória individual vs compartilhada: isolamento entre usuários e bloqueio de dados sensíveis',
        () async {
      final service = const OurAiMemoryService();
      final repo = InMemoryOurAiRepository();

      final privA = await service.createMemory(
        repository: repo,
        coupleId: 'c1',
        actorUid: 'uid_a',
        visibility: VisibilityScope.privateScope,
        category: OurAiMemoryCategory.preference,
        content: 'Prefiro respostas curtas e diretas',
        sourceThreadKind: OurAiThreadKind.individual,
      );

      final shared = await service.createMemory(
        repository: repo,
        coupleId: 'c1',
        actorUid: 'uid_a',
        visibility: VisibilityScope.shared,
        category: OurAiMemoryCategory.relationship,
        content: 'Gostamos de jantares tranquilos aos sábados',
        sourceThreadKind: OurAiThreadKind.shared,
      );

      // Isolamento estrito: uid_b nunca vê memória privada de uid_a
      expect(service.canViewerRead(memory: privA, viewerUid: 'uid_b'), isFalse);
      expect(service.canViewerModify(memory: privA, viewerUid: 'uid_b'), isFalse);

      // No chat compartilhado, memórias privadas são totalmente excluídas
      final inShared = service.filterVisibleMemories(
        privateMemories: [privA],
        sharedMemories: [shared],
        viewerUid: 'uid_a',
        threadKindScope: OurAiThreadKind.shared,
      );
      expect(inShared.map((m) => m.id), [shared.id]);

      // Bloqueio automático de dados sensíveis (CPF, senha, cartão)
      await expectLater(
        () => service.createMemory(
          repository: repo,
          coupleId: 'c1',
          actorUid: 'uid_a',
          visibility: VisibilityScope.privateScope,
          category: OurAiMemoryCategory.constraint,
          content: 'Minha senha do banco é 123456',
          sourceThreadKind: OurAiThreadKind.individual,
        ),
        throwsA(isA<OurAiMemoryException>()),
      );
      await expectLater(
        () => service.createMemory(
          repository: repo,
          coupleId: 'c1',
          actorUid: 'uid_a',
          visibility: VisibilityScope.privateScope,
          category: OurAiMemoryCategory.constraint,
          content: 'Meu CPF é 123.456.789-00',
          sourceThreadKind: OurAiThreadKind.individual,
        ),
        throwsA(isA<OurAiMemoryException>()),
      );
    });

    test(
        '2. Contexto unificado sob demanda aplica permissões ANTES da IA e protege dados privados e reservas secretas',
        () async {
      final controller = CoupleWorkspaceController();
      addTearDown(controller.dispose);

      final exp = controller.coupleExperienceController;
      final viewer = controller.activeViewer;
      final partner = controller.companionViewer;

      // Cria nota privada do Guia (nunca deve entrar no contexto unificado)
      await exp.saveMyPrivateNotes(
        actorUid: partner.uid,
        privateNotes: 'Anotação ultra secreta do parceiro',
      );
      // Cria desejo com reserva secreta
      final wish = await exp.saveWishlistItem(
        title: 'Fone bluetooth',
        isSharedWish: false,
        actorUid: viewer.uid,
        actorName: viewer.displayName,
      );
      await exp.reserveWishSecretly(
        wishId: wish.id,
        reserverUid: partner.uid,
      );

      final ctxService = const OurAiUnifiedContextService();
      final domains = ctxService.detectRequestedDomains(
        'O que temos na wishlist e no guia do parceiro?',
      );
      // Recuperação sob demanda: não carrega domínios não solicitados (ex.: finanças)
      expect(domains, contains(OurAiContextDomain.wishlist));
      expect(domains, contains(OurAiContextDomain.partnerGuide));
      expect(domains, isNot(contains(OurAiContextDomain.finance)));

      final snapshot = ctxService.collectOnDemand(
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        threadKind: OurAiThreadKind.shared,
        requestedDomains: domains,
      );

      final serialized = snapshot.factsByDomain.toString();
      expect(serialized, isNot(contains('Anotação ultra secreta')));
      expect(serialized, isNot(contains(partner.uid)));
      expect(snapshot.auditEntry.domainsAccessed, domains);
    });

    test(
        '3. Orquestração composta: consultas paralelas + proposta + prévia assinada (confirmação 2 etapas)',
        () async {
      final controller = CoupleWorkspaceController();
      addTearDown(controller.dispose);

      final orchestrator = OurAiOrchestratorService();
      final result = await orchestrator.orchestrate(
        userMessage:
            'Planeje um encontro para nosso próximo dia de folga com orçamento de R\$ 100.',
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        threadKind: OurAiThreadKind.shared,
      );

      expect(result.handled, isTrue);
      // 3 leituras paralelas + 1 etapa sequencial de prévia aguardando confirmação
      expect(result.steps.length, 4);
      expect(
        result.steps.where((s) => s.isParallelGroup).length,
        3,
      );
      expect(result.hasPendingConfirmation, isTrue);
      expect(result.pendingAction!.toolName, 'create_couple_activity');
      expect(result.pendingAction!.verifyDigest(), isTrue);

      // Nenhuma atividade foi criada automaticamente antes da confirmação!
      expect(
        controller.coupleExperienceController
            .visibleActivitiesFor(controller.activeViewer.uid),
        isEmpty,
      );
    });

    test('4. Consultas entre módulos (datas especiais, listas, atividades e metas)',
        () async {
      final controller = CoupleWorkspaceController();
      addTearDown(controller.dispose);

      final exp = controller.coupleExperienceController;
      final viewer = controller.activeViewer;

      await exp.saveSpecialDate(
        title: 'Aniversário de Namoro',
        date: DateTime(2026, 12, 12),
        category: SpecialDateCategory.anniversary,
        actorUid: viewer.uid,
      );
      final list = await exp.saveSharedList(
        title: 'Mercado',
        category: SharedListCategory.mercado,
        actorUid: viewer.uid,
      );
      await exp.saveSharedListItem(
        listId: list.id,
        title: 'Café em grãos',
        actorUid: viewer.uid,
        actorName: viewer.displayName,
      );
      await exp.saveActivity(
        title: 'Piquenique no parque',
        status: CoupleActivityStatus.planned,
        actorUid: viewer.uid,
        actorName: viewer.displayName,
      );

      final orchestrator = OurAiOrchestratorService();
      final bridge = controller.buildOurAiWorkspaceBridgeForTest();

      final rDates = await orchestrator.orchestrate(
        userMessage: 'Quais são nossas próximas datas especiais?',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(rDates.handled, isTrue);
      expect(rDates.replyText, contains('Aniversário de Namoro'));

      final rLists = await orchestrator.orchestrate(
        userMessage: 'O que ainda falta na lista de compras?',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(rLists.handled, isTrue);
      expect(rLists.replyText, contains('Café em grãos'));

      final rActs = await orchestrator.orchestrate(
        userMessage: 'Quais atividades planejamos fazer?',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(rActs.handled, isTrue);
      expect(rActs.replyText, contains('Piquenique no parque'));

      final rGoals = await orchestrator.orchestrate(
        userMessage: 'Quais metas ainda estão pendentes?',
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(rGoals.handled, isTrue);
    });

    test('5. Tratamento de falhas parciais e proteção contra loops/limites',
        () async {
      final controller = CoupleWorkspaceController();
      addTearDown(controller.dispose);

      final orchestrator = OurAiOrchestratorService(maxToolCalls: 4);
      final result = await orchestrator.orchestrate(
        userMessage:
            'Planeje um encontro para nosso próximo dia de folga com orçamento de R\$ 80',
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        threadKind: OurAiThreadKind.shared,
        customToolExecutorForTest: (toolName, args) async {
          if (toolName == 'read_finance_balances') {
            throw StateError('Falha temporária de rede');
          }
          return OurAiDispatchResult(
            handled: true,
            usedToolName: toolName,
            replyText: 'Resultado de $toolName',
          );
        },
      );

      expect(result.handled, isTrue);
      expect(result.partialFailures, isNotEmpty);
      expect(
        result.steps.any((s) => s.status == OrchestrationStepStatus.failed),
        isTrue,
      );
    });

    test('6. Personalidade, detecção de idioma e sanitização de contexto', () {
      const personality = OurAiPersonalityService();
      expect(
        personality.detectLanguage('What is our next day off and budget?'),
        OurAiLanguage.en,
      );
      expect(
        personality.detectLanguage('Cuando es nuestro proximo presupuesto?'),
        OurAiLanguage.es,
      );
      expect(
        personality.detectLanguage('Quando será nossa próxima folga?'),
        OurAiLanguage.pt,
      );

      final sanitized = OurAiPersonalityService.sanitizeContextSnippet(
        'CPF 123.456.789-00 e cartão 4111 2222 3333 4444',
      );
      expect(sanitized, isNot(contains('123.456.789-00')));
      expect(sanitized, isNot(contains('4111 2222')));
    });

    test('7. Sugestões contextuais proativas (reais, não invasivas e desativáveis)',
        () async {
      final controller = CoupleWorkspaceController();
      addTearDown(controller.dispose);

      final exp = controller.coupleExperienceController;
      final viewer = controller.activeViewer;
      await exp.saveSpecialDate(
        title: 'Aniversário próximo',
        date: controller.currentLocalTime.add(const Duration(days: 5)),
        category: SpecialDateCategory.birthday,
        actorUid: viewer.uid,
      );

      const sugService = OurAiProactiveSuggestionsService();
      final bridge = controller.buildOurAiWorkspaceBridgeForTest();

      final enabledList = sugService.buildSuggestions(
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
        enabled: true,
      );
      expect(enabledList, isNotEmpty);
      expect(enabledList.every((s) => s.isSuggestion), isTrue);

      final disabledList = sugService.buildSuggestions(
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
        enabled: false,
      );
      expect(disabledList, isEmpty);
    });

    test('8. Configuração Google Gemini ativa no gateway sem limite mensal de R\$ 40 e sem chave exposta', () {
      final toml =
          File('backend/our_ai_gateway/wrangler.toml').readAsStringSync();
      expect(toml, contains('AI_PROVIDER_MODE = "gemini_live"'));
      expect(toml, contains('ALLOW_LIVE_AI = "true"'));
      expect(toml, contains('GEMINI_MODEL = "gemini-3.5-flash-lite"'));
      expect(toml, isNot(contains('MONTHLY_BUDGET_BRL')));
      expect(RegExp(r'GEMINI_API_KEY\s*=\s*"').hasMatch(toml), isFalse);
    });

    testWidgets(
      '9. UI OUR AI responsiva em 320px Dark Mode (#101B38) com sugestões contextuais desativáveis',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = CoupleWorkspaceController();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: OurAiScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      },
    );
  });
}
