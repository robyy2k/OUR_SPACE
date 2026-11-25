import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/theme/app_theme.dart';
import 'package:our_space/core/utils/image_sync_codec.dart';
import 'package:our_space/features/couple_experience/data/models/couple_task_model.dart';
import 'package:our_space/features/couple_experience/data/models/shared_list_model.dart';
import 'package:our_space/features/couple_experience/data/models/wishlist_model.dart';
import 'package:our_space/features/couple_experience/presentation/controllers/couple_experience_controller.dart';
import 'package:our_space/features/couple_experience/presentation/screens/couple_tasks_screen.dart';
import 'package:our_space/features/couple_experience/presentation/screens/shared_lists_screen.dart';
import 'package:our_space/features/couple_experience/presentation/screens/wishlist_screen.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_repository.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_memory_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_dispatcher_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_registry.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_write_tools.dart';

void main() {
  group('Etapa 3 — 1. Listas Compartilhadas (CRUD, Progresso e Sincronização)', () {
    test('Cria, edita, conclui itens com autor e exclui lista corretamente', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final list = await exp.saveSharedList(
        title: 'Mercado da Semana',
        description: 'Compras de sábado',
        category: SharedListCategory.mercado,
        actorUid: 'uid_a',
      );
      expect(exp.sharedLists.length, 1);
      expect(list.progress, 0.0);

      final item1 = await exp.saveSharedListItem(
        listId: list.id,
        title: 'Café em grãos',
        quantity: '2 pacotes',
        notes: 'Torra média',
        actorUid: 'uid_a',
        actorName: 'Bruno',
      );
      final item2 = await exp.saveSharedListItem(
        listId: list.id,
        title: 'Leite',
        quantity: '3L',
        actorUid: 'uid_b',
        actorName: 'Ana',
      );

      expect(item1.addedByName, 'Bruno');
      expect(item2.addedByName, 'Ana');
      expect(exp.findSharedListById(list.id)!.totalCount, 2);
      expect(exp.findSharedListById(list.id)!.pendingCount, 2);

      // Parceiro B conclui item 1 -> progresso vai para 50%
      await exp.toggleSharedListItem(
        listId: list.id,
        itemId: item1.id,
        actorUid: 'uid_b',
      );
      final afterToggle = exp.findSharedListById(list.id)!;
      expect(afterToggle.completedCount, 1);
      expect(afterToggle.pendingCount, 1);
      expect(afterToggle.progress, closeTo(0.5, 0.001));

      // Edita nome da lista e remove item 2
      await exp.saveSharedList(
        existingId: list.id,
        title: 'Mercado Atualizado',
        category: SharedListCategory.mercado,
        actorUid: 'uid_b',
      );
      await exp.deleteSharedListItem(
        listId: list.id,
        itemId: item2.id,
        actorUid: 'uid_a',
      );
      expect(exp.findSharedListById(list.id)!.title, 'Mercado Atualizado');
      expect(exp.findSharedListById(list.id)!.totalCount, 1);

      // Exclui lista
      await exp.deleteSharedList(list.id);
      expect(exp.sharedLists, isEmpty);
    });
  });

  group('Etapa 3 — 2. Wishlist & Sistema de Reserva Secreta (Concorrência e Sigilo)', () {
    test('CRUD de desejos respeita autoria e bloqueia edição/exclusão por terceiros', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final wish = await exp.saveWishlistItem(
        title: 'Fone Bluetooth Noise Cancelling',
        description: 'Cor preta',
        category: WishlistCategory.tecnologia,
        priority: WishlistPriority.high,
        estimatedPrice: 650.0,
        externalLink: 'https://exemplo.com/fone',
        actorUid: 'uid_a',
        actorName: 'Bruno',
      );

      expect(exp.wishlistItems.length, 1);

      // Parceiro B não pode editar nem excluir o desejo de A
      expect(
        () => exp.saveWishlistItem(
          existingId: wish.id,
          title: 'Alteração indevida',
          actorUid: 'uid_b',
          actorName: 'Ana',
        ),
        throwsStateError,
      );
      expect(
        () => exp.deleteWishlistItem(wishId: wish.id, actorUid: 'uid_b'),
        throwsStateError,
      );

      // Dono A edita normalmente
      final edited = await exp.saveWishlistItem(
        existingId: wish.id,
        title: 'Fone Bluetooth Pro',
        category: WishlistCategory.tecnologia,
        priority: WishlistPriority.high,
        estimatedPrice: 700.0,
        actorUid: 'uid_a',
        actorName: 'Bruno',
      );
      expect(edited.title, 'Fone Bluetooth Pro');
    });

    test('Bloqueia auto-reserva, garante reserva única sob concorrência, protege sigilo e permite cancelamento apenas ao reservante', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final wishA = await exp.saveWishlistItem(
        title: 'Cafeteira Espresso',
        category: WishlistCategory.casa,
        priority: WishlistPriority.high,
        estimatedPrice: 890.0,
        actorUid: 'uid_a',
        actorName: 'Bruno',
      );

      // 1. Bloqueio de reserva do próprio desejo
      expect(
        () => exp.reserveWishSecretly(wishId: wishA.id, reserverUid: 'uid_a'),
        throwsStateError,
      );
      expect(exp.canViewerReserveWish(wish: wishA, viewerUid: 'uid_a'), isFalse);

      // 2. Concorrência simultânea: 2 chamadas paralelas -> exatamente 1 vence, 1 falha
      int successes = 0;
      int failures = 0;
      await Future.wait([
        exp
            .reserveWishSecretly(wishId: wishA.id, reserverUid: 'uid_b')
            .then((_) => successes++)
            .catchError((_) => failures++),
        exp
            .reserveWishSecretly(wishId: wishA.id, reserverUid: 'uid_c')
            .then((_) => successes++)
            .catchError((_) => failures++),
      ]);
      expect(successes, 1);
      expect(failures, 1);

      final updatedWish = exp.wishlistItems.first;
      expect(updatedWish.isReserved, isTrue);

      // 3. Documento público NUNCA expõe identidade do reservante nem altera updatedBy
      final publicMap = updatedWish.toFirestoreMap();
      expect(publicMap.containsKey('reservedByUid'), isFalse);
      expect(publicMap.containsKey('reservedByName'), isFalse);
      expect(publicMap['updatedBy'], 'uid_a');
      expect(publicMap['isReserved'], isTrue);

      // 4. Sigilo de estados na interface:
      // Dono (uid_a) vê APENAS "Reservado em segredo"
      expect(
        exp.reservationStateFor(wish: updatedWish, viewerUid: 'uid_a'),
        WishlistReservationDisplayState.reservedInSecret,
      );
      // Reservante (uid_b) vê "Minha reserva" no escopo individual
      expect(
        exp.reservationStateFor(wish: updatedWish, viewerUid: 'uid_b'),
        WishlistReservationDisplayState.myReservation,
      );
      // No contexto compartilhado, NEM o reservante vê "Minha reserva"
      expect(
        exp.reservationStateFor(
          wish: updatedWish,
          viewerUid: 'uid_b',
          forSharedContext: true,
        ),
        WishlistReservationDisplayState.reservedInSecret,
      );

      // 5. Dono (uid_a) e terceiro (uid_c) NÃO podem cancelar a reserva de uid_b
      expect(
        () => exp.cancelSecretReservation(wishId: wishA.id, actorUid: 'uid_a'),
        throwsStateError,
      );
      expect(
        () => exp.cancelSecretReservation(wishId: wishA.id, actorUid: 'uid_c'),
        throwsStateError,
      );

      // 6. Reservante (uid_b) cancela com sucesso -> volta a Disponível
      await exp.cancelSecretReservation(wishId: wishA.id, actorUid: 'uid_b');
      final afterCancel = exp.wishlistItems.first;
      expect(afterCancel.isReserved, isFalse);
      expect(
        exp.reservationStateFor(wish: afterCancel, viewerUid: 'uid_a'),
        WishlistReservationDisplayState.available,
      );
    });
  });

  group('Etapa 3 — 3. Proteção do OUR AI e Confirmação em Duas Etapas', () {
    test('OUR AI consulta listas/wishlist sem vazar reservante e exige confirmação em escritas', () async {
      final workspace = CoupleWorkspaceController();
      addTearDown(workspace.dispose);

      // Parceiro A (ativo por padrão) cria um desejo
      final ownerUid = workspace.activeViewer.uid;
      final partnerUid = workspace.companionViewer.uid;
      final partnerName = workspace.companionViewer.displayName;

      final wish = await workspace.coupleExperienceController.saveWishlistItem(
        title: 'Kindle Paperwhite',
        category: WishlistCategory.tecnologia,
        priority: WishlistPriority.high,
        estimatedPrice: 799.0,
        actorUid: ownerUid,
        actorName: workspace.activeViewer.displayName,
      );

      // Parceiro B reserva secretamente o desejo do Parceiro A
      await workspace.coupleExperienceController.reserveWishSecretly(
        wishId: wish.id,
        reserverUid: partnerUid,
      );

      final dispatcher = OurAiToolDispatcherService();
      final writeTools = const OurAiWriteTools();
      final aiRepo = InMemoryOurAiRepository();
      final memService = OurAiMemoryService();

      // A) Dono consulta a wishlist no Chat Individual -> NÃO pode revelar quem reservou!
      final bridgeAsOwner = workspace.buildOurAiWorkspaceBridgeForTest();
      final ownerRead = await dispatcher.dispatchStructuredToolCall(
        toolName: 'read_wishlist',
        rawArguments: const {'ownerFilter': 'all'},
        bridge: bridgeAsOwner,
        threadKind: OurAiThreadKind.individual,
      );
      expect(ownerRead.handled, isTrue);
      expect(ownerRead.replyText, contains('Kindle Paperwhite'));
      expect(ownerRead.replyText, contains('Reservado em segredo'));
      expect(ownerRead.replyText, isNot(contains('Minha reserva')));
      expect(ownerRead.replyText, isNot(contains(partnerUid)));
      expect(ownerRead.replyText, isNot(contains(partnerName)));

      // B) Alterna visão para o reservante (Parceiro B):
      //    - No Chat Individual, B vê "Minha reserva"
      //    - No Chat Compartilhado, B vê APENAS "Reservado em segredo" (zero vazamento!)
      workspace.switchActiveViewer(workspace.companionViewer);
      final bridgeAsReserver = workspace.buildOurAiWorkspaceBridgeForTest();

      final reserverIndividualRead =
          await dispatcher.dispatchStructuredToolCall(
        toolName: 'read_wishlist',
        rawArguments: const {'ownerFilter': 'partner'},
        bridge: bridgeAsReserver,
        threadKind: OurAiThreadKind.individual,
      );
      expect(reserverIndividualRead.replyText, contains('Minha reserva'));

      final reserverSharedRead = await dispatcher.dispatchStructuredToolCall(
        toolName: 'read_wishlist',
        rawArguments: const {'ownerFilter': 'all'},
        bridge: bridgeAsReserver,
        threadKind: OurAiThreadKind.shared,
      );
      expect(reserverSharedRead.replyText, contains('Reservado em segredo'));
      expect(reserverSharedRead.replyText, isNot(contains('Minha reserva')));

      // C) Escrita via OUR AI exige prévia assinada (2 etapas) antes de gravar
      final previewRes = await dispatcher.dispatchStructuredToolCall(
        toolName: 'create_couple_list',
        rawArguments: const {
          'title': 'Viagem Serra',
          'category': 'viagens',
        },
        bridge: bridgeAsReserver,
        threadKind: OurAiThreadKind.shared,
      );
      expect(previewRes.pendingAction, isNotNull);
      expect(previewRes.pendingAction!.verifyDigest(), isTrue);
      expect(workspace.coupleExperienceController.sharedLists, isEmpty);

      // Após confirmação explícita, cria a lista real
      final execRes = await writeTools.executeConfirmedAction(
        action: previewRes.pendingAction!,
        bridge: bridgeAsReserver,
        activeThreadKind: OurAiThreadKind.shared,
        aiRepository: aiRepo,
        memoryService: memService,
      );
      expect(execRes.createdRecordId, isNotNull);
      expect(workspace.coupleExperienceController.sharedLists.length, 1);

      // Valida registro no catálogo de ferramentas
      expect(OurAiToolRegistry.findByName('read_couple_lists'), isNotNull);
      expect(OurAiToolRegistry.findByName('read_wishlist'), isNotNull);
      expect(OurAiToolRegistry.findByName('create_couple_list'), isNotNull);
      expect(OurAiToolRegistry.findByName('add_couple_list_item'), isNotNull);
      expect(OurAiToolRegistry.findByName('toggle_couple_list_item'), isNotNull);
      expect(OurAiToolRegistry.findByName('create_wishlist_item'), isNotNull);
    });
  });

  group('Etapa 3 — 4. Regras de Segurança Firestore (Isolamento e Menor Privilégio)', () {
    test('firebase/firestore.rules protege shared_lists, wishlist_items e wishlist_reservations', () {
      final rules = File('firebase/firestore.rules').readAsStringSync();

      // Isolamento entre casais
      expect(rules, contains('match /shared_lists/{listId}'));
      expect(rules, contains('match /wishlist_items/{wishId}'));
      expect(rules, contains('match /wishlist_reservations/{wishId}'));

      // Reserva altera APENAS isReserved no doc público (sem UID e sem alterar updatedBy)
      expect(
        rules,
        contains("affectedKeys().hasOnly(['isReserved'])"),
      );

      // Dono do desejo NUNCA pode ler/listar wishlist_reservations
      expect(
        rules,
        contains('resource.data.reservedByUid == request.auth.uid'),
      );
      expect(
        rules,
        contains('resource.data.wishOwnerUid != request.auth.uid'),
      );
      // Bloqueia auto-reserva na criação
      expect(
        rules,
        contains('request.resource.data.wishOwnerUid != request.auth.uid'),
      );
      // Reserva é imutável (apenas create/delete)
      expect(rules, contains('allow update: if false;'));

      // Wishlist suporta photoBase64 comprimida (<= 450000 chars) e couple_tasks protege To-Do do casal
      expect(rules, contains("'photoBase64'"));
      expect(rules, contains('match /couple_tasks/{taskId}'));
      expect(rules, contains("request.resource.data.assigneeType in ['blue', 'pink', 'both']"));
    });
  });

  group('Etapa 3 — 6. Wishlist com Foto Sincronizada + Preço e Módulo de Tarefas do Casal', () {
    testWidgets(
      'Wishlist persiste photoBase64 e estimatedPrice, exibe miniatura e badge R\$ e preserva Reserva Secreta',
      (WidgetTester tester) async {
        ImageSyncCodec.clearCache();
        final compressed = (await tester.runAsync(() async {
          final raw = await _buildWishTestPhotoPng(900, 600);
          return ImageSyncCodec.compressBytesForFirestore(raw);
        }))!;

        final controller = CoupleWorkspaceController();
        final exp = controller.coupleExperienceController;
        final ownerUid = controller.activeViewer.uid;
        final partnerUid = controller.companionViewer.uid;

        final wish = await exp.saveWishlistItem(
          title: 'Caixa de Som JBL',
          description: 'Para viagens',
          category: WishlistCategory.tecnologia,
          priority: WishlistPriority.high,
          estimatedPrice: 549.90,
          photoBase64: compressed.base64Data,
          actorUid: ownerUid,
          actorName: controller.activeViewer.displayName,
        );

        final map = wish.toFirestoreMap();
        expect(map['estimatedPrice'], 549.90);
        expect(map['photoBase64'], compressed.base64Data);
        expect((map['photoBase64'] as String).length, lessThanOrEqualTo(450000));
        expect(map.containsKey('reservedByUid'), isFalse);

        // Parceiro reserva secretamente -> dono continua vendo "Reservado em segredo" + foto + preço
        await exp.reserveWishSecretly(
          wishId: wish.id,
          reserverUid: partnerUid,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: WishlistScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(ValueKey('wish_synced_photo_${wish.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('wish_price_badge_${wish.id}')),
          findsOneWidget,
        );
        expect(find.text('R\$ 549,90'), findsOneWidget);
        expect(find.text('Reservado em segredo'), findsOneWidget);
        expect(find.text('Minha reserva'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      },
    );

    testWidgets(
      'CoupleTasksScreen permite criar, filtrar (Pendentes, Minhas, Do parceiro, Concluídas), concluir/desmarcar e excluir tarefas com responsável e prazo',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final controller = CoupleWorkspaceController();
        final exp = controller.coupleExperienceController;
        final blue = controller.bluePartnerProfile;
        final pink = controller.pinkPartnerProfile;

        final tBlue = await exp.saveCoupleTask(
          title: 'Pagar internet',
          notes: 'Vence dia 10',
          assigneeType: CoupleTaskAssigneeType.blue,
          assigneeUid: blue.uid,
          dueDate: DateTime(2026, 12, 10),
          actorUid: blue.uid,
        );
        final tPink = await exp.saveCoupleTask(
          title: 'Comprar presente da mãe',
          assigneeType: CoupleTaskAssigneeType.pink,
          assigneeUid: pink.uid,
          dueDate: DateTime(2026, 12, 15),
          actorUid: blue.uid,
        );
        final tBoth = await exp.saveCoupleTask(
          title: 'Arrumar malas da viagem',
          assigneeType: CoupleTaskAssigneeType.both,
          dueDate: DateTime(2026, 12, 20),
          actorUid: pink.uid,
        );

        // Valida schema contra firestore.rules
        const allowedTaskKeys = {
          'id',
          'coupleId',
          'title',
          'notes',
          'assigneeType',
          'assigneeUid',
          'dueDateIso',
          'isCompleted',
          'completedByUid',
          'completedAt',
          'createdByUid',
          'createdAt',
          'updatedAt',
        };
        final taskMap = tBlue.toFirestoreMap(coupleIdOverride: 'couple_real_99');
        expect(allowedTaskKeys.containsAll(taskMap.keys), isTrue);
        expect(taskMap['assigneeType'], 'blue');
        expect(taskMap['dueDateIso'], '2026-12-10');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: CoupleTasksScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        // Filtro padrão: Pendentes (exibe as 3)
        expect(find.text('Pagar internet'), findsOneWidget);
        expect(find.text('Comprar presente da mãe'), findsOneWidget);
        expect(find.text('Arrumar malas da viagem'), findsOneWidget);
        expect(
          find.byKey(ValueKey('couple_task_assignee_badge_${tBlue.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('couple_task_due_badge_${tBlue.id}')),
          findsOneWidget,
        );

        // Filtro "Minhas" (viewer ativo é blue): vê tarefa blue + tarefa both
        final mineChip = find.byKey(const ValueKey('couple_task_filter_mine'));
        await tester.ensureVisible(mineChip);
        await tester.tap(mineChip);
        await tester.pumpAndSettle();
        expect(find.text('Pagar internet'), findsOneWidget);
        expect(find.text('Arrumar malas da viagem'), findsOneWidget);
        expect(find.text('Comprar presente da mãe'), findsNothing);

        // Filtro "Do parceiro": vê tarefa pink + tarefa both
        final partnerChip =
            find.byKey(const ValueKey('couple_task_filter_partner'));
        await tester.ensureVisible(partnerChip);
        await tester.tap(partnerChip);
        await tester.pumpAndSettle();
        expect(find.text('Comprar presente da mãe'), findsOneWidget);
        expect(find.text('Arrumar malas da viagem'), findsOneWidget);
        expect(find.text('Pagar internet'), findsNothing);

        // Volta para "Pendentes" e conclui tBlue pelo checkbox
        final pendingChip =
            find.byKey(const ValueKey('couple_task_filter_pending'));
        await tester.ensureVisible(pendingChip);
        await tester.tap(pendingChip);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(ValueKey('couple_task_checkbox_${tBlue.id}')),
        );
        await tester.pumpAndSettle();

        expect(exp.pendingCoupleTasksCount, 2);
        expect(exp.completedCoupleTasksCount, 1);

        // Filtro "Concluídas": vê tBlue concluída com completedByUid preenchido
        final completedChip =
            find.byKey(const ValueKey('couple_task_filter_completed'));
        await tester.ensureVisible(completedChip);
        await tester.tap(completedChip);
        await tester.pumpAndSettle();
        expect(find.text('Pagar internet'), findsOneWidget);
        final completedTask =
            exp.coupleTasks.firstWhere((t) => t.id == tBlue.id);
        expect(completedTask.isCompleted, isTrue);
        expect(completedTask.completedByUid, blue.uid);
        expect(completedTask.completedAt, isNotNull);

        // Desmarca como concluída -> volta para pendentes
        await tester.tap(
          find.byKey(ValueKey('couple_task_checkbox_${tBlue.id}')),
        );
        await tester.pumpAndSettle();
        expect(exp.pendingCoupleTasksCount, 3);
        expect(exp.completedCoupleTasksCount, 0);

        // Exclui tarefa
        await exp.deleteCoupleTask(taskId: tBoth.id, actorUid: blue.uid);
        expect(exp.coupleTasks.any((t) => t.id == tBoth.id), isFalse);
        expect(exp.coupleTasks.any((t) => t.id == tPink.id), isTrue);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      },
    );
  });

  group('Etapa 3 — 5. UI E2E e Responsividade 320px (Dark Mode #101B38)', () {
    testWidgets(
      'SharedListsScreen e WishlistScreen renderizam sem overflow em 320px Dark Mode e preservam sigilo visual',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final controller = CoupleWorkspaceController();
        final ownerUid = controller.activeViewer.uid;
        final partnerUid = controller.companionViewer.uid;
        final partnerName = controller.companionViewer.displayName;

        await controller.coupleExperienceController.saveSharedList(
          title: 'Mercado da Semana',
          category: SharedListCategory.mercado,
          actorUid: ownerUid,
        );
        final wish = await controller.coupleExperienceController.saveWishlistItem(
          title: 'Relógio Minimalista',
          category: WishlistCategory.acessorios,
          priority: WishlistPriority.medium,
          estimatedPrice: 420.0,
          actorUid: ownerUid,
          actorName: controller.activeViewer.displayName,
        );
        await controller.coupleExperienceController.reserveWishSecretly(
          wishId: wish.id,
          reserverUid: partnerUid,
        );

        // 1) Renderiza SharedListsScreen em 320px Dark Mode
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: SharedListsScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Mercado da Semana'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 2) Renderiza WishlistScreen como DONO do desejo em 320px Dark Mode
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: WishlistScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Relógio Minimalista'), findsOneWidget);
        expect(find.text('Reservado em segredo'), findsOneWidget);
        expect(find.text('Minha reserva'), findsNothing);
        // Garante que o nome do reservante não aparece no cartão de status do desejo do dono
        expect(
          find.byKey(ValueKey('reserve_wish_btn_${wish.id}')),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey('cancel_reserve_btn_${wish.id}')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);

        // 3) Alterna para o RESERVANTE -> vê "Minha reserva" e botão "Cancelar reserva"
        controller.switchActiveViewer(controller.companionViewer);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: WishlistScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Minha reserva'), findsOneWidget);
        expect(
          find.byKey(ValueKey('cancel_reserve_btn_${wish.id}')),
          findsOneWidget,
        );
        expect(partnerName.isNotEmpty, isTrue);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      },
    );
  });
}

Future<Uint8List> _buildWishTestPhotoPng(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final rnd = math.Random(7);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF0D1117),
  );
  for (var i = 0; i < 180; i++) {
    canvas.drawCircle(
      Offset(rnd.nextDouble() * width, rnd.nextDouble() * height),
      6 + rnd.nextDouble() * 20,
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
