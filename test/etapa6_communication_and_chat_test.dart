import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/core/theme/app_theme.dart';
import 'package:our_space/features/communication/data/models/couple_chat_message_model.dart';
import 'package:our_space/features/communication/data/models/in_app_notification_model.dart';
import 'package:our_space/features/communication/data/models/partner_presence_model.dart';
import 'package:our_space/features/communication/presentation/controllers/communication_controller.dart';
import 'package:our_space/features/communication/presentation/screens/couple_chat_screen.dart';
import 'package:our_space/features/communication/presentation/screens/notifications_center_screen.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_dispatcher_service.dart';

void main() {
  group('Etapa 6 — Comunicação, Chat do Casal, Presença e Notificações', () {
    test(
        '1. Envio, falha/reenvio, edição e exclusão (com bloqueio de terceiros)',
        () async {
      final comm = CommunicationController();
      addTearDown(comm.dispose);

      // Envio bem-sucedido
      final msg = await comm.sendMessage(
        text: 'Oi amor, que horas saímos hoje?',
        senderUid: 'uid_a',
        senderName: 'Integrante 1',
        recipientUid: 'uid_b',
      );
      expect(msg.deliveryStatus, ChatDeliveryStatus.sent);
      expect(comm.visibleMessages(), hasLength(1));

      // Edição pelo próprio autor funciona
      final edited = await comm.editMessage(
        messageId: msg.id,
        newText: 'Oi amor, vamos sair às 20h?',
        actorUid: 'uid_a',
      );
      expect(edited.text, 'Oi amor, vamos sair às 20h?');
      expect(edited.isEdited, isTrue);

      // Parceiro NÃO pode editar nem excluir mensagem de terceiro
      await expectLater(
        () => comm.editMessage(
          messageId: msg.id,
          newText: 'Tentativa indevida',
          actorUid: 'uid_b',
        ),
        throwsStateError,
      );
      await expectLater(
        () => comm.deleteMessage(messageId: msg.id, actorUid: 'uid_b'),
        throwsStateError,
      );

      // Falha de envio + tentativa de reenvio
      final failed = await comm.sendMessage(
        text: 'Mensagem com erro temporário',
        senderUid: 'uid_a',
        senderName: 'Integrante 1',
        recipientUid: 'uid_b',
        simulateFailureForTest: true,
      );
      expect(failed.deliveryStatus, ChatDeliveryStatus.failed);
      expect(comm.lastError, isNotNull);

      final retried = await comm.retryMessage(messageId: failed.id);
      expect(retried.deliveryStatus, ChatDeliveryStatus.sent);
      expect(comm.lastError, isNull);

      // Exclusão pelo próprio autor funciona
      final deleted = await comm.deleteMessage(
        messageId: msg.id,
        actorUid: 'uid_a',
      );
      expect(deleted.isDeleted, isTrue);
    });

    test(
        '2. Respostas, reações com emojis, favoritas e compartilhamento por referência sem duplicação',
        () async {
      final comm = CommunicationController();
      addTearDown(comm.dispose);

      final original = await comm.sendMessage(
        text: 'Vamos escolher um filme?',
        senderUid: 'uid_a',
        senderName: 'Integrante 1',
        recipientUid: 'uid_b',
      );

      // Resposta referenciando mensagem original
      final reply = await comm.sendMessage(
        text: 'Sim! Comédia romântica!',
        senderUid: 'uid_b',
        senderName: 'Integrante 2',
        recipientUid: 'uid_a',
        replyTo: original,
      );
      expect(reply.replyToMessageId, original.id);
      expect(reply.replyToSenderName, 'Integrante 1');

      // Reação com emoji + notificação gerada para autor da mensagem
      final reacted = await comm.toggleReaction(
        messageId: original.id,
        emoji: '❤️',
        actorUid: 'uid_b',
        actorName: 'Integrante 2',
      );
      expect(reacted.reactions['uid_b'], '❤️');
      expect(
        comm
            .notificationsFor('uid_a')
            .any((n) => n.type == InAppNotificationType.messageReaction),
        isTrue,
      );

      // Favoritar mensagem
      await comm.toggleFavoriteMessage(messageId: reply.id, actorUid: 'uid_a');
      expect(
        comm.visibleMessages(onlyFavorites: true, viewerUid: 'uid_a'),
        hasLength(1),
      );

      // Compartilhamento por referência (Memória, Atividade, Data Especial)
      final sharedMem = await comm.sendMessage(
        text: 'Olha nossa viagem!',
        senderUid: 'uid_a',
        senderName: 'Integrante 1',
        recipientUid: 'uid_b',
        sharedContent: const SharedContentReference(
          type: SharedContentRefType.memory,
          refId: 'mem_123',
          title: 'Viagem para a serra',
          subtitle: '2026-08-14',
        ),
      );
      expect(sharedMem.sharedContent?.refId, 'mem_123');
      expect(sharedMem.sharedContent?.type, SharedContentRefType.memory);
    });

    test('3. Contador de não lidas, confirmação de leitura e paginação',
        () async {
      final comm = CommunicationController(pageSize: 5);
      addTearDown(comm.dispose);

      // Envia 8 mensagens de uid_a para uid_b
      for (int i = 0; i < 8; i++) {
        await comm.sendMessage(
          text: 'Mensagem #$i',
          senderUid: 'uid_a',
          senderName: 'Integrante 1',
          recipientUid: 'uid_b',
          now: DateTime(2026, 11, 21, 10, i),
        );
      }

      // Não lidas para uid_b = 8; para uid_a = 0
      expect(comm.unreadMessagesCountFor('uid_b'), 8);
      expect(comm.unreadMessagesCountFor('uid_a'), 0);

      // Confirmação de leitura
      final marked = await comm.markAllMessagesAsRead('uid_b');
      expect(marked, 8);
      expect(comm.unreadMessagesCountFor('uid_b'), 0);
      expect(
        comm.visibleMessages().every((m) => m.isReadByOtherThanSender()),
        isTrue,
      );

      // Testa paginação em nova instância com pageSize = 3
      final paged = CommunicationController(pageSize: 3);
      addTearDown(paged.dispose);
      for (int i = 0; i < 6; i++) {
        await paged.sendMessage(
          text: 'Histórico $i',
          senderUid: 'uid_a',
          senderName: 'Integrante 1',
          now: DateTime(2026, 11, 21, 9, i),
        );
      }
      expect(paged.totalMessagesCount, 6);
    });

    test(
        '4. Presença responsável (sem falso online), throttle 30s e opção de ocultar última atividade',
        () async {
      final comm = CommunicationController();
      addTearDown(comm.dispose);

      final t0 = DateTime(2026, 11, 21, 12, 0, 0);
      final wrote1 = await comm.recordHeartbeat(
        uid: 'uid_a',
        isOnline: true,
        now: t0,
      );
      expect(wrote1, isTrue);

      // Throttle impede gravação excessiva em 10s
      final wroteThrottled = await comm.recordHeartbeat(
        uid: 'uid_a',
        isOnline: true,
        now: t0.add(const Duration(seconds: 10)),
      );
      expect(wroteThrottled, isFalse);

      // Dentro de 90s -> Online
      expect(
        comm.presenceStatusFor('uid_a', now: t0.add(const Duration(seconds: 40))),
        PresenceStatus.online,
      );

      // Após 5 minutos sem evidência recente -> NUNCA mostra online (visto recentemente)
      expect(
        comm.presenceStatusFor('uid_a', now: t0.add(const Duration(minutes: 5))),
        PresenceStatus.recentlySeen,
      );

      // Após 2 horas -> offline com última atividade
      expect(
        comm.presenceStatusFor('uid_a', now: t0.add(const Duration(hours: 2))),
        PresenceStatus.offline,
      );

      // Usuário desativa exibição de última atividade -> hidden
      await comm.updatePreferences(
        uid: 'uid_a',
        preferences: comm.preferencesFor('uid_a').copyWith(
              showLastActivity: false,
            ),
      );
      expect(
        comm.presenceStatusFor('uid_a', now: t0.add(const Duration(seconds: 20))),
        PresenceStatus.hidden,
      );
    });

    test(
        '5. Notificações internas (dedup, preferências por categoria, leitura/exclusão) e lembretes locais Android',
        () async {
      final comm = CommunicationController();
      addTearDown(comm.dispose);

      // Deduplicação impede notificação duplicada
      final n1 = await comm.emitNotification(
        recipientUid: 'uid_b',
        actorUid: 'uid_a',
        actorName: 'Integrante 1',
        type: InAppNotificationType.newMemory,
        title: 'Nova memória do casal',
        body: 'Nosso jantar especial',
        dedupKey: 'mem_unique_1',
        targetRoute: NotificationTargetRoute.memories,
      );
      final n1Dup = await comm.emitNotification(
        recipientUid: 'uid_b',
        actorUid: 'uid_a',
        actorName: 'Integrante 1',
        type: InAppNotificationType.newMemory,
        title: 'Nova memória do casal',
        body: 'Nosso jantar especial',
        dedupKey: 'mem_unique_1',
        targetRoute: NotificationTargetRoute.memories,
      );
      expect(n1, isNotNull);
      expect(n1Dup, isNull);
      expect(comm.unreadNotificationsCountFor('uid_b'), 1);

      // Desativar categoria bloqueia novas notificações daquela categoria
      await comm.updatePreferences(
        uid: 'uid_b',
        preferences: comm
            .preferencesFor('uid_b')
            .copyWith(notifyNewSpecialDate: false),
      );
      final blocked = await comm.emitNotification(
        recipientUid: 'uid_b',
        actorUid: 'uid_a',
        actorName: 'Integrante 1',
        type: InAppNotificationType.newSpecialDate,
        title: 'Nova data especial',
        body: 'Aniversário',
        dedupKey: 'date_1',
        targetRoute: NotificationTargetRoute.specialDates,
      );
      expect(blocked, isNull);

      // Marcar todas como lidas e excluir
      await comm.markAllNotificationsRead('uid_b');
      expect(comm.unreadNotificationsCountFor('uid_b'), 0);
      await comm.deleteNotification(n1!.id);
      expect(comm.notificationsFor('uid_b'), isEmpty);

      // Lembretes locais Android: sem repetição e atualiza quando data/horário mudam
      final now = DateTime(2026, 11, 21, 10, 0);
      final dt1 = DateTime(2026, 11, 22, 19, 0);
      final dt2 = DateTime(2026, 11, 23, 20, 30);

      final first = await comm.scheduleOrUpdateLocalReminder(
        userUid: 'uid_b',
        recordId: 'act_1',
        title: 'Jantar',
        body: 'Lembrete',
        scheduledFor: dt1,
        now: now,
      );
      final duplicate = await comm.scheduleOrUpdateLocalReminder(
        userUid: 'uid_b',
        recordId: 'act_1',
        title: 'Jantar',
        body: 'Lembrete',
        scheduledFor: dt1,
        now: now,
      );
      final rescheduled = await comm.scheduleOrUpdateLocalReminder(
        userUid: 'uid_b',
        recordId: 'act_1',
        title: 'Jantar',
        body: 'Lembrete reagendado',
        scheduledFor: dt2,
        now: now,
      );
      expect(first, isTrue);
      expect(duplicate, isFalse);
      expect(rescheduled, isTrue);
      expect(comm.scheduledDeviceReminders['act_1']?.scheduledFor, dt2);
    });

    test(
        '6. Privacidade do Chat Compartilhado OUR AI: memórias privadas e reservas secretas nunca vazam',
        () async {
      final controller = CoupleWorkspaceController();
      addTearDown(controller.dispose);

      final exp = controller.coupleExperienceController;
      final viewer = controller.activeViewer;
      final partner = controller.companionViewer;

      // Memória privada de viewer não aparece no chat compartilhado
      await exp.saveMemory(
        title: 'Segredo particular do diário',
        eventDate: DateTime(2026, 11, 20),
        visibility: VisibilityScope.privateScope,
        actorUid: viewer.uid,
        actorName: viewer.displayName,
      );

      // Desejo de viewer reservado secretamente pelo parceiro
      final wish = await exp.saveWishlistItem(
        title: 'Relógio desejado',
        isSharedWish: false,
        actorUid: viewer.uid,
        actorName: viewer.displayName,
      );
      await exp.reserveWishSecretly(
        wishId: wish.id,
        reserverUid: partner.uid,
      );

      final dispatcher = OurAiToolDispatcherService();
      final bridge = controller.buildOurAiWorkspaceBridgeForTest();

      final memSharedRead = await dispatcher.dispatchStructuredToolCall(
        toolName: 'read_couple_memories',
        rawArguments: const {},
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(memSharedRead.replyText, isNot(contains('Segredo particular')));

      final wishSharedRead = await dispatcher.dispatchStructuredToolCall(
        toolName: 'read_wishlist',
        rawArguments: const {},
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      // Nunca revela quem reservou
      expect(wishSharedRead.replyText, isNot(contains(partner.uid)));
      expect(wishSharedRead.replyText, isNot(contains('Reservado por')));
    });

    test('7. Regras Firestore da Etapa 6 validam autoria e menor privilégio',
        () {
      final rules = File('firebase/firestore.rules').readAsStringSync();
      expect(rules, contains('match /couple_chat_messages/{messageId}'));
      expect(rules, contains('match /partner_presence/{memberUid}'));
      expect(rules, contains('match /in_app_notifications/{notificationId}'));
      expect(rules, contains("'communication_prefs'"));
      expect(rules, contains('resource.data.senderUid == request.auth.uid'));
      expect(rules, contains('resource.data.recipientUid == request.auth.uid'));
    });

    testWidgets(
      '8. UI responsiva 320px + Dark Mode (#101B38) sem overflow em Chat e Notificações',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = CoupleWorkspaceController();
        final viewer = controller.activeViewer;
        final partner = controller.companionViewer;

        await controller.communicationController.sendMessage(
          text: 'Oi! Tudo pronto para o nosso passeio de sábado?',
          senderUid: partner.uid,
          senderName: partner.displayName,
          recipientUid: viewer.uid,
        );
        await controller.communicationController.recordHeartbeat(
          uid: partner.uid,
          isOnline: true,
        );

        // Chat do Casal em 320px Dark Mode
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: CoupleChatScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Online agora'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Envia mensagem pela UI
        await tester.enterText(find.byType(TextField), 'Tudo pronto sim!');
        await tester.tap(find.byTooltip('Enviar'));
        await tester.pumpAndSettle();
        expect(find.text('Tudo pronto sim!'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Centro de Notificações (Avisos + Preferências) em 320px Dark Mode
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: NotificationsCenterScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Preferências'));
        await tester.pumpAndSettle();
        expect(
          find.text('Exibir minha última atividade no chat'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      },
    );

    test(
      '7. Notificações estilo WhatsApp (Chat, Nova Meta e Pergunta Diária sem vazar resposta) + deduplicação nativa',
      () async {
        final workspace = CoupleWorkspaceController();
        addTearDown(workspace.dispose);
        await workspace.signUp(
          displayName: 'Roberth',
          email: 'roberth.notif@ourspace.app',
          password: 'Password#123',
          partnerTheme: 'blue',
        );
        await workspace.createCoupleSpace(spaceName: 'Nosso Espaço');

        final comm = workspace.communicationController;
        final partnerUid = workspace.companionViewer.uid;
        final actorUid = workspace.activeViewer.uid;

        // Simula o receptor conectado para verificar o disparo nativo + deduplicação
        final dispatched = <InAppNotificationModel>[];
        comm.onNativeNotificationDispatched = dispatched.add;

        // 1) Nova mensagem no Chat do Casal -> emite notificação com target coupleChat
        await comm.sendMessage(
          text: 'Comprei chocolate para nós!',
          senderUid: actorUid,
          senderName: workspace.activeViewer.displayName,
          recipientUid: partnerUid,
        );

        // 2) Nova Meta criada -> emite notificação com target goals
        await workspace.createDetailedGoal(
          title: 'Viagem para Gramado',
          description: 'Sonho do casal',
          coverImageKey: 'travel',
          categoryName: 'Viagens',
          targetAmount: 3500,
          isSharedType: true,
          visibility: VisibilityScope.shared,
        );

        // 3) Pergunta Diária respondida -> emite notificação com target dailyQuestion
        //    e NUNCA inclui o texto secreto da resposta!
        const secretAnswer = 'Quero fazer um pedido especial no jantar!';
        await workspace.coupleExperienceController.submitDailyQuestionAnswer(
          actorUid: actorUid,
          actorName: workspace.activeViewer.displayName,
          partnerUid: partnerUid,
          answerText: secretAnswer,
          dateKey: '2026-11-26',
        );
        await Future<void>.delayed(Duration.zero);

        final partnerNotifs = comm.notificationsFor(partnerUid);
        expect(
          partnerNotifs.any((n) => n.type == InAppNotificationType.newMessage),
          isTrue,
        );
        expect(
          partnerNotifs.any(
            (n) =>
                n.type == InAppNotificationType.newGoal &&
                n.body == 'Viagem para Gramado' &&
                n.targetRoute == NotificationTargetRoute.goals,
          ),
          isTrue,
        );
        final dqNotif = partnerNotifs.firstWhere(
          (n) => n.type == InAppNotificationType.dailyQuestionAnswered,
        );
        expect(dqNotif.targetRoute, NotificationTargetRoute.dailyQuestion);
        expect(dqNotif.body, isNot(contains(secretAnswer)));

        // Verifica deduplicação nativa ao tentar re-disparar a mesma notificação
        final firstDispatch = await comm.dispatchNativeAlertIfNeeded(dqNotif);
        final duplicateDispatch =
            await comm.dispatchNativeAlertIfNeeded(dqNotif);
        expect(firstDispatch, isTrue);
        expect(duplicateDispatch, isFalse);
        expect(dispatched.where((n) => n.id == dqNotif.id).length, 1);

        // Navegação ao tocar na notificação
        workspace.handleNotificationRoute('goals');
        expect(workspace.currentTabIndex, 2);
      },
    );
  });
}
