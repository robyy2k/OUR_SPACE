import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/core/theme/app_theme.dart';
import 'package:our_space/features/couple_experience/data/models/couple_memory_model.dart';
import 'package:our_space/features/couple_experience/data/models/home_layout_config_model.dart';
import 'package:our_space/features/couple_experience/data/models/special_date_model.dart';
import 'package:our_space/features/couple_experience/presentation/controllers/couple_experience_controller.dart';
import 'package:our_space/features/couple_experience/presentation/screens/memories_and_timeline_screen.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_repository.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_memory_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_dispatcher_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_tool_registry.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_write_tools.dart';

void main() {
  group('Etapa 4 — 1. CRUD de Memórias, Validação, Ordenação, Filtros e Favoritos', () {
    test('Valida título obrigatório, ordena cronologicamente, filtra categoria/busca/favoritos e salva reações', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      // Validação de campo obrigatório
      expect(
        () => exp.saveMemory(
          title: '   ',
          eventDate: DateTime(2026, 5, 10),
          actorUid: 'uid_a',
          actorName: 'Bruno',
        ),
        throwsArgumentError,
      );

      final m1 = await exp.saveMemory(
        title: 'Viagem para Gramado',
        description: 'Frio e fondue',
        eventDate: DateTime(2025, 7, 15),
        category: CoupleMemoryCategory.trips,
        location: 'Gramado, RS',
        isFavorite: true,
        actorUid: 'uid_a',
        actorName: 'Bruno',
      );
      final m2 = await exp.saveMemory(
        title: 'Primeiro café juntos',
        description: 'Chuva lá fora',
        eventDate: DateTime(2024, 6, 12),
        category: CoupleMemoryCategory.firstDate,
        actorUid: 'uid_b',
        actorName: 'Ana',
      );
      final mPrivate = await exp.saveMemory(
        title: 'Nota privada de A',
        eventDate: DateTime(2026, 1, 10),
        category: CoupleMemoryCategory.dailyLife,
        visibility: VisibilityScope.privateScope,
        actorUid: 'uid_a',
        actorName: 'Bruno',
      );

      // Ordenação mais recentes primeiro (para A: 2026 -> 2025 -> 2024)
      final listA = exp.visibleMemoriesFor('uid_a', newestFirst: true);
      expect(listA.map((m) => m.id).toList(), [mPrivate.id, m1.id, m2.id]);

      // Ordenação mais antigas primeiro
      final oldestA = exp.visibleMemoriesFor('uid_a', newestFirst: false);
      expect(oldestA.map((m) => m.id).toList(), [m2.id, m1.id, mPrivate.id]);

      // Privacidade: B NÃO vê memória privada de A
      final listB = exp.visibleMemoriesFor('uid_b');
      expect(listB.map((m) => m.id).toList(), [m1.id, m2.id]);

      // Filtro por categoria e favoritos e palavra-chave
      expect(
        exp.visibleMemoriesFor('uid_b', category: CoupleMemoryCategory.trips).length,
        1,
      );
      expect(exp.visibleMemoriesFor('uid_b', onlyFavorites: true).first.id, m1.id);
      expect(exp.visibleMemoriesFor('uid_b', query: 'fondue').first.id, m1.id);

      // Favoritar e reagir
      await exp.toggleMemoryFavorite(memoryId: m2.id, actorUid: 'uid_b');
      await exp.setMemoryReaction(
        memoryId: m2.id,
        actorUid: 'uid_b',
        emoji: '❤️',
      );
      final updatedM2 =
          exp.visibleMemoriesFor('uid_b').firstWhere((m) => m.id == m2.id);
      expect(updatedM2.isFavorite, isTrue);
      expect(updatedM2.reactions['uid_b'], '❤️');

      // Bloqueia edição/exclusão de memória privada por outro integrante
      expect(
        () => exp.deleteMemory(memoryId: mPrivate.id, actorUid: 'uid_b'),
        throwsStateError,
      );

      // Exclusão legítima
      await exp.deleteMemory(memoryId: mPrivate.id, actorUid: 'uid_a');
      expect(exp.visibleMemoriesFor('uid_a').length, 2);
    });
  });

  group('Etapa 4 — 2. Proteção de Fotografias Locais (Sem Storage / Sem Blob no Firestore)', () {
    test('Preserva arquivo local apenas no dispositivo do autor e nunca grava bytes/path no Firestore', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      // Cria arquivo temporário local simulando foto da galeria
      final tempDir = Directory.systemTemp.createTempSync('our_space_mem_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final fakePhoto = File('${tempDir.path}/foto_praia.jpg')
        ..writeAsBytesSync(const [1, 2, 3, 4]);

      final mem = await exp.saveMemory(
        title: 'Pôr do sol',
        eventDate: DateTime(2026, 2, 14),
        category: CoupleMemoryCategory.outings,
        localPhoto: MemoryLocalPhotoInfo(
          fileName: 'foto_praia.jpg',
          ownerUid: 'uid_a',
          sha256: 'abc123',
          localFilePath: fakePhoto.path,
        ),
        actorUid: 'uid_a',
        actorName: 'Bruno',
      );

      // Metadados no Firestore NUNCA contêm caminho local do SO nem bytes
      final map = mem.toFirestoreMap();
      expect(map['hasLocalPhoto'], isTrue);
      expect(map['localPhotoFileName'], 'foto_praia.jpg');
      expect(map['localPhotoOwnerUid'], 'uid_a');
      expect(map.containsKey('localFilePath'), isFalse);
      expect(map.containsKey('base64Data'), isFalse);

      // Dispositivo de A resolve o arquivo local; dispositivo de B recebe null (honestidade!)
      expect(
        exp.localPhotoPathForMemory(memory: mem, viewerUid: 'uid_a'),
        fakePhoto.path,
      );
      expect(
        exp.localPhotoPathForMemory(memory: mem, viewerUid: 'uid_b'),
        isNull,
      );
    });
  });

  group('Etapa 4 — 3. Linha do Tempo, Datas Especiais e Cartão Redimensionável', () {
    test('Integra início do namoro, datas especiais passadas/futuras e memórias sem duplicar', () async {
      final exp = CoupleExperienceController();
      addTearDown(exp.dispose);

      final refNow = DateTime(2026, 6, 1);

      await exp.setRelationshipStartDate(
        date: DateTime(2024, 6, 12),
        actorUid: 'uid_a',
      );
      // Data especial com mesma data + categoria relationshipStart NÃO deve duplicar
      await exp.saveSpecialDate(
        title: 'Começo do namoro',
        date: DateTime(2024, 6, 12),
        category: SpecialDateCategory.relationshipStart,
        actorUid: 'uid_a',
      );
      final futureTripDate = await exp.saveSpecialDate(
        title: 'Viagem de férias',
        date: DateTime(2026, 12, 20),
        category: SpecialDateCategory.custom,
        isRecurringYearly: false,
        actorUid: 'uid_a',
      );
      final pastAnniv = await exp.saveSpecialDate(
        title: '1º Aniversário',
        date: DateTime(2025, 6, 12),
        category: SpecialDateCategory.anniversary,
        actorUid: 'uid_a',
      );
      await exp.saveMemory(
        title: 'Jantar do 1º ano',
        eventDate: DateTime(2025, 6, 12),
        category: CoupleMemoryCategory.specialDates,
        linkedSpecialDateId: pastAnniv.id,
        actorUid: 'uid_a',
        actorName: 'Bruno',
      );
      await exp.saveMemory(
        title: 'Chaves do apartamento',
        eventDate: DateTime(2026, 3, 1),
        category: CoupleMemoryCategory.achievements,
        actorUid: 'uid_b',
        actorName: 'Ana',
      );

      final timeline = exp.buildTimelineFor(
        'uid_a',
        newestFirst: true,
        now: refNow,
      );

      // 1 start + 2 special dates (sem duplicar start) + 2 memories = 5
      expect(timeline.length, 5);
      expect(timeline.first.kind, TimelineEntryKind.specialDateUpcoming);
      expect(timeline.first.isFuture, isTrue);
      expect(timeline.first.specialDate?.id, futureTripDate.id);

      final achievementNode = timeline.firstWhere(
        (e) => e.kind == TimelineEntryKind.achievement,
      );
      expect(achievementNode.title, 'Chaves do apartamento');

      final linkedAnnivNode = timeline.firstWhere(
        (e) => e.specialDate?.id == pastAnniv.id,
      );
      expect(linkedAnnivNode.linkedMemoriesCount, 1);
      expect(linkedAnnivNode.isFuture, isFalse);

      // Redimensionamento do cartão de Memórias na Home Modular
      expect(
        exp.homeLayoutFor('uid_a').widthFor(HomeCardId.memories),
        HomeCardWidth.full,
      );
      await exp.toggleHomeCardWidth(
        userUid: 'uid_a',
        cardId: HomeCardId.memories,
      );
      expect(
        exp.homeLayoutFor('uid_a').widthFor(HomeCardId.memories),
        HomeCardWidth.half,
      );
      final restored = HomeLayoutConfig.fromFirestore(
        exp.homeLayoutFor('uid_a').toFirestoreMap(),
      );
      expect(restored.widthFor(HomeCardId.memories), HomeCardWidth.half);
    });
  });

  group('Etapa 4 — 4. Integração OUR AI e Regras Firestore', () {
    test('OUR AI consulta memórias/linha do tempo respeitando privacidade e exige confirmação para criar/excluir', () async {
      final workspace = CoupleWorkspaceController();
      addTearDown(workspace.dispose);

      final ownerUid = workspace.activeViewer.uid;
      await workspace.coupleExperienceController.saveMemory(
        title: 'Segredo pessoal',
        eventDate: DateTime(2026, 4, 1),
        visibility: VisibilityScope.privateScope,
        actorUid: ownerUid,
        actorName: workspace.activeViewer.displayName,
      );
      final sharedMem = await workspace.coupleExperienceController.saveMemory(
        title: 'Show inesquecível',
        eventDate: DateTime(2026, 5, 1),
        category: CoupleMemoryCategory.outings,
        actorUid: ownerUid,
        actorName: workspace.activeViewer.displayName,
      );

      final dispatcher = OurAiToolDispatcherService();
      final writeTools = const OurAiWriteTools();
      final aiRepo = InMemoryOurAiRepository();
      final memService = OurAiMemoryService();

      final bridge = workspace.buildOurAiWorkspaceBridgeForTest();

      // No Chat Compartilhado, memória privada NÃO aparece!
      final sharedRead = await dispatcher.dispatchStructuredToolCall(
        toolName: 'read_couple_memories',
        rawArguments: const {},
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(sharedRead.replyText, contains('Show inesquecível'));
      expect(sharedRead.replyText, isNot(contains('Segredo pessoal')));

      // Linha do tempo via OUR AI
      final timelineRead = await dispatcher.dispatchStructuredToolCall(
        toolName: 'read_relationship_timeline',
        rawArguments: const {},
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(timelineRead.replyText, contains('Show inesquecível'));
      expect(timelineRead.replyText, isNot(contains('Segredo pessoal')));

      // Criação exige confirmação em 2 etapas
      final createPreview = await dispatcher.dispatchStructuredToolCall(
        toolName: 'create_couple_memory',
        rawArguments: const {
          'title': 'Piquenique no parque',
          'eventDateIso': '2026-06-10',
          'category': 'passeios',
        },
        bridge: bridge,
        threadKind: OurAiThreadKind.shared,
      );
      expect(createPreview.pendingAction, isNotNull);
      expect(createPreview.pendingAction!.verifyDigest(), isTrue);

      final created = await writeTools.executeConfirmedAction(
        action: createPreview.pendingAction!,
        bridge: bridge,
        activeThreadKind: OurAiThreadKind.shared,
        aiRepository: aiRepo,
        memoryService: memService,
      );
      expect(created.createdRecordId, isNotNull);

      // Exclusão exige confirmação em 2 etapas
      final bridgeAfter = workspace.buildOurAiWorkspaceBridgeForTest();
      final delPreview = await dispatcher.dispatchStructuredToolCall(
        toolName: 'delete_couple_memory',
        rawArguments: {'memoryId': sharedMem.id},
        bridge: bridgeAfter,
        threadKind: OurAiThreadKind.shared,
      );
      expect(delPreview.pendingAction, isNotNull);
      await writeTools.executeConfirmedAction(
        action: delPreview.pendingAction!,
        bridge: bridgeAfter,
        activeThreadKind: OurAiThreadKind.shared,
        aiRepository: aiRepo,
        memoryService: memService,
      );
      expect(
        workspace.coupleExperienceController
            .visibleMemoriesFor(ownerUid)
            .any((m) => m.id == sharedMem.id),
        isFalse,
      );

      expect(OurAiToolRegistry.findByName('read_couple_memories'), isNotNull);
      expect(
        OurAiToolRegistry.findByName('read_relationship_timeline'),
        isNotNull,
      );
      expect(OurAiToolRegistry.findByName('create_couple_memory'), isNotNull);
      expect(OurAiToolRegistry.findByName('delete_couple_memory'), isNotNull);
    });

    test('firebase/firestore.rules protege couple_memories com isolamento e menor privilégio', () {
      final rules = File('firebase/firestore.rules').readAsStringSync();
      expect(rules, contains('match /couple_memories/{memoryId}'));
      expect(rules, contains('allow read: if canReadScopedDoc(coupleId);'));
      expect(rules, contains("'localPhotoFileName'"));
      expect(rules, contains("'widthOverrides'"));
    });
  });

  group('Etapa 4 — 5. UI E2E e Responsividade 320px (Dark Mode #101B38)', () {
    testWidgets(
      'MemoriesAndTimelineScreen renderiza abas Memórias e Linha do Tempo sem overflow em 320px Dark Mode',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final controller = CoupleWorkspaceController();
        final ownerUid = controller.activeViewer.uid;

        await controller.coupleExperienceController.setRelationshipStartDate(
          date: DateTime(2024, 6, 12),
          actorUid: ownerUid,
        );
        await controller.coupleExperienceController.saveMemory(
          title: 'Nosso primeiro show',
          description: 'Noite incrível juntos',
          eventDate: DateTime(2026, 5, 10),
          category: CoupleMemoryCategory.outings,
          location: 'São Paulo',
          localPhoto: const MemoryLocalPhotoInfo(
            fileName: 'show.jpg',
            ownerUid: 'other_device_uid',
            sha256: 'hash',
          ),
          actorUid: ownerUid,
          actorName: controller.activeViewer.displayName,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: MemoriesAndTimelineScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nosso primeiro show'), findsOneWidget);
        // Honestidade visual: foto antiga sem photoBase64 exibe nota neutra e remove aviso "sem nuvem no plano gratuito"
        expect(find.textContaining('Foto antiga no aparelho de'), findsOneWidget);
        expect(find.textContaining('sem nuvem no plano gratuito'), findsNothing);
        expect(tester.takeException(), isNull);

        // Alterna para a aba Linha do Tempo
        await tester.tap(find.text('Linha do Tempo'));
        await tester.pumpAndSettle();
        expect(find.text('Início do nosso relacionamento'), findsOneWidget);
        expect(find.text('Nosso primeiro show'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      },
    );
  });
}
