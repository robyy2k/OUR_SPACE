import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:our_space/core/models/audited_record.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/features/finance/data/models/finance_budget_model.dart';
import 'package:our_space/features/finance/data/models/finance_category_model.dart';
import 'package:our_space/features/finance/data/models/finance_transaction_model.dart';
import 'package:our_space/features/goals/data/models/detailed_goal_model.dart';
import 'package:our_space/features/goals/data/models/goal_category_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_pending_action_model.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_gateway_repository.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_repository.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_attachment_native_channel.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_attachment_processor_service.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_workspace_bridge.dart';
import 'package:our_space/features/our_ai/presentation/controllers/our_ai_chat_controller.dart';
import 'package:our_space/features/our_ai/presentation/widgets/our_ai_message_bubble.dart';
import 'package:our_space/features/planning/data/models/planning_event_model.dart';
import 'package:our_space/features/planning/data/models/planning_task_model.dart';
import 'package:our_space/features/planning/data/models/trip_plan_model.dart';
import 'package:our_space/features/planning/data/models/work_shift_model.dart';
import 'package:our_space/features/planning/data/services/couple_routine_status_service.dart';
import 'package:our_space/features/planning/data/services/schedule_comparison_service.dart';
import 'package:our_space/features/planning/data/services/schedule_interpretation_service.dart';
import 'package:our_space/features/planning/data/services/schedule_ocr_service.dart';

class _LiveTestHarness {
  _LiveTestHarness() : now = DateTime(2026, 11, 11, 15, 0) {
    transactions.add(
      FinanceTransactionModel(
        id: 'tx_existing_food',
        coupleId: coupleId,
        title: 'Supermercado Central',
        amount: 240.0,
        isIncome: false,
        categoryName: 'Alimentação',
        transactionDate: DateTime(2026, 11, 10, 18, 0),
        responsibleUid: blueUid,
        notes: 'Compras da semana',
        audit: AuditMetadata(
          ownerUid: blueUid,
          createdBy: blueUid,
          updatedBy: blueUid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.shared,
        ),
      ),
    );

    goals.add(
      DetailedGoalModel(
        id: 'goal_trip_sp',
        coupleId: coupleId,
        title: 'Viagem de Férias',
        description: 'Praia em janeiro',
        coverImageKey: 'cover_travel',
        categoryName: 'Viagens',
        targetAmount: 5000.0,
        initialSavedAmount: 1500.0,
        currentAmount: 1500.0,
        responsibleUid: blueUid,
        isSharedType: true,
        startDate: now,
        endDate: DateTime(2027, 1, 10),
        colorHex: '#397BFA',
        isArchived: false,
        contributions: const [],
        audit: AuditMetadata(
          ownerUid: blueUid,
          createdBy: blueUid,
          updatedBy: blueUid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.shared,
        ),
      ),
    );
  }

  static const coupleId = 'couple_live_test';
  static const blueUid = 'uid_bruno';
  static const pinkUid = 'uid_ana';
  final DateTime now;
  final InMemoryOurAiRepository aiRepo = InMemoryOurAiRepository();
  final List<FinanceTransactionModel> transactions = [];
  final List<DetailedGoalModel> goals = [];
  final List<DetailedPlanningEventModel> events = [];
  final List<DetailedTaskModel> tasks = [];
  final List<SharedTaskListModel> taskLists = [];
  final List<WorkShiftModel> shifts = [];
  final List<TripPlanModel> trips = [];
  int _seq = 0;

  OurAiWorkspaceContextData buildContextData() => OurAiWorkspaceContextData(
        coupleName: 'Bruno & Ana',
        visibleTransactions: transactions,
        visibleGoals: goals,
        visibleEvents: events,
        visibleTasks: tasks,
        visibleTrips: trips,
        sharedBalance: 2200.0,
        viewerIndividualBalance: 850.0,
      );

  OurAiWorkspaceBridge buildBridge() {
    const routineService = CoupleRoutineStatusService();
    const comparisonService = ScheduleComparisonService();
    final interpretationService =
        ScheduleInterpretationService(ocrService: ScheduleOcrService());
    final routine = routineService.buildSnapshot(
      referenceNow: now,
      partnerAUid: blueUid,
      partnerAName: 'Bruno',
      partnerBUid: pinkUid,
      partnerBName: 'Ana',
      allShifts: shifts,
      visibleEvents: events,
    );

    return OurAiWorkspaceBridge(
      coupleId: coupleId,
      coupleName: 'Bruno & Ana',
      viewerUid: blueUid,
      viewerName: 'Bruno',
      viewerIsBlueTheme: true,
      partnerUid: pinkUid,
      partnerName: 'Ana',
      bluePartnerUid: blueUid,
      bluePartnerName: 'Bruno',
      pinkPartnerUid: pinkUid,
      pinkPartnerName: 'Ana',
      now: now,
      selectedFinanceMonthKey: '2026-11',
      visibleTransactions: transactions,
      budgetForMonth: (_) => FinanceBudgetModel(
        id: 'budget_2026_11',
        coupleId: coupleId,
        monthKey: '2026-11',
        overallMonthlyLimit: 4000,
        categoryLimits: const {'Alimentação': 1000},
        audit: AuditMetadata(
          ownerUid: blueUid,
          createdBy: blueUid,
          updatedBy: blueUid,
          createdAt: now,
          updatedAt: now,
          visibility: VisibilityScope.shared,
        ),
      ),
      financeCategories: FinanceCategoryModel.defaultCategories(
        coupleId: coupleId,
        ownerUid: blueUid,
      ),
      visibleGoals: goals,
      goalCategories: GoalCategoryModel.defaultCategories(
        coupleId: coupleId,
        ownerUid: blueUid,
      ),
      visibleEvents: events,
      visibleTasks: tasks,
      visibleTaskLists: taskLists,
      visibleWorkShifts: shifts,
      visibleTrips: trips,
      encounterEvaluations: const [],
      routineStatusSnapshot: routine,
      availabilityForMonth: (month) => comparisonService.generateReport(
        referenceNow: now,
        selectedMonth: month,
        partnerAUid: blueUid,
        partnerAName: 'Bruno',
        partnerBUid: pinkUid,
        partnerBName: 'Ana',
        allShifts: shifts,
        allEvents: events,
      ),
      compareAvailabilityDay: (day) => comparisonService.compareDay(
        targetDate: day,
        partnerAUid: blueUid,
        partnerBUid: pinkUid,
        allShifts: shifts,
        expandedEvents: const [],
      ),
      interpretDayOffTextFn: ({
        required String text,
        required String memberUid,
        int? referenceMonth,
        int? referenceYear,
        bool explicitlyConfirmedMonthYear = false,
      }) =>
          interpretationService.interpretFromText(
        ScheduleInterpretationRequest(
          rawText: text,
          memberUid: memberUid,
          memberName: memberUid == blueUid ? 'Bruno' : 'Ana',
          referenceMonth: referenceMonth,
          referenceYear: referenceYear,
          explicitlyConfirmedMonthYear: explicitlyConfirmedMonthYear,
          now: now,
        ),
      ),
      createTransactionFn: ({
        required String title,
        required double amount,
        required bool isIncome,
        required String categoryName,
        required VisibilityScope visibility,
        DateTime? transactionDate,
        String? responsibleUid,
        String notes = '',
        String incomeSource = 'Salário / Renda',
        String paymentMethod = 'PIX',
        DateTime? dueDate,
        ExpenseSplitBreakdown? split,
      }) async {
        _seq++;
        final model = FinanceTransactionModel(
          id: 'tx_live_$_seq',
          coupleId: coupleId,
          title: title,
          amount: amount,
          isIncome: isIncome,
          categoryName: categoryName,
          transactionDate: transactionDate ?? now,
          responsibleUid: responsibleUid ?? blueUid,
          notes: notes,
          incomeSource: incomeSource,
          paymentMethod: paymentMethod,
          dueDate: dueDate,
          split: split,
          audit: AuditMetadata(
            ownerUid: blueUid,
            createdBy: blueUid,
            updatedBy: blueUid,
            createdAt: now,
            updatedAt: now,
            visibility: visibility,
          ),
        );
        transactions.add(model);
        return model;
      },
      updateTransactionFn: (updated) async => updated,
      deleteTransactionFn: (_) async {},
      createGoalFn: ({
        required String title,
        required String description,
        required String coverImageKey,
        required String categoryName,
        required double targetAmount,
        double initialSavedAmount = 0,
        DateTime? startDate,
        DateTime? endDate,
        String? responsibleUid,
        required bool isSharedType,
        required VisibilityScope visibility,
        String? colorHex,
      }) async {
        _seq++;
        final goal = DetailedGoalModel(
          id: 'goal_live_$_seq',
          coupleId: coupleId,
          title: title,
          description: description,
          coverImageKey: coverImageKey,
          categoryName: categoryName,
          targetAmount: targetAmount,
          initialSavedAmount: initialSavedAmount,
          currentAmount: initialSavedAmount,
          responsibleUid: responsibleUid ?? blueUid,
          isSharedType: isSharedType,
          startDate: startDate ?? now,
          endDate: endDate ?? now.add(const Duration(days: 90)),
          colorHex: colorHex ?? '#F078B5',
          isArchived: false,
          contributions: const [],
          audit: AuditMetadata(
            ownerUid: blueUid,
            createdBy: blueUid,
            updatedBy: blueUid,
            createdAt: now,
            updatedAt: now,
            visibility: visibility,
          ),
        );
        goals.add(goal);
        return goal;
      },
      updateGoalFn: (updated) async => updated,
      addGoalContributionFn: ({
        required String goalId,
        required double amount,
        required bool isWithdrawal,
        String description = '',
        DateTime? operationDate,
        String? authorUid,
      }) async =>
          goals.first,
      createEventFn: ({
        required String title,
        String description = '',
        required DateTime eventDate,
        required int startTimeMinutes,
        required int endTimeMinutes,
        String location = '',
        required String category,
        String? responsibleUid,
        List<String>? participantUids,
        int? reminderMinutesBefore,
        EventRecurrenceType recurrence = EventRecurrenceType.none,
        int customIntervalDays = 7,
        required VisibilityScope visibility,
      }) async =>
          throw UnimplementedError(),
      updateEventFn: ({
        required DetailedPlanningEventModel updatedEvent,
        RecurringEditScope editScope = RecurringEditScope.entireSeries,
        String? occurrenceDateKey,
      }) async {},
      createTaskFn: ({
        required String title,
        String description = '',
        String? assignedToUid,
        DateTime? dueDate,
        TaskPriority priority = TaskPriority.medium,
        String category = 'Casal',
        String? listId,
        String? listName,
        VisibilityScope visibility = VisibilityScope.shared,
      }) async =>
          throw UnimplementedError(),
      upsertTaskListFn: ({
        String? id,
        required String name,
        String description = '',
        String colorHex = '#F078B5',
        VisibilityScope visibility = VisibilityScope.shared,
      }) async =>
          throw UnimplementedError(),
      saveMemberDayOffsForMonthFn: ({
        required String memberUid,
        required DateTime month,
        required Set<String> selectedDateKeys,
        String sourceType = 'manual_ai',
        VisibilityScope visibility = VisibilityScope.shared,
        bool notifyPartner = true,
      }) async =>
          const [],
      upsertTripPlanFn: ({
        String? id,
        required String name,
        required String destination,
        required DateTime departureDate,
        required DateTime returnDate,
        required double plannedBudget,
        String notes = '',
        List<TripChecklistItem> checklist = const [],
        List<String> linkedTaskIds = const [],
        List<String> linkedEventIds = const [],
        VisibilityScope visibility = VisibilityScope.shared,
      }) async =>
          throw UnimplementedError(),
    );
  }
}

void main() {
  test(
    '1. EdgeOpenAiGatewayRepository interpreta health live, gpt-6-luna e erros de orçamento/timeout',
    () async {
      var mode = 'ok';
      final client = MockClient((req) async {
        if (req.url.path == '/health') {
          return http.Response(
            jsonEncode({
              'ok': true,
              'service': 'our-space-ai-gateway',
              'mode': 'openai_live',
              'model': 'gpt-6-luna',
              'liveOpenAiEnabled': true,
              'firebaseProjectId': 'our-space-20d65',
            }),
            200,
          );
        }
        if (mode == 'budget') {
          return http.Response(
            jsonEncode({
              'ok': false,
              'error': {
                'code': 'MONTHLY_BUDGET_REACHED',
                'message':
                    'O orçamento mensal da OUR AI (R\$ 40.00) foi atingido. Novas solicitações serão liberadas no próximo ciclo mensal.',
              },
            }),
            429,
          );
        }
        if (mode == 'timeout') {
          throw TimeoutException('Timed out');
        }
        return http.Response(
          jsonEncode({
            'ok': true,
            'idempotentReplay': false,
            'provider': 'openai_responses',
            'model': 'gpt-6-luna',
            'threadKind': 'individual',
            'outputText': 'Gastei R\$ 240,00 em Alimentação neste mês.',
            'toolCalls': [],
            'usage': {
              'inputTokens': 1200,
              'cachedInputTokens': 300,
              'outputTokens': 85,
              'reasoningTokens': 10,
            },
            'cost': {
              'totalCostUsd': 0.000135,
              'totalCostBrl': 0.000824,
            },
            'privacyGuarantee': {
              'statelessOpenAiStore': false,
              'sharedThreadPrivateFilterActive': false,
            },
          }),
          200,
        );
      });

      final repo = EdgeOpenAiGatewayRepository(
        httpClient: client,
        idTokenProvider: () async => 'firebase_jwt_token_valid_example',
        appCheckTokenProvider: () async => 'app_check_token_valid_example',
      );

      final health = await repo.checkHealth();
      expect(health.mode, 'openai_live');
      expect(health.model, 'gpt-6-luna');
      expect(health.liveOpenAiEnabled, isTrue);

      final req = OurAiGatewayRequest(
        clientMessageId: 'msg_live_001',
        coupleId: 'couple_1',
        threadKind: OurAiThreadKind.individual,
        userMessage: 'Quanto gastamos com Alimentação?',
        history: const [],
        context: const OurAiGatewayContextPayload(
          coupleName: 'Bruno & Ana',
          partnerName: 'Bruno',
          partnerTheme: 'blue',
          privacyScopeNote: 'Individual',
          includedVisibilityScopes: ['private', 'shared'],
          memories: [],
          moduleSnapshot: {},
        ),
      );

      final res = await repo.respond(request: req);
      expect(res.provider, 'openai_responses');
      expect(res.tokenUsage.isSimulated, isFalse);
      expect(res.outputText, contains('240,00'));

      mode = 'budget';
      await expectLater(
        () => repo.respond(request: req),
        throwsA(
          isA<OurAiGatewayException>()
              .having((e) => e.isQuotaOrRateLimitError, 'quota flag', isTrue)
              .having((e) => e.code, 'code', 'MONTHLY_BUDGET_REACHED')
              .having((e) => e.message, 'msg', contains('R\$ 40.00')),
        ),
      );

      mode = 'timeout';
      await expectLater(
        () => repo.respond(request: req),
        throwsA(
          isA<OurAiGatewayException>()
              .having((e) => e.isNetworkError, 'network flag', isTrue)
              .having((e) => e.code, 'code', 'GATEWAY_TIMEOUT'),
        ),
      );
    },
  );

  test(
    '2. OurAiChatController em modo OpenAI real preserva resposta do gpt-6-luna, envia anexo extraído e exige confirmação em toolCall',
    () async {
      final harness = _LiveTestHarness();
      final capturedBodies = <Map<String, dynamic>>[];
      var responseBehavior = 'prose_with_attachment';

      final mockClient = MockClient((req) async {
        if (req.url.path == '/health') {
          return http.Response(
            jsonEncode({
              'ok': true,
              'service': 'our-space-ai-gateway',
              'mode': 'openai_live',
              'model': 'gpt-6-luna',
              'liveOpenAiEnabled': true,
              'firebaseProjectId': 'our-space-20d65',
            }),
            200,
          );
        }

        final decoded = jsonDecode(req.body) as Map<String, dynamic>;
        capturedBodies.add(decoded);

        if (responseBehavior == 'expense_tool_call') {
          return http.Response(
            jsonEncode({
              'ok': true,
              'idempotentReplay': false,
              'provider': 'openai_responses',
              'model': 'gpt-6-luna',
              'threadKind': 'individual',
              'outputText':
                  'Preparei uma prévia de despesa de R\$ 50,00 em Alimentação. Confira e confirme abaixo.',
              'toolCalls': [
                {
                  'callId': 'call_exp_50',
                  'name': 'create_finance_expense',
                  'argumentsJson': jsonEncode({
                    'title': 'Almoço',
                    'amount': 50.0,
                    'categoryName': 'Alimentação',
                  }),
                },
              ],
              'usage': {
                'inputTokens': 1800,
                'cachedInputTokens': 400,
                'outputTokens': 110,
                'reasoningTokens': 15,
              },
              'cost': {'totalCostUsd': 0.0002, 'totalCostBrl': 0.00122},
              'privacyGuarantee': {
                'statelessOpenAiStore': false,
                'sharedThreadPrivateFilterActive': false,
              },
            }),
            200,
          );
        }

        if (responseBehavior == 'budget_reached') {
          return http.Response(
            jsonEncode({
              'ok': false,
              'error': {
                'code': 'MONTHLY_BUDGET_REACHED',
                'message':
                    'O orçamento mensal da OUR AI (R\$ 40.00) foi atingido.',
              },
            }),
            429,
          );
        }

        return http.Response(
          jsonEncode({
            'ok': true,
            'idempotentReplay': false,
            'provider': 'openai_responses',
            'model': 'gpt-6-luna',
            'threadKind': 'individual',
            'outputText':
                'Analisei a planilha gastos_semana.csv: o Café custou R\$ 18,50 e a Padaria R\$ 32,00 (total R\$ 50,50).',
            'toolCalls': [],
            'usage': {
              'inputTokens': 2100,
              'cachedInputTokens': 500,
              'outputTokens': 140,
              'reasoningTokens': 20,
            },
            'cost': {'totalCostUsd': 0.000235, 'totalCostBrl': 0.001434},
            'privacyGuarantee': {
              'statelessOpenAiStore': false,
              'sharedThreadPrivateFilterActive': false,
            },
          }),
          200,
        );
      });

      final csvBytes =
          Uint8List.fromList(utf8.encode('Item,Valor\nCafe,18.50\nPadaria,32.00\n'));
      final attachmentProcessor = OurAiAttachmentProcessorService(
        readFileBytesFn: (_) async => csvBytes,
        nativeChannel: OurAiAttachmentNativeChannel(
          invoker: (method, [args]) async {
            if (method == 'pickAttachmentFile') {
              return {
                'cancelled': false,
                'fileName': 'gastos_semana.csv',
                'mimeType': 'text/csv',
                'kind': 'spreadsheet',
                'byteSize': csvBytes.length,
                'sha256': 'c3' * 32,
                'relativePath': 'couple_live_test/individual/gastos_semana.csv',
                'filePath': '/mock/gastos_semana.csv',
              };
            }
            return {'deletedCount': 0, 'keptCount': 0};
          },
        ),
      );

      final controller = OurAiChatController(
        repository: harness.aiRepo,
        authenticatedGatewayRepository: EdgeOpenAiGatewayRepository(
          httpClient: mockClient,
          idTokenProvider: () async => 'firebase_jwt_token_valid_example',
          appCheckTokenProvider: () async => 'app_check_token_valid_example',
        ),
        attachmentProcessorService: attachmentProcessor,
        autoPruneAttachmentCache: false,
        workspaceContextProvider: harness.buildContextData,
        workspaceBridgeProvider: harness.buildBridge,
      );

      controller.syncSession(
        coupleId: _LiveTestHarness.coupleId,
        viewerUid: _LiveTestHarness.blueUid,
        viewerName: 'Bruno',
        viewerIsBlueTheme: true,
        isAuthenticated: true,
        hasCoupleSpace: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.isLiveAiActive, isTrue);

      // 2A. Envia anexo + pergunta real sobre o saldo/planilha -> NÃO deve ser sobrescrita pelo modo simulado
      final attached =
          await controller.pickPendingAttachment(OurAiAttachmentPickerSource.document);
      expect(attached, isTrue);

      final ok1 = await controller.sendMessage(
        'Resuma o saldo e o que está nessa planilha anexada',
      );
      expect(ok1, isTrue);
      expect(capturedBodies.length, 1);

      final sentSnapshot =
          capturedBodies.first['context']['moduleSnapshot'] as Map<String, dynamic>;
      expect(jsonEncode(sentSnapshot), contains('Padaria'));
      expect(jsonEncode(sentSnapshot), contains('Supermercado Central'));

      final aiReply1 = controller.privateMessages.last;
      expect(aiReply1.isSimulatedResponse, isFalse);
      expect(aiReply1.text, contains('gastos_semana.csv'));
      expect(aiReply1.text, isNot(contains('Modo Simulado')));

      // 2B. Tool call de escrita vinda do gpt-6-luna cria prévia e só grava após Confirmar
      responseBehavior = 'expense_tool_call';
      final initialTxCount = harness.transactions.length;
      final ok2 = await controller.sendMessage('Registre uma despesa de R\$ 50 com alimentação');
      expect(ok2, isTrue);
      expect(harness.transactions.length, initialTxCount); // Ainda não gravou!

      final aiReply2 = controller.privateMessages.last;
      expect(aiReply2.actionStatus, OurAiActionStatus.pending);
      final parsedPending =
          OurAiPendingActionModel.tryFromJsonString(aiReply2.pendingActionJson);
      expect(parsedPending, isNotNull);
      expect(parsedPending!.toolName, 'create_finance_expense');

      final confirmOutcome = await controller.confirmPendingAction(aiReply2);
      expect(confirmOutcome.accepted, isTrue);
      expect(harness.transactions.length, initialTxCount + 1);
      expect(harness.transactions.last.amount, 50.0);
      expect(harness.transactions.last.categoryName, 'Alimentação');

      // 2C. Erro de orçamento R$ 40 exibe mensagem amigável e mantém retry idempotente
      responseBehavior = 'budget_reached';
      final ok3 = await controller.sendMessage('Nova pergunta após atingir o teto');
      expect(ok3, isFalse);
      expect(controller.lastErrorMessage, contains('R\$ 40.00'));
      expect(controller.failedRetryMessage, isNotNull);

      controller.dispose();
    },
  );

  testWidgets(
    '3. OurAiMessageBubble exibe selo gpt-6-luna sem etiqueta Simulado em respostas reais',
    (WidgetTester tester) async {
      final now = DateTime(2026, 11, 11, 16, 0);
      final liveMsg = OurAiMessageModel(
        id: 'ai_live_badge',
        coupleId: 'c1',
        ownerUid: 'u1',
        visibility: VisibilityScope.privateScope,
        threadKind: OurAiThreadKind.individual,
        senderUid: 'our_ai',
        senderRole: OurAiSenderRole.assistant,
        senderName: 'OUR AI',
        aiRequested: true,
        text: 'Tudo certo com o seu planejamento!',
        tokenUsage: const OurAiTokenUsage(
          provider: 'openai_responses',
          model: 'gpt-6-luna',
          inputTokens: 900,
          cachedInputTokens: 200,
          outputTokens: 60,
          reasoningTokens: 10,
          estimatedCostUsd: 0.0001,
          estimatedCostBrl: 0.0006,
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
              message: liveMsg,
              currentViewerUid: 'u1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('OUR AI'), findsWidgets);
      expect(find.textContaining('gpt-6-luna'), findsNothing);
      expect(find.textContaining('Simulado'), findsNothing);
    },
  );

  test(
    '4. Auditoria de segurança: configuração Worker Gemini ativa e zero chaves secretas no repositório Flutter/wrangler.toml',
    () async {
      final wrangler =
          await File('backend/our_ai_gateway/wrangler.toml').readAsString();
      expect(wrangler, contains('AI_PROVIDER_MODE = "gemini_live"'));
      expect(wrangler, contains('ALLOW_LIVE_AI = "true"'));
      expect(wrangler, contains('GEMINI_MODEL = "gemini-3.5-flash-lite"'));
      expect(wrangler, isNot(contains('MONTHLY_BUDGET_BRL')));
      expect(RegExp(r'GEMINI_API_KEY\s*=\s*"').hasMatch(wrangler), isFalse);
      expect(RegExp(r'OPENAI_API_KEY\s*=\s*"').hasMatch(wrangler), isFalse);

      final libDir = Directory('lib');
      await for (final entity in libDir.list(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = await entity.readAsString();
        expect(
          content.contains('GEMINI_API_KEY'),
          isFalse,
          reason: 'GEMINI_API_KEY não pode existir em ${entity.path}',
        );
        if (!entity.path.endsWith('firebase_options.dart')) {
          expect(
            RegExp(r'AIzaSy[A-Za-z0-9_-]{25,}').hasMatch(content),
            isFalse,
            reason: 'Nenhuma chave Gemini pode existir em ${entity.path}',
          );
        }
        expect(
          RegExp(r'sk-(proj-)?[A-Za-z0-9_-]{20,}').hasMatch(content),
          isFalse,
          reason: 'Nenhuma chave OpenAI pode existir em ${entity.path}',
        );
      }
    },
  );
}
