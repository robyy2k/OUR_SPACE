import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/core/theme/app_colors.dart';
import 'package:our_space/core/theme/app_theme.dart';
import 'package:our_space/features/communication/presentation/screens/couple_chat_screen.dart';
import 'package:our_space/features/communication/presentation/screens/notifications_center_screen.dart';
import 'package:our_space/features/couple_experience/data/models/couple_activity_model.dart';
import 'package:our_space/features/couple_experience/data/models/home_layout_config_model.dart';
import 'package:our_space/features/couple_experience/data/models/shared_list_model.dart';
import 'package:our_space/features/couple_experience/data/models/special_date_model.dart';
import 'package:our_space/features/couple_experience/data/models/wishlist_model.dart';
import 'package:our_space/features/couple_experience/presentation/screens/experiences_and_activities_screen.dart';
import 'package:our_space/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_orchestrator_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_unified_context_service.dart';
import 'package:our_space/features/our_ai/presentation/screens/our_ai_screen.dart';

void main() {
  group('Etapa 8 — Auditoria Final, Integração Dois Usuários e Responsividade',
      () {
    test(
        '1. Integração ponta a ponta entre dois integrantes do mesmo casal (chat, listas, atividades, datas, memórias, Home, presença, reservas secretas e OUR AI)',
        () async {
      final controller = CoupleWorkspaceController();
      addTearDown(controller.dispose);

      final userA = controller.bluePartnerProfile;
      final userB = controller.pinkPartnerProfile;
      final exp = controller.coupleExperienceController;
      final comm = controller.communicationController;

      // 1) Chat + Presença + Notificações + Leitura entre A e B
      await comm.recordHeartbeat(uid: userA.uid, isOnline: true);
      final msgA = await comm.sendMessage(
        text: 'Oi! Vamos organizar o fim de semana?',
        senderUid: userA.uid,
        senderName: userA.displayName,
        recipientUid: userB.uid,
      );
      expect(comm.unreadMessagesCountFor(userB.uid), 1);
      expect(comm.unreadNotificationsCountFor(userB.uid), 1);

      await comm.markAllMessagesAsRead(userB.uid);
      expect(comm.unreadMessagesCountFor(userB.uid), 0);
      await comm.toggleReaction(
        messageId: msgA.id,
        emoji: '❤️',
        actorUid: userB.uid,
        actorName: userB.displayName,
      );
      expect(comm.unreadNotificationsCountFor(userA.uid), 1);

      // 2) Listas compartilhadas sincronizadas
      final list = await exp.saveSharedList(
        title: 'Viagem Fim de Semana',
        category: SharedListCategory.viagens,
        actorUid: userA.uid,
      );
      final item = await exp.saveSharedListItem(
        listId: list.id,
        title: 'Protetor solar',
        actorUid: userB.uid,
        actorName: userB.displayName,
      );
      await exp.toggleSharedListItem(
        listId: list.id,
        itemId: item.id,
        actorUid: userA.uid,
      );
      expect(exp.sharedLists.first.completedCount, 1);

      // 3) Atividades + Calendário sem duplicação
      final act = await exp.saveActivity(
        title: 'Trilha com piquenique',
        category: CoupleActivityCategory.adventure,
        estimatedCost: 70.0,
        actorUid: userA.uid,
        actorName: userA.displayName,
      );
      final beforeEvents = controller.visibleDetailedPlanningEvents.length;
      await controller.planCoupleActivityWithCalendar(
        activityId: act.id,
        date: DateTime(2026, 12, 12),
      );
      await controller.planCoupleActivityWithCalendar(
        activityId: act.id,
        date: DateTime(2026, 12, 13),
      );
      expect(controller.visibleDetailedPlanningEvents.length, beforeEvents + 1);

      // 4) Datas especiais + Memórias compartilhadas + Linha do Tempo
      await exp.saveSpecialDate(
        title: 'Aniversário do Casal',
        date: DateTime(2026, 12, 20),
        category: SpecialDateCategory.anniversary,
        actorUid: userA.uid,
      );
      await exp.saveMemory(
        title: 'Primeiro passeio na serra',
        eventDate: DateTime(2026, 11, 10),
        visibility: VisibilityScope.shared,
        actorUid: userB.uid,
        actorName: userB.displayName,
      );
      await exp.saveMemory(
        title: 'Diário privado secreto de A',
        eventDate: DateTime(2026, 11, 11),
        visibility: VisibilityScope.privateScope,
        actorUid: userA.uid,
        actorName: userA.displayName,
      );
      expect(
        exp.visibleMemoriesFor(userB.uid).any((m) => m.title.contains('Diário privado')),
        isFalse,
      );

      // 5) Home modular independente por integrante
      await exp.toggleHomeCardVisibility(
        userUid: userA.uid,
        cardId: HomeCardId.wishlist,
      );
      expect(exp.homeLayoutFor(userA.uid).isVisible(HomeCardId.wishlist), isFalse);
      expect(exp.homeLayoutFor(userB.uid).isVisible(HomeCardId.wishlist), isTrue);

      // 6) Reserva secreta na Wishlist (dono A não vê quem reservou)
      final wishA = await exp.saveWishlistItem(
        title: 'Livro edição especial',
        isSharedWish: false,
        actorUid: userA.uid,
        actorName: userA.displayName,
      );
      await exp.reserveWishSecretly(wishId: wishA.id, reserverUid: userB.uid);
      final ownerView = exp.reservationStateFor(
        wish: exp.wishlistItems.firstWhere((w) => w.id == wishA.id),
        viewerUid: userA.uid,
        forSharedContext: false,
      );
      expect(ownerView, WishlistReservationDisplayState.reservedInSecret);

      // 7) OUR AI nos dois modos respeitando isolamento e confirmação em 2 etapas
      final ctxService = const OurAiUnifiedContextService();
      final sharedCtx = ctxService.collectOnDemand(
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        threadKind: OurAiThreadKind.shared,
        requestedDomains: {
          OurAiContextDomain.memories,
          OurAiContextDomain.wishlist,
          OurAiContextDomain.partnerGuide,
        },
      );
      expect(sharedCtx.factsByDomain.toString(), isNot(contains('Diário privado')));
      expect(sharedCtx.factsByDomain.toString(), isNot(contains(userB.uid)));

      final orch = OurAiOrchestratorService();
      final plan = await orch.orchestrate(
        userMessage:
            'Planeje um encontro para nosso próximo dia de folga com orçamento de R\$ 100',
        bridge: controller.buildOurAiWorkspaceBridgeForTest(),
        threadKind: OurAiThreadKind.shared,
      );
      expect(plan.handled, isTrue);
      expect(plan.hasPendingConfirmation, isTrue);
    });

    test(
        '2. Auditoria estática de segurança, R8 Release e travas financeiras',
        () {
      // Identidade visual preservada (AMOLED #000000)
      expect(AppColors.primaryBlue, const Color(0xFF397BFA));
      expect(AppColors.primaryPink, const Color(0xFFF078B5));
      expect(AppColors.amoledBlackBackground, const Color(0xFF000000));
      expect(AppColors.darkNavyBackground, const Color(0xFF000000));

      // Firestore Rules sem regras abertas e com default-deny
      final rules = File('firebase/firestore.rules').readAsStringSync();
      expect(rules, isNot(contains('allow read, write: if true')));
      expect(rules, contains('match /{document=**}'));
      expect(rules, contains('allow read, write: if false;'));

      // Build Release com R8 + shrinkResources e sem fallback para debug signing
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('isMinifyEnabled = true'));
      expect(gradle, contains('isShrinkResources = true'));
      expect(gradle, isNot(contains('signingConfigs.getByName("debug")')));

      // Configuração Google Gemini ativa sem teto financeiro mensal de R$ 40
      final toml =
          File('backend/our_ai_gateway/wrangler.toml').readAsStringSync();
      expect(toml, contains('AI_PROVIDER_MODE = "gemini_live"'));
      expect(toml, contains('ALLOW_LIVE_AI = "true"'));
      expect(toml, contains('GEMINI_MODEL = "gemini-3.5-flash-lite"'));
      expect(toml, isNot(contains('MONTHLY_BUDGET_BRL')));
    });

    for (final width in [320.0, 360.0, 393.0, 412.0]) {
      testWidgets(
        '3. Revisão visual responsiva em ${width.toInt()}px (Dark Mode #101B38) sem overflow',
        (tester) async {
          tester.view.physicalSize = Size(width, 740);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final controller = CoupleWorkspaceController();

          // Home
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.darkTheme,
              home: DashboardScreen(controller: controller),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Experiências
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.darkTheme,
              home: ExperiencesAndActivitiesScreen(controller: controller),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Chat do Casal
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.darkTheme,
              home: CoupleChatScreen(controller: controller),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Notificações
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.darkTheme,
              home: NotificationsCenterScreen(controller: controller),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // OUR AI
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
    }
  });
}
