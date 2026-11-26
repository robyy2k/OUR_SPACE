import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/core/theme/app_theme.dart';
import 'package:our_space/features/couple_experience/data/models/couple_activity_model.dart';
import 'package:our_space/features/couple_experience/data/models/home_layout_config_model.dart';
import 'package:our_space/features/couple_experience/data/models/open_when_letter_model.dart';
import 'package:our_space/features/couple_experience/presentation/controllers/couple_experience_controller.dart';
import 'package:our_space/features/couple_experience/presentation/screens/experiences_and_activities_screen.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_repository.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_memory_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_dispatcher_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_registry.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_write_tools.dart';

void main() {
  group('Etapa 5 — Experiências, Atividades, Roleta, Sugestões e Calendário', () {
    test('1. CRUD de atividades, filtros, busca, status e histórico de concluídas',
        () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final a1 = await exp.saveActivity(
        title: 'Jantar italiano caseiro',
        description: 'Massa artesanal juntos em casa',
        category: CoupleActivityCategory.gastronomy,
        estimatedDurationMinutes: 120,
        estimatedCost: 85.0,
        location: 'Nossa cozinha',
        priority: CoupleActivityPriority.high,
        status: CoupleActivityStatus.idea,
        actorUid: 'uid_a',
        actorName: 'Integrante 1',
      );

      final a2 = await exp.saveActivity(
        title: 'Trilha no parque',
        description: 'Caminhada leve pela manhã',
        category: CoupleActivityCategory.adventure,
        estimatedDurationMinutes: 180,
        estimatedCost: 20.0,
        priority: CoupleActivityPriority.medium,
        status: CoupleActivityStatus.planned,
        plannedDate: DateTime(2026, 12, 5),
        actorUid: 'uid_b',
        actorName: 'Integrante 2',
      );

      // Atividade privada de uid_a não pode aparecer para uid_b
      await exp.saveActivity(
        title: 'Surpresa secreta de aniversário',
        category: CoupleActivityCategory.romanticDates,
        visibility: VisibilityScope.privateScope,
        actorUid: 'uid_a',
        actorName: 'Integrante 1',
      );

      expect(exp.visibleActivitiesFor('uid_a'), hasLength(3));
      expect(exp.visibleActivitiesFor('uid_b'), hasLength(2));
      expect(
        exp.visibleActivitiesFor('uid_a', forSharedContext: true),
        hasLength(2),
      );

      // Filtros por categoria e busca
      expect(
        exp.visibleActivitiesFor(
          'uid_a',
          category: CoupleActivityCategory.gastronomy,
        ),
        hasLength(1),
      );
      expect(
        exp.visibleActivitiesFor('uid_a', query: 'trilha').map((e) => e.id),
        contains(a2.id),
      );

      // Edição + conclusão + histórico
      final edited = await exp.saveActivity(
        existingId: a1.id,
        title: 'Jantar italiano com vinho',
        category: CoupleActivityCategory.gastronomy,
        estimatedDurationMinutes: 150,
        estimatedCost: 110.0,
        status: CoupleActivityStatus.inProgress,
        actorUid: 'uid_b',
        actorName: 'Integrante 2',
      );
      expect(edited.title, 'Jantar italiano com vinho');
      expect(edited.completedAt, isNull);

      final completed = await exp.updateActivityStatus(
        activityId: a1.id,
        status: CoupleActivityStatus.completed,
        actorUid: 'uid_a',
      );
      expect(completed.isCompleted, isTrue);
      expect(completed.completedAt, isNotNull);
      expect(
        exp.completedActivitiesHistoryFor('uid_a').map((e) => e.id),
        [a1.id],
      );

      // Reabrir limpa completedAt
      final reopened = await exp.updateActivityStatus(
        activityId: a1.id,
        status: CoupleActivityStatus.idea,
        actorUid: 'uid_a',
      );
      expect(reopened.completedAt, isNull);

      // Exclusão
      await exp.deleteActivity(activityId: a2.id, actorUid: 'uid_a');
      expect(exp.findActivityById(a2.id), isNull);
    });

    test(
        '2. Roleta de decisões 100% local: filtros, orçamento, exclusão de concluídas e opções personalizadas',
        () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final cheapIdea = await exp.saveActivity(
        title: 'Cinema em casa',
        category: CoupleActivityCategory.moviesAndSeries,
        estimatedCost: 30.0,
        status: CoupleActivityStatus.idea,
        actorUid: 'uid_a',
        actorName: 'Integrante 1',
      );
      await exp.saveActivity(
        title: 'Restaurante chique',
        category: CoupleActivityCategory.gastronomy,
        estimatedCost: 300.0,
        status: CoupleActivityStatus.idea,
        actorUid: 'uid_a',
        actorName: 'Integrante 1',
      );
      final doneAct = await exp.saveActivity(
        title: 'Piquenique concluído',
        category: CoupleActivityCategory.outings,
        estimatedCost: 40.0,
        status: CoupleActivityStatus.completed,
        actorUid: 'uid_a',
        actorName: 'Integrante 1',
      );

      final all = exp.visibleActivitiesFor('uid_a');

      // Exclui concluídas por padrão + filtra orçamento <= 100
      final poolFiltered = DecisionRouletteEngine.buildPool(
        activities: all,
        maxBudget: 100.0,
        includeCompleted: false,
      );
      expect(poolFiltered.map((e) => e.label), [cheapIdea.title]);

      // Incluindo concluídas + opções personalizadas
      final poolWithDoneAndCustom = DecisionRouletteEngine.buildPool(
        activities: all,
        maxBudget: 100.0,
        includeCompleted: true,
        customOptions: const ['Sorvete na praça'],
      );
      expect(
        poolWithDoneAndCustom.map((e) => e.label),
        containsAll([cheapIdea.title, doneAct.title, 'Sorvete na praça']),
      );

      // Sorteio local determinístico
      final winner = DecisionRouletteEngine.spin(
        pool: poolWithDoneAndCustom,
        random: Random(42),
      );
      expect(winner, isNotNull);
      expect(poolWithDoneAndCustom.contains(winner), isTrue);
    });

    test('3. Sugestões de encontros genéricas, favoritos e conversão em atividade',
        () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      expect(DateSuggestionsCatalog.all.length, greaterThanOrEqualTo(8));
      for (final s in DateSuggestionsCatalog.all) {
        expect(s.description.toLowerCase(), contains('ideia genérica'));
      }

      final idea = DateSuggestionsCatalog.all.first;
      final fav1 = await exp.toggleFavoriteSuggestion(
        userUid: 'uid_a',
        suggestionId: idea.id,
      );
      expect(fav1, isTrue);
      expect(exp.isSuggestionFavorited(userUid: 'uid_a', suggestionId: idea.id), isTrue);
      expect(exp.isSuggestionFavorited(userUid: 'uid_b', suggestionId: idea.id), isFalse);

      final created = await exp.addActivityFromSuggestion(
        suggestion: idea,
        actorUid: 'uid_a',
        actorName: 'Integrante 1',
      );
      expect(created.title, idea.name);
      expect(created.category, idea.category);
    });

    test(
        '4. Integração com Calendário/Planejamento cria evento e reagenda SEM duplicar',
        () async {
      final controller = CoupleWorkspaceController();
      addTearDown(controller.dispose);

      final exp = controller.coupleExperienceController;
      final initialEventCount = controller.visibleDetailedPlanningEvents.length;

      final act = await exp.saveActivity(
        title: 'Noite de jogos de tabuleiro',
        category: CoupleActivityCategory.games,
        estimatedDurationMinutes: 120,
        location: 'Sala de estar',
        actorUid: controller.activeViewer.uid,
        actorName: controller.activeViewer.displayName,
      );

      final date1 = DateTime(2026, 12, 10);
      final planned1 = await controller.planCoupleActivityWithCalendar(
        activityId: act.id,
        date: date1,
        startTimeMinutes: 20 * 60,
      );

      expect(planned1.status, CoupleActivityStatus.planned);
      expect(planned1.plannedDateIso, '2026-12-10');
      expect(planned1.linkedCalendarEventId, isNotNull);
      expect(
        controller.visibleDetailedPlanningEvents.length,
        initialEventCount + 1,
      );
      expect(
        controller.findCoupleActivityByCalendarEventId(
          planned1.linkedCalendarEventId!,
        )?.id,
        act.id,
      );

      // Reagendar para outra data NÃO deve duplicar evento no calendário
      final date2 = DateTime(2026, 12, 14);
      final planned2 = await controller.planCoupleActivityWithCalendar(
        activityId: act.id,
        date: date2,
        startTimeMinutes: 19 * 60,
      );

      expect(planned2.plannedDateIso, '2026-12-14');
      expect(planned2.linkedCalendarEventId, planned1.linkedCalendarEventId);
      expect(
        controller.visibleDetailedPlanningEvents.length,
        initialEventCount + 1,
      );

      // Consulta de disponibilidade é informativa e nunca bloqueia
      final hint = controller.availabilitySummaryForActivityDate(date2);
      expect(hint, isNotEmpty);
    });

    test('5. Home modular suporta HomeCardId.experiences (visibilidade, ordem e tamanho)',
        () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final initial = exp.homeLayoutFor('uid_a');
      expect(initial.orderedIds, contains(HomeCardId.experiences));
      expect(initial.isVisible(HomeCardId.experiences), isTrue);

      await exp.toggleHomeCardWidth(
        userUid: 'uid_a',
        cardId: HomeCardId.experiences,
      );
      expect(
        exp.homeLayoutFor('uid_a').widthFor(HomeCardId.experiences),
        HomeCardWidth.half,
      );

      await exp.toggleHomeCardVisibility(
        userUid: 'uid_a',
        cardId: HomeCardId.experiences,
      );
      expect(
        exp.homeLayoutFor('uid_a').isVisible(HomeCardId.experiences),
        isFalse,
      );
    });

    test(
        '6. Integração OUR AI: 45 ferramentas, leituras sem invenção e escritas com confirmação em 2 etapas',
        () async {
      final controller = CoupleWorkspaceController();
      addTearDown(controller.dispose);

      expect(OurAiToolRegistry.allTools, hasLength(46));
      expect(
        OurAiToolRegistry.toolsForThread(OurAiThreadKind.shared),
        hasLength(45),
      );

      final dispatcher = OurAiToolDispatcherService();
      final writeTools = OurAiWriteTools();
      final aiRepo = InMemoryOurAiRepository();
      final memService = OurAiMemoryService();
      final bridge = controller.buildOurAiWorkspaceBridgeForTest();

      // Leitura vazia não inventa atividades
      final emptyRead = await dispatcher.dispatchStructuredToolCall(
        toolName: 'read_couple_activities',
        rawArguments: const {},
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(emptyRead.handled, isTrue);
      expect(emptyRead.replyText, contains('Não inventarei'));

      // Leitura de sugestões
      final sugRead = await dispatcher.dispatchStructuredToolCall(
        toolName: 'read_date_suggestions',
        rawArguments: const {'environment': 'home'},
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(sugRead.handled, isTrue);
      expect(sugRead.replyText, contains('Ideias genéricas'));

      // Criação via OUR AI exige confirmação em 2 etapas
      final createDispatch = await dispatcher.dispatchStructuredToolCall(
        toolName: 'create_couple_activity',
        rawArguments: const {
          'title': 'Piquenique no jardim botânico',
          'category': 'passeios',
          'estimatedDurationMinutes': 150,
          'estimatedCost': 60,
        },
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(createDispatch.pendingAction, isNotNull);
      expect(
        controller.coupleExperienceController
            .visibleActivitiesFor(controller.activeViewer.uid),
        isEmpty,
      );

      final createExec = await writeTools.executeConfirmedAction(
        action: createDispatch.pendingAction!,
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        activeThreadKind: OurAiThreadKind.shared,
        aiRepository: aiRepo,
        memoryService: memService,
      );
      expect(createExec.createdRecordId, isNotNull);
      final activityId = createExec.createdRecordId!;

      // Agendar atividade via OUR AI (confirmação em 2 etapas + calendário)
      final planDispatch = await dispatcher.dispatchStructuredToolCall(
        toolName: 'plan_couple_activity_on_date',
        rawArguments: {
          'activityId': activityId,
          'dateIso': '2026-12-20',
          'startHour': 17,
        },
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        threadKind: OurAiThreadKind.shared,
      );
      expect(planDispatch.pendingAction, isNotNull);

      await writeTools.executeConfirmedAction(
        action: planDispatch.pendingAction!,
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        activeThreadKind: OurAiThreadKind.shared,
        aiRepository: aiRepo,
        memoryService: memService,
      );
      final planned =
          controller.coupleExperienceController.findActivityById(activityId);
      expect(planned?.plannedDateIso, '2026-12-20');
      expect(planned?.linkedCalendarEventId, isNotNull);

      // Atualizar status via OUR AI
      final statusDispatch = await dispatcher.dispatchStructuredToolCall(
        toolName: 'update_couple_activity_status',
        rawArguments: {
          'activityId': activityId,
          'status': 'concluida',
        },
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        threadKind: OurAiThreadKind.shared,
      );
      expect(statusDispatch.pendingAction, isNotNull);
      await writeTools.executeConfirmedAction(
        action: statusDispatch.pendingAction!,
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        activeThreadKind: OurAiThreadKind.shared,
        aiRepository: aiRepo,
        memoryService: memService,
      );
      expect(
        controller.coupleExperienceController
            .findActivityById(activityId)
            ?.isCompleted,
        isTrue,
      );

      // Favoritar sugestão via OUR AI
      final favDispatch = await dispatcher.dispatchStructuredToolCall(
        toolName: 'toggle_favorite_date_suggestion',
        rawArguments: {'suggestionId': DateSuggestionsCatalog.all.first.id},
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        threadKind: OurAiThreadKind.individual,
      );
      expect(favDispatch.pendingAction, isNotNull);
      await writeTools.executeConfirmedAction(
        action: favDispatch.pendingAction!,
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        activeThreadKind: OurAiThreadKind.individual,
        aiRepository: aiRepo,
        memoryService: memService,
      );
      expect(
        controller.coupleExperienceController.isSuggestionFavorited(
          userUid: controller.activeViewer.uid,
          suggestionId: DateSuggestionsCatalog.all.first.id,
        ),
        isTrue,
      );
    });

    test('7. Regras Firestore protegem couple_activities e favorite_suggestions sem duplicação',
        () {
      final rules = File('firebase/firestore.rules').readAsStringSync();
      final matches =
          RegExp(r'match /couple_activities/\{activityId\}').allMatches(rules);
      expect(matches.length, 1);
      expect(rules, contains("'favorite_suggestions'"));
      expect(rules, contains('canReadScopedDoc(coupleId)'));
    });

    testWidgets(
      '8. UI Dark Mode (#101B38) e tela compacta 320px sem overflow nas 3 abas',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = CoupleWorkspaceController();
        await controller.coupleExperienceController.saveActivity(
          title: 'Jantar romântico com vista panorâmica',
          description: 'Celebrar o mês juntos',
          category: CoupleActivityCategory.romanticDates,
          estimatedCost: 150.0,
          location: 'Restaurante favorito',
          status: CoupleActivityStatus.planned,
          plannedDate: DateTime(2026, 12, 18),
          actorUid: controller.activeViewer.uid,
          actorName: controller.activeViewer.displayName,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: ExperiencesAndActivitiesScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Experiências & Atividades'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Aba Roleta
        await tester.tap(find.text('Roleta'));
        await tester.pumpAndSettle();
        final spinBtn = find.text('Girar roleta');
        await tester.scrollUntilVisible(
          spinBtn,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(spinBtn);
        await tester.pumpAndSettle();
        expect(find.text('Resultado sorteado'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Aba Sugestões
        await tester.tap(find.text('Sugestões'));
        await tester.pumpAndSettle();
        expect(find.text('Adicionar às atividades'), findsWidgets);
        expect(tester.takeException(), isNull);

        // Aba Pergunta Diária (movida da Home para o menu de Experiências junto com Roleta e Sugestões)
        await tester.tap(find.text('Pergunta'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('daily_question_home_card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('daily_question_answer_btn')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Cartão modular da Home
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: ExperiencesHomeCard(controller: controller),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Experiências & Atividades'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
        controller.dispose();
      },
    );

    testWidgets(
      '9. Cartinhas "Abra Quando..." (criação + abertura pelo destinatário) e Cápsula do Tempo (bloqueio antes da data e liberação após a data)',
      (tester) async {
        final controller = CoupleWorkspaceController();
        final exp = controller.coupleExperienceController;
        final sender = controller.activeViewer;
        final recipient = controller.companionViewer;

        // 1) Cartinha "Abra Quando..."
        final letter = await exp.saveOpenWhenLetter(
          trigger: OpenWhenTrigger.hardDay,
          message: 'Lembra que eu sempre estou do seu lado ❤️',
          senderUid: sender.uid,
          senderName: sender.displayName,
          recipientUid: recipient.uid,
        );
        expect(letter.isOpened, isFalse);
        expect(letter.displayTitle, 'Abra quando estiver num dia difícil');

        // Remetente não abre a própria cartinha destinada ao par
        expect(
          () => exp.openOpenWhenLetter(
            letterId: letter.id,
            actorUid: sender.uid,
          ),
          throwsStateError,
        );

        // Alterna para o destinatário e abre pela UI
        controller.switchActiveViewer(recipient);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: ExperiencesAndActivitiesScreen(
              controller: controller,
              initialTabIndex: 4,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(ValueKey('open_letter_btn_${letter.id}')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(ValueKey('open_letter_btn_${letter.id}')));
        await tester.pumpAndSettle();
        expect(
          find.text('Lembra que eu sempre estou do seu lado ❤️'),
          findsWidgets,
        );
        await tester.tap(find.text('Guardar com carinho'));
        await tester.pumpAndSettle();
        expect(exp.openWhenLetters.first.isOpened, isTrue);
        expect(exp.openWhenLetters.first.openedAt, isNotNull);

        // 2) Cápsula do Tempo (bloqueio antes da data e liberação na/após a data)
        final baseToday = DateTime(2026, 11, 26);
        controller.setClockOverrideForTesting(baseToday);
        final capsule = await exp.saveTimeCapsule(
          title: 'Nosso 1º ano juntos',
          message: 'Mensagem secreta do passado para o futuro!',
          isJoint: true,
          unlockDate: DateTime(2026, 12, 25),
          authorUid: sender.uid,
          authorName: sender.displayName,
        );

        // Antes da data (26/11 < 25/12): bloqueada!
        expect(capsule.isReadyToUnlock(now: baseToday), isFalse);
        expect(capsule.isSealed(now: baseToday), isTrue);
        expect(
          () => exp.unlockTimeCapsule(
            capsuleId: capsule.id,
            actorUid: recipient.uid,
            now: baseToday,
          ),
          throwsStateError,
        );

        // Na aba Cápsula antes da data, mostra selada (faltam 29 dias)
        await tester.tap(find.byKey(const ValueKey('capsules_section_chip')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('capsule_sealed_badge_${capsule.id}')),
          findsOneWidget,
        );
        expect(
          find.text('Mensagem secreta do passado para o futuro!'),
          findsNothing,
        );

        // Avança o relógio para 25/12/2026 -> destranca e revela!
        controller.setClockOverrideForTesting(DateTime(2026, 12, 25));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(ValueKey('unlock_capsule_btn_${capsule.id}')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('capsule_unlocked_message_${capsule.id}')),
          findsOneWidget,
        );
        expect(
          find.text('Mensagem secreta do passado para o futuro!'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
        controller.dispose();
      },
    );
  });
}
