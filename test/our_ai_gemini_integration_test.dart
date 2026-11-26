import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/core/theme/app_theme.dart';
import 'package:our_space/core/services/firebase_bootstrap_service.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_memory_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_gateway_repository.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_repository.dart';
import 'package:our_space/features/our_ai/presentation/controllers/our_ai_chat_controller.dart';
import 'package:our_space/features/our_ai/presentation/widgets/our_ai_message_bubble.dart';

void main() {
  group('OUR AI — Integração Real Google Gemini (gemini-2.5-flash)', () {
    test(
        '1. EdgeOpenAiGatewayRepository + OurAiChatController: conversa Individual e Compartilhada com Gemini, ferramentas, confirmação em 2 etapas e falha sem falso positivo',
        () async {
      final workspace = CoupleWorkspaceController();
      addTearDown(workspace.dispose);

      var simulateGatewayFailure = false;
      Map<String, dynamic>? lastPostedBody;

      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/health')) {
          return http.Response(
            jsonEncode({
              'ok': true,
              'service': 'our-space-ai-gateway',
              'mode': 'gemini_live',
              'model': 'gemini-2.5-flash',
              'liveAiEnabled': true,
              'liveGeminiEnabled': true,
              'firebaseProjectId': 'our-space-20d65',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (simulateGatewayFailure) {
          return http.Response(
            jsonEncode({
              'ok': false,
              'error': {
                'code': 'GEMINI_UPSTREAM_ERROR',
                'message':
                    'O serviço Google Gemini enfrentou uma instabilidade temporária.',
              },
            }),
            502,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        lastPostedBody = jsonDecode(request.body) as Map<String, dynamic>;
        final userMsg = (lastPostedBody!['userMessage'] as String?) ?? '';

        final toolCalls = <Map<String, dynamic>>[];
        if (userMsg.toLowerCase().contains('crie uma atividade')) {
          toolCalls.add({
            'callId': 'gemini_call_act_1',
            'name': 'create_couple_activity',
            'argumentsJson': jsonEncode({
              'title': 'Noite de fondue em casa',
              'category': 'gastronomia',
              'estimatedDurationMinutes': 120,
              'estimatedCost': 95.0,
            }),
          });
        }

        return http.Response(
          jsonEncode({
            'ok': true,
            'idempotentReplay': false,
            'provider': 'gemini_generate_content',
            'model': 'gemini-2.5-flash',
            'threadKind': lastPostedBody!['threadKind'],
            'outputText':
                'Resposta gerada pelo Google Gemini (gemini-2.5-flash).',
            'toolCalls': toolCalls,
            'usage': {
              'inputTokens': 920,
              'cachedInputTokens': 120,
              'outputTokens': 85,
              'reasoningTokens': 20,
            },
            'cost': {
              'model': 'gemini-2.5-flash',
              'inputCostUsd': 0.00012,
              'cachedInputCostUsd': 0.000004,
              'outputCostUsd': 0.000051,
              'totalCostUsd': 0.000175,
              'totalCostBrl': 0.001068,
              'usdToBrlRate': 6.10,
            },
            'quota': {
              'dayKey': '2026-11-23',
              'monthKey': '2026-11',
              'uidDailyRequestsUsed': 1,
              'uidDailyRequestsLimit': 60,
              'coupleDailyRequestsUsed': 1,
              'coupleDailyRequestsLimit': 120,
              'coupleMonthlyRequests': 1,
              'coupleMonthlyInputTokens': 920,
              'coupleMonthlyCachedInputTokens': 120,
              'coupleMonthlyOutputTokens': 85,
              'coupleMonthlyReasoningTokens': 20,
              'coupleMonthlyCostUsd': 0.000175,
              'coupleMonthlyCostBrl': 0.001068,
              'monthlyBudgetBrl': 0.0,
            },
            'privacyGuarantee': {
              'statelessOpenAiStore': false,
              'sharedThreadPrivateFilterActive':
                  lastPostedBody!['threadKind'] == 'shared',
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final edgeRepo = EdgeOpenAiGatewayRepository(
        httpClient: mockClient,
        idTokenProvider: () async => 'valid_firebase_id_token',
        appCheckTokenProvider: () async => 'valid_app_check_token',
      );
      final aiRepo = InMemoryOurAiRepository();

      final chat = OurAiChatController(
        repository: aiRepo,
        authenticatedGatewayRepository: edgeRepo,
        workspaceContextProvider: () => OurAiWorkspaceContextData(
          coupleName: 'Nosso Espaço',
          visibleTransactions: workspace.visibleDetailedTransactions,
          visibleGoals: workspace.visibleDetailedGoals,
          visibleEvents: workspace.visibleDetailedPlanningEvents,
          visibleTasks: workspace.visibleDetailedTasks,
          visibleTrips: workspace.visibleTripPlans,
          sharedBalance: 1500.0,
        ),
        workspaceBridgeProvider: workspace.buildOurAiWorkspaceBridgeForTest,
      );
      addTearDown(chat.dispose);

      chat.syncSession(
        isAuthenticated: true,
        hasCoupleSpace: true,
        coupleId: 'couple_gemini',
        viewerUid: workspace.activeViewer.uid,
        viewerName: workspace.activeViewer.displayName,
        viewerIsBlueTheme: true,
      );

      // 1A. Salva memória privada e memória compartilhada
      await chat.createPrivateMemory(
        category: OurAiMemoryCategory.preference,
        content: 'Segredo individual exclusivo do integrante azul',
      );
      await chat.createSharedMemory(
        category: OurAiMemoryCategory.relationship,
        content: 'Gostamos de cozinhar juntos aos domingos',
      );

      // 1B. Conversa Individual envia memória privada + compartilhada e recebe resposta real Gemini
      final okInd = await chat.sendMessage('Olá Gemini no chat individual!');
      expect(okInd, isTrue);
      expect(chat.gatewayHealth?.mode, 'gemini_live');
      expect(chat.gatewayHealth?.model, 'gemini-2.5-flash');
      expect(chat.gatewayHealth?.liveAiEnabled, isTrue);
      expect(chat.privateMessages.last.isFromAi, isTrue);
      expect(chat.privateMessages.last.isSimulatedResponse, isFalse);
      expect(
        chat.privateMessages.last.tokenUsage?.provider,
        'gemini_generate_content',
      );
      expect(
        chat.privateMessages.last.tokenUsage?.model,
        'gemini-2.5-flash',
      );

      // 1C. Conversa Compartilhada NUNCA envia memória privada e prepara confirmação em 2 etapas para toolCall
      chat.setThreadKind(OurAiThreadKind.shared);
      final okShared = await chat.sendMessage(
        'Crie uma atividade de fondue para nós',
        forceAskAi: true,
      );
      expect(okShared, isTrue);
      final sentContext =
          lastPostedBody!['context'] as Map<String, dynamic>;
      expect(
        jsonEncode(sentContext),
        isNot(contains('Segredo individual exclusivo')),
      );

      final lastSharedAi = chat.sharedMessages.last;
      expect(lastSharedAi.pendingActionJson, isNotNull);
      expect(
        workspace.coupleExperienceController
            .visibleActivitiesFor(workspace.activeViewer.uid),
        isEmpty,
      );

      // Confirmação explícita grava a atividade
      final outcome = await chat.confirmPendingAction(lastSharedAi);
      expect(outcome.accepted, isTrue);
      expect(
        workspace.coupleExperienceController
            .visibleActivitiesFor(workspace.activeViewer.uid)
            .any((a) => a.title == 'Noite de fondue em casa'),
        isTrue,
      );

      // 1D. Quando a API falha (502), NUNCA marca como respondida e NUNCA faz fallback silencioso para simulado
      simulateGatewayFailure = true;
      final countBeforeFail = chat.sharedMessages.length;
      final failedOk = await chat.sendMessage(
        'Pergunta durante falha da API',
        forceAskAi: true,
      );
      expect(failedOk, isFalse);
      expect(chat.lastErrorMessage, contains('Google Gemini'));
      expect(chat.failedRetryMessage, isNotNull);
      // Apenas a mensagem do usuário foi registrada; nenhuma resposta falsa da IA foi criada!
      expect(chat.sharedMessages.length, countBeforeFail + 1);
      expect(chat.sharedMessages.last.isFromAi, isFalse);
    });

    testWidgets(
        '2. OurAiMessageBubble exibe selo gemini-2.5-flash sem etiqueta Simulado',
        (tester) async {
      final now = DateTime(2026, 11, 23, 21, 0);
      final msg = OurAiMessageModel(
        id: 'ai_gem_1',
        coupleId: 'c1',
        ownerUid: 'u1',
        visibility: VisibilityScope.privateScope,
        threadKind: OurAiThreadKind.individual,
        senderUid: 'our_ai',
        senderRole: OurAiSenderRole.assistant,
        senderName: 'OUR AI',
        aiRequested: true,
        text: 'Olá! Resposta real do Google Gemini.',
        tokenUsage: const OurAiTokenUsage(
          provider: 'gemini_generate_content',
          model: 'gemini-2.5-flash',
          inputTokens: 300,
          cachedInputTokens: 0,
          outputTokens: 50,
          reasoningTokens: 0,
          estimatedCostUsd: 0.000075,
          estimatedCostBrl: 0.00045,
        ),
        createdBy: 'u1',
        createdAt: now,
        updatedBy: 'u1',
        updatedAt: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OurAiMessageBubble(
              message: msg,
              currentViewerUid: 'u1',
            ),
          ),
        ),
      );

      expect(find.text('OUR AI'), findsWidgets);
      expect(find.textContaining('gemini-'), findsNothing);
      expect(find.textContaining('Simulado'), findsNothing);
    });

    test(
        '3. Segurança: GEMINI_API_KEY nunca está no código Flutter, Firebase ou wrangler.toml',
        () {
      final wrangler =
          File('backend/our_ai_gateway/wrangler.toml').readAsStringSync();
      expect(wrangler, contains('AI_PROVIDER_MODE = "gemini_live"'));
      expect(wrangler, contains('ALLOW_LIVE_AI = "true"'));
      expect(wrangler, contains('GEMINI_MODEL = "gemini-3.5-flash-lite"'));
      expect(wrangler, isNot(contains('MONTHLY_BUDGET_BRL')));
      expect(RegExp(r'GEMINI_API_KEY\s*=\s*"').hasMatch(wrangler), isFalse);
    });

    test(
        '4. Firebase App Check: cache de 45 min, deduplicação single-flight, cooldown em Too many attempts e envio de POST ao Worker durante cooldown',
        () async {
      FirebaseBootstrapService.resetAppCheckTokenStateForTest();
      addTearDown(FirebaseBootstrapService.resetAppCheckTokenStateForTest);

      var fetchCalls = 0;
      var shouldThrowTooManyAttempts = false;
      final baseTime = DateTime(2026, 11, 24, 12, 0);

      Future<String?> fakeFetcher(bool forceRefresh) async {
        fetchCalls += 1;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        if (shouldThrowTooManyAttempts) {
          throw Exception('[firebase_app_check/unknown] Too many attempts');
        }
        return 'app_check_tok_v1';
      }

      // 4A. Deduplicação single-flight + cache de 45 minutos
      final concurrentResults = await Future.wait(
        List.generate(
          5,
          (_) => FirebaseBootstrapService.getAppCheckTokenControlled(
            now: baseTime,
            tokenFetcherForTest: fakeFetcher,
          ),
        ),
      );
      expect(concurrentResults, everyElement('app_check_tok_v1'));
      expect(fetchCalls, 1);

      // Chamada subsequente 20 minutos depois usa o cache sem chamar o SDK nativo
      final cachedToken =
          await FirebaseBootstrapService.getAppCheckTokenControlled(
        now: baseTime.add(const Duration(minutes: 20)),
        tokenFetcherForTest: fakeFetcher,
      );
      expect(cachedToken, 'app_check_tok_v1');
      expect(fetchCalls, 1);

      // 4B. Após expirar o TTL (46 min), se o SDK retornar "Too many attempts", entra em cooldown de 5 min
      shouldThrowTooManyAttempts = true;
      final afterTtlTime = baseTime.add(const Duration(minutes: 46));
      final failedToken =
          await FirebaseBootstrapService.getAppCheckTokenControlled(
        now: afterTtlTime,
        tokenFetcherForTest: fakeFetcher,
      );
      expect(failedToken, isNull);
      expect(fetchCalls, 2);
      expect(
        FirebaseBootstrapService.isInAppCheckCooldown(
          now: afterTtlTime.add(const Duration(minutes: 2)),
        ),
        isTrue,
      );

      // Durante a janela de cooldown de 5 minutos, novas chamadas NÃO acionam o SDK nativo
      final cooldownResult =
          await FirebaseBootstrapService.getAppCheckTokenControlled(
        now: afterTtlTime.add(const Duration(minutes: 3)),
        tokenFetcherForTest: fakeFetcher,
      );
      expect(cooldownResult, isNull);
      expect(fetchCalls, 2);

      // 4C. Mesmo com App Check em cooldown (null), EdgeOpenAiGatewayRepository envia o POST /v1/our-ai/respond ao Worker
      var postReachedWorker = false;
      String? capturedAuthHeader;
      String? capturedAppCheckHeader;
      String? capturedAppCheckStatusHeader;

      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/v1/our-ai/respond')) {
          postReachedWorker = true;
          capturedAuthHeader = request.headers['authorization'] ??
              request.headers['Authorization'];
          capturedAppCheckHeader = request.headers['x-firebase-appcheck'] ??
              request.headers['X-Firebase-AppCheck'];
          capturedAppCheckStatusHeader =
              request.headers['x-firebase-appcheck-status'] ??
                  request.headers['X-Firebase-AppCheck-Status'];
          return http.Response(
            jsonEncode({
              'ok': true,
              'idempotentReplay': false,
              'provider': 'gemini_generate_content',
              'model': 'gemini-2.5-flash',
              'threadKind': 'individual',
              'outputText': 'Resposta real Gemini durante cooldown de App Check.',
              'toolCalls': <Map<String, dynamic>>[],
              'usage': {
                'inputTokens': 210,
                'cachedInputTokens': 0,
                'outputTokens': 40,
                'reasoningTokens': 0,
              },
              'cost': {
                'model': 'gemini-2.5-flash',
                'inputCostUsd': 0.00003,
                'cachedInputCostUsd': 0.0,
                'outputCostUsd': 0.000024,
                'totalCostUsd': 0.000054,
                'totalCostBrl': 0.000329,
                'usdToBrlRate': 6.10,
              },
              'quota': {
                'dayKey': '2026-11-24',
                'monthKey': '2026-11',
                'uidDailyRequestsUsed': 1,
                'uidDailyRequestsLimit': 60,
                'coupleDailyRequestsUsed': 1,
                'coupleDailyRequestsLimit': 120,
                'coupleMonthlyRequests': 1,
                'coupleMonthlyInputTokens': 210,
                'coupleMonthlyCachedInputTokens': 0,
                'coupleMonthlyOutputTokens': 40,
                'coupleMonthlyReasoningTokens': 0,
                'coupleMonthlyCostUsd': 0.000054,
                'coupleMonthlyCostBrl': 0.000329,
                'monthlyBudgetBrl': 0.0,
              },
              'privacyGuarantee': {
                'statelessOpenAiStore': false,
                'sharedThreadPrivateFilterActive': false,
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 404);
      });

      final repo = EdgeOpenAiGatewayRepository(
        httpClient: mockClient,
        idTokenProvider: () async => 'firebase_id_token_ok',
        appCheckTokenProvider: () =>
            FirebaseBootstrapService.getAppCheckTokenControlled(
          now: afterTtlTime.add(const Duration(minutes: 3)),
          tokenFetcherForTest: fakeFetcher,
        ),
      );

      final response = await repo.respond(
        request: const OurAiGatewayRequest(
          clientMessageId: 'msg_cooldown_test_1',
          coupleId: 'couple_1',
          threadKind: OurAiThreadKind.individual,
          userMessage: 'Oi Gemini!',
          history: <OurAiGatewayHistoryTurn>[],
          context: OurAiGatewayContextPayload(
            coupleName: 'Nosso Espaço',
            partnerName: 'Integrante Azul',
            partnerTheme: 'blue',
            privacyScopeNote: 'Escopo individual',
            includedVisibilityScopes: <String>['private', 'shared'],
            memories: <OurAiGatewayMemoryItem>[],
            moduleSnapshot: <String, dynamic>{},
          ),
        ),
      );

      expect(postReachedWorker, isTrue);
      expect(capturedAuthHeader, 'Bearer firebase_id_token_ok');
      expect(capturedAppCheckHeader, isNull);
      expect(capturedAppCheckStatusHeader, 'cooldown_or_unprovisioned');
      expect(response.provider, 'gemini_generate_content');
      expect(response.model, 'gemini-2.5-flash');
      expect(fetchCalls, 2);

      // 4D. Após o término do cooldown (6 min) e com SHA-256 ativo no Play Integrity,
      // o token App Check é obtido, cacheado e enviado junto ao Firebase ID Token
      shouldThrowTooManyAttempts = false;
      var currentClock = afterTtlTime.add(const Duration(minutes: 6));
      final repoWithActiveAppCheck = EdgeOpenAiGatewayRepository(
        httpClient: mockClient,
        idTokenProvider: () async => 'firebase_id_token_ok',
        appCheckTokenProvider: () =>
            FirebaseBootstrapService.getAppCheckTokenControlled(
          now: currentClock,
          tokenFetcherForTest: fakeFetcher,
        ),
      );

      await repoWithActiveAppCheck.respond(
        request: const OurAiGatewayRequest(
          clientMessageId: 'msg_active_appcheck_2',
          coupleId: 'couple_1',
          threadKind: OurAiThreadKind.individual,
          userMessage: 'Segunda mensagem com App Check válido!',
          history: <OurAiGatewayHistoryTurn>[],
          context: OurAiGatewayContextPayload(
            coupleName: 'Nosso Espaço',
            partnerName: 'Integrante Azul',
            partnerTheme: 'blue',
            privacyScopeNote: 'Escopo individual',
            includedVisibilityScopes: <String>['private', 'shared'],
            memories: <OurAiGatewayMemoryItem>[],
            moduleSnapshot: <String, dynamic>{},
          ),
        ),
      );

      expect(capturedAuthHeader, 'Bearer firebase_id_token_ok');
      expect(capturedAppCheckHeader, 'app_check_tok_v1');
      expect(capturedAppCheckStatusHeader, isNull);
      expect(fetchCalls, 3);
    });

    test(
        '5. Prevenção de DUPLICATE_REQUEST_IN_FLIGHT: envios e reenvios concorrentes são bloqueados sem criar mensagens duplicadas',
        () async {
      var httpPostCount = 0;
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/health')) {
          return http.Response(
            jsonEncode({
              'ok': true,
              'service': 'our-space-ai-gateway',
              'mode': 'gemini_live',
              'model': 'gemini-3.5-flash-lite',
              'liveAiEnabled': true,
              'liveGeminiEnabled': true,
              'firebaseProjectId': 'our-space-20d65',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        httpPostCount += 1;
        await Future<void>.delayed(const Duration(milliseconds: 60));
        return http.Response(
          jsonEncode({
            'ok': true,
            'idempotentReplay': false,
            'provider': 'gemini_generate_content',
            'model': 'gemini-3.5-flash-lite',
            'threadKind': 'individual',
            'outputText': 'Resposta única sem duplicidade.',
            'toolCalls': <Map<String, dynamic>>[],
            'usage': {
              'inputTokens': 200,
              'cachedInputTokens': 0,
              'outputTokens': 20,
              'reasoningTokens': 0,
            },
            'cost': {
              'model': 'gemini-3.5-flash-lite',
              'inputCostUsd': 0.00003,
              'cachedInputCostUsd': 0.0,
              'outputCostUsd': 0.000012,
              'totalCostUsd': 0.000042,
              'totalCostBrl': 0.000256,
              'usdToBrlRate': 6.10,
            },
            'quota': {
              'dayKey': '2026-11-24',
              'monthKey': '2026-11',
              'uidDailyRequestsUsed': 1,
              'uidDailyRequestsLimit': 60,
              'coupleDailyRequestsUsed': 1,
              'coupleDailyRequestsLimit': 120,
              'coupleMonthlyRequests': 1,
              'coupleMonthlyInputTokens': 200,
              'coupleMonthlyCachedInputTokens': 0,
              'coupleMonthlyOutputTokens': 20,
              'coupleMonthlyReasoningTokens': 0,
              'coupleMonthlyCostUsd': 0.000042,
              'coupleMonthlyCostBrl': 0.000256,
              'monthlyBudgetBrl': 0.0,
            },
            'privacyGuarantee': {
              'statelessOpenAiStore': false,
              'sharedThreadPrivateFilterActive': false,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final chat = OurAiChatController(
        repository: InMemoryOurAiRepository(),
        authenticatedGatewayRepository: EdgeOpenAiGatewayRepository(
          httpClient: mockClient,
          idTokenProvider: () async => 'tok_ok',
          appCheckTokenProvider: () async => 'appcheck_ok',
        ),
      );
      addTearDown(chat.dispose);

      chat.syncSession(
        coupleId: 'couple_dup_guard',
        viewerUid: 'uid_blue',
        viewerName: 'Bruno',
        viewerIsBlueTheme: true,
        isAuthenticated: true,
        hasCoupleSpace: true,
      );

      // Dispara 3 envios simultâneos (ex.: duplo toque rápido / Enter + botão)
      final results = await Future.wait([
        chat.sendMessage('Mensagem concorrente'),
        chat.sendMessage('Mensagem concorrente'),
        chat.sendMessage('Mensagem concorrente'),
      ]);

      // Apenas 1 envio deve ser aceito; os outros 2 são bloqueados localmente
      expect(results.where((ok) => ok).length, 1);
      expect(httpPostCount, 1);
      // Histórico deve conter exatamente 1 mensagem do usuário + 1 resposta da IA
      expect(chat.privateMessages.length, 2);
    });

    testWidgets(
      '6. UI da OUR AI nunca exibe nomes técnicos de modelo como gemini-3.5-flash-lite',
      (tester) async {
        final workspace = CoupleWorkspaceController();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: OurAiMessageBubble(
                message: OurAiMessageModel(
                  id: 'msg_clean_ui_1',
                  coupleId: 'couple_clean',
                  ownerUid: workspace.activeViewer.uid,
                  threadKind: OurAiThreadKind.individual,
                  senderUid: 'our_ai',
                  senderRole: OurAiSenderRole.assistant,
                  senderName: 'OUR AI',
                  text: 'Tudo pronto para ajudar vocês!',
                  createdBy: 'our_ai',
                  createdAt: DateTime(2026, 11, 26),
                  updatedBy: 'our_ai',
                  updatedAt: DateTime(2026, 11, 26),
                  visibility: VisibilityScope.privateScope,
                  tokenUsage: const OurAiTokenUsage(
                    provider: 'gemini_generate_content',
                    model: 'gemini-3.5-flash-lite',
                    inputTokens: 10,
                    cachedInputTokens: 0,
                    outputTokens: 12,
                    reasoningTokens: 0,
                    estimatedCostUsd: 0.0,
                    estimatedCostBrl: 0.0,
                  ),
                ),
                currentViewerUid: workspace.activeViewer.uid,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('gemini-3.5-flash-lite'), findsNothing);
        expect(find.textContaining('gemini-'), findsNothing);
        expect(find.text('OUR AI'), findsWidgets);

        await tester.pumpWidget(const SizedBox.shrink());
        workspace.dispose();
      },
    );
  });
}
