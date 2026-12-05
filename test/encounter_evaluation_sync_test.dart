import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/app.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/features/auth_and_profile/data/models/couple_invitation_model.dart';
import 'package:our_space/features/auth_and_profile/data/models/couple_space_model.dart';
import 'package:our_space/features/auth_and_profile/data/models/user_profile_model.dart';
import 'package:our_space/features/auth_and_profile/data/repositories/couple_auth_repository.dart';
import 'package:our_space/features/finance/data/repositories/finance_repository.dart';
import 'package:our_space/features/goals/data/repositories/goals_repository.dart';
import 'package:our_space/features/planning/data/models/encounter_evaluation_model.dart';
import 'package:our_space/features/planning/data/repositories/planning_repository.dart';

/// AuthRepository de dispositivo único em memória, permitindo que dois
/// [CoupleWorkspaceController] fiquem logados simultaneamente em contas
/// distintas compartilhando o mesmo backend em memória.
class _PinnedDeviceAuthRepository implements CoupleAuthRepository {
  _PinnedDeviceAuthRepository(this._shared, {UserProfileModel? initialUser})
      : _localUser = initialUser;

  final InMemoryCoupleAuthRepository _shared;
  UserProfileModel? _localUser;
  final StreamController<UserProfileModel?> _localAuthController =
      StreamController<UserProfileModel?>.broadcast();

  @override
  UserProfileModel? get currentUserProfile => _localUser;

  @override
  bool get isAuthenticated => _localUser != null;

  @override
  Stream<UserProfileModel?> watchCurrentUserProfile() async* {
    yield _localUser;
    yield* _localAuthController.stream;
  }

  @override
  Stream<UserProfileModel?> watchUserProfileById(String uid) =>
      _shared.watchUserProfileById(uid);

  void setSessionUser(UserProfileModel? user) {
    _localUser = user;
    if (!_localAuthController.isClosed) {
      _localAuthController.add(user);
    }
  }

  @override
  Future<UserProfileModel> signIn({
    required String email,
    required String password,
  }) async {
    final signed = await _shared.signIn(email: email, password: password);
    setSessionUser(signed);
    return signed;
  }

  @override
  Future<void> signOut() async {
    setSessionUser(null);
  }

  @override
  Future<UserProfileModel> signUp({
    required String displayName,
    required String email,
    required String password,
    required String partnerTheme,
  }) async {
    final user = await _shared.signUp(
      displayName: displayName,
      email: email,
      password: password,
      partnerTheme: partnerTheme,
    );
    setSessionUser(user);
    return user;
  }

  @override
  Future<UserProfileModel> updateCharacterConfig(
    Map<String, dynamic> characterConfig,
  ) async {
    return _shared.updateCharacterConfig(characterConfig);
  }

  @override
  Future<UserProfileModel> updateProfile({
    required String displayName,
    required String partnerTheme,
  }) async {
    final current = _localUser;
    if (current == null) {
      throw const CoupleSpaceException('Sessão expirada.');
    }
    await _shared.signIn(
      email: current.email,
      password: 'Password#123',
    );
    final updated = await _shared.updateProfile(
      displayName: displayName,
      partnerTheme: partnerTheme,
    );
    setSessionUser(updated);
    return updated;
  }

  @override
  Future<UserProfileModel> updateAvatarBase64(String? avatarBase64) async {
    final current = _localUser;
    if (current == null) {
      throw const CoupleSpaceException('Sessão expirada.');
    }
    final updated = await _shared.updateAvatarBase64(avatarBase64);
    setSessionUser(updated);
    return updated;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) =>
      _shared.sendPasswordResetEmail(email);

  @override
  Future<CoupleSpaceModel> createCoupleSpace({
    required String spaceName,
    String? nextJointDayOff,
  }) =>
      _shared.createCoupleSpace(
        spaceName: spaceName,
        nextJointDayOff: nextJointDayOff,
      );

  @override
  Future<CoupleInvitationModel> generateInviteCode({
    String? targetEmail,
    Duration validity = const Duration(hours: 48),
  }) =>
      _shared.generateInviteCode(
        targetEmail: targetEmail,
        validity: validity,
      );

  @override
  Future<void> revokeInviteCode(String inviteCode) =>
      _shared.revokeInviteCode(inviteCode);

  @override
  Future<CoupleSpaceModel> joinCoupleWithInvite({
    required String inviteCode,
  }) =>
      _shared.joinCoupleWithInvite(inviteCode: inviteCode);

  @override
  Stream<CoupleSpaceModel?> watchCoupleSpace(String coupleId) =>
      _shared.watchCoupleSpace(coupleId);

  @override
  Stream<List<CoupleMemberModel>> watchCoupleMembers(String coupleId) =>
      _shared.watchCoupleMembers(coupleId);

  @override
  Stream<CoupleInvitationModel?> watchInvitation(String inviteCode) =>
      _shared.watchInvitation(inviteCode);

  @override
  Stream<List<FinanceEntryItem>> watchTransactions(
    String coupleId,
    String currentUid,
  ) =>
      _shared.watchTransactions(coupleId, currentUid);

  @override
  Stream<List<GoalItem>> watchGoals(String coupleId, String currentUid) =>
      _shared.watchGoals(coupleId, currentUid);

  @override
  Stream<List<PlanningEventItem>> watchCalendarEvents(
    String coupleId,
    String currentUid,
  ) =>
      _shared.watchCalendarEvents(coupleId, currentUid);

  @override
  Stream<List<ActivityLogItem>> watchActivityLogs(
    String coupleId,
    String currentUid,
  ) =>
      _shared.watchActivityLogs(coupleId, currentUid);

  @override
  Future<void> addTransaction({
    required String coupleId,
    required String title,
    required String category,
    required double amount,
    required bool isIncome,
    required VisibilityScope visibility,
  }) =>
      _shared.addTransaction(
        coupleId: coupleId,
        title: title,
        category: category,
        amount: amount,
        isIncome: isIncome,
        visibility: visibility,
      );

  @override
  Future<void> addGoal({
    required String coupleId,
    required String title,
    required String subtitle,
    required double currentAmount,
    required double targetAmount,
    required String deadlineLabel,
    required VisibilityScope visibility,
  }) =>
      _shared.addGoal(
        coupleId: coupleId,
        title: title,
        subtitle: subtitle,
        currentAmount: currentAmount,
        targetAmount: targetAmount,
        deadlineLabel: deadlineLabel,
        visibility: visibility,
      );

  @override
  Future<void> addCalendarEvent({
    required String coupleId,
    required String title,
    required String notes,
    required String eventType,
    required DateTime eventDate,
    required VisibilityScope visibility,
  }) =>
      _shared.addCalendarEvent(
        coupleId: coupleId,
        title: title,
        notes: notes,
        eventType: eventType,
        eventDate: eventDate,
        visibility: visibility,
      );

  Future<void> dispose() async {
    await _localAuthController.close();
  }
}

class _TwoDeviceEvalFixture {
  _TwoDeviceEvalFixture({
    required this.sharedAuth,
    required this.finRepo,
    required this.goalsRepo,
    required this.planRepo,
    required this.bruno,
    required this.ana,
    required this.brunoAuth,
    required this.anaAuth,
    required this.brunoCtrl,
    required this.anaCtrl,
  });

  final InMemoryCoupleAuthRepository sharedAuth;
  final InMemoryFinanceRepository finRepo;
  final InMemoryGoalsRepository goalsRepo;
  final InMemoryPlanningRepository planRepo;
  final UserProfileModel bruno;
  final UserProfileModel ana;
  final _PinnedDeviceAuthRepository brunoAuth;
  final _PinnedDeviceAuthRepository anaAuth;
  final CoupleWorkspaceController brunoCtrl;
  final CoupleWorkspaceController anaCtrl;
  bool _brunoDisposed = false;
  bool _anaDisposed = false;

  CoupleWorkspaceController spawnControllerFor(
    _PinnedDeviceAuthRepository deviceAuth, {
    DateTime? clock,
  }) {
    final ctrl = CoupleWorkspaceController(
      repository: deviceAuth,
      financeRepository: finRepo,
      goalsRepository: goalsRepo,
      planningRepository: planRepo,
      initialShowDemoData: false,
    );
    if (clock != null) {
      ctrl.setClockOverrideForTesting(clock);
    }
    return ctrl;
  }

  void disposeBruno() {
    if (_brunoDisposed) return;
    _brunoDisposed = true;
    brunoCtrl.dispose();
  }

  void disposeAna() {
    if (_anaDisposed) return;
    _anaDisposed = true;
    anaCtrl.dispose();
  }

  Future<void> dispose() async {
    disposeBruno();
    disposeAna();
    await brunoAuth.dispose();
    await anaAuth.dispose();
  }
}

Future<_TwoDeviceEvalFixture> _createTwoDeviceFixture({
  bool autoUnlockPartnerResponses = false,
  String brunoTheme = 'blue',
  String anaTheme = 'pink',
  DateTime? clock,
}) async {
  final sharedAuth = InMemoryCoupleAuthRepository();
  final finRepo = InMemoryFinanceRepository();
  final goalsRepo = InMemoryGoalsRepository();
  final planRepo = InMemoryPlanningRepository(
    autoUnlockPartnerResponses: autoUnlockPartnerResponses,
  );

  await sharedAuth.signUp(
    displayName: 'Bruno',
    email: 'bruno.sync@ourspace.app',
    password: 'Password#123',
    partnerTheme: brunoTheme,
  );
  await sharedAuth.createCoupleSpace(spaceName: 'Nosso Espaço Sync');
  final invite = await sharedAuth.generateInviteCode();
  await sharedAuth.signOut();

  await sharedAuth.signUp(
    displayName: 'Ana',
    email: 'ana.sync@ourspace.app',
    password: 'Password#456',
    partnerTheme: anaTheme,
  );
  await sharedAuth.joinCoupleWithInvite(inviteCode: invite.code);
  await sharedAuth.signOut();

  final brunoUser = await sharedAuth.signIn(
    email: 'bruno.sync@ourspace.app',
    password: 'Password#123',
  );
  await sharedAuth.signOut();
  final anaUser = await sharedAuth.signIn(
    email: 'ana.sync@ourspace.app',
    password: 'Password#456',
  );
  await sharedAuth.signOut();

  final brunoAuth = _PinnedDeviceAuthRepository(
    sharedAuth,
    initialUser: brunoUser,
  );
  final anaAuth = _PinnedDeviceAuthRepository(
    sharedAuth,
    initialUser: anaUser,
  );

  final effectiveClock = clock ?? DateTime(2026, 11, 10, 14, 0);
  final brunoCtrl = CoupleWorkspaceController(
    repository: brunoAuth,
    financeRepository: finRepo,
    goalsRepository: goalsRepo,
    planningRepository: planRepo,
    initialShowDemoData: false,
  )..setClockOverrideForTesting(effectiveClock);

  final anaCtrl = CoupleWorkspaceController(
    repository: anaAuth,
    financeRepository: finRepo,
    goalsRepository: goalsRepo,
    planningRepository: planRepo,
    initialShowDemoData: false,
  )..setClockOverrideForTesting(effectiveClock);

  await Future<void>.delayed(const Duration(milliseconds: 20));

  return _TwoDeviceEvalFixture(
    sharedAuth: sharedAuth,
    finRepo: finRepo,
    goalsRepo: goalsRepo,
    planRepo: planRepo,
    bruno: brunoUser,
    ana: anaUser,
    brunoAuth: brunoAuth,
    anaAuth: anaAuth,
    brunoCtrl: brunoCtrl,
    anaCtrl: anaCtrl,
  );
}

Future<void> _pumpMicrotasks() async {
  await Future<void>.delayed(const Duration(milliseconds: 25));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('br.com.ourspace.our_space/planning_native'),
    (_) async => true,
  );

  group('Sincronizacao e conclusao da avaliacao Como foi nosso encontro', () {
    test(
      'Cenário 1: Primeiro integrante responde e segundo ainda não — pendência e sigilo preservados nos dois aparelhos',
      () async {
        final fixture = await _createTwoDeviceFixture(
          autoUnlockPartnerResponses: false,
        );
        addTearDown(fixture.dispose);

        await fixture.brunoCtrl.createDetailedPlanningEvent(
          title: 'Café da Manhã Especial',
          description: 'Padaria artesanal',
          eventDate: DateTime(2026, 11, 10),
          startTimeMinutes: 9 * 60,
          endTimeMinutes: 11 * 60,
          location: 'Boulangerie Central',
          category: 'Encontro',
          responsibleUid: fixture.bruno.uid,
          visibility: VisibilityScope.shared,
        );
        await fixture.brunoCtrl.reconcileEndedEncounters();
        await _pumpMicrotasks();

        final initialReq =
            fixture.brunoCtrl.latestEncounterEvaluation!.request;
        await fixture.brunoCtrl.submitMyEncounterEvaluation(
          request: initialReq,
          rating: 5,
          whatLikedMost: 'Café e conversa gostosa',
          likedTags: const ['Clima romântico'],
          howFelt: 'Leve e feliz',
          feelingTags: const ['Feliz'],
          whatCouldBeBetter: 'Nada',
          improvementTags: const ['Tudo ótimo!'],
        );
        await _pumpMicrotasks();

        final brunoSummary = fixture.brunoCtrl.latestEncounterEvaluation!;
        expect(brunoSummary.isCompletedByBoth, isFalse);
        expect(brunoSummary.isWaitingPartner, isTrue);
        expect(brunoSummary.myEvaluation, isNotNull);
        expect(brunoSummary.partnerEvaluation, isNull);
        expect(fixture.brunoCtrl.pendingEncounterEvaluations, hasLength(1));

        final anaSummary = fixture.anaCtrl.latestEncounterEvaluation!;
        expect(anaSummary.isCompletedByBoth, isFalse);
        expect(anaSummary.isWaitingMyResponse, isTrue);
        expect(anaSummary.isWaitingPartner, isFalse);
        expect(anaSummary.myEvaluation, isNull);
        // Sigilo estrito preservado: Ana não enxerga nota/texto de Bruno antes de responder
        expect(anaSummary.partnerEvaluation, isNull);
        expect(anaSummary.request.hasSubmitted(fixture.bruno.uid), isTrue);
        expect(anaSummary.request.hasSubmitted(fixture.ana.uid), isFalse);
        expect(fixture.anaCtrl.pendingEncounterEvaluations, hasLength(1));
      },
    );

    test(
      'Cenário 2 (Modo Spark): Segundo integrante responde -> NÃO fica pendente mesmo antes do aparelho 1 destrancar sigilo',
      () async {
        final fixture = await _createTwoDeviceFixture(
          autoUnlockPartnerResponses: false,
        );
        addTearDown(fixture.dispose);

        await fixture.brunoCtrl.createDetailedPlanningEvent(
          title: 'Cinema e Pipoca',
          description: 'Sessão da manhã',
          eventDate: DateTime(2026, 11, 10),
          startTimeMinutes: 9 * 60,
          endTimeMinutes: 11 * 60,
          location: 'Cine Parque',
          category: 'Encontro',
          responsibleUid: fixture.bruno.uid,
          visibility: VisibilityScope.shared,
        );
        await fixture.brunoCtrl.reconcileEndedEncounters();
        await _pumpMicrotasks();

        // Dispositivo 1 envia e fecha em seguida (simula aparelho offline no plano Spark)
        final reqBruno = fixture.brunoCtrl.latestEncounterEvaluation!.request;
        await fixture.brunoCtrl.submitMyEncounterEvaluation(
          request: reqBruno,
          rating: 5,
          whatLikedMost: 'Filme ótimo',
          likedTags: const ['Diversão'],
          howFelt: 'Alegre',
          feelingTags: const ['Feliz'],
          whatCouldBeBetter: 'Nada',
          improvementTags: const ['Tudo ótimo!'],
        );
        await _pumpMicrotasks();

        // Pausa/desconecta temporariamente o controller 1 antes de Ana responder
        fixture.disposeBruno();

        // Dispositivo 2 (Ana) envia sua resposta
        final reqAna = fixture.anaCtrl.latestEncounterEvaluation!.request;
        await fixture.anaCtrl.submitMyEncounterEvaluation(
          request: reqAna,
          rating: 4,
          whatLikedMost: 'Companhia maravilhosa',
          likedTags: const ['Carinho'],
          howFelt: 'Acolhida',
          feelingTags: const ['Amado(a)'],
          whatCouldBeBetter: 'Sala estava fria',
          improvementTags: const ['Tudo ótimo!'],
        );
        await _pumpMicrotasks();

        // No plano Spark (autoUnlockPartnerResponses == false), evalResp de Bruno
        // ainda está private; MESMO ASSIM a avaliação DEVE constar concluída na Ana!
        final anaAfter = fixture.anaCtrl.latestEncounterEvaluation!;
        expect(anaAfter.request.isCompletedByBoth, isTrue);
        expect(anaAfter.isCompletedByBoth, isTrue);
        expect(anaAfter.isWaitingMyResponse, isFalse);
        expect(anaAfter.isWaitingPartner, isFalse);
        expect(anaAfter.isAwaitingPartnerUnlock, isTrue);
        expect(anaAfter.hasUnlockedPartnerDetails, isFalse);
        expect(fixture.anaCtrl.pendingEncounterEvaluations, isEmpty);
        expect(fixture.anaCtrl.completedEncounterEvaluations, hasLength(1));

        // Dispositivo 1 reabre o aplicativo -> destranca automaticamente a resposta privada de Bruno
        final brunoReopened = fixture.spawnControllerFor(
          fixture.brunoAuth,
          clock: DateTime(2026, 11, 10, 14, 5),
        );
        addTearDown(brunoReopened.dispose);
        await _pumpMicrotasks();
        await brunoReopened.reconcileEndedEncounters();
        await _pumpMicrotasks();

        final brunoFinal = brunoReopened.latestEncounterEvaluation!;
        final anaFinal = fixture.anaCtrl.latestEncounterEvaluation!;
        expect(brunoFinal.isCompletedByBoth, isTrue);
        expect(brunoFinal.hasUnlockedPartnerDetails, isTrue);
        expect(brunoFinal.averageRating, 4.5);

        expect(anaFinal.isCompletedByBoth, isTrue);
        expect(anaFinal.isAwaitingPartnerUnlock, isFalse);
        expect(anaFinal.hasUnlockedPartnerDetails, isTrue);
        expect(anaFinal.averageRating, 4.5);
      },
    );

    testWidgets(
      'Cenário 2/3 (Widget Spark + Tempo Real): Cartão na Home e Modal aberto atualizam imediatamente quando o casal conclui',
      (WidgetTester tester) async {
        late _TwoDeviceEvalFixture fixture;
        await tester.runAsync(() async {
          fixture = await _createTwoDeviceFixture(
            autoUnlockPartnerResponses: false,
          );

          await fixture.brunoCtrl.createDetailedPlanningEvent(
            title: 'Piquenique no Lago',
            description: 'Tarde juntos',
            eventDate: DateTime(2026, 11, 10),
            startTimeMinutes: 10 * 60,
            endTimeMinutes: 12 * 60,
            location: 'Lago Azul',
            category: 'Encontro',
            responsibleUid: fixture.bruno.uid,
            visibility: VisibilityScope.shared,
          );
          await fixture.brunoCtrl.reconcileEndedEncounters();
          await _pumpMicrotasks();

          final req = fixture.brunoCtrl.latestEncounterEvaluation!.request;
          await fixture.brunoCtrl.submitMyEncounterEvaluation(
            request: req,
            rating: 5,
            whatLikedMost: 'Paisagem linda',
            likedTags: const ['Clima romântico'],
            howFelt: 'Em paz',
            feelingTags: const ['Em paz'],
            whatCouldBeBetter: 'Nada',
            improvementTags: const ['Tudo ótimo!'],
          );
          await _pumpMicrotasks();
        });
        addTearDown(() => tester.runAsync(() => fixture.dispose()));

        await tester.pumpWidget(OurSpaceApp(controller: fixture.brunoCtrl));
        await tester.pumpAndSettle();

        expect(find.text('Em sigilo'), findsOneWidget);
        expect(find.text('Lembrar Ana'), findsOneWidget);

        final ctaBtn1 =
            find.byKey(const ValueKey('home_encounter_eval_cta_button'));
        await tester.ensureVisible(ctaBtn1);
        await tester.pumpAndSettle();
        await tester.tap(ctaBtn1);
        await tester.pumpAndSettle();
        expect(
          find.text('Aguardando avaliação do parceiro'),
          findsOneWidget,
        );

        // Enquanto o modal do Bruno está ABERTO, Ana envia no Dispositivo 2!
        await tester.runAsync(() async {
          await fixture.anaCtrl.submitMyEncounterEvaluation(
            request: fixture.anaCtrl.latestEncounterEvaluation!.request,
            rating: 4,
            whatLikedMost: 'Lanche e risadas',
            likedTags: const ['Clima romântico'],
            howFelt: 'Muito bem',
            feelingTags: const ['Conectado(a)'],
            whatCouldBeBetter: 'Nada',
            improvementTags: const ['Tudo ótimo!'],
          );
          await _pumpMicrotasks();
        });
        await tester.pumpAndSettle();

        // Modal aberto transiciona ao vivo para avaliação completa (com 4.5 / 5.0)!
        expect(find.text('MÉDIA DE SATISFAÇÃO DO CASAL'), findsOneWidget);
        expect(find.text('4.5 / 5.0'), findsOneWidget);
        expect(find.text('♥ Clima romântico'), findsWidgets);
        expect(find.text('Aguardando avaliação do parceiro'), findsNothing);

        Navigator.of(
          tester.element(find.text('MÉDIA DE SATISFAÇÃO DO CASAL')),
        ).pop();
        await tester.pumpAndSettle();

        // Valida também na tela da Ana quando autoUnlock=false antes do parceiro destrancar
        late CoupleWorkspaceController isolatedAna;
        await tester.runAsync(() async {
          final isolatedPlan = InMemoryPlanningRepository(
            autoUnlockPartnerResponses: false,
          );
          final baseAuth = InMemoryCoupleAuthRepository();
          await baseAuth.signUp(
            displayName: 'Bruno',
            email: 'b.spark@ourspace.app',
            password: 'Password#123',
            partnerTheme: 'blue',
          );
          await baseAuth.createCoupleSpace(spaceName: 'Espaço Spark');
          final inv = await baseAuth.generateInviteCode();
          await baseAuth.signOut();
          await baseAuth.signUp(
            displayName: 'Ana',
            email: 'a.spark@ourspace.app',
            password: 'Password#456',
            partnerTheme: 'pink',
          );
          await baseAuth.joinCoupleWithInvite(inviteCode: inv.code);
          await baseAuth.signOut();
          final brunoU = await baseAuth.signIn(
            email: 'b.spark@ourspace.app',
            password: 'Password#123',
          );
          await baseAuth.signOut();
          final anaU = await baseAuth.signIn(
            email: 'a.spark@ourspace.app',
            password: 'Password#456',
          );
          await baseAuth.signOut();

          final anaOnlyAuth = _PinnedDeviceAuthRepository(
            baseAuth,
            initialUser: anaU,
          );
          isolatedAna = CoupleWorkspaceController(
            repository: anaOnlyAuth,
            financeRepository: InMemoryFinanceRepository(),
            goalsRepository: InMemoryGoalsRepository(),
            planningRepository: isolatedPlan,
            initialShowDemoData: false,
          )..setClockOverrideForTesting(DateTime(2026, 11, 10, 14, 0));

          final reqOnly = EncounterEvaluationRequestModel(
            id: 'evalreq_evt_spark_2026-11-10',
            coupleId: anaU.coupleId!,
            eventId: 'evt_spark',
            occurrenceDateKey: '2026-11-10',
            eventTitle: 'Almoço Spark',
            eventLocation: 'Bistrô',
            eventStartAt: DateTime(2026, 11, 10, 11, 0),
            eventEndAt: DateTime(2026, 11, 10, 13, 0),
            participantUids: [brunoU.uid, anaU.uid],
            submittedUids: [brunoU.uid, anaU.uid],
            reminderEnabledForUids: const [],
            reminderIntervalHours: 6,
            ownerUid: brunoU.uid,
            createdAt: DateTime(2026, 11, 10, 13, 0),
            updatedAt: DateTime(2026, 11, 10, 13, 15),
            updatedByUid: anaU.uid,
          );
          final anaResp = EncounterPartnerEvaluationModel(
            id: 'evalresp_evt_spark_2026-11-10_${anaU.uid}',
            coupleId: anaU.coupleId!,
            encounterKey: 'evt_spark_2026-11-10',
            eventId: 'evt_spark',
            occurrenceDateKey: '2026-11-10',
            eventTitle: 'Almoço Spark',
            authorUid: anaU.uid,
            authorName: 'Ana',
            rating: 5,
            whatLikedMost: 'Ótima companhia',
            likedTags: const ['Carinho'],
            howFelt: 'Feliz',
            feelingTags: const ['Feliz'],
            whatCouldBeBetter: 'Nada',
            improvementTags: const ['Tudo ótimo!'],
            submittedAt: DateTime(2026, 11, 10, 13, 15),
            updatedAt: DateTime(2026, 11, 10, 13, 15),
            scope: VisibilityScope.individualTransparent,
          );
          isolatedPlan.seedEvaluationStateForTesting(
            request: reqOnly,
            responses: [anaResp],
          );
          await _pumpMicrotasks();
        });
        addTearDown(() async {
          isolatedAna.dispose();
        });

        await tester.pumpWidget(
          OurSpaceApp(
            key: const ValueKey('isolated_ana_spark_app'),
            controller: isolatedAna,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Concluída • Ambos responderam'), findsOneWidget);
        expect(find.text('Ver minha avaliação'), findsOneWidget);
        expect(find.text('Lembrar Bruno'), findsNothing);
        expect(find.text('Falta sua avaliação'), findsNothing);

        final ctaBtn2 =
            find.byKey(const ValueKey('home_encounter_eval_cta_button'));
        await tester.ensureVisible(ctaBtn2);
        await tester.pumpAndSettle();
        await tester.tap(ctaBtn2);
        await tester.pumpAndSettle();
        expect(find.text('Avaliação concluída por ambos!'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('submit_encounter_eval_button')),
          findsNothing,
        );
      },
    );

    test(
      'Cenário 4: Primeiro integrante fecha e reinicia o app sem perder respostas nem quebrar estado concluído',
      () async {
        final fixture = await _createTwoDeviceFixture(
          autoUnlockPartnerResponses: true,
        );
        addTearDown(fixture.dispose);

        await fixture.brunoCtrl.createDetailedPlanningEvent(
          title: 'Show Acústico',
          description: 'Noite musical',
          eventDate: DateTime(2026, 11, 10),
          startTimeMinutes: 9 * 60,
          endTimeMinutes: 11 * 60,
          location: 'Teatro Municipal',
          category: 'Encontro',
          responsibleUid: fixture.bruno.uid,
          visibility: VisibilityScope.shared,
        );
        await fixture.brunoCtrl.reconcileEndedEncounters();
        await _pumpMicrotasks();

        await fixture.brunoCtrl.submitMyEncounterEvaluation(
          request: fixture.brunoCtrl.latestEncounterEvaluation!.request,
          rating: 5,
          whatLikedMost: 'Banda incrível',
          likedTags: const ['Música boa'],
          howFelt: 'Animado',
          feelingTags: const ['Feliz'],
          whatCouldBeBetter: 'Nada',
          improvementTags: const ['Tudo ótimo!'],
        );
        await _pumpMicrotasks();

        // Bruno fecha e reinicia o app antes de Ana responder
        fixture.disposeBruno();
        final brunoRestarted1 = fixture.spawnControllerFor(fixture.brunoAuth);
        await _pumpMicrotasks();
        expect(
          brunoRestarted1.latestEncounterEvaluation!.myEvaluation?.rating,
          5,
        );
        expect(
          brunoRestarted1.latestEncounterEvaluation!.isWaitingPartner,
          isTrue,
        );

        // Ana responde depois
        await fixture.anaCtrl.submitMyEncounterEvaluation(
          request: fixture.anaCtrl.latestEncounterEvaluation!.request,
          rating: 5,
          whatLikedMost: 'Cantamos juntos',
          likedTags: const ['Música boa'],
          howFelt: 'Radiante',
          feelingTags: const ['Feliz'],
          whatCouldBeBetter: 'Nada',
          improvementTags: const ['Tudo ótimo!'],
        );
        await _pumpMicrotasks();

        // Bruno reinicia novamente -> tudo concluído e preservado
        brunoRestarted1.dispose();
        final brunoRestarted2 = fixture.spawnControllerFor(fixture.brunoAuth);
        addTearDown(brunoRestarted2.dispose);
        await _pumpMicrotasks();

        final summary = brunoRestarted2.latestEncounterEvaluation!;
        expect(summary.isCompletedByBoth, isTrue);
        expect(summary.hasUnlockedPartnerDetails, isTrue);
        expect(summary.averageRating, 5.0);
        expect(summary.myEvaluation?.whatLikedMost, 'Banda incrível');
        expect(summary.partnerEvaluation?.whatLikedMost, 'Cantamos juntos');
        expect(brunoRestarted2.pendingEncounterEvaluations, isEmpty);
      },
    );

    test(
      'Cenário 5: Concorrência simultânea com snapshot local desatualizado preserva ambos os submittedUids',
      () async {
        final fixture = await _createTwoDeviceFixture(
          autoUnlockPartnerResponses: true,
        );
        addTearDown(fixture.dispose);

        await fixture.brunoCtrl.createDetailedPlanningEvent(
          title: 'Almoço de Domingo',
          description: 'Massa caseira',
          eventDate: DateTime(2026, 11, 10),
          startTimeMinutes: 11 * 60,
          endTimeMinutes: 13 * 60,
          location: 'Cantina da Serra',
          category: 'Encontro',
          responsibleUid: fixture.bruno.uid,
          visibility: VisibilityScope.shared,
        );
        await fixture.brunoCtrl.reconcileEndedEncounters();
        await _pumpMicrotasks();

        // Ambos seguram cópias locais ainda vazias (submittedUids: [])
        final staleReqBruno = fixture.brunoCtrl.latestEncounterEvaluation!.request;
        final staleReqAna = fixture.anaCtrl.latestEncounterEvaluation!.request;
        expect(staleReqBruno.submittedUids, isEmpty);
        expect(staleReqAna.submittedUids, isEmpty);

        // Enviam praticamente ao mesmo tempo usando a referência local desatualizada
        await Future.wait([
          fixture.brunoCtrl.submitMyEncounterEvaluation(
            request: staleReqBruno,
            rating: 5,
            whatLikedMost: 'Nhoque perfeito',
            likedTags: const ['Comida deliciosa'],
            howFelt: 'Muito bem',
            feelingTags: const ['Conectado(a)'],
            whatCouldBeBetter: 'Nada',
            improvementTags: const ['Tudo ótimo!'],
          ),
          fixture.anaCtrl.submitMyEncounterEvaluation(
            request: staleReqAna,
            rating: 4,
            whatLikedMost: 'Sobremesa ótima',
            likedTags: const ['Conversa leve'],
            howFelt: 'Acolhida',
            feelingTags: const ['Conectado(a)'],
            whatCouldBeBetter: 'Fila inicial',
            improvementTags: const ['Chegar mais cedo'],
          ),
        ]);
        await _pumpMicrotasks();

        final brunoFinal = fixture.brunoCtrl.latestEncounterEvaluation!;
        final anaFinal = fixture.anaCtrl.latestEncounterEvaluation!;
        expect(brunoFinal.request.normalizedSubmittedUids, hasLength(2));
        expect(
          brunoFinal.request.normalizedSubmittedUids,
          containsAll([fixture.bruno.uid, fixture.ana.uid]),
        );
        expect(brunoFinal.isCompletedByBoth, isTrue);
        expect(brunoFinal.hasUnlockedPartnerDetails, isTrue);
        expect(anaFinal.isCompletedByBoth, isTrue);
        expect(anaFinal.hasUnlockedPartnerDetails, isTrue);
        expect(fixture.brunoCtrl.pendingEncounterEvaluations, isEmpty);
        expect(fixture.anaCtrl.pendingEncounterEvaluations, isEmpty);
      },
    );

    test(
      'Cenário 6: Avaliação concluída não volta a pendente e envio duplicado acidental é bloqueado sem sobrescrever',
      () async {
        final fixture = await _createTwoDeviceFixture(
          autoUnlockPartnerResponses: true,
        );
        addTearDown(fixture.dispose);

        await fixture.brunoCtrl.createDetailedPlanningEvent(
          title: 'Passeio no Jardim Botânico',
          description: 'Caminhada matinal',
          eventDate: DateTime(2026, 11, 10),
          startTimeMinutes: 8 * 60,
          endTimeMinutes: 10 * 60,
          location: 'Jardim Botânico',
          category: 'Encontro',
          responsibleUid: fixture.bruno.uid,
          visibility: VisibilityScope.shared,
        );
        await fixture.brunoCtrl.reconcileEndedEncounters();
        await _pumpMicrotasks();

        final req = fixture.brunoCtrl.latestEncounterEvaluation!.request;
        await fixture.brunoCtrl.submitMyEncounterEvaluation(
          request: req,
          rating: 5,
          whatLikedMost: 'Natureza tranquila',
          likedTags: const ['Paz'],
          howFelt: 'Pleno',
          feelingTags: const ['Em paz'],
          whatCouldBeBetter: 'Nada',
          improvementTags: const ['Tudo ótimo!'],
        );
        await _pumpMicrotasks();

        await fixture.anaCtrl.submitMyEncounterEvaluation(
          request: fixture.anaCtrl.latestEncounterEvaluation!.request,
          rating: 5,
          whatLikedMost: 'Flores lindas',
          likedTags: const ['Paz'],
          howFelt: 'Feliz',
          feelingTags: const ['Em paz'],
          whatCouldBeBetter: 'Nada',
          improvementTags: const ['Tudo ótimo!'],
        );
        await _pumpMicrotasks();

        // Novo encontro futuro + reconciliações sucessivas não revertem o status
        await fixture.brunoCtrl.createDetailedPlanningEvent(
          title: 'Viagem Futura',
          description: 'Próximo mês',
          eventDate: DateTime(2026, 11, 20),
          startTimeMinutes: 10 * 60,
          endTimeMinutes: 18 * 60,
          location: 'Serra',
          category: 'Encontro',
          responsibleUid: fixture.bruno.uid,
          visibility: VisibilityScope.shared,
        );
        await fixture.brunoCtrl.reconcileEndedEncounters();
        await fixture.anaCtrl.reconcileEndedEncounters();
        await _pumpMicrotasks();

        expect(fixture.brunoCtrl.pendingEncounterEvaluations, isEmpty);
        expect(fixture.anaCtrl.pendingEncounterEvaluations, isEmpty);
        expect(
          fixture.brunoCtrl.latestEncounterEvaluation!.isCompletedByBoth,
          isTrue,
        );

        // Tentativa de envio duplicado pelo controller e direto no repositório é rejeitada
        await expectLater(
          () => fixture.brunoCtrl.submitMyEncounterEvaluation(
            request: req,
            rating: 1,
            whatLikedMost: 'Tentativa sobrescrever',
            likedTags: const [],
            howFelt: 'Tentativa',
            feelingTags: const [],
            whatCouldBeBetter: 'Nada',
            improvementTags: const [],
          ),
          throwsA(
            isA<CoupleSpaceException>().having(
              (e) => e.code,
              'code',
              'already-exists',
            ),
          ),
        );

        final preservedResp =
            fixture.brunoCtrl.latestEncounterEvaluation!.myEvaluation!;
        expect(preservedResp.rating, 5);
        expect(preservedResp.whatLikedMost, 'Natureza tranquila');
      },
    );

    test(
      'Cenário 7: Auto-reparo de avaliação corrompida/antiga sem perder respostas e suporte a colisão de tema',
      () async {
        final fixture = await _createTwoDeviceFixture(
          autoUnlockPartnerResponses: false,
          brunoTheme: 'blue',
          anaTheme: 'blue', // Colisão proposital de tema igual entre os dois
        );
        addTearDown(fixture.dispose);

        final eventStart = DateTime(2026, 11, 10, 9, 0);
        final eventEnd = DateTime(2026, 11, 10, 11, 0);
        const occKey = '2026-11-10';
        const eventId = 'evt_corrupted_legacy';
        final encKey = '${eventId}_$occKey';

        // Semeia estado corrompido antigo:
        // Ambas as respostas já existem, mas o evalreq só preservou ana.uid
        // (perdendo bruno.uid por sobrescrita antiga) e respBruno ainda está private.
        final corruptedReq = EncounterEvaluationRequestModel(
          id: 'evalreq_$encKey',
          coupleId: fixture.bruno.coupleId!,
          eventId: eventId,
          occurrenceDateKey: occKey,
          eventTitle: 'Encontro Histórico Legado',
          eventLocation: 'Praça Central',
          eventStartAt: eventStart,
          eventEndAt: eventEnd,
          participantUids: [fixture.bruno.uid, fixture.ana.uid],
          submittedUids: [fixture.ana.uid], // UID de Bruno perdido
          reminderEnabledForUids: [fixture.bruno.uid],
          reminderIntervalHours: 6,
          notificationSentAt: eventEnd,
          ownerUid: fixture.bruno.uid,
          createdAt: eventEnd,
          updatedAt: eventEnd,
          updatedByUid: fixture.ana.uid,
        );

        final brunoOldResp = EncounterPartnerEvaluationModel(
          id: 'evalresp_${encKey}_${fixture.bruno.uid}',
          coupleId: fixture.bruno.coupleId!,
          encounterKey: encKey,
          eventId: eventId,
          occurrenceDateKey: occKey,
          eventTitle: 'Encontro Histórico Legado',
          authorUid: fixture.bruno.uid,
          authorName: 'Bruno',
          rating: 5,
          whatLikedMost: 'Lembrança preservada do Bruno',
          likedTags: const ['Conversa leve'],
          howFelt: 'Conectado',
          feelingTags: const ['Conectado(a)'],
          whatCouldBeBetter: 'Nada',
          improvementTags: const ['Tudo ótimo!'],
          submittedAt: eventEnd.add(const Duration(minutes: 10)),
          updatedAt: eventEnd.add(const Duration(minutes: 10)),
          scope: VisibilityScope.privateScope,
        );

        final anaOldResp = EncounterPartnerEvaluationModel(
          id: 'evalresp_${encKey}_${fixture.ana.uid}',
          coupleId: fixture.bruno.coupleId!,
          encounterKey: encKey,
          eventId: eventId,
          occurrenceDateKey: occKey,
          eventTitle: 'Encontro Histórico Legado',
          authorUid: fixture.ana.uid,
          authorName: 'Ana',
          rating: 4,
          whatLikedMost: 'Lembrança preservada da Ana',
          likedTags: const ['Conversa leve'],
          howFelt: 'Feliz',
          feelingTags: const ['Conectado(a)'],
          whatCouldBeBetter: 'Nada',
          improvementTags: const ['Tudo ótimo!'],
          submittedAt: eventEnd.add(const Duration(minutes: 20)),
          updatedAt: eventEnd.add(const Duration(minutes: 20)),
          scope: VisibilityScope.individualTransparent,
        );

        fixture.planRepo.seedEvaluationStateForTesting(
          request: corruptedReq,
          responses: [brunoOldResp, anaOldResp],
        );
        await _pumpMicrotasks();

        // Mesmo com colisão de tema ('blue'/'blue'), otherPartnerProfile resolve corretamente
        expect(fixture.brunoCtrl.otherPartnerProfile.uid, fixture.ana.uid);
        expect(fixture.anaCtrl.otherPartnerProfile.uid, fixture.bruno.uid);

        // Reconciliação no aparelho do Bruno repara o evalReq e destranca respBruno sem perder dados
        await fixture.brunoCtrl.reconcileEndedEncounters();
        await _pumpMicrotasks();

        final repairedBruno = fixture.brunoCtrl.latestEncounterEvaluation!;
        final repairedAna = fixture.anaCtrl.latestEncounterEvaluation!;

        expect(
          repairedBruno.request.normalizedSubmittedUids,
          containsAll([fixture.bruno.uid, fixture.ana.uid]),
        );
        expect(repairedBruno.isCompletedByBoth, isTrue);
        expect(repairedBruno.hasUnlockedPartnerDetails, isTrue);
        expect(repairedBruno.averageRating, 4.5);
        expect(
          repairedBruno.myEvaluation?.whatLikedMost,
          'Lembrança preservada do Bruno',
        );
        expect(
          repairedBruno.partnerEvaluation?.whatLikedMost,
          'Lembrança preservada da Ana',
        );

        expect(
          repairedAna.request.normalizedSubmittedUids,
          containsAll([fixture.bruno.uid, fixture.ana.uid]),
        );
        expect(repairedAna.isCompletedByBoth, isTrue);
        expect(repairedAna.hasUnlockedPartnerDetails, isTrue);
        expect(repairedAna.averageRating, 4.5);
        expect(fixture.brunoCtrl.pendingEncounterEvaluations, isEmpty);
        expect(fixture.anaCtrl.pendingEncounterEvaluations, isEmpty);
      },
    );
  });
}
