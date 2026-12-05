import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/app.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/core/theme/app_colors.dart';
import 'package:our_space/core/theme/app_theme.dart';
import 'package:our_space/core/theme/app_theme_controller.dart';
import 'package:our_space/core/utils/image_sync_codec.dart';
import 'package:our_space/core/widgets/christmas_accents.dart';
import 'package:our_space/core/widgets/couple_avatar_widget.dart';
import 'package:our_space/features/auth_and_profile/data/repositories/couple_auth_repository.dart';
import 'package:our_space/features/couple_experience/data/models/couple_activity_model.dart';
import 'package:our_space/features/couple_experience/data/models/couple_memory_model.dart';
import 'package:our_space/features/couple_experience/data/models/couple_task_model.dart';
import 'package:our_space/features/couple_experience/data/models/couple_house_model.dart';
import 'package:our_space/features/couple_experience/data/models/daily_question_model.dart';
import 'package:our_space/features/couple_experience/data/models/daily_vibe_model.dart';
import 'package:our_space/features/couple_experience/data/models/home_layout_config_model.dart';
import 'package:our_space/features/couple_experience/data/models/partner_guide_model.dart';
import 'package:our_space/features/couple_experience/data/models/shared_list_model.dart';
import 'package:our_space/features/couple_experience/data/models/soundtrack_track_model.dart';
import 'package:our_space/features/couple_experience/data/models/special_date_model.dart';
import 'package:our_space/features/couple_experience/data/models/sync_level_model.dart';
import 'package:our_space/features/couple_experience/data/models/wishlist_model.dart';
import 'package:our_space/features/couple_experience/data/repositories/activities_repository.dart';
import 'package:our_space/features/couple_experience/data/repositories/couple_experience_repository.dart';
import 'package:our_space/features/couple_experience/data/repositories/lists_and_wishlist_repository.dart';
import 'package:our_space/features/couple_experience/data/repositories/memories_repository.dart';
import 'package:our_space/features/couple_experience/data/services/soundtrack_ai_meaning_service.dart';
import 'package:our_space/features/couple_experience/data/services/soundtrack_preview_service.dart';
import 'package:our_space/features/couple_experience/presentation/controllers/couple_experience_controller.dart';
import 'package:our_space/features/couple_experience/presentation/screens/memories_and_timeline_screen.dart';
import 'package:our_space/features/couple_experience/presentation/screens/partner_guide_screen.dart';
import 'package:our_space/features/couple_experience/presentation/screens/sync_levels_screen.dart';
import 'package:our_space/features/couple_experience/presentation/widgets/flash_challenge_card.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_gateway_repository.dart';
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
        // Pergunta Diária foi removida da Home (agora vive em Experiências & Atividades)
        expect(
          find.byKey(const ValueKey('daily_question_home_card')),
          findsNothing,
        );
        // Contador nunca inventa data inicial
        final emptyDaysFinder =
            find.byKey(const ValueKey('days_together_empty_card'));
        if (emptyDaysFinder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(emptyDaysFinder, 120);
        }
        await tester.ensureVisible(emptyDaysFinder);
        await tester.pumpAndSettle();
        expect(emptyDaysFinder, findsOneWidget);

        // Abre modal Personalizar Início
        final customizeBtn =
            find.byKey(const ValueKey('open_home_customize_btn'));
        if (customizeBtn.evaluate().isEmpty) {
          await tester.scrollUntilVisible(customizeBtn, 100);
        }
        await tester.ensureVisible(customizeBtn);
        await tester.pumpAndSettle();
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
        if (customizeBtn.evaluate().isEmpty) {
          await tester.scrollUntilVisible(customizeBtn, -120);
        }
        await tester.ensureVisible(customizeBtn);
        await tester.pumpAndSettle();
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

    test(
      '3. Persistência e sincronia real entre dois aparelhos (Memórias + Pergunta Diária) compatível com firestore.rules + rollback em erro',
      () async {
        final cloudBus = _FakeCoupleFirestoreBus();
        addTearDown(cloudBus.dispose);

        final deviceA = CoupleExperienceController(
          repository: _FakeCoupleExperienceRepo(cloudBus),
          memoriesRepository: _FakeMemoriesRepo(cloudBus),
          listsAndWishlistRepository: _FakeListsAndWishlistRepo(),
          activitiesRepository: _FakeActivitiesRepo(),
        );
        final deviceB = CoupleExperienceController(
          repository: _FakeCoupleExperienceRepo(cloudBus),
          memoriesRepository: _FakeMemoriesRepo(cloudBus),
          listsAndWishlistRepository: _FakeListsAndWishlistRepo(),
          activitiesRepository: _FakeActivitiesRepo(),
        );
        addTearDown(deviceA.dispose);
        addTearDown(deviceB.dispose);

        final day = DateTime(2026, 11, 25);

        // Simula frame inicial antes do login (que antes gravava 'couple_preview_01')
        final preAuthSession = deviceA.currentDailyQuestionSession(
          viewerUid: 'demo_uid',
          now: day,
        );
        expect(preAuthSession.coupleId, 'couple_preview_01');

        // Agora vincula os dois aparelhos ao casal autenticado real 'couple_real_99'
        deviceA.bindAuthenticatedSession(
          userUid: 'uid_bruno',
          coupleId: 'couple_real_99',
          partnerUid: null, // Mesmo se partnerUid chegar atrasado, a sincronia deve funcionar!
          coupleRelationshipStartDate: '2023-05-10',
        );
        deviceB.bindAuthenticatedSession(
          userUid: 'uid_ana',
          coupleId: 'couple_real_99',
          partnerUid: 'uid_bruno',
          coupleRelationshipStartDate: '2023-05-10',
        );
        await Future<void>.delayed(Duration.zero);

        // Confirma que 'couple_preview_01' foi descartado e ambos sorteiam a MESMA pergunta
        final qA = deviceA.currentDailyQuestionSession(
          viewerUid: 'uid_bruno',
          now: day,
        );
        final qB = deviceB.currentDailyQuestionSession(
          viewerUid: 'uid_ana',
          now: day,
        );
        expect(qA.coupleId, 'couple_real_99');
        expect(qB.coupleId, 'couple_real_99');
        expect(qA.questionId, qB.questionId);

        // 1) Aparelho A salva uma Memória -> valida schema contra firestore.rules e sincronia imediata no Aparelho B
        final savedMem = await deviceA.saveMemory(
          title: 'Pôr do sol em Florianópolis',
          description: 'Nosso passeio especial à beira-mar',
          eventDate: day,
          category: CoupleMemoryCategory.trips,
          location: 'Florianópolis',
          isFavorite: true,
          visibility: VisibilityScope.shared,
          actorUid: 'uid_bruno',
          actorName: 'Bruno',
        );
        await Future<void>.delayed(Duration.zero);

        final memMap = savedMem.toFirestoreMap(coupleId: 'couple_real_99');
        const allowedMemoryKeys = {
          'id',
          'coupleId',
          'title',
          'description',
          'eventDateIso',
          'category',
          'location',
          'reactions',
          'isFavorite',
          'linkedSpecialDateId',
          'hasLocalPhoto',
          'localPhotoFileName',
          'localPhotoOwnerUid',
          'localPhotoSha256',
          'photoBase64',
          'createdByName',
          'visibility',
          'ownerUid',
          'createdBy',
          'updatedBy',
          'createdAt',
          'updatedAt',
        };
        expect(memMap['coupleId'], 'couple_real_99');
        expect(allowedMemoryKeys.containsAll(memMap.keys), isTrue);
        expect(deviceA.visibleMemoriesFor('uid_bruno'), hasLength(1));
        expect(deviceB.visibleMemoriesFor('uid_ana'), hasLength(1));
        expect(
          deviceB.visibleMemoriesFor('uid_ana').first.title,
          'Pôr do sol em Florianópolis',
        );

        // 2) Aparelho A responde à Pergunta Diária -> Aparelho B recebe em tempo real (com sigilo!)
        await deviceA.submitDailyQuestionAnswer(
          actorUid: 'uid_bruno',
          actorName: 'Bruno',
          answerText: 'Jantar em Veneza olhando os canais',
          now: day,
        );
        await Future<void>.delayed(Duration.zero);

        // Mesmo passando placeholder 'pending_blue_partner', o modelo detecta a resposta real na sessão!
        final viewOnBBefore = deviceB.currentDailyQuestionView(
          viewerUid: 'uid_ana',
          partnerUid: 'pending_blue_partner',
          viewerName: 'Ana',
          partnerName: 'Bruno',
          now: day,
        );
        expect(viewOnBBefore.partnerHasAnswered, isTrue);
        expect(viewOnBBefore.viewerHasAnswered, isFalse);
        expect(viewOnBBefore.isRevealed, isFalse);
        expect(viewOnBBefore.partnerAnswerText, isNull);

        // 3) Aparelho B responde -> merge atômico preserva a resposta de A e revela nos DOIS aparelhos!
        await deviceB.submitDailyQuestionAnswer(
          actorUid: 'uid_ana',
          actorName: 'Ana',
          answerText: 'Noite estrelada no deserto do Atacama',
          now: day,
        );
        await Future<void>.delayed(Duration.zero);

        final viewOnAAfter = deviceA.currentDailyQuestionView(
          viewerUid: 'uid_bruno',
          partnerUid: 'pending_pink_partner',
          viewerName: 'Bruno',
          partnerName: 'Ana',
          now: day,
        );
        final viewOnBAfter = deviceB.currentDailyQuestionView(
          viewerUid: 'uid_ana',
          partnerUid: 'uid_bruno',
          viewerName: 'Ana',
          partnerName: 'Bruno',
          now: day,
        );
        expect(viewOnAAfter.isRevealed, isTrue);
        expect(
          viewOnAAfter.partnerAnswerText,
          'Noite estrelada no deserto do Atacama',
        );
        expect(viewOnBAfter.isRevealed, isTrue);
        expect(
          viewOnBAfter.partnerAnswerText,
          'Jantar em Veneza olhando os canais',
        );

        // 4) Falha simulada de permissão no Firestore faz rollback explícito e propaga StateError claro
        cloudBus.failWrites = true;
        await expectLater(
          deviceA.saveMemory(
            title: 'Memória bloqueada',
            eventDate: day,
            actorUid: 'uid_bruno',
            actorName: 'Bruno',
          ),
          throwsStateError,
        );
        expect(deviceA.visibleMemoriesFor('uid_bruno'), hasLength(1));
      },
    );
  });

  group('Etapa 6 — Sincronização gratuita de fotos (Base64 comprimido no Firestore)', () {
    testWidgets(
      '1. ImageSyncCodec redimensiona para <= 900px, comprime <= 220 KB e usa cache LRU',
      (WidgetTester tester) async {
        ImageSyncCodec.clearCache();
        final compressed = await tester.runAsync(() async {
          final raw = await _buildTestPhotoPng(1400, 1000);
          return ImageSyncCodec.compressBytesForFirestore(raw);
        });
        expect(compressed, isNotNull);
        final photo = compressed!;
        expect(photo.width, lessThanOrEqualTo(ImageSyncCodec.maxDimension));
        expect(photo.height, lessThanOrEqualTo(ImageSyncCodec.maxDimension));
        expect(photo.width > photo.height, isTrue); // proporção preservada
        expect(photo.byteLength, lessThanOrEqualTo(220 * 1024));
        expect(photo.base64Data.length, lessThanOrEqualTo(450000));
        expect(ImageSyncCodec.isWithinLimits(photo.base64Data), isTrue);

        final first = ImageSyncCodec.decodePhotoCached(
          cacheKey: 'mem_test',
          photoBase64: photo.base64Data,
        );
        final second = ImageSyncCodec.decodePhotoCached(
          cacheKey: 'mem_test',
          photoBase64: photo.base64Data,
        );
        expect(first, isNotNull);
        expect(identical(first, second), isTrue); // sem base64Decode repetido
        expect(ImageSyncCodec.cachedEntryCount, 1);
        expect(
          ImageSyncCodec.decodePhotoCached(cacheKey: 'x', photoBase64: null),
          isNull,
        );
        expect(
          ImageSyncCodec.decodePhotoCached(cacheKey: 'y', photoBase64: '%%%'),
          isNull,
        );
      },
    );

    testWidgets(
      '2. Foto do Aparelho A aparece no Aparelho B via photoBase64 (sem aviso de "sem nuvem")',
      (WidgetTester tester) async {
        ImageSyncCodec.clearCache();
        final photo = (await tester.runAsync(() async {
          final raw = await _buildTestPhotoPng(1200, 800);
          return ImageSyncCodec.compressBytesForFirestore(raw);
        }))!;

        final cloudBus = _FakeCoupleFirestoreBus();
        addTearDown(cloudBus.dispose);
        final deviceA = CoupleExperienceController(
          repository: _FakeCoupleExperienceRepo(cloudBus),
          memoriesRepository: _FakeMemoriesRepo(cloudBus),
          listsAndWishlistRepository: _FakeListsAndWishlistRepo(),
          activitiesRepository: _FakeActivitiesRepo(),
        );
        final deviceB = CoupleExperienceController(
          repository: _FakeCoupleExperienceRepo(cloudBus),
          memoriesRepository: _FakeMemoriesRepo(cloudBus),
          listsAndWishlistRepository: _FakeListsAndWishlistRepo(),
          activitiesRepository: _FakeActivitiesRepo(),
        );
        addTearDown(deviceA.dispose);
        addTearDown(deviceB.dispose);
        deviceA.bindAuthenticatedSession(
          userUid: 'uid_bruno',
          coupleId: 'couple_real_99',
          partnerUid: 'uid_ana',
          coupleRelationshipStartDate: '2023-05-10',
        );
        deviceB.bindAuthenticatedSession(
          userUid: 'uid_ana',
          coupleId: 'couple_real_99',
          partnerUid: 'uid_bruno',
          coupleRelationshipStartDate: '2023-05-10',
        );
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));

        final saved = (await tester.runAsync(
          () => deviceA.saveMemory(
            title: 'Viagem à serra',
            eventDate: DateTime(2026, 11, 20),
            category: CoupleMemoryCategory.trips,
            visibility: VisibilityScope.shared,
            localPhoto: MemoryLocalPhotoInfo(
              fileName: 'serra.jpg',
              ownerUid: 'uid_bruno',
              photoBase64: photo.base64Data,
            ),
            actorUid: 'uid_bruno',
            actorName: 'Bruno',
          ),
        ))!;
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));

        // Payload compatível com firestore.rules (chave permitida + limite de tamanho)
        final payload = cloudBus.memoriesById[saved.id]!;
        expect(payload['photoBase64'], photo.base64Data);
        expect((payload['photoBase64'] as String).length, lessThanOrEqualTo(450000));

        // Aparelho B (parceira) recebe a foto pelo stream do Firestore
        final onB = deviceB
            .visibleMemoriesFor('uid_ana')
            .firstWhere((m) => m.id == saved.id);
        expect(onB.hasSyncedPhoto, isTrue);
        expect(onB.photoBase64, photo.base64Data);

        // Edição sem nova foto preserva a foto sincronizada
        final edited = (await tester.runAsync(
          () => deviceB.saveMemory(
            existingId: saved.id,
            title: 'Viagem à serra ❤️',
            eventDate: DateTime(2026, 11, 20),
            category: CoupleMemoryCategory.trips,
            actorUid: 'uid_ana',
            actorName: 'Ana',
          ),
        ))!;
        expect(edited.photoBase64, photo.base64Data);

        // Renderização no aparelho da parceira (Dark Mode) com Image.memory
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: MemoryPhotoView(memory: onB, height: 150),
            ),
          ),
        );
        await tester.pump();
        final imageFinder = find.byKey(ValueKey('memory_synced_photo_${onB.id}'));
        expect(imageFinder, findsOneWidget);
        expect(tester.widget<Image>(imageFinder).image, isA<MemoryImage>());
        expect(find.textContaining('sem nuvem'), findsNothing);
      },
    );
  });

  group('Etapa 7 — Humor/Vibe do Dia + Marcos Automáticos & Sugestão Segura da Wishlist', () {
    test(
      '1. Humor/Vibe do Dia sincroniza em tempo real entre os dois aparelhos, trunca frase em 80 chars e bloqueia escrita em UID alheio',
      () async {
        final cloudBus = _FakeCoupleFirestoreBus();
        addTearDown(cloudBus.dispose);
        final deviceA = CoupleExperienceController(
          repository: _FakeCoupleExperienceRepo(cloudBus),
          memoriesRepository: _FakeMemoriesRepo(cloudBus),
          listsAndWishlistRepository: _FakeListsAndWishlistRepo(),
          activitiesRepository: _FakeActivitiesRepo(),
        );
        final deviceB = CoupleExperienceController(
          repository: _FakeCoupleExperienceRepo(cloudBus),
          memoriesRepository: _FakeMemoriesRepo(cloudBus),
          listsAndWishlistRepository: _FakeListsAndWishlistRepo(),
          activitiesRepository: _FakeActivitiesRepo(),
        );
        addTearDown(deviceA.dispose);
        addTearDown(deviceB.dispose);

        deviceA.bindAuthenticatedSession(
          userUid: 'uid_roberth',
          coupleId: 'couple_real_99',
          partnerUid: 'uid_juciele',
          coupleRelationshipStartDate: '2024-06-12',
        );
        deviceB.bindAuthenticatedSession(
          userUid: 'uid_juciele',
          coupleId: 'couple_real_99',
          partnerUid: 'uid_roberth',
          coupleRelationshipStartDate: '2024-06-12',
        );
        await Future<void>.delayed(Duration.zero);

        // Bloqueia tentativa de Roberth gravar no documento de Juciele
        expect(
          () => deviceA.updateMyDailyVibe(
            actorUid: 'uid_juciele',
            mood: DailyMoodOption.excited,
          ),
          throwsStateError,
        );

        // Roberth atualiza sua própria vibe + frase curta
        final longNote = 'Chegando em casa com pizza quentinha! ' * 3;
        final savedVibe = await deviceA.updateMyDailyVibe(
          actorUid: 'uid_roberth',
          mood: DailyMoodOption.missingPartner,
          note: longNote,
        );
        await Future<void>.delayed(Duration.zero);

        expect(savedVibe.note.length, 80);
        const allowedVibeKeys = {
          'moodKey',
          'emoji',
          'label',
          'note',
          'updatedAt',
        };
        final vibeMap = savedVibe.toFirestoreMap();
        expect(allowedVibeKeys.containsAll(vibeMap.keys), isTrue);
        expect(vibeMap['moodKey'], 'com_saudade');

        // Aparelho B (Juciele) recebe o humor de Roberth em tempo real
        final onB = deviceB.dailyVibeFor('uid_roberth');
        expect(onB, isNotNull);
        expect(onB!.label, 'Com saudade');
        expect(onB.emoji, '🥹');
        expect(onB.note.length, 80);
      },
    );

    test(
      '2. Marcos automáticos calculam múltiplos de 100 dias, aniversário de namoro e aniversários dos perfis + sugestões da Wishlist filtram estritamente !isReserved',
      () async {
        final exp = CoupleExperienceController();
        addTearDown(exp.dispose);

        // Data de início: 01/01/2025 -> em 16/09/2025 são 258 dias juntos
        // Próximo múltiplo de 100 dias = 300 dias (28/10/2025, faltam 42 dias)
        // Próximo aniversário de namoro = 1 ano (01/01/2026, faltam 107 dias)
        await exp.setRelationshipStartDate(
          date: DateTime(2025, 1, 1),
          actorUid: 'uid_roberth',
        );
        exp.setMemberBirthDate(
          memberUid: 'uid_juciele',
          birthDateIso: '1998-10-05', // Aniversário em 05/10/2025 (faltam 19 dias)
        );

        final refNow = DateTime(2025, 9, 16);
        final milestones = exp.upcomingAutomaticMilestones(
          viewerUid: 'uid_roberth',
          partnerUid: 'uid_juciele',
          viewerName: 'Roberth',
          partnerName: 'Juciele',
          now: refNow,
        );

        expect(milestones.length, greaterThanOrEqualTo(3));
        // 1º mais próximo: Aniversário de Juciele (19 dias)
        expect(milestones[0].title, 'Aniversário de Juciele');
        expect(milestones[0].daysUntil, 19);
        // 2º: 300 dias juntos (42 dias — múltiplo de 100!)
        expect(milestones[1].title, '300 dias juntos');
        expect(milestones[1].daysUntil, 42);
        // 3º: 1 ano de namoro (107 dias)
        expect(milestones[2].title, '1 ano de namoro');
        expect(milestones[2].daysUntil, 107);

        // Sugestões da Wishlist do parceiro: filtra estritamente ownerUid == partnerUid && !isReserved
        final wishAvailable = await exp.saveWishlistItem(
          title: 'Perfume Floral',
          priority: WishlistPriority.high,
          estimatedPrice: 320.0,
          actorUid: 'uid_juciele',
          actorName: 'Juciele',
        );
        final wishReserved = await exp.saveWishlistItem(
          title: 'Bolsa Surpresa',
          priority: WishlistPriority.high,
          estimatedPrice: 450.0,
          actorUid: 'uid_juciele',
          actorName: 'Juciele',
        );
        // Meu próprio desejo (não deve aparecer nas sugestões para presentear o par)
        await exp.saveWishlistItem(
          title: 'Controle Sem Fio',
          priority: WishlistPriority.high,
          actorUid: 'uid_roberth',
          actorName: 'Roberth',
        );

        // Reserva secretamente `wishReserved`
        await exp.reserveWishSecretly(
          wishId: wishReserved.id,
          reserverUid: 'uid_roberth',
        );

        final suggestionsForRoberth = exp.unreservedPartnerWishlistSuggestions(
          viewerUid: 'uid_roberth',
          partnerUid: 'uid_juciele',
        );
        expect(suggestionsForRoberth.map((w) => w.id).toList(), [wishAvailable.id]);
        expect(
          suggestionsForRoberth.any((w) => w.id == wishReserved.id),
          isFalse,
        );
      },
    );
  });

  group('Etapa 2 — 7. Trilha Sonora de Vocês (Spotify)', () {
    test('normaliza URL do Spotify e converte para URI nativa spotify:', () {
      expect(
        SoundtrackTrackModel.buildSpotifyUrl(
          rawUrl: 'https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC?si=abc',
          title: 'Never Gonna Give You Up',
          artist: 'Rick Astley',
        ),
        'https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC?si=abc',
      );

      expect(
        SoundtrackTrackModel.buildSpotifyUrl(
          rawUrl: 'spotify:track:4uLU6hMCjMI75M1A2tKUQC',
          title: 'Never Gonna Give You Up',
          artist: 'Rick Astley',
        ),
        'spotify:track:4uLU6hMCjMI75M1A2tKUQC',
      );

      expect(
        SoundtrackTrackModel.buildSpotifyUrl(
          rawUrl: '',
          title: 'Ainda Bem',
          artist: 'Marisa Monte',
        ),
        'https://open.spotify.com/search/Ainda%20Bem%20Marisa%20Monte',
      );

      expect(
        SoundtrackTrackModel.toNativeSpotifyUri(
          'https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC?si=xyz',
        )?.toString(),
        'spotify:track:4uLU6hMCjMI75M1A2tKUQC',
      );

      expect(
        SoundtrackTrackModel.toNativeSpotifyUri(
          'https://open.spotify.com/search/Ainda%20Bem',
        )?.toString(),
        'spotify:search:Ainda%20Bem',
      );

      expect(
        SoundtrackTrackModel.toNativeSpotifyUri('https://example.com/music'),
        isNull,
      );
    });

    test('adiciona, destaca e remove faixas na Trilha Sonora em modo preview e autenticado', () async {
      final bus = _FakeCoupleFirestoreBus();
      addTearDown(bus.dispose);

      final exp = CoupleExperienceController(
        repository: _FakeCoupleExperienceRepo(bus),
        memoriesRepository: _FakeMemoriesRepo(bus),
        listsAndWishlistRepository: _FakeListsAndWishlistRepo(),
        activitiesRepository: _FakeActivitiesRepo(),
      );
      addTearDown(exp.dispose);

      exp.bindAuthenticatedSession(
        userUid: 'uid_roberth',
        coupleId: 'couple_soundtrack_1',
        partnerUid: 'uid_juciele',
        coupleRelationshipStartDate: '2023-05-10',
      );
      await Future<void>.delayed(Duration.zero);

      expect(exp.soundtrackTracks, isEmpty);
      expect(exp.featuredSoundtrackTrack, isNull);

      final first = await exp.addSoundtrackTrack(
        title: 'Ainda Bem',
        artist: 'Marisa Monte',
        dedicationNote: 'Nossa música de domingo',
        addedByUid: 'uid_roberth',
        addedByName: 'Roberth',
        now: DateTime(2026, 12, 4, 20, 0),
      );
      await Future<void>.delayed(Duration.zero);

      expect(exp.soundtrackTracks, hasLength(1));
      expect(exp.featuredSoundtrackTrack?.id, first.id);
      expect(
        first.spotifyUrl,
        'https://open.spotify.com/search/Ainda%20Bem%20Marisa%20Monte',
      );

      final second = await exp.addSoundtrackTrack(
        title: 'Partilhar',
        artist: 'Rubel',
        rawSpotifyUrl: 'https://open.spotify.com/track/1234567890abcdef',
        dedicationNote: 'Para nossa próxima viagem',
        addedByUid: 'uid_juciele',
        addedByName: 'Juciele',
        now: DateTime(2026, 12, 4, 21, 0),
      );
      await Future<void>.delayed(Duration.zero);

      expect(exp.soundtrackTracks, hasLength(2));
      expect(exp.featuredSoundtrackTrack?.id, second.id);

      await exp.deleteSoundtrackTrack(second.id);
      await Future<void>.delayed(Duration.zero);

      expect(exp.soundtrackTracks, hasLength(1));
      expect(exp.featuredSoundtrackTrack?.id, first.id);
    });

    test('OUR AI gera e persiste aiMeaningSummary na Trilha Sonora com cache e fallback offline', () async {
      final bus = _FakeCoupleFirestoreBus();
      addTearDown(bus.dispose);

      final fakeGateway = _FakeSoundtrackGateway();
      final exp = CoupleExperienceController(
        repository: _FakeCoupleExperienceRepo(bus),
        memoriesRepository: _FakeMemoriesRepo(bus),
        listsAndWishlistRepository: _FakeListsAndWishlistRepo(),
        activitiesRepository: _FakeActivitiesRepo(),
        soundtrackAiService: SoundtrackAiMeaningService(gateway: fakeGateway),
      );
      addTearDown(exp.dispose);

      exp.bindAuthenticatedSession(
        userUid: 'uid_roberth',
        coupleId: 'couple_soundtrack_ai',
        partnerUid: 'uid_juciele',
        coupleRelationshipStartDate: '2023-05-10',
      );
      await Future<void>.delayed(Duration.zero);

      final track = await exp.addSoundtrackTrack(
        title: 'Ainda Bem',
        artist: 'Marisa Monte',
        dedicationNote: 'Nossa canção',
        addedByUid: 'uid_roberth',
        addedByName: 'Roberth',
        now: DateTime(2026, 12, 4, 22, 0),
      );
      await Future<void>.delayed(Duration.zero);

      expect(fakeGateway.calls, 1);
      expect(
        exp.featuredSoundtrackTrack?.aiMeaningSummary,
        contains('celebra o encontro'),
      );

      // Segunda consulta deve reutilizar o campo salvo sem gastar requisição de IA.
      final cachedResult = await exp.ensureSoundtrackTrackMeaning(
        exp.featuredSoundtrackTrack!,
      );
      expect(cachedResult.fromAi, isTrue);
      expect(fakeGateway.calls, 1);

      // Modo offline (falha no gateway) retorna fallback elegante sem sobrescrever.
      fakeGateway.shouldFail = true;
      final offlineTrack = SoundtrackTrackModel(
        id: 'track_offline',
        coupleId: 'couple_soundtrack_ai',
        title: 'Partilhar',
        artist: 'Rubel',
        spotifyUrl: 'https://open.spotify.com/search/Partilhar%20Rubel',
        addedByUid: 'uid_juciele',
        addedByName: 'Juciele',
        createdAt: DateTime(2026, 12, 4, 22, 5),
      );
      final offlineResult = await exp.ensureSoundtrackTrackMeaning(offlineTrack);
      expect(offlineResult.fromAi, isFalse);
      expect(offlineResult.summary, contains('Partilhar'));
      expect(track.id, isNotEmpty);
    });
  });

  group('Etapa 2 — 8. Foto de Perfil (256x256) e CoupleAvatarWidget', () {
    test('ImageSyncCodec comprime avatar <= 256px e < 35 KB e reutiliza cache de MemoryImage', () async {
      ImageSyncCodec.clearCache();
      final png = await _buildTestPhotoPng(800, 600);
      final compressed = await ImageSyncCodec.compressAvatarBytesForFirestore(png);

      expect(compressed.width, lessThanOrEqualTo(256));
      expect(compressed.height, lessThanOrEqualTo(256));
      expect(compressed.byteLength, lessThanOrEqualTo(35 * 1024));

      final p1 = ImageSyncCodec.cachedAvatarProvider(
        cacheKey: 'user_1',
        avatarBase64: compressed.base64Data,
      );
      final p2 = ImageSyncCodec.cachedAvatarProvider(
        cacheKey: 'user_1',
        avatarBase64: compressed.base64Data,
      );
      expect(p1, isNotNull);
      expect(identical(p1, p2), isTrue);
    });

    testWidgets('CoupleAvatarWidget exibe foto real ou iniciais com moldura luminosa opcional', (tester) async {
      final compressed = await tester.runAsync(() async {
        final png = await _buildTestPhotoPng(128, 128);
        return ImageSyncCodec.compressAvatarBytesForFirestore(png);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Column(
              children: [
                CoupleAvatarWidget(
                  key: const ValueKey('avatar_with_photo'),
                  cacheKey: 'u1',
                  initials: 'RO',
                  avatarBase64: compressed!.base64Data,
                  showLuminousFrame: true,
                ),
                CoupleAvatarWidget(
                  key: const ValueKey('avatar_fallback'),
                  cacheKey: 'u2',
                  initials: 'JU',
                  isBlueTheme: false,
                ),
              ],
            ),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('avatar_with_photo')),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('avatar_fallback')),
          matching: find.text('JU'),
        ),
        findsOneWidget,
      );
    });
  });

  group('Etapa 2 — 9. Níveis de Sintonia, Aurora Boreal e Novos Toques Fantasma', () {
    test('calcula os 4 níveis de sintonia corretamente (0, 50, 100 e 200 pts)', () {
      final lvl1 = SyncLevelInfo.fromPoints(0);
      expect(lvl1.level, 1);
      expect(lvl1.title, 'Faísca');
      expect(lvl1.hasAvatarFrames, isFalse);
      expect(lvl1.hasAdvancedPulseTouches, isFalse);
      expect(lvl1.hasStamps, isFalse);
      expect(lvl1.hasAuroraTheme, isFalse);
      expect(lvl1.pointsNeededForAurora, 200);

      final lvl2 = SyncLevelInfo.fromPoints(50);
      expect(lvl2.level, 2);
      expect(lvl2.title, 'Conexão');
      expect(lvl2.hasAvatarFrames, isTrue);
      expect(lvl2.hasAdvancedPulseTouches, isTrue);
      expect(lvl2.hasStamps, isFalse);
      expect(lvl2.hasAuroraTheme, isFalse);
      expect(lvl2.pointsNeededForAurora, 150);

      final lvl3 = SyncLevelInfo.fromPoints(100);
      expect(lvl3.level, 3);
      expect(lvl3.title, 'Cumplicidade');
      expect(lvl3.hasAvatarFrames, isTrue);
      expect(lvl3.hasAdvancedPulseTouches, isTrue);
      expect(lvl3.hasStamps, isTrue);
      expect(lvl3.hasAuroraTheme, isFalse);
      expect(lvl3.pointsNeededForAurora, 100);

      final lvl4 = SyncLevelInfo.fromPoints(200);
      expect(lvl4.level, 4);
      expect(lvl4.title, 'Sintonia Máxima');
      expect(lvl4.hasAvatarFrames, isTrue);
      expect(lvl4.hasAdvancedPulseTouches, isTrue);
      expect(lvl4.hasStamps, isTrue);
      expect(lvl4.hasAuroraTheme, isTrue);
      expect(lvl4.pointsNeededForAurora, 0);
    });

    test('Tema Aurora Boreal aplica paleta oficial e persiste no AppThemeController', () {
      AppThemeController.instance.resetToDefault(clearStorage: false);
      expect(AppTheme.auroraTheme.scaffoldBackgroundColor, const Color(0xFF050B14));
      expect(AppTheme.auroraTheme.colorScheme.surfaceContainer, const Color(0xFF0C1726));
      expect(AppTheme.auroraTheme.colorScheme.primary, const Color(0xFF2DD4BF));
      expect(AppTheme.auroraTheme.colorScheme.secondary, const Color(0xFFA855F7));
      expect(AppColors.auroraBorder, const Color(0xFF1E344D));

      AppThemeController.instance.setVisualTheme(
        AppVisualTheme.aurora,
        persist: false,
      );
      expect(AppThemeController.instance.isAurora, isTrue);
      expect(AppThemeController.instance.themeMode, ThemeMode.dark);
      AppThemeController.instance.resetToDefault(clearStorage: false);
    });

    test('Toque Fantasma suporta padrões sos e triple_kiss além de heartbeat', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final sos = await exp.sendPulseTouch(
        fromUid: 'uid_a',
        fromName: 'Roberth',
        toUid: 'uid_b',
        type: 'sos',
      );
      expect(sos.type, 'sos');

      final kiss = await exp.sendPulseTouch(
        fromUid: 'uid_b',
        fromName: 'Juciele',
        toUid: 'uid_a',
        type: 'triple_kiss',
      );
      expect(kiss.type, 'triple_kiss');
    });
  });

  group('Etapa 2 — 10. Prévia Spotify (30s) e Enfeites Natalinos', () {
    test('SoundtrackPreviewService extrai trackId e previewUrl do embed HTML e persiste no modelo', () {
      expect(
        SoundtrackPreviewService.extractTrackId(
          'https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC?si=123',
        ),
        '4uLU6hMCjMI75M1A2tKUQC',
      );
      expect(
        SoundtrackPreviewService.extractTrackId('spotify:track:abc123XYZ'),
        'abc123XYZ',
      );
      expect(
        SoundtrackPreviewService.extractPreviewUrlFromEmbedHtml(
          r'{"audioPreview":{"url":"https:\/\/p.scdn.co\/mp3-preview\/999abc?cid=1"}}',
        ),
        'https://p.scdn.co/mp3-preview/999abc?cid=1',
      );

      final track = SoundtrackTrackModel(
        id: 't_prev_1',
        coupleId: 'c1',
        title: 'Ainda Bem',
        artist: 'Marisa Monte',
        spotifyUrl: 'https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC',
        previewAudioUrl: 'https://p.scdn.co/mp3-preview/999abc',
        coverUrl: 'https://i.scdn.co/image/cover123',
        addedByUid: 'u1',
        addedByName: 'Roberth',
        createdAt: DateTime(2026, 12, 4),
      );
      final restored = SoundtrackTrackModel.fromFirestore(
        track.id,
        track.toRestMap(),
      );
      expect(restored.previewAudioUrl, 'https://p.scdn.co/mp3-preview/999abc');
      expect(restored.coverUrl, 'https://i.scdn.co/image/cover123');
    });

    testWidgets('ChristmasBallonAccent e ChristmasButtonAccent exibem enfeites apenas no tema Natalino', (tester) async {
      AppThemeController.instance.setVisualTheme(
        AppVisualTheme.christmas,
        persist: false,
      );
      addTearDown(
        () => AppThemeController.instance.resetToDefault(clearStorage: false),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.christmasTheme,
          home: const Scaffold(
            body: Column(
              children: [
                ChristmasBallonAccent(
                  child: SizedBox(width: 120, height: 40),
                ),
                ChristmasButtonAccent(
                  child: Text('Botão Natal'),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('🎄'), findsOneWidget);
      expect(find.text('❄️'), findsOneWidget);

      AppThemeController.instance.setVisualTheme(
        AppVisualTheme.dark,
        persist: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: Column(
              children: [
                ChristmasBallonAccent(
                  child: SizedBox(width: 120, height: 40),
                ),
                ChristmasButtonAccent(
                  child: Text('Botão Dark'),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('🎄'), findsNothing);
      expect(find.text('❄️'), findsNothing);
    });
  });

  group('Etapa 2 — 11. Economia Dual, +25 pts Pergunta do Dia e Casa 2D Pixel Art', () {
    test('Pergunta do Dia rende +25 pts ao ser respondida pelos dois e loja desconta apenas availableSyncPoints', () async {
      expect(kCoupleHouseCatalog.length, greaterThanOrEqualTo(24));
      expect(
        kCoupleHouseCatalog.where((i) => i.isChristmasItem).length,
        greaterThanOrEqualTo(3),
      );

      final bus = _FakeCoupleFirestoreBus();
      addTearDown(bus.dispose);

      final exp = CoupleExperienceController(
        repository: _FakeCoupleExperienceRepo(bus),
        memoriesRepository: _FakeMemoriesRepo(bus),
        listsAndWishlistRepository: _FakeListsAndWishlistRepo(),
        activitiesRepository: _FakeActivitiesRepo(),
      );
      addTearDown(exp.dispose);

      exp.bindAuthenticatedSession(
        userUid: 'uid_a',
        coupleId: 'couple_tree_1',
        partnerUid: 'uid_b',
        coupleRelationshipStartDate: '2023-05-10',
      );
      await Future<void>.delayed(Duration.zero);

      // 1o parceiro responde -> mantém 40 pts iniciais
      final firstAns = await exp.submitDailyQuestionAnswer(
        actorUid: 'uid_a',
        actorName: 'Roberth',
        partnerUid: 'uid_b',
        answerText: 'Nosso primeiro café juntos.',
        dateKey: '2026-12-04',
      );
      await Future<void>.delayed(Duration.zero);
      expect(firstAns.pointsAwarded, isFalse);
      expect(exp.syncPoints, 40);

      // Bloqueia compra de item Nível 2 enquanto está no Nível 1 (40 pts)
      final lvl2Item =
          kCoupleHouseCatalog.firstWhere((i) => i.id == 'bed_double_pink');
      final blocked = await exp.buyTreeItem(lvl2Item, actorUid: 'uid_a');
      expect(blocked, isFalse);

      // 2o parceiro responde -> +25 pts (40 + 25 = 65 pts, Nível 2!)
      final secondAns = await exp.submitDailyQuestionAnswer(
        actorUid: 'uid_b',
        actorName: 'Juciele',
        partnerUid: 'uid_a',
        answerText: 'Aquele passeio na chuva.',
        dateKey: '2026-12-04',
      );
      await Future<void>.delayed(Duration.zero);
      expect(secondAns.pointsAwarded, isTrue);
      expect(exp.syncPoints, 65);
      expect(exp.availableSyncPoints, 65);

      // Compra item Nível 1 (30 pts) -> syncPoints permanece 65, availableSyncPoints cai para 35
      final bedItem =
          kCoupleHouseCatalog.firstWhere((i) => i.id == 'bed_double_blue');
      final bought = await exp.buyTreeItem(bedItem, actorUid: 'uid_a');
      expect(bought, isTrue);
      expect(exp.syncPoints, 65);
      expect(exp.availableSyncPoints, 35);
      expect(exp.treeCustomization.isEquipped('bed_double_blue'), isTrue);
    });

    testWidgets('SyncLevelsScreen exibe Casa 2D Pixel Art, bonequinhos vivos, editor e entrega de móvel', (tester) async {
      final ws = CoupleWorkspaceController();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: SyncLevelsScreen(controller: ws),
        ),
      );
      await tester.pump();

      expect(find.text('Níveis & Nossa Casa'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('couple_house_2d_stage')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('house_2d_hud_hint')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('house_wall_couple_photos')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('open_character_editor_btn')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('wallet_available_points')), findsOneWidget);

      // Abre o editor de bonequinho pixel art
      await tester.tap(find.byKey(const ValueKey('open_character_editor_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.byKey(const ValueKey('character_editor_preview')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('save_character_config_btn')),
        findsOneWidget,
      );
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Prévia e compra de móvel na loja
      final bedFinder = find.byKey(const ValueKey('house_item_bed_double_blue'));
      await tester.scrollUntilVisible(
        bedFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text('Cama de Casal Azul'), findsOneWidget);

      await tester.tap(bedFinder);
      await tester.pump();
      final previewBannerFinder = find.byKey(
        const ValueKey('tree_live_preview_banner'),
      );
      await tester.scrollUntilVisible(
        previewBannerFinder,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(previewBannerFinder, findsOneWidget);

      // Compra o móvel pela prévia e dispara animação de entrega
      await tester.tap(find.text('Comprar (30 pts)'));
      await tester.pump();
      expect(ws.coupleExperienceController.availableSyncPoints, 10);
      expect(
        ws.coupleExperienceController.treeCustomization.isEquipped('bed_double_blue'),
        isTrue,
      );

      // Botão "Mover Móveis" ativa o modo de grid
      final moveBtnFinder =
          find.byKey(const ValueKey('toggle_move_furniture_btn'));
      await tester.scrollUntilVisible(
        moveBtnFinder,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(moveBtnFinder, findsOneWidget);
      await tester.tap(moveBtnFinder);
      await tester.pump();
      expect(find.text('Concluir'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      ws.dispose();
    });

    test('moveHouseFurniture e storeHouseFurniture validam grid e serializam placedFurniture', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      expect(isHouseTileValid(11, 7, isWallItem: false), isTrue);
      expect(isHouseTileValid(0, 0, isWallItem: false), isFalse);
      expect(isHouseTileValid(2, 4, isWallItem: true), isTrue);
      // Cerca/balaustrada (row 3) e parede divisória (col 6, row 5) são bloqueadas
      expect(isHouseTileValid(12, 3, isWallItem: false), isFalse);
      expect(isHouseTileValid(6, 5, isWallItem: false), isFalse);

      // Móvel 2x2 (bed_double_blue) não pode atravessar a parede divisória (col=5..6) nem sobrepor criado-mudo (3,5)
      final doubleBed = findHouseItemById('bed_double_blue')!;
      expect(
        exp.treeCustomization.canPlaceItemAt(doubleBed, 5, 5, level: 1),
        isFalse,
      );
      expect(
        exp.treeCustomization.canPlaceItemAt(doubleBed, 2, 5, level: 1),
        isFalse,
      );
      expect(
        exp.treeCustomization.canPlaceItemAt(doubleBed, 1, 5, level: 1),
        isTrue,
      );

      await exp.moveHouseFurniture('table_small_starter', 9, 8, actorUid: 'u1');
      final tableItem = findHouseItemById('table_small_starter')!;
      expect(exp.treeCustomization.tileForItem(tableItem), (9, 8));

      final roundTrip = CoupleHouseStateModel.fromFirestore(
        exp.treeCustomization.toRestMap(),
      );
      expect(roundTrip.tileForItem(tableItem), (9, 8));

      await exp.storeHouseFurniture('table_small_starter', actorUid: 'u1');
      expect(exp.treeCustomization.isEquipped('table_small_starter'), isFalse);
    });

    test('walkableGrid bloqueia cerca/móveis e findTilePath obriga passagem pela escada central', () {
      final state = CoupleHouseStateModel.defaults();
      final walkable = buildWalkableGrid(state, level: 1);

      // Cerca (row 3, col 12) bloqueada; escada central (row 3, col 9..10) liberada
      expect(walkable[3][12], isFalse);
      expect(walkable[3][9], isTrue);
      expect(walkable[3][10], isTrue);
      // Mesa inicial em (11..12, 7) bloqueia movimento; tapete em (13, 8) é caminhável
      expect(walkable[7][11], isFalse);
      expect(walkable[8][13], isTrue);

      // Rota do Hall Superior (12, 2) até a Sala (12, 6) DEVE atravessar a escada (col 9 ou 10, row 3)
      final path = findTilePath(walkable, (12, 2), (12, 6));
      expect(path, isNotEmpty);
      expect(path.last, (12, 6));
      expect(path.any((p) => p.$2 == 3 && (p.$1 == 9 || p.$1 == 10)), isTrue);
      // Nenhum passo da rota pisa em célula não-caminhável
      for (final step in path) {
        expect(walkable[step.$2][step.$1], isTrue);
      }
    });
  });

  group('Etapa 2 — 12. Limite Diário de 3 Desafios e Avatar do Parceiro', () {
    test('bloqueia 4o desafio no mesmo dia e libera na virada do dia', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final day1 = DateTime(2026, 12, 4, 14, 0);
      for (var i = 0; i < 3; i++) {
        final c = await exp.createFlashChallenge(
          actorUid: 'uid_a',
          customTitle: 'Missão $i',
          now: day1.add(Duration(minutes: i)),
        );
        await exp.completeFlashChallenge(
          challengeId: c.id,
          actorUid: 'uid_a',
          now: day1.add(Duration(minutes: i, seconds: 30)),
        );
      }

      expect(exp.flashChallengesCompletedTodayCount(now: day1), 3);
      expect(exp.canCreateFlashChallengeToday(now: day1), isFalse);
      expect(exp.syncPoints, 70);

      await expectLater(
        () => exp.createFlashChallenge(actorUid: 'uid_a', now: day1),
        throwsA(isA<StateError>()),
      );

      // Na virada do dia (00:00 do dia seguinte), volta a permitir!
      final day2 = DateTime(2026, 12, 5, 0, 5);
      expect(exp.flashChallengesCompletedTodayCount(now: day2), 0);
      expect(exp.canCreateFlashChallengeToday(now: day2), isTrue);
      final nextChallenge =
          await exp.createFlashChallenge(actorUid: 'uid_a', now: day2);
      expect(nextChallenge.title, isNotEmpty);
    });

    testWidgets('FlashChallengeCard exibe Hoje: X/3 concluídos e bloqueia ao atingir 3/3', (tester) async {
      final ws = CoupleWorkspaceController();
      final now = DateTime.now();
      for (var i = 0; i < 3; i++) {
        final c = await ws.coupleExperienceController.createFlashChallenge(
          actorUid: ws.activeViewer.uid,
          customTitle: 'Desafio $i',
          now: now.add(Duration(milliseconds: i)),
        );
        await ws.coupleExperienceController.completeFlashChallenge(
          challengeId: c.id,
          actorUid: ws.activeViewer.uid,
          now: now.add(Duration(milliseconds: i + 10)),
        );
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: FlashChallengeCard(controller: ws),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Hoje: 3/3 concluídos'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('flash_daily_limit_msg')),
        findsOneWidget,
      );
      final btn = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey('draw_flash_challenge_btn')),
      );
      expect(btn.onPressed, isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      ws.dispose();
    });

    test('CoupleWorkspaceController sincroniza avatarBase64 do parceiro via /users/{uid}', () async {
      final repo = InMemoryCoupleAuthRepository();

      await repo.signUp(
        displayName: 'Roberth',
        email: 'roberth@ourspace.app',
        password: 'Password#123',
        partnerTheme: 'blue',
      );
      final space = await repo.createCoupleSpace(spaceName: 'Nosso Espaço');
      final invite = await repo.generateInviteCode();

      await repo.signOut();
      await repo.signUp(
        displayName: 'Juciele',
        email: 'juciele@ourspace.app',
        password: 'Password#123',
        partnerTheme: 'pink',
      );
      await repo.joinCoupleWithInvite(inviteCode: invite.code);
      await repo.updateAvatarBase64('fake_partner_avatar_b64');

      // Roberth loga e deve enxergar avatarBase64 da Juciele via watchUserProfileById
      await repo.signOut();
      await repo.signIn(
        email: 'roberth@ourspace.app',
        password: 'Password#123',
      );

      final ws = CoupleWorkspaceController(repository: repo);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(ws.coupleSpace?.coupleId, space.coupleId);
      expect(ws.otherPartnerProfile.displayName, 'Juciele');
      expect(ws.otherPartnerProfile.avatarBase64, 'fake_partner_avatar_b64');
      expect(ws.pinkPartnerProfile.avatarBase64, 'fake_partner_avatar_b64');

      ws.dispose();
    });
  });
}

Future<Uint8List> _buildTestPhotoPng(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final rnd = math.Random(42);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(width.toDouble(), height.toDouble()),
        const [Color(0xFF397BFA), Color(0xFFF078B5)],
      ),
  );
  for (var i = 0; i < 600; i++) {
    canvas.drawCircle(
      Offset(rnd.nextDouble() * width, rnd.nextDouble() * height),
      4 + rnd.nextDouble() * 30,
      Paint()..color = Color(0xFF000000 | rnd.nextInt(0xFFFFFF)),
    );
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

class _FakeCoupleFirestoreBus {
  final Map<String, Map<String, dynamic>> memoriesById = {};
  final Map<String, Map<String, dynamic>> dailyQuestionsByDate = {};
  final Map<String, Map<String, dynamic>> dailyVibesByUid = {};
  final Map<String, Map<String, dynamic>> soundtrackById = {};
  CoupleHouseStateModel treeCustomization =
      CoupleHouseStateModel.defaults();
  final StreamController<void> _changes = StreamController<void>.broadcast();
  bool failWrites = false;

  Stream<void> get onChanged => _changes.stream;

  void notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void dispose() {
    _changes.close();
  }
}

class _FakeMemoriesRepo extends MemoriesRepository {
  _FakeMemoriesRepo(this.bus);
  final _FakeCoupleFirestoreBus bus;

  @override
  Stream<List<CoupleMemoryModel>> watchMemories({
    required String coupleId,
    required String currentUid,
  }) {
    List<CoupleMemoryModel> current() {
      return bus.memoriesById.entries
          .map((e) => CoupleMemoryModel.fromFirestore(e.key, e.value))
          .where(
            (m) =>
                m.audit.visibility == VisibilityScope.shared ||
                m.audit.ownerUid == currentUid,
          )
          .toList();
    }

    return Stream<List<CoupleMemoryModel>>.multi((ctrl) {
      ctrl.add(current());
      final sub = bus.onChanged.listen((_) => ctrl.add(current()));
      ctrl.onCancel = sub.cancel;
    });
  }

  @override
  Future<void> saveMemory({
    required String coupleId,
    required CoupleMemoryModel memory,
  }) async {
    if (bus.failWrites) {
      throw StateError('Permissão negada simulada ao salvar memória.');
    }
    final payload = memory.toFirestoreMap(coupleId: coupleId);
    // Simula exatamente a exigência de hasValidScopedBaseOnCreate(coupleId) no Firestore Rules
    if (payload['coupleId'] != coupleId) {
      throw StateError('coupleId ausente ou inválido no payload de memória.');
    }
    bus.memoriesById[memory.id] = payload;
    bus.notify();
  }
}

class _FakeCoupleExperienceRepo extends CoupleExperienceRepository {
  _FakeCoupleExperienceRepo(this.bus);
  final _FakeCoupleFirestoreBus bus;

  @override
  Stream<HomeLayoutConfig> watchHomeLayout(String uid) =>
      Stream.value(HomeLayoutConfig.defaults());

  @override
  Stream<PartnerPrivateGuideNotesModel> watchPartnerPrivateNotes(String uid) =>
      Stream.value(PartnerPrivateGuideNotesModel.empty(uid));

  @override
  Stream<List<SpecialDateModel>> watchSpecialDates({
    required String coupleId,
    required String currentUid,
  }) =>
      Stream.value(const []);

  @override
  Stream<PartnerSharedGuideModel?> watchPartnerSharedGuide({
    required String coupleId,
    required String ownerUid,
  }) =>
      Stream.value(null);

  @override
  Stream<List<DailyQuestionSessionModel>> watchDailyQuestions(String coupleId) {
    List<DailyQuestionSessionModel> current() {
      return bus.dailyQuestionsByDate.entries
          .map((e) => DailyQuestionSessionModel.fromFirestore(e.key, e.value))
          .toList();
    }

    return Stream<List<DailyQuestionSessionModel>>.multi((ctrl) {
      ctrl.add(current());
      final sub = bus.onChanged.listen((_) => ctrl.add(current()));
      ctrl.onCancel = sub.cancel;
    });
  }

  @override
  Stream<List<DailyVibeModel>> watchDailyVibes(String coupleId) {
    List<DailyVibeModel> current() {
      return bus.dailyVibesByUid.entries
          .map((e) => DailyVibeModel.fromFirestore(e.key, e.value))
          .toList();
    }

    return Stream<List<DailyVibeModel>>.multi((ctrl) {
      ctrl.add(current());
      final sub = bus.onChanged.listen((_) => ctrl.add(current()));
      ctrl.onCancel = sub.cancel;
    });
  }

  @override
  Future<void> saveDailyVibe({
    required String coupleId,
    required DailyVibeModel vibe,
  }) async {
    if (bus.failWrites) {
      throw StateError('Permissão negada simulada ao salvar humor do dia.');
    }
    bus.dailyVibesByUid[vibe.memberUid] = vibe.toFirestoreMap();
    bus.notify();
  }

  @override
  Future<void> upsertDailyQuestionAnswer({
    required String coupleId,
    required DailyQuestionSessionModel session,
    required String actorUid,
    required DailyQuestionAnswer answer,
    bool? actorConsent,
  }) async {
    if (bus.failWrites) {
      throw StateError('Permissão negada simulada na Pergunta Diária.');
    }
    if (session.coupleId != coupleId) {
      throw StateError('coupleId divergente na Pergunta Diária.');
    }
    // Simula SetOptions(merge: true) do Firestore mesclando answers.<actorUid> sem apagar o par
    final prev = Map<String, dynamic>.from(
      bus.dailyQuestionsByDate[session.dateKey] ?? const <String, dynamic>{},
    );
    final mergedAnswers = Map<String, dynamic>.from(
      prev['answers'] as Map? ?? const <String, dynamic>{},
    )..[actorUid] = answer.toFirestoreMap();
    final mergedConsents = Map<String, dynamic>.from(
      prev['intimateConsentByUid'] as Map? ?? const <String, dynamic>{},
    );
    if (actorConsent != null) {
      mergedConsents[actorUid] = actorConsent;
    }
    bus.dailyQuestionsByDate[session.dateKey] = {
      'dateKey': session.dateKey,
      'coupleId': coupleId,
      'questionId': session.questionId,
      'category': session.category.firestoreValue,
      'questionText': session.questionText,
      'skipCount': session.skipCount,
      'skippedQuestionIds': session.skippedQuestionIds,
      'answers': mergedAnswers,
      'intimateConsentByUid': mergedConsents,
      'pointsAwarded': session.pointsAwarded,
      'updatedBy': actorUid,
      'updatedAt': session.updatedAt.toIso8601String(),
    };
    bus.notify();
  }

  @override
  Stream<List<SoundtrackTrackModel>> watchSoundtrack(String coupleId) {
    List<SoundtrackTrackModel> current() {
      final list = bus.soundtrackById.entries
          .map((e) => SoundtrackTrackModel.fromFirestore(e.key, e.value))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    }

    return Stream<List<SoundtrackTrackModel>>.multi((ctrl) {
      ctrl.add(current());
      final sub = bus.onChanged.listen((_) => ctrl.add(current()));
      ctrl.onCancel = sub.cancel;
    });
  }

  @override
  Future<void> saveSoundtrackTrack({
    required String coupleId,
    required SoundtrackTrackModel track,
  }) async {
    if (bus.failWrites) {
      throw StateError('Permissão negada simulada ao salvar trilha sonora.');
    }
    bus.soundtrackById[track.id] = track.toRestMap(coupleIdOverride: coupleId);
    bus.notify();
  }

  @override
  Future<void> deleteSoundtrackTrack({
    required String coupleId,
    required String trackId,
  }) async {
    if (bus.failWrites) {
      throw StateError('Permissão negada simulada ao remover trilha sonora.');
    }
    bus.soundtrackById.remove(trackId);
    bus.notify();
  }

  @override
  Stream<CoupleHouseStateModel> watchTreeCustomization(String coupleId) {
    return Stream<CoupleHouseStateModel>.multi((ctrl) {
      ctrl.add(bus.treeCustomization);
      final sub = bus.onChanged.listen((_) => ctrl.add(bus.treeCustomization));
      ctrl.onCancel = sub.cancel;
    });
  }

  @override
  Future<void> saveTreeCustomization({
    required String coupleId,
    required CoupleHouseStateModel tree,
    int? syncPoints,
    int? availableSyncPoints,
  }) async {
    if (bus.failWrites) {
      throw StateError('Permissão negada simulada ao salvar árvore.');
    }
    bus.treeCustomization = tree;
    bus.notify();
  }

  @override
  Future<void> rebaseCouplePointsTo40(String coupleId) async {}

  @override
  Future<void> saveCouplePoints({
    required String coupleId,
    required int syncPoints,
    required int availableSyncPoints,
  }) async {}
}

class _FakeListsAndWishlistRepo extends ListsAndWishlistRepository {
  @override
  Stream<List<SharedListModel>> watchSharedLists(String coupleId) =>
      Stream.value(const []);

  @override
  Stream<List<CoupleTaskModel>> watchCoupleTasks(String coupleId) =>
      Stream.value(const []);

  @override
  Stream<List<WishlistItemModel>> watchWishlistItems(String coupleId) =>
      Stream.value(const []);

  @override
  Stream<Set<String>> watchMyReservedWishIds({
    required String coupleId,
    required String currentUid,
  }) =>
      Stream.value(const {});
}

class _FakeActivitiesRepo extends ActivitiesRepository {
  @override
  Stream<Set<String>> watchFavoriteSuggestionIds(String uid) =>
      Stream.value(const {});

  @override
  Stream<List<CoupleActivityModel>> watchActivities({
    required String coupleId,
    required String currentUid,
  }) =>
      Stream.value(const []);
}

class _FakeSoundtrackGateway extends SimulatedOurAiGatewayRepository {
  int calls = 0;
  bool shouldFail = false;

  @override
  Future<OurAiGatewayResponse> respond({
    required OurAiGatewayRequest request,
  }) async {
    calls += 1;
    if (shouldFail) {
      throw const OurAiGatewayException(
        code: 'NETWORK_ERROR',
        message: 'Sem internet simulado',
      );
    }
    final base = await super.respond(request: request);
    return OurAiGatewayResponse(
      ok: true,
      idempotentReplay: false,
      provider: base.provider,
      model: base.model,
      threadKind: request.threadKind,
      outputText:
          'A música celebra o encontro e a cumplicidade do casal, transformando cada momento simples em uma dedicatória cheia de afeto.',
      tokenUsage: base.tokenUsage,
      sharedThreadPrivateFilterActive: true,
    );
  }
}
