import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/app.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/features/couple_experience/data/models/daily_question_model.dart';
import 'package:our_space/features/couple_experience/data/models/home_layout_config_model.dart';
import 'package:our_space/features/couple_experience/data/models/partner_guide_model.dart';
import 'package:our_space/features/couple_experience/data/models/special_date_model.dart';
import 'package:our_space/features/couple_experience/presentation/controllers/couple_experience_controller.dart';
import 'package:our_space/features/couple_experience/presentation/screens/partner_guide_screen.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_dispatcher_service.dart';
import 'package:our_space/features/planning/presentation/screens/planning_overview_screen.dart';

void main() {
  group('Etapa 2 — 1. Contador de dias juntos e fusos horários', () {
    test('Não inventa data inicial e calcula dias civis sem distorção de horário/bissexto', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      // Nunca inventa data inicial
      expect(exp.relationshipStartDateIso, isNull);
      expect(exp.milestoneSummary(), isNull);

      // Configura 29/02/2024 (ano bissexto) e verifica cálculo em 01/03/2025
      await exp.setRelationshipStartDate(
        date: DateTime(2024, 2, 29),
        actorUid: 'uid_a',
      );
      expect(exp.relationshipStartDateIso, '2024-02-29');

      final summary = exp.milestoneSummary(now: DateTime(2025, 3, 1, 23, 55));
      expect(summary, isNotNull);
      expect(summary!.daysTogether, 366);
      // Próximo marco redondo: 400 dias (em 34 dias)
      expect(summary.nextMilestoneLabel, '400 dias juntos');
      expect(summary.daysUntilNextMilestone, 34);

      // Sincronização vinda do documento /couples/{coupleId} para o outro parceiro
      final partnerSide = CoupleExperienceController();
      addTearDown(partnerSide.dispose);
      partnerSide.syncRelationshipStartDateFromCouple('2024-02-29');
      expect(partnerSide.relationshipStartDateIso, '2024-02-29');
      expect(
        partnerSide.milestoneSummary(now: DateTime(2025, 3, 1))!.daysTogether,
        366,
      );
    });
  });

  group('Etapa 2 — 2. Marcos e Datas Especiais (CRUD + Privacidade)', () {
    test('Ordena próximos marcos, suporta recorrência anual e isola marcos privados', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final refNow = DateTime(2026, 6, 1);

      final sharedAnniv = await exp.saveSpecialDate(
        title: 'Aniversário de namoro',
        date: DateTime(2023, 6, 12),
        category: SpecialDateCategory.anniversary,
        description: 'Nosso jantar especial',
        isRecurringYearly: true,
        visibility: VisibilityScope.shared,
        actorUid: 'uid_a',
      );

      final privateSurprise = await exp.saveSpecialDate(
        title: 'Surpresa secreta para B',
        date: DateTime(2026, 6, 5),
        category: SpecialDateCategory.custom,
        isRecurringYearly: false,
        visibility: VisibilityScope.privateScope,
        actorUid: 'uid_a',
      );

      // Parceiro A vê ambos, ordenados pelo mais próximo (5/jun antes de 12/jun)
      final visibleToA = exp.visibleSpecialDatesFor('uid_a', now: refNow);
      expect(visibleToA.map((e) => e.id).toList(), [
        privateSurprise.id,
        sharedAnniv.id,
      ]);
      expect(visibleToA.first.countdownLabel(now: refNow), 'Em 4 dias');

      // Parceiro B vê APENAS o compartilhado — nunca vê o privado de A
      final visibleToB = exp.visibleSpecialDatesFor('uid_b', now: refNow);
      expect(visibleToB.map((e) => e.id).toList(), [sharedAnniv.id]);

      // Parceiro B não pode editar nem excluir marco privado de A
      expect(
        () => exp.saveSpecialDate(
          existingId: privateSurprise.id,
          title: 'Tentativa indevida',
          date: DateTime(2026, 6, 5),
          category: SpecialDateCategory.custom,
          actorUid: 'uid_b',
        ),
        throwsStateError,
      );
      expect(
        () => exp.deleteSpecialDate(
          dateId: privateSurprise.id,
          actorUid: 'uid_b',
        ),
        throwsStateError,
      );

      // Edição e exclusão legítima pelo dono
      await exp.saveSpecialDate(
        existingId: sharedAnniv.id,
        title: 'Nosso Aniversário',
        date: DateTime(2023, 6, 12),
        category: SpecialDateCategory.anniversary,
        actorUid: 'uid_b',
      );
      expect(
        exp.visibleSpecialDatesFor('uid_b', now: refNow).first.title,
        'Nosso Aniversário',
      );

      await exp.deleteSpecialDate(dateId: privateSurprise.id, actorUid: 'uid_a');
      expect(exp.visibleSpecialDatesFor('uid_a', now: refNow).length, 1);
    });
  });

  group('Etapa 2 — 3. Home Modular (Personalização e Persistência)', () {
    test('Reordena, oculta, serializa/restaura e retorna ao padrão corretamente', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final initial = exp.homeLayoutFor('uid_a');
      expect(initial.orderedIds.length, HomeCardRegistry.all.length);
      expect(initial.hiddenIds, isEmpty);

      // Oculta Resumo Financeiro e sobe Guia do Parceiro
      await exp.toggleHomeCardVisibility(
        userUid: 'uid_a',
        cardId: HomeCardId.financeSummary,
      );
      await exp.moveHomeCardUp(
        userUid: 'uid_a',
        cardId: HomeCardId.partnerGuide,
      );

      final customized = exp.homeLayoutFor('uid_a');
      expect(customized.isVisible(HomeCardId.financeSummary), isFalse);
      expect(
        customized.orderedIds.indexOf(HomeCardId.partnerGuide),
        lessThan(initial.orderedIds.indexOf(HomeCardId.partnerGuide)),
      );

      // Serialização/Deserialização Firestore preserva ordem e ocultos
      final restored = HomeLayoutConfig.fromFirestore(customized.toFirestoreMap());
      expect(restored.orderedIds, customized.orderedIds);
      expect(restored.hiddenIds, customized.hiddenIds);

      // Preferência do usuário A não altera a Home do usuário B
      expect(exp.homeLayoutFor('uid_b').isVisible(HomeCardId.financeSummary), isTrue);

      // Restaurar padrão
      await exp.resetHomeLayoutToDefault(userUid: 'uid_a');
      expect(exp.homeLayoutFor('uid_a').hiddenIds, isEmpty);
      expect(exp.homeLayoutFor('uid_a').orderedIds, HomeLayoutConfig.defaults().orderedIds);
    });
  });

  group('Etapa 2 — 4. Guia do Parceiro (Privacidade e Separação Estrita)', () {
    test('Respeita compartilhamento, bloqueia edição cruzada e isola notas privadas', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final guideA = PartnerSharedGuideModel(
        ownerUid: 'uid_a',
        shirtSize: 'M',
        pantsSize: '40',
        shoeSize: '41',
        favoriteFood: 'Lasanha',
        favoriteDrink: 'Suco de uva',
        favoriteCoffee: 'Cappuccino sem açúcar',
        preferences: 'Passeios ao ar livre',
        allergies: 'Nenhuma',
        importantNotes: 'Prefere cores neutras',
        isSharedWithPartner: true,
        updatedAt: DateTime(2026, 6, 1),
      );

      await exp.saveMySharedGuide(actorUid: 'uid_a', guide: guideA);
      await exp.saveMyPrivateNotes(
        actorUid: 'uid_a',
        privateNotes: 'Ideia secreta de anel para o aniversário',
      );

      // Notas privadas NÃO existem no mapa compartilhado
      expect(guideA.toFirestoreMap().containsKey('privateNotes'), isFalse);

      // Parceiro B consegue consultar o guia compartilhado de A
      final seenByB = exp.visiblePartnerGuideFor(
        viewerUid: 'uid_b',
        partnerUid: 'uid_a',
      );
      expect(seenByB, isNotNull);
      expect(seenByB!.favoriteCoffee, 'Cappuccino sem açúcar');

      // Notas privadas de B estão vazias (não vaza nada de A)
      expect(exp.myPrivateNotesFor('uid_b').privateNotes, isEmpty);
      expect(
        exp.myPrivateNotesFor('uid_a').privateNotes,
        'Ideia secreta de anel para o aniversário',
      );

      // Parceiro B NÃO pode editar o guia de A
      expect(
        () => exp.saveMySharedGuide(actorUid: 'uid_b', guide: guideA),
        throwsStateError,
      );

      // Parceiro A desativa compartilhamento -> B deixa de ver imediatamente
      await exp.saveMySharedGuide(
        actorUid: 'uid_a',
        guide: guideA.copyWith(isSharedWithPartner: false),
      );
      expect(
        exp.visiblePartnerGuideFor(viewerUid: 'uid_b', partnerUid: 'uid_a'),
        isNull,
      );
      expect(
        exp.isPartnerGuideHiddenByPrivacy(
          viewerUid: 'uid_b',
          partnerUid: 'uid_a',
        ),
        isTrue,
      );
    });
  });

  group('Etapa 2 — 5. UI E2E e Responsividade 320px (Claro e Escuro #101B38)', () {
    testWidgets(
      'Home exibe Contador vazio, permite personalizar/ocultar/restaurar cartões e funciona em 320px Dark Mode',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          const OurSpaceApp(themeModeOverride: ThemeMode.dark),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        // Contador nunca inventa data inicial
        final emptyDaysFinder =
            find.byKey(const ValueKey('days_together_empty_card'));
        await tester.scrollUntilVisible(emptyDaysFinder, 200);
        expect(emptyDaysFinder, findsOneWidget);

        // Abre modal Personalizar Início
        final customizeBtn =
            find.byKey(const ValueKey('open_home_customize_btn'));
        await tester.scrollUntilVisible(customizeBtn, 250);
        await tester.tap(customizeBtn);
        await tester.pumpAndSettle();

        expect(find.text('Personalizar Início'), findsOneWidget);

        // Oculta o cartão de Datas Especiais
        final toggleSpecial =
            find.byKey(const ValueKey('toggle_vis_special_dates'));
        await tester.ensureVisible(toggleSpecial);
        await tester.tap(toggleSpecial);
        await tester.pumpAndSettle();

        // Fecha modal e verifica que o slot desapareceu da Home
        Navigator.of(tester.element(find.text('Personalizar Início'))).pop();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('modular_slot_special_dates')),
          findsNothing,
        );

        // Reabre modal e restaura padrão
        await tester.scrollUntilVisible(customizeBtn, 200);
        await tester.tap(customizeBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('home_customize_reset_btn')));
        await tester.pumpAndSettle();
        Navigator.of(tester.element(find.text('Personalizar Início'))).pop();
        await tester.pumpAndSettle();

        final specialSlotFinder =
            find.byKey(const ValueKey('modular_slot_special_dates'));
        await tester.scrollUntilVisible(specialSlotFinder, 250);
        expect(specialSlotFinder, findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PartnerGuideScreen renderiza sem overflow em 320px Dark Mode e separa Meu Guia vs Sobre Parceiro',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final controller = CoupleWorkspaceController();

        await tester.pumpWidget(
          MaterialApp(
            themeMode: ThemeMode.dark,
            darkTheme: ThemeData.dark(useMaterial3: true),
            home: PartnerGuideScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Meu Guia'), findsOneWidget);
        expect(find.text('Informações compartilhadas'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Desmonta e descarta controller antes do teardown de invariantes de Timer
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      },
    );
  });

  group(
      'Etapa 2 — 6. Sincronização Unificada da Data de Início do Relacionamento (Home, Datas Especiais e Planejamento)',
      () {
    test(
      '1 & 2. Salvar marco SpecialDateCategory.relationshipStart sincroniza relationshipStartDateIso e vice-versa sem duplicar',
      () async {
        final workspace = CoupleWorkspaceController();
        addTearDown(workspace.dispose);
        final exp = workspace.coupleExperienceController;

        expect(exp.relationshipStartDateIso, isNull);

        // 1) Criar marco categoria "Início do namoro" em Datas Especiais atualiza relationshipStartDateIso
        final milestone1 = await exp.saveSpecialDate(
          title: 'Início do namoro',
          date: DateTime(2022, 5, 14),
          category: SpecialDateCategory.relationshipStart,
          actorUid: workspace.activeViewer.uid,
        );
        expect(exp.relationshipStartDateIso, '2022-05-14');
        expect(
          exp
              .visibleSpecialDatesFor(workspace.activeViewer.uid)
              .where((d) => d.category == SpecialDateCategory.relationshipStart)
              .length,
          1,
        );

        // 2) Salvar novo marco da mesma categoria sem existingId reutiliza o existente (sem duplicar) e atualiza a data
        final milestone2 = await exp.saveSpecialDate(
          title: 'Nosso início oficial',
          date: DateTime(2022, 6, 12),
          category: SpecialDateCategory.relationshipStart,
          actorUid: workspace.activeViewer.uid,
        );
        expect(milestone2.id, milestone1.id);
        expect(exp.relationshipStartDateIso, '2022-06-12');
        expect(
          exp
              .visibleSpecialDatesFor(workspace.activeViewer.uid)
              .where((d) => d.category == SpecialDateCategory.relationshipStart)
              .length,
          1,
        );

        // 3) Alterar via setRelationshipStartDate atualiza também o marco existente em Datas Especiais
        await exp.setRelationshipStartDate(
          date: DateTime(2021, 10, 20),
          actorUid: workspace.activeViewer.uid,
        );
        expect(exp.relationshipStartDateIso, '2021-10-20');
        final syncedMilestones = exp
            .visibleSpecialDatesFor(workspace.activeViewer.uid)
            .where((d) => d.category == SpecialDateCategory.relationshipStart)
            .toList();
        expect(syncedMilestones.length, 1);
        expect(syncedMilestones.first.dateIso, '2021-10-20');
      },
    );

    testWidgets(
      '3. Aba Planejamento exibe atalho discreto para Data de Início do Relacionamento e abre modal de edição',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final controller = CoupleWorkspaceController();

        await tester.pumpWidget(
          MaterialApp(
            home: PlanningOverviewScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        final bannerFinder = find.byKey(
          const ValueKey('planning_relationship_start_date_banner'),
        );
        expect(bannerFinder, findsOneWidget);
        expect(find.text('Data de início do relacionamento'), findsOneWidget);

        // Toca no atalho na aba Planejamento para abrir o modal
        await tester.tap(bannerFinder);
        await tester.pumpAndSettle();

        expect(find.text('Início do relacionamento'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('save_relationship_date_btn')),
          findsOneWidget,
        );

        // Fecha o modal e atualiza a data para confirmar reflexo imediato no banner do Planejamento
        Navigator.of(tester.element(find.text('Início do relacionamento')))
            .pop();
        await tester.pumpAndSettle();

        await controller.coupleExperienceController.setRelationshipStartDate(
          date: DateTime(2023, 8, 15),
          actorUid: controller.activeViewer.uid,
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Início do relacionamento: 15/08/2023'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      },
    );
  });

  group(
      'Etapa 2 — 7. Pergunta Diária do Casal (Sigilo Mútuo, Consentimento Íntimo, Pular e OUR AI)',
      () {
    test(
      '1. Sigilo mútuo antes de ambos responderem, revelação simultânea após o 2º responder, bloqueio de categoria íntima sem consentimento mútuo e limite de 2 pulos/dia',
      () async {
        final exp = CoupleExperienceController();
        addTearDown(exp.dispose);
        final testDay = DateTime(2026, 11, 24);

        // Sem consentimento mútuo, perguntas íntimas estão bloqueadas
        expect(
          exp.isIntimateQuestionUnlockedForCouple(
            viewerUid: 'uid_a',
            partnerUid: 'uid_b',
          ),
          isFalse,
        );
        expect(
          DailyQuestionCatalog.eligiblePrompts(allowIntimate: false)
              .any((q) => q.category == DailyQuestionCategory.intima),
          isFalse,
        );

        // Apenas 1 parceiro consente -> ainda bloqueado
        await exp.setIntimateQuestionsConsent(
          actorUid: 'uid_a',
          partnerUid: 'uid_b',
          allow: true,
          now: testDay,
        );
        expect(
          exp.isIntimateQuestionUnlockedForCouple(
            viewerUid: 'uid_a',
            partnerUid: 'uid_b',
          ),
          isFalse,
        );
        await expectLater(
          exp.skipDailyQuestion(
            actorUid: 'uid_a',
            partnerUid: 'uid_b',
            preferredCategory: DailyQuestionCategory.intima,
            now: testDay,
          ),
          throwsStateError,
        );

        // Parceiro A responde primeiro -> Parceiro B NÃO pode ver o texto da resposta de A
        await exp.submitDailyQuestionAnswer(
          actorUid: 'uid_a',
          actorName: 'Lucas',
          partnerUid: 'uid_b',
          answerText: 'Minha resposta secreta sobre viagem a Paris!',
          now: testDay,
        );

        final viewForB = exp.currentDailyQuestionView(
          viewerUid: 'uid_b',
          partnerUid: 'uid_a',
          viewerName: 'Marina',
          partnerName: 'Lucas',
          now: testDay,
        );
        expect(viewForB.viewerHasAnswered, isFalse);
        expect(viewForB.partnerHasAnswered, isTrue);
        expect(viewForB.isRevealed, isFalse);
        expect(viewForB.partnerAnswerText, isNull);

        // Parceiro B responde -> Revelação simultânea das duas respostas!
        await exp.submitDailyQuestionAnswer(
          actorUid: 'uid_b',
          actorName: 'Marina',
          partnerUid: 'uid_a',
          answerText: 'Eu escolheria um jantar em Roma ao pôr do sol!',
          now: testDay,
        );

        final revealedForB = exp.currentDailyQuestionView(
          viewerUid: 'uid_b',
          partnerUid: 'uid_a',
          viewerName: 'Marina',
          partnerName: 'Lucas',
          now: testDay,
        );
        expect(revealedForB.isRevealed, isTrue);
        expect(
          revealedForB.viewerAnswerText,
          'Eu escolheria um jantar em Roma ao pôr do sol!',
        );
        expect(
          revealedForB.partnerAnswerText,
          'Minha resposta secreta sobre viagem a Paris!',
        );

        // Em outro dia, testa pular pergunta (até 2 pulos por dia)
        final nextDay = DateTime(2026, 11, 25);
        final q0 = exp.currentDailyQuestionSession(
          viewerUid: 'uid_a',
          partnerUid: 'uid_b',
          now: nextDay,
        );
        final q1 = await exp.skipDailyQuestion(
          actorUid: 'uid_a',
          partnerUid: 'uid_b',
          now: nextDay,
        );
        expect(q1.questionId, isNot(equals(q0.questionId)));
        expect(q1.skipCount, 1);

        final q2 = await exp.skipDailyQuestion(
          actorUid: 'uid_b',
          partnerUid: 'uid_a',
          now: nextDay,
        );
        expect(q2.questionId, isNot(equals(q1.questionId)));
        expect(q2.skipCount, 2);
        expect(q2.remainingSkips, 0);

        // 3º pulo no mesmo dia é bloqueado
        await expectLater(
          exp.skipDailyQuestion(
            actorUid: 'uid_a',
            partnerUid: 'uid_b',
            now: nextDay,
          ),
          throwsStateError,
        );
      },
    );

    test(
      '2. Regra de privacidade da OUR AI (read_daily_question_status): nunca vaza resposta não revelada no chat individual nem compartilhado',
      () async {
        final workspace = CoupleWorkspaceController();
        addTearDown(workspace.dispose);
        final exp = workspace.coupleExperienceController;
        final dispatcher = OurAiToolDispatcherService();

        final blue = workspace.bluePartnerProfile;
        final pink = workspace.pinkPartnerProfile;

        // Parceiro Rosa responde primeiro
        await exp.submitDailyQuestionAnswer(
          actorUid: pink.uid,
          actorName: pink.displayName,
          partnerUid: blue.uid,
          answerText: 'Segredo super confidencial da Pergunta Diária',
          now: workspace.currentLocalTime,
        );

        // Parceiro Azul consulta via OUR AI no Chat Individual e no Chat Compartilhado
        final indRead = await dispatcher.dispatchStructuredToolCall(
          toolName: 'read_daily_question_status',
          rawArguments: const {},
          bridge: workspace.buildOurAiWorkspaceBridgeForTest(),
          threadKind: OurAiThreadKind.individual,
        );
        expect(indRead.handled, isTrue);
        expect(
          indRead.replyText,
          isNot(contains('Segredo super confidencial')),
        );
        expect(indRead.replyText, contains('responda para revelar'));

        final sharedRead = await dispatcher.dispatchStructuredToolCall(
          toolName: 'read_daily_question_status',
          rawArguments: const {},
          bridge: workspace.buildOurAiWorkspaceBridgeForTest(),
          threadKind: OurAiThreadKind.shared,
        );
        expect(sharedRead.handled, isTrue);
        expect(
          sharedRead.replyText,
          isNot(contains('Segredo super confidencial')),
        );

        // Agora Parceiro Azul também responde -> OUR AI passa a exibir ambas as respostas
        await exp.submitDailyQuestionAnswer(
          actorUid: blue.uid,
          actorName: blue.displayName,
          partnerUid: pink.uid,
          answerText: 'Minha resposta oficial revelada',
          now: workspace.currentLocalTime,
        );

        final revealedRead = await dispatcher.dispatchStructuredToolCall(
          toolName: 'read_daily_question_status',
          rawArguments: const {},
          bridge: workspace.buildOurAiWorkspaceBridgeForTest(),
          threadKind: OurAiThreadKind.shared,
        );
        expect(revealedRead.handled, isTrue);
        expect(
          revealedRead.replyText,
          contains('Segredo super confidencial da Pergunta Diária'),
        );
        expect(
          revealedRead.replyText,
          contains('Minha resposta oficial revelada'),
        );
      },
    );
  });
}
