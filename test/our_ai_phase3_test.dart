import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:our_space/app.dart';
import 'package:our_space/core/models/audited_record.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/features/auth_and_profile/data/repositories/couple_auth_repository.dart';
import 'package:our_space/features/finance/data/models/finance_transaction_model.dart';
import 'package:our_space/features/finance/data/repositories/finance_repository.dart';
import 'package:our_space/features/goals/data/models/detailed_goal_model.dart';
import 'package:our_space/features/goals/data/repositories/goals_repository.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_memory_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_thread_summary_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_usage_model.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_gateway_repository.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_repository.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_memory_service.dart';
import 'package:our_space/features/our_ai/presentation/controllers/our_ai_chat_controller.dart';
import 'package:our_space/features/planning/data/models/planning_event_model.dart';
import 'package:our_space/features/planning/data/repositories/planning_repository.dart';

class _SpyGatewayRepository implements OurAiGatewayRepository {
  _SpyGatewayRepository({
    OurAiGatewayRepository? delegate,
  }) : _delegate = delegate ?? SimulatedOurAiGatewayRepository();

  final OurAiGatewayRepository _delegate;
  final List<OurAiGatewayRequest> recordedRequests = [];

  @override
  Future<OurAiGatewayHealth> checkHealth() => _delegate.checkHealth();

  @override
  Future<OurAiQuotaSnapshot> fetchUsage({required String coupleId}) =>
      _delegate.fetchUsage(coupleId: coupleId);

  @override
  Future<OurAiGatewayResponse> respond({
    required OurAiGatewayRequest request,
  }) async {
    recordedRequests.add(request);
    return _delegate.respond(request: request);
  }
}

void main() {
  test(
    '1. Modelos OUR AI serializam campos exatos esperados pelas Firestore Rules',
    () {
      final now = DateTime(2026, 11, 11, 10, 30);

      final privMsg = OurAiMessageModel(
        id: 'msg_priv_01',
        coupleId: 'couple_1',
        ownerUid: 'uid_a',
        visibility: VisibilityScope.privateScope,
        threadKind: OurAiThreadKind.individual,
        senderUid: 'uid_a',
        senderRole: OurAiSenderRole.partnerBlue,
        senderName: 'Bruno',
        text: 'Nota privada sobre surpresa',
        createdBy: 'uid_a',
        createdAt: now,
        updatedBy: 'uid_a',
        updatedAt: now,
      );
      final privMap = privMsg.toPrivateFirestoreMap();
      expect(privMap.keys.length, 18);
      expect(privMap.containsKey('aiRequested'), isFalse);
      expect(privMap['visibility'], 'private');
      expect(privMap['threadKind'], 'individual');

      final sharedMsg = OurAiMessageModel(
        id: 'msg_shared_01',
        coupleId: 'couple_1',
        ownerUid: 'uid_b',
        visibility: VisibilityScope.shared,
        threadKind: OurAiThreadKind.shared,
        senderUid: 'our_ai',
        senderRole: OurAiSenderRole.assistant,
        senderName: 'OUR AI',
        aiRequested: true,
        text: 'Sugestão para o casal',
        tokenUsage: const OurAiTokenUsage(
          provider: 'simulated',
          model: 'gpt-6-luna',
          inputTokens: 320,
          cachedInputTokens: 120,
          outputTokens: 64,
          reasoningTokens: 0,
          estimatedCostUsd: 0,
          estimatedCostBrl: 0,
        ),
        createdBy: 'uid_b',
        createdAt: now,
        updatedBy: 'uid_b',
        updatedAt: now,
      );
      final sharedMap = sharedMsg.toSharedFirestoreMap();
      expect(sharedMap.keys.length, 19);
      expect(sharedMap['aiRequested'], isTrue);
      expect(sharedMap['senderUid'], 'our_ai');
      expect(sharedMap['senderRole'], 'assistant');

      final privMem = OurAiMemoryModel(
        id: 'mem_1',
        coupleId: 'couple_1',
        ownerUid: 'uid_a',
        visibility: VisibilityScope.privateScope,
        category: OurAiMemoryCategory.financeRule,
        content: 'Reserva surpresa de R\$ 300',
        sourceThreadKind: OurAiThreadKind.shared, // deve forçar individual
        isPinned: true,
        confidence: 1.0,
        lastUsedAt: now,
        createdBy: 'uid_a',
        createdAt: now,
        updatedBy: 'uid_a',
        updatedAt: now,
      );
      final memMap = privMem.toFirestoreMap();
      expect(memMap.keys.length, 14);
      expect(memMap['sourceThreadKind'], 'individual');

      final summaryId = OurAiThreadSummaryModel.resolveDocumentId(
        threadKind: OurAiThreadKind.individual,
        ownerUid: 'uid_a',
      );
      expect(summaryId, 'private_uid_a');
      expect(
        OurAiThreadSummaryModel.resolveDocumentId(
          threadKind: OurAiThreadKind.shared,
          ownerUid: 'uid_a',
        ),
        'shared',
      );

      final usage = OurAiUsageModel.empty(
        coupleId: 'couple_1',
        ownerUid: 'uid_a',
        monthKey: '2026-11',
        now: now,
      ).accumulate(
        actorUid: 'uid_a',
        delta: sharedMsg.tokenUsage!,
        now: now,
      );
      final usageMap = usage.toFirestoreMap();
      expect(usageMap.keys.length, 18);
      expect(usageMap['requestCount'], 1);
      expect(usageMap['visibility'], 'shared');
    },
  );

  test(
    '2. Dois usuários simultâneos: isolamento estrito no Individual, sincronização em tempo real no Compartilhado e bloqueio de IA sem solicitação',
    () async {
      final ourAiRepo = InMemoryOurAiRepository();
      final spyGatewayUser1 = _SpyGatewayRepository();
      final spyGatewayUser2 = _SpyGatewayRepository();

      final now = DateTime(2026, 11, 11, 14, 0);
      const coupleId = 'couple_ana_bruno';
      const brunoUid = 'uid_bruno';
      const anaUid = 'uid_ana';

      // Dados privados + compartilhados para auditar barreira de contexto
      final transactions = [
        FinanceTransactionModel(
          id: 'tx_shared',
          coupleId: coupleId,
          title: 'Mercado Compartilhado',
          amount: 450.0,
          isIncome: false,
          categoryName: 'Alimentação',
          transactionDate: now,
          responsibleUid: brunoUid,
          notes: 'Despesa do casal',
          paymentMethod: 'PIX',
          audit: AuditMetadata(
            ownerUid: brunoUid,
            createdBy: brunoUid,
            updatedBy: brunoUid,
            createdAt: now,
            updatedAt: now,
            visibility: VisibilityScope.shared,
          ),
        ),
        FinanceTransactionModel(
          id: 'tx_bruno_secret',
          coupleId: coupleId,
          title: 'Aliança Secreta Bruno',
          amount: 1200.0,
          isIncome: false,
          categoryName: 'Presentes',
          transactionDate: now,
          responsibleUid: brunoUid,
          notes: 'Surpresa privada do Bruno',
          paymentMethod: 'PIX',
          audit: AuditMetadata(
            ownerUid: brunoUid,
            createdBy: brunoUid,
            updatedBy: brunoUid,
            createdAt: now,
            updatedAt: now,
            visibility: VisibilityScope.privateScope,
          ),
        ),
        FinanceTransactionModel(
          id: 'tx_ana_secret',
          coupleId: coupleId,
          title: 'Presente Secreto Ana',
          amount: 380.0,
          isIncome: false,
          categoryName: 'Presentes',
          transactionDate: now,
          responsibleUid: anaUid,
          notes: 'Surpresa privada da Ana',
          paymentMethod: 'PIX',
          audit: AuditMetadata(
            ownerUid: anaUid,
            createdBy: anaUid,
            updatedBy: anaUid,
            createdAt: now,
            updatedAt: now,
            visibility: VisibilityScope.privateScope,
          ),
        ),
      ];

      final goals = [
        DetailedGoalModel(
          id: 'goal_shared',
          coupleId: coupleId,
          title: 'Viagem de Férias',
          description: 'Meta do casal',
          coverImageKey: 'cover_travel',
          categoryName: 'Viagens',
          targetAmount: 5000,
          initialSavedAmount: 1500,
          currentAmount: 2500,
          startDate: now,
          endDate: now.add(const Duration(days: 90)),
          responsibleUid: brunoUid,
          isSharedType: true,
          colorHex: '#F078B5',
          isArchived: false,
          contributions: const [],
          audit: AuditMetadata(
            ownerUid: brunoUid,
            createdBy: brunoUid,
            updatedBy: brunoUid,
            createdAt: now,
            updatedAt: now,
            visibility: VisibilityScope.shared,
          ),
        ),
        DetailedGoalModel(
          id: 'goal_bruno_priv',
          coupleId: coupleId,
          title: 'Surpresa Secreta Aniversário',
          description: 'Só Bruno vê',
          coverImageKey: 'cover_gift',
          categoryName: 'Presentes',
          targetAmount: 800,
          initialSavedAmount: 200,
          currentAmount: 400,
          startDate: now,
          endDate: now.add(const Duration(days: 30)),
          responsibleUid: brunoUid,
          isSharedType: false,
          colorHex: '#397BFA',
          isArchived: false,
          contributions: const [],
          audit: AuditMetadata(
            ownerUid: brunoUid,
            createdBy: brunoUid,
            updatedBy: brunoUid,
            createdAt: now,
            updatedAt: now,
            visibility: VisibilityScope.privateScope,
          ),
        ),
      ];

      final events = [
        DetailedPlanningEventModel(
          id: 'ev_priv_bruno',
          coupleId: coupleId,
          title: 'Buscar aliança em segredo',
          description: 'Privado',
          eventDate: now.add(const Duration(days: 2)),
          startTimeMinutes: 14 * 60,
          endTimeMinutes: 15 * 60,
          category: 'Pessoal',
          responsibleUid: brunoUid,
          responsibleName: 'Bruno',
          participantUids: const [brunoUid],
          ownerUid: brunoUid,
          scope: VisibilityScope.privateScope,
          createdAt: now,
          updatedAt: now,
          updatedByUid: brunoUid,
        ),
      ];

      OurAiWorkspaceContextData buildCtxFor(String uid) =>
          OurAiWorkspaceContextData(
            coupleName: 'Ana & Bruno',
            visibleTransactions: transactions
                .where(
                  (t) =>
                      t.audit.visibility != VisibilityScope.privateScope ||
                      t.audit.ownerUid == uid,
                )
                .toList(),
            visibleGoals: goals
                .where(
                  (g) =>
                      g.audit.visibility != VisibilityScope.privateScope ||
                      g.audit.ownerUid == uid,
                )
                .toList(),
            visibleEvents: events.where((e) => e.ownerUid == uid).toList(),
            visibleTasks: const [],
            visibleTrips: const [],
            sharedBalance: 3550.0,
            viewerIndividualBalance: uid == brunoUid ? -1200.0 : -380.0,
          );

      final brunoCtrl = OurAiChatController(
        repository: ourAiRepo,
        authenticatedGatewayRepository: spyGatewayUser1,
        workspaceContextProvider: () => buildCtxFor(brunoUid),
      );
      final anaCtrl = OurAiChatController(
        repository: ourAiRepo,
        authenticatedGatewayRepository: spyGatewayUser2,
        workspaceContextProvider: () => buildCtxFor(anaUid),
      );

      brunoCtrl.syncSession(
        coupleId: coupleId,
        viewerUid: brunoUid,
        viewerName: 'Bruno',
        viewerIsBlueTheme: true,
        isAuthenticated: true,
        hasCoupleSpace: true,
      );
      anaCtrl.syncSession(
        coupleId: coupleId,
        viewerUid: anaUid,
        viewerName: 'Ana',
        viewerIsBlueTheme: false,
        isAuthenticated: true,
        hasCoupleSpace: true,
      );
      await Future<void>.delayed(Duration.zero);

      // A) Memórias privadas separadas + memória compartilhada
      final brunoPrivMem = await brunoCtrl.createPrivateMemory(
        category: OurAiMemoryCategory.constraint,
        content: 'Segredo do Bruno: guardar R\$ 1.200 sem avisar a Ana',
        isPinned: true,
      );
      final anaPrivMem = await anaCtrl.createPrivateMemory(
        category: OurAiMemoryCategory.preference,
        content: 'Segredo da Ana: comprar camisa surpresa para o Bruno',
      );
      final sharedMem = await brunoCtrl.createSharedMemory(
        category: OurAiMemoryCategory.routine,
        content: 'Combinamos jantar leve às sextas-feiras',
      );
      await Future<void>.delayed(Duration.zero);

      expect(brunoPrivMem, isNotNull);
      expect(anaPrivMem, isNotNull);
      expect(sharedMem, isNotNull);

      // Bruno vê apenas sua memória privada + compartilhada; jamais vê a da Ana
      expect(brunoCtrl.privateMemories.map((m) => m.id), [brunoPrivMem!.id]);
      expect(anaCtrl.privateMemories.map((m) => m.id), [anaPrivMem!.id]);
      expect(brunoCtrl.sharedMemories.map((m) => m.id), [sharedMem!.id]);
      expect(anaCtrl.sharedMemories.map((m) => m.id), [sharedMem.id]);

      // Ana não pode editar nem excluir memória privada do Bruno
      await expectLater(
        () => anaCtrl.updateMemory(
          existing: brunoPrivMem,
          newContent: 'Tentativa indevida',
        ),
        throwsA(isA<OurAiMemoryException>()),
      );
      await expectLater(
        () => anaCtrl.deleteMemory(brunoPrivMem),
        throwsA(isA<OurAiMemoryException>()),
      );

      // B) Mensagem no Chat Individual do Bruno NÃO aparece para Ana
      await brunoCtrl.sendMessage('Qual meu resumo financeiro individual?');
      await Future<void>.delayed(Duration.zero);

      expect(brunoCtrl.privateMessages.length, 2); // Bruno + OUR AI
      expect(anaCtrl.privateMessages, isEmpty);
      expect(spyGatewayUser1.recordedRequests.length, 1);
      final privReq = spyGatewayUser1.recordedRequests.last;
      expect(
        privReq.context.memories.any((m) => m.visibility == 'private'),
        isTrue,
      );
      expect(
        privReq.context.memories.any((m) => m.content.contains('camisa surpresa')),
        isFalse,
      );

      // C) Alterna ambos para Chat Compartilhado
      brunoCtrl.setThreadKind(OurAiThreadKind.shared);
      anaCtrl.setThreadKind(OurAiThreadKind.shared);

      // Mensagem normal entre integrantes NÃO chama gateway nem aciona IA
      await brunoCtrl.sendMessage('Amor, que horas saímos hoje?');
      await Future<void>.delayed(Duration.zero);

      expect(spyGatewayUser1.recordedRequests.length, 1); // não aumentou!
      expect(brunoCtrl.sharedMessages.length, 1);
      expect(anaCtrl.sharedMessages.length, 1);
      expect(anaCtrl.sharedMessages.first.senderName, 'Bruno');
      expect(anaCtrl.sharedMessages.first.aiRequested, isFalse);

      // Ana responde normalmente (também sem acionar IA)
      await anaCtrl.sendMessage('Por volta das 19h!');
      await Future<void>.delayed(Duration.zero);

      expect(spyGatewayUser2.recordedRequests, isEmpty);
      expect(brunoCtrl.sharedMessages.length, 2);
      expect(brunoCtrl.sharedMessages[1].senderName, 'Ana');
      expect(brunoCtrl.sharedMessages[1].senderRole, OurAiSenderRole.partnerPink);

      // Agora Bruno solicita explicitamente a OUR AI no Chat Compartilhado
      await brunoCtrl.sendMessage(
        '@ourai qual o resumo das finanças e metas do casal?',
      );
      await Future<void>.delayed(Duration.zero);

      expect(spyGatewayUser1.recordedRequests.length, 2);
      final sharedReq = spyGatewayUser1.recordedRequests.last;
      expect(sharedReq.threadKind, OurAiThreadKind.shared);
      // Barreira estrita no Chat Compartilhado: zero memórias/dados privados
      expect(sharedReq.context.includedVisibilityScopes, isNot(contains('private')));
      expect(
        sharedReq.context.memories.any((m) => m.visibility == 'private'),
        isFalse,
      );
      expect(
        jsonEncode(sharedReq.toJson()),
        isNot(contains('Aliança Secreta Bruno')),
      );
      expect(
        jsonEncode(sharedReq.toJson()),
        isNot(contains('Segredo do Bruno')),
      );
      expect(
        jsonEncode(sharedReq.toJson()),
        isNot(contains('Segredo da Ana')),
      );
      expect(
        sharedReq.context.moduleSnapshot['finance']?['individualBalance'],
        isNull,
      );
      // Soma compartilhada ignora os R$ 1.200 privados do Bruno (apenas R$ 450)
      expect(
        sharedReq.context.moduleSnapshot['finance']?['monthlyExpenseTotal'],
        450.0,
      );

      // Ambos enxergam a solicitação + resposta da OUR AI sincronizadas
      expect(brunoCtrl.sharedMessages.length, 4);
      expect(anaCtrl.sharedMessages.length, 4);
      expect(anaCtrl.sharedMessages.last.isFromAi, isTrue);
      expect(anaCtrl.sharedMessages.last.isSimulatedResponse, isTrue);

      // D) CRUD em memória compartilhada (editar e excluir) reflete nos dois usuários
      await anaCtrl.updateMemory(
        existing: sharedMem,
        newContent: 'Combinamos jantar leve às sextas e filmes aos domingos',
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        brunoCtrl.sharedMemories.first.content,
        'Combinamos jantar leve às sextas e filmes aos domingos',
      );

      await anaCtrl.deleteMemory(sharedMem);
      await Future<void>.delayed(Duration.zero);
      expect(brunoCtrl.sharedMemories, isEmpty);

      // E) Recuperação de histórico ao reabrir o aplicativo (novo controller)
      final reopenedBrunoCtrl = OurAiChatController(
        repository: ourAiRepo,
        authenticatedGatewayRepository: spyGatewayUser1,
      );
      reopenedBrunoCtrl.syncSession(
        coupleId: coupleId,
        viewerUid: brunoUid,
        viewerName: 'Bruno',
        viewerIsBlueTheme: true,
        isAuthenticated: true,
        hasCoupleSpace: true,
      );
      await Future<void>.delayed(Duration.zero);

      expect(reopenedBrunoCtrl.privateMessages.length, 2);
      expect(reopenedBrunoCtrl.sharedMessages.length, 4);
      expect(reopenedBrunoCtrl.privateMemories.length, 1);
      expect(reopenedBrunoCtrl.monthlyUsage?.requestCount, 2);

      reopenedBrunoCtrl.dispose();
      brunoCtrl.dispose();
      anaCtrl.dispose();
      ourAiRepo.dispose();
    },
  );

  test(
    '3. Integracao HTTP EdgeOpenAiGatewayRepository: ID Token, App Check Token, idempotencia no retry e tratamento de erros',
    () async {
      int postCount = 0;
      String? capturedAuthHeader;
      String? capturedAppCheckHeader;
      final List<String> clientMessageIds = [];

      final mockHttp = MockClient((http.Request req) async {
        if (req.method == 'GET' && req.url.path == '/health') {
          return http.Response(
            jsonEncode({
              'ok': true,
              'service': 'our-space-ai-gateway',
              'mode': 'simulated',
              'model': 'gpt-6-luna',
              'liveOpenAiEnabled': false,
              'firebaseProjectId': 'our-space-20d65',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (req.method == 'POST' && req.url.path == '/v1/our-ai/respond') {
          postCount += 1;
          capturedAuthHeader = req.headers['Authorization'];
          capturedAppCheckHeader = req.headers['X-Firebase-AppCheck'];
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          clientMessageIds.add(body['clientMessageId'] as String);

          if (postCount == 1) {
            throw const SocketException('Temporary offline error');
          }

          return http.Response(
            jsonEncode({
              'ok': true,
              'idempotentReplay': false,
              'provider': 'simulated',
              'model': 'gpt-6-luna',
              'threadKind': body['threadKind'],
              'outputText':
                  '[Simulado Worker] Resposta autenticada recebida com sucesso.',
              'toolCalls': [],
              'encryptedReasoningItems': [],
              'usage': {
                'inputTokens': 260,
                'cachedInputTokens': 150,
                'outputTokens': 55,
                'reasoningTokens': 0,
              },
              'cost': {
                'model': 'gpt-6-luna',
                'totalCostUsd': 0.0,
                'totalCostBrl': 0.0,
              },
              'quota': {
                'dayKey': '2026-11-11',
                'monthKey': '2026-11',
                'uidDailyRequestsUsed': 1,
                'uidDailyRequestsLimit': 15,
                'coupleDailyRequestsUsed': 1,
                'coupleDailyRequestsLimit': 25,
                'coupleMonthlyRequests': 1,
                'coupleMonthlyInputTokens': 260,
                'coupleMonthlyCachedInputTokens': 150,
                'coupleMonthlyOutputTokens': 55,
                'coupleMonthlyReasoningTokens': 0,
                'coupleMonthlyCostUsd': 0.0,
                'coupleMonthlyCostBrl': 0.0,
                'monthlyBudgetBrl': 40.0,
              },
              'privacyGuarantee': {
                'statelessOpenAiStore': false,
                'sharedThreadPrivateFilterActive':
                    body['threadKind'] == 'shared',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.Response('Not found', 404);
      });

      final edgeGateway = EdgeOpenAiGatewayRepository(
        httpClient: mockHttp,
        idTokenProvider: () async => 'firebase_id_token_mock_1234567890',
        appCheckTokenProvider: () async => 'app_check_token_mock_1234567890',
      );

      final health = await edgeGateway.checkHealth();
      expect(health.ok, isTrue);
      expect(health.mode, 'simulated');
      expect(health.liveOpenAiEnabled, isFalse);

      final ourAiRepo = InMemoryOurAiRepository();
      final ctrl = OurAiChatController(
        repository: ourAiRepo,
        authenticatedGatewayRepository: edgeGateway,
      );
      ctrl.syncSession(
        coupleId: 'couple_http',
        viewerUid: 'uid_http_1',
        viewerName: 'Bruno',
        viewerIsBlueTheme: true,
        isAuthenticated: true,
        hasCoupleSpace: true,
      );
      await Future<void>.delayed(Duration.zero);

      // 1ª tentativa falha com erro de rede -> mensagem do usuário fica salva + retry disponível
      final firstResult = await ctrl.sendMessage('Testando conexão segura');
      expect(firstResult, isFalse);
      expect(ctrl.lastErrorMessage, contains('Sem conexão'));
      expect(ctrl.failedRetryMessage, isNotNull);
      expect(ctrl.privateMessages.length, 1);

      // Reenvio mantém exatamente o mesmo clientMessageId para idempotência
      final retryResult = await ctrl.retryFailedMessage();
      expect(retryResult, isTrue);
      expect(ctrl.lastErrorMessage, isNull);
      expect(ctrl.failedRetryMessage, isNull);
      expect(ctrl.privateMessages.length, 2);
      expect(ctrl.privateMessages.last.text, contains('[Simulado Worker]'));
      expect(clientMessageIds.length, 2);
      expect(clientMessageIds[0], clientMessageIds[1]);
      expect(capturedAuthHeader, 'Bearer firebase_id_token_mock_1234567890');
      expect(capturedAppCheckHeader, 'app_check_token_mock_1234567890');

      // Teste de barreira contra injeção privada no Chat Compartilhado
      await expectLater(
        () => edgeGateway.respond(
          request: OurAiGatewayRequest(
            clientMessageId: 'msg_privacy_probe_01',
            coupleId: 'couple_http',
            threadKind: OurAiThreadKind.shared,
            userMessage: 'Tente vazar privado',
            history: const [],
            context: const OurAiGatewayContextPayload(
              coupleName: 'Teste',
              partnerName: 'Bruno',
              partnerTheme: 'blue',
              privacyScopeNote: 'Casal',
              includedVisibilityScopes: ['shared', 'private'],
              memories: [],
              moduleSnapshot: {},
            ),
          ),
        ),
        throwsA(
          isA<OurAiGatewayException>()
              .having((e) => e.code, 'code', 'PRIVACY_BOUNDARY_VIOLATION')
              .having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      // Teste de erro 429 (cota excedida)
      final quotaExceededGateway = EdgeOpenAiGatewayRepository(
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'ok': false,
              'error': {
                'code': 'DAILY_USER_QUOTA_EXCEEDED',
                'message': 'Limite diário individual atingido (15/15).',
              },
            }),
            429,
          ),
        ),
        idTokenProvider: () async => 'firebase_id_token_mock_1234567890',
        appCheckTokenProvider: () async => 'app_check_token_mock_1234567890',
      );
      await expectLater(
        () => quotaExceededGateway.respond(
          request: const OurAiGatewayRequest(
            clientMessageId: 'msg_quota_probe_01',
            coupleId: 'couple_http',
            threadKind: OurAiThreadKind.individual,
            userMessage: 'Oi',
            history: [],
            context: OurAiGatewayContextPayload(
              coupleName: 'Teste',
              partnerName: 'Bruno',
              partnerTheme: 'blue',
              privacyScopeNote: 'Individual',
              includedVisibilityScopes: ['private', 'shared'],
              memories: [],
              moduleSnapshot: {},
            ),
          ),
        ),
        throwsA(
          isA<OurAiGatewayException>()
              .having((e) => e.statusCode, 'statusCode', 429)
              .having((e) => e.isQuotaOrRateLimitError, 'isQuota', isTrue),
        ),
      );

      ctrl.dispose();
      ourAiRepo.dispose();
    },
  );

  testWidgets(
    '4. Interface OUR AI: alternancia Individual/Casal, envio sem IA no Casal, acionamento explicito e gerenciador de memorias',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = CoupleWorkspaceController(
        repository: InMemoryCoupleAuthRepository(),
        financeRepository: InMemoryFinanceRepository(),
        goalsRepository: InMemoryGoalsRepository(),
        planningRepository: InMemoryPlanningRepository(),
        ourAiRepository: InMemoryOurAiRepository(),
        initialShowDemoData: true,
      );

      await tester.pumpWidget(OurSpaceApp(controller: controller));
      await tester.pumpAndSettle();

      // Navega até a aba OUR AI
      await tester.tap(find.text('OUR AI'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('our_ai_mode_individual')), findsOneWidget);
      expect(find.byKey(const ValueKey('our_ai_mode_shared')), findsOneWidget);
      expect(find.byKey(const ValueKey('our_ai_memories_button')), findsOneWidget);

      // Envia mensagem no Chat Individual -> deve receber resposta simulada da OUR AI
      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        'Como está nossa próxima folga conjunta?',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      expect(
        controller.ourAiController.lastErrorMessage,
        isNull,
        reason: 'Erro inesperado: ${controller.ourAiController.lastErrorMessage}',
      );
      expect(
        controller.ourAiController.privateMessages.map((m) => m.text).toList(),
        hasLength(2),
      );

      expect(
        find.textContaining('Como está nossa próxima folga conjunta?'),
        findsOneWidget,
      );
      expect(find.textContaining('Modo Simulado • Chat Individual'), findsOneWidget);

      // Alterna para Chat Compartilhado (Casal)
      await tester.tap(find.byKey(const ValueKey('our_ai_mode_shared')));
      await tester.pumpAndSettle();

      // Mensagem normal entre integrantes NÃO aciona a IA
      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        'Oi amor, tudo bem?',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      expect(find.text('Oi amor, tudo bem?'), findsOneWidget);
      expect(find.textContaining('Modo Simulado • Chat Compartilhado'), findsNothing);

      // Ativa explicitamente "Chamar OUR AI" e envia mensagem
      await tester.tap(
        find.byKey(const ValueKey('our_ai_shared_ask_ai_toggle')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        'Qual o saldo do casal?',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Modo Simulado • Chat Compartilhado'),
        findsOneWidget,
      );

      // Abre painel de memórias e adiciona uma memória compartilhada
      await tester.tap(find.byKey(const ValueKey('our_ai_memories_button')));
      await tester.pumpAndSettle();
      expect(find.text('Memórias da OUR AI'), findsOneWidget);

      await tester.tap(find.text('Nova'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).last,
        'Preferimos viajar para cidades de serra.',
      );
      await tester.tap(find.text('Adicionar'));
      await tester.pumpAndSettle();

      expect(
        find.text('Preferimos viajar para cidades de serra.'),
        findsOneWidget,
      );

      controller.dispose();
    },
  );
}
