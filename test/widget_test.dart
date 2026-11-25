import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/app.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/core/models/visibility_scope.dart';
import 'package:our_space/core/widgets/couple_profiles_bar.dart';
import 'package:our_space/core/widgets/demo_mode_banner.dart';
import 'package:our_space/features/auth_and_profile/data/repositories/couple_auth_repository.dart';
import 'package:our_space/features/finance/data/models/finance_budget_model.dart';
import 'package:our_space/features/finance/data/models/finance_transaction_model.dart';
import 'package:our_space/features/finance/data/repositories/finance_repository.dart';
import 'package:our_space/features/goals/data/models/detailed_goal_model.dart';
import 'package:our_space/features/goals/data/repositories/goals_repository.dart';
import 'package:our_space/features/goals/data/services/goals_calculator_service.dart';
import 'package:our_space/features/planning/data/models/planning_event_model.dart';
import 'package:our_space/features/planning/data/models/planning_task_model.dart';
import 'package:our_space/features/planning/data/models/work_shift_model.dart';
import 'package:our_space/features/planning/data/repositories/planning_repository.dart';
import 'package:our_space/features/planning/data/services/couple_routine_status_service.dart';
import 'package:our_space/features/planning/data/services/encounter_theme_service.dart';
import 'package:our_space/features/planning/data/services/schedule_comparison_service.dart';
import 'package:our_space/features/planning/presentation/widgets/planning_modals_and_sheets.dart';
import 'package:our_space/firebase_options.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('br.com.ourspace.our_space/planning_native'),
    (_) async => true,
  );

  test(
      '1. Valida opcoes de configuracao FlutterFire geradas do google-services.json',
      () {
    expect(DefaultFirebaseOptions.android.projectId, 'our-space-20d65');
    expect(
      DefaultFirebaseOptions.android.appId,
      '1:1073744183431:android:903d0c50faec1c4b4b7822',
    );
    expect(DefaultFirebaseOptions.android.messagingSenderId, '1073744183431');
  });

  test(
      '2. Etapa 1: Cadastro de 2 usuarios, Login/Logout, Recuperacao de senha, Espaco do Casal, Convite de uso unico e Bloqueio de 3o integrante',
      () async {
    final repo = InMemoryCoupleAuthRepository();
    final finRepo = InMemoryFinanceRepository();
    final controller = CoupleWorkspaceController(
      repository: repo,
      financeRepository: finRepo,
      initialShowDemoData: false,
    );

    final ana = await controller.signUp(
      displayName: 'Ana Clara',
      email: 'ana@ourspace.app',
      password: 'Password#123',
      partnerTheme: 'pink',
    );
    expect(controller.isAuthenticated, isTrue);
    expect(controller.showDemoData, isFalse);

    await controller.sendPasswordReset('ana@ourspace.app');
    expect(repo.passwordResetEmailsSent, contains('ana@ourspace.app'));

    final space = await controller.createCoupleSpace(
      spaceName: 'Nosso Espaço Ana & Bruno',
    );
    expect(controller.hasCoupleSpace, isTrue);
    expect(space.memberUids, [ana.uid]);

    final invite = await controller.generateInviteCode();
    expect(invite.code, startsWith('OS-'));

    await controller.signOut();
    final bruno = await controller.signUp(
      displayName: 'Bruno Silva',
      email: 'bruno@ourspace.app',
      password: 'Password#456',
      partnerTheme: 'blue',
    );
    final joinedSpace = await controller.joinCoupleWithInvite(invite.code);
    expect(joinedSpace.isComplete, isTrue);
    expect(joinedSpace.memberUids, [ana.uid, bruno.uid]);

    await controller.signOut();
    await controller.signUp(
      displayName: 'Carlos Intruso',
      email: 'carlos@ourspace.app',
      password: 'Password#789',
      partnerTheme: 'blue',
    );
    await expectLater(
      () => controller.joinCoupleWithInvite(invite.code),
      throwsA(isA<CoupleSpaceException>()),
    );

    controller.dispose();
  });

  test(
      '3. Etapa 2 Modulo Financeiro Completo: Receitas, Despesas, Edicao/Exclusao, Saldos, Divisao 50/50 e Personalizada, Orcamentos/Alertas, Categorias e Privacidade',
      () async {
    final authRepo = InMemoryCoupleAuthRepository();
    final finRepo = InMemoryFinanceRepository();
    final controller = CoupleWorkspaceController(
      repository: authRepo,
      financeRepository: finRepo,
      initialShowDemoData: false,
    );

    // Vincula o casal Bruno (Azul) e Ana (Rosa)
    final bruno = await controller.signUp(
      displayName: 'Bruno Azul',
      email: 'bruno@fin.app',
      password: 'Password#123',
      partnerTheme: 'blue',
    );
    await controller.createCoupleSpace(spaceName: 'Casal Finanças');
    final invite = await controller.generateInviteCode();

    await controller.signOut();
    final ana = await controller.signUp(
      displayName: 'Ana Rosa',
      email: 'ana@fin.app',
      password: 'Password#123',
      partnerTheme: 'pink',
    );
    await controller.joinCoupleWithInvite(invite.code);
    await Future<void>.delayed(Duration.zero);

    final now = DateTime.now();

    // 3.1 Cadastro de Receitas (Compartilhada e Individual Transparente)
    final sharedIncome = await controller.createDetailedTransaction(
      title: 'Aporte Mensal Conjunto',
      amount: 6000.00,
      isIncome: true,
      categoryName: 'Moradia',
      visibility: VisibilityScope.shared,
      transactionDate: now,
      responsibleUid: ana.uid,
      incomeSource: 'Salário Conjunto',
      notes: 'Receita compartilhada do casal',
    );

    final anaIndividualIncome = await controller.createDetailedTransaction(
      title: 'Freelance Design Ana',
      amount: 1500.00,
      isIncome: true,
      categoryName: 'Outros',
      visibility: VisibilityScope.individualTransparent,
      transactionDate: now,
      responsibleUid: ana.uid,
      incomeSource: 'Freelance',
    );

    // 3.2 Cadastro de Despesa com Divisão 50/50
    final split5050 = ExpenseSplitBreakdown.equal5050(
      totalAmount: 1000.00,
      partnerAUid: bruno.uid,
      partnerBUid: ana.uid,
      partnerAPaidAmount: 500.00,
      partnerBPaidAmount: 300.00, // Ana ainda deve 200.00
    );
    final expense5050 = await controller.createDetailedTransaction(
      title: 'Supermercado Mensal',
      amount: 1000.00,
      isIncome: false,
      categoryName: 'Alimentação',
      visibility: VisibilityScope.shared,
      transactionDate: now,
      dueDate: now.add(const Duration(days: 5)),
      responsibleUid: bruno.uid,
      paymentMethod: 'Cartão de Crédito',
      split: split5050,
    );

    // 3.3 Cadastro de Despesa com Divisão Personalizada (60% Bruno / 40% Ana)
    final splitCustom = ExpenseSplitBreakdown.customByPercentage(
      totalAmount: 2000.00,
      partnerAUid: bruno.uid,
      partnerBUid: ana.uid,
      partnerAPercent: 60.0,
      partnerAPaidAmount: 1200.00,
      partnerBPaidAmount: 800.00,
    );
    await controller.createDetailedTransaction(
      title: 'Aluguel & Condomínio',
      amount: 2000.00,
      isIncome: false,
      categoryName: 'Moradia',
      visibility: VisibilityScope.shared,
      transactionDate: now,
      responsibleUid: bruno.uid,
      paymentMethod: 'PIX',
      split: splitCustom,
    );

    // 3.4 Cadastro de Despesa Privada de Ana (invisível para Bruno)
    final anaPrivateExpense = await controller.createDetailedTransaction(
      title: 'Presente Secreto para Bruno',
      amount: 300.00,
      isIncome: false,
      categoryName: 'Presentes',
      visibility: VisibilityScope.privateScope,
      transactionDate: now,
      responsibleUid: ana.uid,
      paymentMethod: 'PIX',
    );
    await Future<void>.delayed(Duration.zero);

    // 3.5 Verifica Cálculo de Saldos e Divisões na visão da Ana
    final reportAna = controller.currentMonthlyFinanceReport;
    // Saldo compartilhado = 6000 - 1000 - 2000 = 3000
    expect(reportAna.sharedCoupleBalance, 3000.00);
    // Saldo individual da Ana = 1500 (individual_transparent) - 300 (private) = 1200
    expect(reportAna.userIndividualBalance, 1200.00);
    // Total de receitas do mês (visíveis para Ana) = 6000 + 1500 = 7500
    expect(reportAna.monthlyIncomeTotal, 7500.00);
    // Total de despesas do mês (visíveis para Ana) = 1000 + 2000 + 300 = 3300
    expect(reportAna.monthlyExpenseTotal, 3300.00);
    expect(reportAna.monthlyNetResult, 4200.00);

    // Verifica soma das cotas de divisão (Bruno: 500 + 1200 = 1700; Ana: 500 + 800 + 300 = 1600)
    expect(reportAna.partnerAShareTotal, 1700.00);
    expect(reportAna.partnerBShareTotal, 1600.00);
    expect(reportAna.partnerBRemainingToPay, 200.00);

    // 3.6 Orçamento Mensal Geral e por Categoria + Alertas Visuais
    await controller.saveMonthlyBudget(
      overallMonthlyLimit: 3500.00, // 3300 / 3500 = 94% (>= 80% warningNearLimit)
      categoryLimits: {
        'Moradia': 1800.00, // Gasto real 2000 (> 100% exceeded)
        'Alimentação': 1500.00, // Gasto real 1000 (67% normal)
      },
    );
    await Future<void>.delayed(Duration.zero);

    final budgetReport = controller.currentMonthlyFinanceReport;
    expect(
      budgetReport.overallBudgetAlertLevel,
      BudgetAlertLevel.warningNearLimit,
    );
    final moradiaStatus = budgetReport.categoryBudgetStatuses
        .firstWhere((c) => c.categoryName == 'Moradia');
    expect(moradiaStatus.alertLevel, BudgetAlertLevel.exceeded);

    // 3.7 Categorias Editáveis e Proteção contra exclusão de categoria com lançamentos vinculados
    final customCat = await controller.saveFinanceCategory(
      name: 'Pets & Veterinário',
      iconKey: 'pets',
      colorHex: '#4DB6AC',
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      controller.financeCategories.any((c) => c.name == 'Pets & Veterinário'),
      isTrue,
    );

    // Categoria 'Alimentação' possui lançamento vinculado ('Supermercado Mensal'), logo NÃO pode ser excluída
    final alimentacaoCat = controller.financeCategories
        .firstWhere((c) => c.name == 'Alimentação');
    expect(
      () => controller.deleteFinanceCategory(alimentacaoCat),
      throwsA(isA<CoupleSpaceException>()),
    );

    // Categoria 'Pets & Veterinário' não possui lançamentos, logo pode ser excluída
    await controller.deleteFinanceCategory(customCat);
    await Future<void>.delayed(Duration.zero);

    // 3.8 Alterna para a sessão do Bruno e valida sincronização + privacidade
    await controller.signOut();
    await controller.signIn(
      email: 'bruno@fin.app',
      password: 'Password#123',
    );
    await Future<void>.delayed(Duration.zero);

    // Bruno NÃO vê a despesa privada da Ana ('Presente Secreto para Bruno')
    expect(
      controller.visibleDetailedTransactions.any(
        (tx) => tx.id == anaPrivateExpense.id,
      ),
      isFalse,
    );
    // Bruno vê a receita individual_transparent da Ana ('Freelance Design Ana'), mas NÃO pode editá-la nem excluí-la
    expect(
      controller.visibleDetailedTransactions.any(
        (tx) => tx.id == anaIndividualIncome.id,
      ),
      isTrue,
    );
    await expectLater(
      () => controller.deleteDetailedTransaction(anaIndividualIncome),
      throwsA(isA<CoupleSpaceException>()),
    );

    // Bruno pode editar e excluir itens 'shared' (ex.: 'Supermercado Mensal')
    final updatedExpense = await controller.updateDetailedTransaction(
      expense5050.copyWith(title: 'Supermercado & Feira Mensal', amount: 1100.00),
    );
    await Future<void>.delayed(Duration.zero);
    expect(updatedExpense.title, 'Supermercado & Feira Mensal');

    await controller.deleteDetailedTransaction(sharedIncome);
    await Future<void>.delayed(Duration.zero);
    expect(
      controller.visibleDetailedTransactions.any(
        (tx) => tx.id == sharedIncome.id,
      ),
      isFalse,
    );

    controller.dispose();
  });

  testWidgets(
      '4. Renderiza interface clara & floral, 5 abas e Aba Financas Completa da Etapa 2',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OurSpaceApp());
    await tester.pumpAndSettle();

    expect(find.text('OUR SPACE'), findsOneWidget);

    final navBar = find.byType(NavigationBar);
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Finanças')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Finanças do Casal'), findsOneWidget);
    expect(find.text('Nova Receita'), findsOneWidget);
    expect(find.text('Nova Despesa'), findsOneWidget);

    final financeListFinder = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Divisão de Despesas no Mês'),
      120.0,
      scrollable: financeListFinder,
    );
    expect(find.text('Divisão de Despesas no Mês'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Distribuição Financeira'),
      120.0,
      scrollable: financeListFinder,
    );
    expect(find.text('Distribuição Financeira'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Orçamento Mensal & Limites'),
      120.0,
      scrollable: financeListFinder,
    );
    expect(find.text('Orçamento Mensal & Limites'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Categorias Financeiras'),
      120.0,
      scrollable: financeListFinder,
    );
    expect(find.text('Categorias Financeiras'), findsOneWidget);

    // No Perfil Azul (padrão), rola até o item privado do Perfil Azul e confirma que está visível
    await tester.scrollUntilVisible(
      find.text('[DEMO] Surpresa de Aniversário (Secreta)'),
      120.0,
      scrollable: financeListFinder,
    );
    expect(
      find.text('[DEMO] Surpresa de Aniversário (Secreta)'),
      findsOneWidget,
    );

    // Volta ao topo da aba Finanças para alternar para a visão do Perfil Rosa
    await tester.drag(financeListFinder, const Offset(0, 1800));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perfil Rosa'));
    await tester.pumpAndSettle();

    // Confirma que o item privado do Perfil Azul não existe para o Perfil Rosa
    expect(
      find.text('[DEMO] Surpresa de Aniversário (Secreta)'),
      findsNothing,
    );
  });

  test(
      '5. Etapa 3 Sistema Completo de Metas: 12 cenarios obrigatorios (criacao shared/individual/private, aportes A e B, retirada valida, bloqueio de saldo negativo, porcentagem exata sem arredondar 99.9%, conclusao ao atingir 100%, privacidade, edicao/arquivamento/exclusao e Dashboard)',
      () async {
    final authRepo = InMemoryCoupleAuthRepository();
    final finRepo = InMemoryFinanceRepository();
    final goalsRepo = InMemoryGoalsRepository();
    final controller = CoupleWorkspaceController(
      repository: authRepo,
      financeRepository: finRepo,
      goalsRepository: goalsRepo,
      initialShowDemoData: false,
    );

    // Vincula o casal Bruno (Azul) e Ana (Rosa)
    final bruno = await controller.signUp(
      displayName: 'Bruno Azul',
      email: 'bruno@metas.app',
      password: 'Password#123',
      partnerTheme: 'blue',
    );
    await controller.createCoupleSpace(spaceName: 'Casal Metas');
    final invite = await controller.generateInviteCode();

    await controller.signOut();
    final ana = await controller.signUp(
      displayName: 'Ana Rosa',
      email: 'ana@metas.app',
      password: 'Password#123',
      partnerTheme: 'pink',
    );
    await controller.joinCoupleWithInvite(invite.code);
    await Future<void>.delayed(Duration.zero);

    // Verifica que as 9 categorias iniciais existem + criacao de categoria personalizada
    expect(controller.goalCategories.length, greaterThanOrEqualTo(9));
    final customCat = await controller.saveGoalCategory(
      name: 'Intercâmbio Cultural',
      iconKey: 'studies',
      colorHex: '#8E7CC3',
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      controller.goalCategories.any((c) => c.name == customCat.name),
      isTrue,
    );

    // 1. Criacao de meta compartilhada (Ana cria meta de R$ 1000 com saldo inicial 0 -> Nao iniciada)
    final sharedGoal = await controller.createDetailedGoal(
      title: 'Viagem Bariloche',
      description: 'Inverno a dois na neve',
      coverImageKey: 'cover_travel',
      categoryName: 'Viagens',
      targetAmount: 1000.00,
      initialSavedAmount: 0.0,
      responsibleUid: ana.uid,
      isSharedType: true,
      visibility: VisibilityScope.shared,
      colorHex: '#F078B5',
    );
    expect(sharedGoal.visualStatus(), GoalVisualStatus.notStarted);
    expect(sharedGoal.displayPercentage, 0);

    // 2. Criacao de meta individual transparente (Ana)
    final transpGoal = await controller.createDetailedGoal(
      title: 'MacBook Estudos Ana',
      description: 'Meta individual transparente',
      coverImageKey: 'cover_tech',
      categoryName: 'Eletrônicos',
      targetAmount: 5000.00,
      initialSavedAmount: 1000.00,
      responsibleUid: ana.uid,
      isSharedType: false,
      visibility: VisibilityScope.individualTransparent,
      colorHex: '#397BFA',
    );
    expect(transpGoal.visualStatus(), GoalVisualStatus.inProgress);
    expect(transpGoal.displayPercentage, 20);

    // 3. Criacao de meta privada (Ana)
    final privateGoal = await controller.createDetailedGoal(
      title: 'Relógio Surpresa Bruno',
      description: 'Presente secreto de aniversário',
      coverImageKey: 'cover_ring',
      categoryName: 'Presentes',
      targetAmount: 2000.00,
      initialSavedAmount: 500.00,
      responsibleUid: ana.uid,
      isSharedType: false,
      visibility: VisibilityScope.privateScope,
      colorHex: '#E57399',
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.visibleDetailedGoals.length, 3);

    // 4. Adicao de aporte pelo primeiro usuario (Ana aporta R$ 600 na meta compartilhada)
    var updatedShared = await controller.addGoalContribution(
      goalId: sharedGoal.id,
      amount: 600.00,
      isWithdrawal: false,
      description: 'Aporte Ana Passagens',
      authorUid: ana.uid,
    );
    expect(updatedShared.currentAmount, 600.00);
    expect(updatedShared.displayPercentage, 60);
    expect(updatedShared.visualStatus(), GoalVisualStatus.inProgress);

    // 5. Alterna para Bruno (2o usuario) e valida sincronizacao + bloqueio da meta privada (Item 10)
    await controller.signOut();
    await controller.signIn(
      email: 'bruno@metas.app',
      password: 'Password#123',
    );
    await Future<void>.delayed(Duration.zero);

    // Item 10: Bruno NAO enxerga a meta privada da Ana
    expect(
      controller.visibleDetailedGoals.any((g) => g.id == privateGoal.id),
      isFalse,
    );
    // Bruno enxerga a meta compartilhada e a individual_transparent
    expect(controller.visibleDetailedGoals.length, 2);

    // Item 11: Bruno NAO pode editar nem excluir a meta individual_transparent da Ana
    await expectLater(
      () => controller.deleteDetailedGoal(transpGoal),
      throwsA(isA<CoupleSpaceException>()),
    );

    // Item 5: Adicao de aporte pelo segundo usuario (Bruno aporta R$ 499 na meta compartilhada -> total 1099? Não, vamos aportar R$ 499 e depois retirar R$ 100)
    updatedShared = await controller.addGoalContribution(
      goalId: sharedGoal.id,
      amount: 499.00,
      isWithdrawal: false,
      description: 'Aporte Bruno Hotel',
      authorUid: bruno.uid,
    );
    expect(updatedShared.currentAmount, 1099.00);

    // 6. Retirada valida (Bruno registra retirada de R$ 100 -> saldo fica R$ 999.00 de R$ 1000.00 = 99.9%)
    updatedShared = await controller.addGoalContribution(
      goalId: sharedGoal.id,
      amount: 100.00,
      isWithdrawal: true,
      description: 'Ajuste taxa câmbio',
      authorUid: bruno.uid,
    );

    // 8. Calculo correto da porcentagem e regra estrita: 999 / 1000 = 99.9% NUNCA arredonda para 100% nem marca como concluida!
    expect(updatedShared.currentAmount, 999.00);
    expect(updatedShared.remainingAmount, 1.00);
    expect(updatedShared.isCompleted, isFalse);
    expect(updatedShared.displayPercentage, 99);
    expect(updatedShared.visualStatus(), GoalVisualStatus.nearTarget);
    // Verifica contribuicao liquida de cada integrante: Ana = 600, Bruno = 499 - 100 = 399
    expect(updatedShared.contributedByUid(ana.uid), 600.00);
    expect(updatedShared.contributedByUid(bruno.uid), 399.00);

    // 7. Bloqueio de retirada invalida (tentativa de retirar R$ 1500 deixando saldo negativo -501)
    await expectLater(
      () => controller.addGoalContribution(
        goalId: sharedGoal.id,
        amount: 1500.00,
        isWithdrawal: true,
        description: 'Retirada excessiva inválida',
      ),
      throwsA(isA<CoupleSpaceException>()),
    );
    // Bloqueio de aporte/retirada com valor <= 0
    await expectLater(
      () => controller.addGoalContribution(
        goalId: sharedGoal.id,
        amount: 0.0,
        isWithdrawal: false,
      ),
      throwsA(isA<CoupleSpaceException>()),
    );

    // 9. Mudanca para concluida ao atingir 100% (Bruno aporta R$ 1.00 -> saldo R$ 1000.00)
    updatedShared = await controller.addGoalContribution(
      goalId: sharedGoal.id,
      amount: 1.00,
      isWithdrawal: false,
      description: 'Fechamento 100% da meta',
      authorUid: bruno.uid,
    );
    expect(updatedShared.currentAmount, 1000.00);
    expect(updatedShared.isCompleted, isTrue);
    expect(updatedShared.displayPercentage, 100);
    expect(updatedShared.visualStatus(), GoalVisualStatus.completed);

    // 11 & 12. Arquivamento, Reativacao, Filtros e Resumo do Dashboard
    await Future<void>.delayed(Duration.zero);
    final dashSummary = controller.goalsDashboardSummary;
    expect(dashSummary.totalAccumulatedInSharedGoals, 1000.00);

    final completedFiltered = GoalsCalculatorService.filterAndSortGoals(
      visibleGoals: controller.visibleDetailedGoals,
      filter: GoalFilterType.completed,
      sortOrder: GoalSortOrder.byProgress,
      currentViewerUid: bruno.uid,
      partnerUid: ana.uid,
    );
    expect(completedFiltered.length, 1);
    expect(completedFiltered.first.id, sharedGoal.id);

    // Arquivar e reativar meta compartilhada
    final archived = await controller.toggleArchiveGoal(
      updatedShared,
      archived: true,
    );
    expect(archived.isArchived, isTrue);
    final reactivated = await controller.toggleArchiveGoal(
      archived,
      archived: false,
    );
    expect(reactivated.isArchived, isFalse);

    controller.dispose();
  });

  testWidgets(
      '6. Renderiza Aba Metas da Etapa 3 com filtros, ordenacao, busca, capas e integracao com Dashboard',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OurSpaceApp());
    await tester.pumpAndSettle();

    // No Dashboard (aba 0), verifica o card de resumo de Metas em Andamento
    final dashScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('ACUMULADO EM METAS COMPARTILHADAS'),
      120.0,
      scrollable: dashScroll,
    );
    expect(find.text('ACUMULADO EM METAS COMPARTILHADAS'), findsOneWidget);

    // Navega para a aba Metas (indice 2)
    final navBar = find.byType(NavigationBar);
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Metas')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Metas do Casal & Individuais'), findsOneWidget);
    expect(find.text('Acumulado em Metas Compartilhadas'), findsOneWidget);
    expect(find.byKey(const Key('goals_search_input')), findsOneWidget);
    expect(find.byKey(const Key('goals_sort_menu_button')), findsOneWidget);
    expect(find.byKey(const Key('goals_filter_chip_all')), findsOneWidget);
    expect(find.byKey(const Key('goals_filter_chip_shared')), findsOneWidget);

    // Rola ate a meta privada do Perfil Azul e confirma que aparece para o Perfil Azul
    final goalsScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('[DEMO] Fundo Surpresa Aliança'),
      120.0,
      scrollable: goalsScroll,
    );
    expect(find.text('[DEMO] Fundo Surpresa Aliança'), findsOneWidget);

    // Volta ao topo e alterna para o Perfil Rosa
    await tester.drag(goalsScroll, const Offset(0, 1200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perfil Rosa'));
    await tester.pumpAndSettle();

    // Confirma que a meta privada do Perfil Azul fica oculta para o Perfil Rosa
    expect(find.text('[DEMO] Fundo Surpresa Aliança'), findsNothing);
  });

  test(
      '7. Etapa 4 (Itens 1 a 14): Eventos (criacao, edicao, exclusao, recorrencia unica vs serie), Tarefas (criacao, conclusao, atrasadas), Escalas (manual, turno meia-noite, OCR com revisao manual obrigatoria), Folgas em comum, Proximo encontro disponivel, Sincronizacao e Privacidade',
      () async {
    final authRepo = InMemoryCoupleAuthRepository();
    final finRepo = InMemoryFinanceRepository();
    final goalsRepo = InMemoryGoalsRepository();
    final planRepo = InMemoryPlanningRepository();

    final controller = CoupleWorkspaceController(
      repository: authRepo,
      financeRepository: finRepo,
      goalsRepository: goalsRepo,
      planningRepository: planRepo,
      initialShowDemoData: false,
    );

    // Prepara casal autenticado (Ana e Bruno)
    final ana = await controller.signUp(
      displayName: 'Ana Planejamento',
      email: 'ana@planejamento.app',
      password: 'Password#123',
      partnerTheme: 'blue',
    );
    await controller.createCoupleSpace(spaceName: 'Espaço Ana & Bruno');
    final invite = await controller.generateInviteCode(
      targetEmail: 'bruno@planejamento.app',
    );
    await controller.signOut();

    final bruno = await controller.signUp(
      displayName: 'Bruno Planejamento',
      email: 'bruno@planejamento.app',
      password: 'Password#123',
      partnerTheme: 'pink',
    );
    await controller.joinCoupleWithInvite(invite.code);
    await Future<void>.delayed(Duration.zero);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // -------------------------------------------------------------------------
    // ITENS 1, 2, 3, 4 e 14: Eventos (criacao, edicao, exclusao, recorrencia e privacidade)
    // -------------------------------------------------------------------------
    // Bruno cria evento compartilhado recorrente semanal
    final recurringEvent = await controller.createDetailedPlanningEvent(
      title: 'Noite de Cinema do Casal',
      description: 'Sessão semanal em casa',
      eventDate: today,
      startTimeMinutes: 20 * 60,
      endTimeMinutes: 22 * 60,
      location: 'Sala de Estar',
      category: 'Encontro',
      recurrence: EventRecurrenceType.weekly,
      visibility: VisibilityScope.shared,
    );

    // Bruno cria evento privado (Ana nao podera ler)
    final privateEvent = await controller.createDetailedPlanningEvent(
      title: 'Consulta Surpresa Aliança',
      description: 'Segredo do Bruno',
      eventDate: today.add(const Duration(days: 1)),
      startTimeMinutes: 14 * 60,
      endTimeMinutes: 15 * 60,
      category: 'Outros',
      visibility: VisibilityScope.privateScope,
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.visibleDetailedPlanningEvents.length, 2);

    // Verifica expansao de ocorrencias recorrentes semanais em um intervalo de 15 dias (3 ocorrencias: dia 0, +7, +14)
    final occurrencesBefore = recurringEvent.expandOccurrencesInRange(
      today,
      today.add(const Duration(days: 15)),
    );
    expect(occurrencesBefore.length, 3);

    // Item 2 e 4: Modificacao de APENAS UMA ocorrencia da serie recorrente
    final secondOccurrenceDate = today.add(const Duration(days: 7));
    final secondOccurrenceKey =
        DetailedPlanningEventModel.formatDayKey(secondOccurrenceDate);
    await controller.updateDetailedPlanningEvent(
      updatedEvent: recurringEvent.copyWith(
        title: 'Noite de Cinema Especial (Fora)',
        eventDate: secondOccurrenceDate,
      ),
      editScope: RecurringEditScope.singleOccurrence,
      occurrenceDateKey: secondOccurrenceKey,
    );
    await Future<void>.delayed(Duration.zero);

    // A serie original agora exclui secondOccurrenceKey e existe 1 evento avulso criado para aquela data
    final masterAfterSingleEdit = controller.visibleDetailedPlanningEvents
        .firstWhere((e) => e.id == recurringEvent.id);
    expect(
      masterAfterSingleEdit.excludedDateKeys.contains(secondOccurrenceKey),
      isTrue,
    );
    expect(
      controller.visibleDetailedPlanningEvents
          .any((e) => e.title == 'Noite de Cinema Especial (Fora)'),
      isTrue,
    );

    // Item 3 e 4: Exclusao de APENAS UMA ocorrencia vs serie inteira
    final firstOccurrenceKey = DetailedPlanningEventModel.formatDayKey(today);
    await controller.deleteDetailedPlanningEvent(
      event: masterAfterSingleEdit,
      deleteScope: RecurringEditScope.singleOccurrence,
      occurrenceDateKey: firstOccurrenceKey,
    );
    await Future<void>.delayed(Duration.zero);
    final masterAfterSingleDelete = controller.visibleDetailedPlanningEvents
        .firstWhere((e) => e.id == recurringEvent.id);
    expect(
      masterAfterSingleDelete.excludedDateKeys.contains(firstOccurrenceKey),
      isTrue,
    );

    // -------------------------------------------------------------------------
    // ITENS 5, 6 e 7: Tarefas (criacao, atribuicao ao parceiro, atrasada e conclusao)
    // -------------------------------------------------------------------------
    final overdueTask = await controller.createDetailedTask(
      title: 'Pagar boleto condomínio',
      description: 'Venceu ontem',
      assignedToUid: ana.uid,
      dueDate: today.subtract(const Duration(days: 2)),
      priority: TaskPriority.urgent,
      category: 'Contas & Documentos',
      visibility: VisibilityScope.shared,
    );
    await Future<void>.delayed(Duration.zero);

    // Item 7: Tarefa atrasada detectada corretamente
    expect(overdueTask.isOverdue(now), isTrue);
    expect(controller.overdueTasks.any((t) => t.id == overdueTask.id), isTrue);

    // Item 6: Conclusao da tarefa atualiza status, completedAt e historico (changeLog)
    final completedTask = await controller.updateTaskStatus(
      task: overdueTask,
      newStatus: TaskWorkflowStatus.completed,
    );
    expect(completedTask.isCompleted, isTrue);
    expect(completedTask.completedAt, isNotNull);
    expect(completedTask.isOverdue(now), isFalse);
    expect(completedTask.changeLog.length, greaterThanOrEqualTo(2));

    // -------------------------------------------------------------------------
    // ITEM 13 e 14: Sincronizacao com o 2o integrante (Ana) e protecao de item privado
    // -------------------------------------------------------------------------
    await controller.signOut();
    await controller.signIn(
      email: 'ana@planejamento.app',
      password: 'Password#123',
    );
    await Future<void>.delayed(Duration.zero);

    // Ana NAO enxerga o evento privado do Bruno, mas enxerga os eventos compartilhados e a tarefa concluida
    expect(
      controller.visibleDetailedPlanningEvents
          .any((e) => e.id == privateEvent.id),
      isFalse,
    );
    expect(
      controller.visibleDetailedPlanningEvents
          .any((e) => e.id == recurringEvent.id),
      isTrue,
    );
    expect(
      controller.visibleDetailedTasks
          .firstWhere((t) => t.id == overdueTask.id)
          .isCompleted,
      isTrue,
    );

    // -------------------------------------------------------------------------
    // ITENS 8, 9, 10, 11 e 12: Escalas de Trabalho (Manual, Turno Meia-Noite, OCR + Revisao Manual) e Disponibilidade
    // -------------------------------------------------------------------------
    // Antes de cadastrar escalas dos dois, o sistema NAO inventa disponibilidade (Seção 10)
    expect(controller.availabilityReport.hasSufficientData, isFalse);
    expect(controller.availabilityReport.missingScheduleMessage, isNotNull);

    // Item 8: Cadastro manual de escala da Ana (incluindo turno noturno que atravessa a meia-noite no dia 1 e folga no dia 3)
    final day1 = today.add(const Duration(days: 1));
    final day2 = today.add(const Duration(days: 2));
    final day3 = today.add(const Duration(days: 3));

    // Dia 1: Ana trabalha das 22:00 às 06:00 do Dia 2 (atravessa a meia-noite!)
    final overnightShift = await controller.upsertManualWorkShift(
      memberUid: ana.uid,
      date: day1,
      startTimeMinutes: 22 * 60,
      endTimeMinutes: 6 * 60,
      shiftType: WorkShiftType.onCall,
      notes: 'Plantão noturno 22h-06h',
    );
    expect(overnightShift.crossesMidnight, isTrue);
    // Verifica que ocupa das 00:00 às 06:00 do Dia 2!
    final busyOnDay2 = overnightShift.busyIntervalsForDate(day2);
    expect(busyOnDay2.length, 1);
    expect(busyOnDay2.first.startMinute, 0);
    expect(busyOnDay2.first.endMinute, 6 * 60);
    expect(busyOnDay2.first.fromPreviousDayOvernight, isTrue);

    // Dia 2: Ana de folga apos as 06:00 (cadastra dia 2 como folga do turno principal, mas a madrugada 00-06 está ocupada pelo plantão da véspera)
    // Dia 3: Ana de folga completa
    await controller.upsertManualWorkShift(
      memberUid: ana.uid,
      date: day3,
      startTimeMinutes: 0,
      endTimeMinutes: 0,
      shiftType: WorkShiftType.dayOff,
      notes: 'Folga Ana',
    );

    // Item 9 e 10: Importacao OCR da escala do Bruno + Revisao Manual obrigatoria
    final d1Str =
        '${day1.day.toString().padLeft(2, '0')}/${day1.month.toString().padLeft(2, '0')}/${day1.year}';
    final d3Str =
        '${day3.day.toString().padLeft(2, '0')}/${day3.month.toString().padLeft(2, '0')}/${day3.year}';

    final ocrRawText = '''
$d1Str 08:00 às 17:00 Trabalho
Linha Ilegivel Sem Data 09:00
$d3Str Folga DSR
''';

    final ocrResult = controller.parseScheduleTextWithOcr(ocrRawText);
    expect(ocrResult.draftRows.length, 3);
    // A 2ª linha é incompleta (sem data e sem horário de saída) -> needsManualCorrection == true
    expect(ocrResult.draftRows[1].needsManualCorrection, isTrue);
    expect(ocrResult.draftRows[1].isReadyToSave, isFalse);

    // Tentativa de salvar sem corrigir nem desmarcar a linha incompleta DEVE falhar (Item 10 / Seção 10)
    await expectLater(
      () => controller.confirmAndSaveOcrDraftShifts(
        memberUid: bruno.uid,
        draftRows: ocrResult.draftRows,
      ),
      throwsA(isA<StateError>()),
    );

    // Usuario revisa manualmente: desmarca a linha ilegível e confirma as linhas válidas (Dia 1 Trabalho e Dia 3 Folga)
    final reviewedRows = [
      ocrResult.draftRows[0],
      ocrResult.draftRows[1].copyWith(isIncluded: false),
      ocrResult.draftRows[2],
    ];
    final savedOcrShifts = await controller.confirmAndSaveOcrDraftShifts(
      memberUid: bruno.uid,
      draftRows: reviewedRows,
    );
    expect(savedOcrShifts.length, 2);
    await Future<void>.delayed(Duration.zero);

    // Item 11 e 12: Identificacao automatica de folgas em comum e proximo horario disponivel para encontro
    final report = controller.availabilityReport;
    expect(report.hasSufficientData, isTrue);
    expect(report.nextCommonDayOff, DateTime(day3.year, day3.month, day3.day));
    expect(report.totalSharedDaysOffInMonth, greaterThanOrEqualTo(1));
    expect(report.nextAvailableDateSlot, isNotNull);

    // Confirma que no Dia 1 Bruno trabalha das 08:00 às 17:00 e Ana trabalha das 22:00 às 24:00,
    // logo a janela livre conjunta no Dia 1 é entre 17:00 e 22:00 (nunca marcando disponível durante horário de trabalho!)
    final slotDay1 = controller.scheduleComparisonService.compareDay(
      targetDate: day1,
      partnerAUid: ana.uid,
      partnerBUid: bruno.uid,
      allShifts: controller.visibleWorkShifts,
      expandedEvents: const [],
    );
    expect(slotDay1.comparisonType, DayWorkComparisonType.bothWorking);
    expect(
      slotDay1.commonFreeWindows.any(
        (w) => w.startMinute == 17 * 60 && w.endMinute == 22 * 60,
      ),
      isTrue,
    );

    // Exclusão completa da série recorrente
    await controller.deleteDetailedPlanningEvent(
      event: masterAfterSingleDelete,
      deleteScope: RecurringEditScope.entireSeries,
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      controller.visibleDetailedPlanningEvents
          .any((e) => e.id == recurringEvent.id),
      isFalse,
    );

    controller.dispose();
  });

  testWidgets(
      '8. Renderiza Tela Inicial (Cards de Status + Contagem Regressiva do Encontro) e Novo Calendario de Folgas + Abas Planejamento',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OurSpaceApp());
    await tester.pumpAndSettle();

    // No Dashboard (aba 0), verifica os dois cards de status ao vivo (Azul & Rosa) e contagem regressiva do encontro
    expect(find.text('É amanhã!'), findsOneWidget);
    expect(find.text('Perfil Azul'), findsWidgets);
    expect(find.text('Perfil Rosa'), findsWidgets);

    final dashScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('PRÓXIMO ENCONTRO & CONTAGEM REGRESSIVA'),
      120.0,
      scrollable: dashScroll,
    );
    expect(
      find.text('PRÓXIMO ENCONTRO & CONTAGEM REGRESSIVA'),
      findsOneWidget,
    );

    // Navega para a aba Planejamento (indice 3)
    final navBar = find.byType(NavigationBar);
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Planejamento')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Planejamento & Rotina'), findsOneWidget);
    expect(find.text('Calendário'), findsOneWidget);
    expect(find.text('Escalas & Folgas'), findsOneWidget);
    expect(find.text('Tarefas & Listas'), findsOneWidget);
    expect(find.text('Viagens & Alertas'), findsOneWidget);

    // Alterna para a sub-aba "Escalas & Folgas" -> Novo Calendario Mensal de Folgas (sem botao OCR na tela principal)
    await tester.tap(find.text('Escalas & Folgas'));
    await tester.pumpAndSettle();
    expect(find.text('Calendário Mensal de Folgas'), findsOneWidget);
    expect(find.text('Adicionar por texto'), findsOneWidget);
    expect(find.text('Importar Foto (OCR)'), findsNothing);
    expect(find.text('Painel de Disponibilidade do Casal'), findsOneWidget);

    // Alterna para a sub-aba "Tarefas & Listas"
    await tester.tap(find.text('Tarefas & Listas'));
    await tester.pumpAndSettle();
    expect(find.text('Listas Compartilhadas do Casal'), findsOneWidget);
    expect(find.text('Compras & Casa'), findsOneWidget);

    // Alterna para a sub-aba "Viagens & Alertas"
    await tester.ensureVisible(find.text('Viagens & Alertas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Viagens & Alertas'));
    await tester.pumpAndSettle();
    expect(find.text('Viagens & Passeios do Casal'), findsOneWidget);
    final planScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('[DEMO] Escapada Romântica de Fim de Semana'),
      120.0,
      scrollable: planScroll,
    );
    expect(
      find.text('[DEMO] Escapada Romântica de Fim de Semana'),
      findsOneWidget,
    );
  });

  test(
      '9. Secao 8 (Itens 1 a 15): Calendario de Folgas, Cadastro por Texto (ambiguidade), Status Ao Vivo por Horario, Contagem Regressiva de Encontro, Avaliacao Independente Pós-Encontro, Notificacoes, Privacidade, Compatibilidade Legada e Servico OUR AI',
      () async {
    final authRepo = InMemoryCoupleAuthRepository();
    final finRepo = InMemoryFinanceRepository();
    final goalsRepo = InMemoryGoalsRepository();
    final planRepo = InMemoryPlanningRepository();

    final controller = CoupleWorkspaceController(
      repository: authRepo,
      financeRepository: finRepo,
      goalsRepository: goalsRepo,
      planningRepository: planRepo,
      initialShowDemoData: false,
    );

    final fixedToday = DateTime(2026, 11, 10, 7, 30); // 10/11/2026 07:30
    controller.setClockOverrideForTesting(fixedToday);

    // Cadastro dos 2 integrantes e vinculacao do casal
    final bruno = await controller.signUp(
      displayName: 'Bruno',
      email: 'bruno.evo@ourspace.app',
      password: 'Password#123',
      partnerTheme: 'blue',
    );
    await controller.createCoupleSpace(spaceName: 'Nosso Espaço Real');
    final invite = await controller.generateInviteCode();

    await controller.signOut();
    final ana = await controller.signUp(
      displayName: 'Ana',
      email: 'ana.evo@ourspace.app',
      password: 'Password#123',
      partnerTheme: 'pink',
    );
    await controller.joinCoupleWithInvite(invite.code);
    await Future<void>.delayed(Duration.zero);

    // Item 6: Sem nenhuma escala ou folga cadastrada, o status DEVE ser "Sem escala cadastrada"
    expect(
      controller.bluePartnerStatus.state,
      PartnerAvailabilityState.noScheduleData,
    );
    expect(
      controller.pinkPartnerStatus.state,
      PartnerAvailabilityState.noScheduleData,
    );

    // Item 14: Registro legado com horário (Bruno trabalha 08:00-17:00 no dia 10/11 e vira a noite no dia 12 -> 13/11)
    await controller.upsertManualWorkShift(
      memberUid: bruno.uid,
      date: DateTime(2026, 11, 10),
      startTimeMinutes: 8 * 60,
      endTimeMinutes: 17 * 60,
      shiftType: WorkShiftType.work,
      notes: 'Turno legado diurno',
    );
    await Future<void>.delayed(Duration.zero);

    // Item 2 e 3: Seleção de múltiplas folgas e remoção de data selecionada no Calendário Mensal de Folgas
    final november = DateTime(2026, 11, 1);
    await controller.saveMemberDayOffsForMonth(
      memberUid: ana.uid,
      month: november,
      selectedDateKeys: {'2026-11-12', '2026-11-15', '2026-11-18'},
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.monthlyDayOffCountForMember(ana.uid, november), 3);

    // Remove 18/11 mantendo 12/11 e 15/11
    await controller.saveMemberDayOffsForMonth(
      memberUid: ana.uid,
      month: november,
      selectedDateKeys: {'2026-11-12', '2026-11-15'},
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.monthlyDayOffCountForMember(ana.uid, november), 2);
    expect(controller.visibleDayOffHistory.length, greaterThanOrEqualTo(2));

    // Também salva folgas de Bruno em 15/11 e 22/11 PRESERVANDO o turno legado de Bruno em 10/11!
    await controller.saveMemberDayOffsForMonth(
      memberUid: bruno.uid,
      month: november,
      selectedDateKeys: {'2026-11-15', '2026-11-22'},
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      controller.visibleWorkShifts.any(
        (s) =>
            s.memberUid == bruno.uid &&
            s.dateKey == '2026-11-10' &&
            s.isLegacyTimedShift,
      ),
      isTrue,
    );
    expect(
      controller.availabilityReport.totalSharedDaysOffInMonth,
      greaterThanOrEqualTo(1),
    );

    // Item 4: Cadastro de folgas por texto + bloqueio de ambiguidade antes de confirmar
    final ambiguousRes = controller.interpretDayOffText(
      text: 'Estou de folga nos dias 20 e 21.',
      memberUid: ana.uid,
    );
    expect(ambiguousRes.isMonthAmbiguous, isTrue);
    await expectLater(
      () => controller.applyInterpretedScheduleResult(result: ambiguousRes),
      throwsA(isA<StateError>()),
    );

    final clearTextRes = controller.interpretDayOffText(
      text: 'Estou de folga nos dias 22 e 25 de novembro.',
      memberUid: ana.uid,
    );
    expect(clearTextRes.needsClarification, isFalse);
    expect(clearTextRes.extractedDayOffDates.length, 2);
    await controller.applyInterpretedScheduleResult(result: clearTextRes);
    await Future<void>.delayed(Duration.zero);
    expect(controller.monthlyDayOffCountForMember(ana.uid, november), 4);

    // Item 8: Contagem regressiva APENAS para categoria "Encontro" compartilhado (não confunde com Consulta)
    await controller.createDetailedPlanningEvent(
      title: 'Consulta Dentista',
      eventDate: DateTime(2026, 11, 10),
      startTimeMinutes: 14 * 60,
      endTimeMinutes: 15 * 60,
      category: 'Consulta',
      visibility: VisibilityScope.shared,
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.nextSharedEncounter, isNull); // Consulta NAO é Encontro!

    // Cadastra Encontro para AMANHÃ (11/11 das 20:00 às 22:00) e também um privado do dia 10
    await controller.createDetailedPlanningEvent(
      title: 'Jantar Romântico à Luz de Velas',
      eventDate: DateTime(2026, 11, 11),
      startTimeMinutes: 20 * 60,
      endTimeMinutes: 22 * 60,
      location: 'Bistrô das Flores',
      category: 'Encontro',
      participantUids: [bruno.uid, ana.uid],
      visibility: VisibilityScope.shared,
    );
    await Future<void>.delayed(Duration.zero);

    expect(controller.nextSharedEncounter, isNotNull);
    expect(controller.nextSharedEncounter!.daysRemaining, 1);
    expect(controller.nextSharedEncounter!.countdownHeadline, 'É amanhã!');

    // Cadastra outro Encontro para daqui a 3 dias após amanhã (primeiro permanece amanhã) e testa "Hoje é dia de encontro!" e "Em encontro"
    // Item 7 & 9: Atualização dinâmica de status conforme horário
    // 10/11 às 07:30 -> Bruno ainda fora do turno -> Livre; Ana sem turno -> Livre
    expect(controller.bluePartnerStatus.state, PartnerAvailabilityState.free);
    expect(controller.pinkPartnerStatus.state, PartnerAvailabilityState.free);

    // 10/11 às 10:15 -> Bruno está trabalhando (08:00-17:00) -> Trabalhando!
    controller.setClockOverrideForTesting(DateTime(2026, 11, 10, 10, 15));
    expect(controller.bluePartnerStatus.state, PartnerAvailabilityState.working);
    expect(controller.pinkPartnerStatus.state, PartnerAvailabilityState.free);

    // 11/11 às 18:00 -> Mesmo dia do Encontro (20:00) -> "Hoje é dia de encontro!" e "Começa em 2 horas."
    controller.setClockOverrideForTesting(DateTime(2026, 11, 11, 18, 0));
    expect(
      controller.nextSharedEncounter!.countdownHeadline,
      'Hoje é dia de encontro!',
    );
    expect(
      controller.nextSharedEncounter!.countdownSubtitle,
      contains('Começa em 2 horas.'),
    );

    // 11/11 às 20:30 -> Durante o Encontro -> AMBOS "Em encontro"!
    controller.setClockOverrideForTesting(DateTime(2026, 11, 11, 20, 30));
    expect(controller.bluePartnerStatus.state, PartnerAvailabilityState.inDate);
    expect(controller.pinkPartnerStatus.state, PartnerAvailabilityState.inDate);
    expect(
      controller.nextSharedEncounter!.countdownHeadline,
      'Encontro em andamento.',
    );

    // Item 10: Após o término do Encontro (11/11 às 22:15), sai da lista de próximos e gera "Como foi nosso encontro?"
    controller.setClockOverrideForTesting(DateTime(2026, 11, 11, 22, 15));
    await controller.reconcileEndedEncounters();
    await Future<void>.delayed(Duration.zero);

    expect(controller.nextSharedEncounter, isNull);
    expect(controller.pendingEncounterEvaluations.length, 1);

    // Item 11, 12 e 13: Avaliações independentes + sigilo antes de ambos responderem + notificação + lembrete
    final evalReq = controller.pendingEncounterEvaluations.first.request;
    final afterAnaSubmit = await controller.submitMyEncounterEvaluation(
      request: evalReq,
      rating: 5,
      whatLikedMost: 'O ambiente floral e a sobremesa',
      likedTags: ['Clima romântico', 'Comida / Lugar'],
      howFelt: 'Muito acolhida',
      feelingTags: ['Apaixonado(a)', 'Acolhido(a)'],
      whatCouldBeBetter: 'Mais tempo juntos',
      improvementTags: ['Mais tempo juntos'],
      messageToPartner: 'Te amo muito!',
    );
    await Future<void>.delayed(Duration.zero);
    expect(afterAnaSubmit.isWaitingPartner, isTrue);
    expect(afterAnaSubmit.partnerEvaluation, isNull);

    // Configura e dispara lembrete manual para Bruno
    await controller.updateEncounterReminder(
      request: afterAnaSubmit.request,
      enabled: true,
      intervalHours: 6,
      sendReminderNow: true,
    );
    expect(
      planRepo.dispatchedNotifications
          .any((n) => n['kind'] == 'encounter_eval_reminder'),
      isTrue,
    );

    // Item 5 e 13: Login como Bruno (Parceiro B) -> sincroniza tudo em tempo real, mas NÃO lê a resposta privada de Ana antes de responder!
    await controller.signOut();
    await controller.signIn(
      email: 'bruno.evo@ourspace.app',
      password: 'Password#123',
    );
    await Future<void>.delayed(Duration.zero);

    expect(controller.monthlyDayOffCountForMember(ana.uid, november), 4);
    final brunoPending = controller.pendingEncounterEvaluations.first;
    expect(brunoPending.isWaitingMyResponse, isTrue);
    expect(brunoPending.partnerEvaluation, isNull); // Sigilo preservado!

    // Bruno envia sua avaliação (nota 4) -> Agora ambos veem a média 4.5 e destaques em comum!
    final completedEval = await controller.submitMyEncounterEvaluation(
      request: brunoPending.request,
      rating: 4,
      whatLikedMost: 'Nossa conversa e o jantar',
      likedTags: ['Conversa leve', 'Clima romântico'],
      howFelt: 'Super leve',
      feelingTags: ['Feliz e leve'],
      whatCouldBeBetter: 'Tudo ótimo!',
      improvementTags: ['Tudo ótimo!'],
      messageToPartner: 'Noite perfeita com você!',
    );
    await Future<void>.delayed(Duration.zero);

    expect(completedEval.isCompletedByBoth, isTrue);
    expect(completedEval.averageRating, 4.5);
    expect(completedEval.sharedHighlights, contains('Clima romântico'));

    // Item 15: Serviço reutilizável para OUR AI (texto misto + fotografia OCR)
    final aiTextResult = controller.interpretDayOffText(
      text:
          'Minha escala de novembro é: trabalho nos dias 1, 2, 3, 5, 6, 8 e 9. Folgo nos dias 4, 7 e 10.',
      memberUid: bruno.uid,
    );
    expect(aiTextResult.extractedWorkDates.length, 7);
    expect(aiTextResult.extractedDayOffDates.length, 3);

    final ocrSample = controller.parseScheduleTextWithOcr(
      '19/11/2026 08:00 às 17:00 Trabalho\n28/11/2026 Folga DSR',
    );
    final aiImageResult = controller.scheduleInterpretationService
        .convertOcrExtractionToStructuredResult(
      ocrResult: ocrSample,
      memberUid: bruno.uid,
      memberName: bruno.displayName,
    );
    expect(aiImageResult.extractedWorkDates.length, 1);
    expect(aiImageResult.extractedDayOffDates.length, 1);

    controller.dispose();
  });

  testWidgets(
      '10. Widget: Correcao do botao Salvar Escala (validacao e erro visivel), Calendario de Folgas com selecao multipla e Modal Adicionar por Texto',
      (WidgetTester tester) async {
    final controller = CoupleWorkspaceController(
      repository: InMemoryCoupleAuthRepository(),
      financeRepository: InMemoryFinanceRepository(),
      goalsRepository: InMemoryGoalsRepository(),
      planningRepository: InMemoryPlanningRepository(),
      initialShowDemoData: true,
    );

    await tester.pumpWidget(OurSpaceApp(controller: controller));
    await tester.pumpAndSettle();

    // Testa diretamente PlanningModalsAndSheets.showManualWorkShiftSheet com pausa inválida para garantir que exibe erro em vez de ignorar
    final ctx = tester.element(find.byType(Scaffold).first);
    PlanningModalsAndSheets.showManualWorkShiftSheet(
      ctx,
      controller: controller,
      initialDate: DateTime(2026, 11, 20),
    );
    await tester.pumpAndSettle();

    // Limpa campo Pausa e insere valor inválido "-1" -> clica Salvar Escala
    final pauseField = find.widgetWithText(TextField, 'Pausa (min)');
    await tester.enterText(pauseField, '-1');
    await tester.ensureVisible(find.text('Salvar Escala'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar Escala'));
    await tester.pumpAndSettle();
    expect(
      find.text('Informe uma pausa válida em minutos (0 a 480).'),
      findsOneWidget,
    );

    // Corrige para "60" e salva -> fecha o modal e exibe confirmacao
    await tester.enterText(pauseField, '60');
    await tester.ensureVisible(find.text('Salvar Escala'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar Escala'));
    await tester.pumpAndSettle();
    expect(find.text('Escala salva e sincronizada com sucesso!'), findsOneWidget);

    // Garante que o SnackBar anterior seja dispensado antes de interagir com o restante da tela
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Navega para Planejamento -> Escalas & Folgas
    final navBar = find.byType(NavigationBar);
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Planejamento')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escalas & Folgas'));
    await tester.pumpAndSettle();

    final planningScrollable = find
        .descendant(
          of: find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == 'PlanningOverviewScreen',
          ),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first;

    // Exercita o modal "Adicionar por texto" a partir do botão principal da aba
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('open_dayoff_text_import_button')),
      120.0,
      scrollable: planningScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('open_dayoff_text_import_button')),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('dayoff_text_input')),
      'Estou de folga nos dias 12, 15 e 18 de novembro de 2026.',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('interpret_dayoff_text_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('interpret_dayoff_text_button')),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('confirm_dayoff_text_save_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('confirm_dayoff_text_save_button')),
    );
    await tester.pumpAndSettle();

    expect(
      controller.dayOffDateKeysForMemberInMonth(
        controller.activeViewer.uid,
        DateTime(2026, 11),
      ),
      containsAll(['2026-11-12', '2026-11-15', '2026-11-18']),
    );

    // Dispensa toast de confirmação antes de rolar o calendário até o rodapé
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Seleciona duas datas no calendario mensal e salva em lote
    final targetMonth = controller.selectedPlanningMonth;
    final dayAKey = WorkShiftModel.formatDateKey(
      DateTime(targetMonth.year, targetMonth.month, 26),
    );
    final dayBKey = WorkShiftModel.formatDateKey(
      DateTime(targetMonth.year, targetMonth.month, 27),
    );

    await tester.scrollUntilVisible(
      find.byKey(ValueKey('dayoff_cell_$dayAKey')),
      180.0,
      scrollable: planningScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('dayoff_cell_$dayAKey')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(ValueKey('dayoff_cell_$dayBKey')),
      180.0,
      scrollable: planningScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('dayoff_cell_$dayBKey')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('save_month_dayoffs_button')),
      180.0,
      scrollable: planningScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save_month_dayoffs_button')));
    await tester.pumpAndSettle();

    expect(
      controller.dayOffDateKeysForMemberInMonth(
        controller.activeViewer.uid,
        targetMonth,
      ),
      containsAll([dayAKey, dayBKey]),
    );

    controller.dispose();
  });

  testWidgets(
      '11. Parte 1: Balao Nosso Espaco visivel exclusivamente na Home e sem espacos vazios nas demais abas',
      (WidgetTester tester) async {
    final authRepo = InMemoryCoupleAuthRepository();
    final finRepo = InMemoryFinanceRepository();
    final goalsRepo = InMemoryGoalsRepository();
    final planRepo = InMemoryPlanningRepository();

    final controller = CoupleWorkspaceController(
      repository: authRepo,
      financeRepository: finRepo,
      goalsRepository: goalsRepo,
      planningRepository: planRepo,
      initialShowDemoData: false,
    );

    await controller.signUp(
      displayName: 'Bruno',
      email: 'bruno@ourspace.app',
      password: 'Password#123',
      partnerTheme: 'blue',
    );
    await controller.createCoupleSpace(spaceName: 'Nosso Espaço');
    final inv = await controller.generateInviteCode();

    final partnerCtrl = CoupleWorkspaceController(
      repository: authRepo,
      financeRepository: finRepo,
      goalsRepository: goalsRepo,
      planningRepository: planRepo,
      initialShowDemoData: false,
    );
    await partnerCtrl.signUp(
      displayName: 'Ana',
      email: 'ana@ourspace.app',
      password: 'Password#456',
      partnerTheme: 'pink',
    );
    await partnerCtrl.joinCoupleWithInvite(inv.code);
    partnerCtrl.dispose();

    await controller.signIn(
      email: 'bruno@ourspace.app',
      password: 'Password#123',
    );

    await tester.pumpWidget(OurSpaceApp(controller: controller));
    await tester.pumpAndSettle();

    // 1. Início (Home): casal completo (2/2) NÃO exibe balão técnico de sincronia Firebase
    expect(find.byType(DemoModeBanner), findsNothing);
    expect(
      find.textContaining('SINCRONIZAÇÃO EM TEMPO REAL'),
      findsNothing,
    );
    expect(
      find.text('Espaço "Nosso Espaço" sincronizado (2/2 integrantes).'),
      findsNothing,
    );

    final navBar = find.byType(NavigationBar);

    // 2. Finanças: sem DemoModeBanner e sem espaço vazio no topo
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Finanças')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DemoModeBanner), findsNothing);
    expect(find.byType(CoupleProfilesBar), findsOneWidget);
    final financeProfilesTop = tester.getTopLeft(find.byType(CoupleProfilesBar)).dy;
    final financeSubtitleBottom = tester
        .getBottomLeft(
          find.text('Controle individual e compartilhado com transparência'),
        )
        .dy;
    expect(financeProfilesTop - financeSubtitleBottom, lessThan(24));

    // 3. Metas: sem DemoModeBanner e sem espaço vazio no topo
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Metas')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DemoModeBanner), findsNothing);
    expect(find.byType(CoupleProfilesBar), findsOneWidget);
    final goalsProfilesTop = tester.getTopLeft(find.byType(CoupleProfilesBar)).dy;
    final goalsSubtitleBottom = tester
        .getBottomLeft(
          find.text('Planejamento de sonhos, aportes e conquistas reais'),
        )
        .dy;
    expect(goalsProfilesTop - goalsSubtitleBottom, lessThan(24));

    // 4. Planejamento: sem DemoModeBanner e sem espaço vazio no topo
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Planejamento')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DemoModeBanner), findsNothing);
    final calChipTop = tester.getTopLeft(find.text('Calendário')).dy;
    final planSubtitleBottom = tester
        .getBottomLeft(
          find.text(
            'Calendário compartilhado, escalas, folgas conjuntas, tarefas e viagens',
          ),
        )
        .dy;
    expect(calChipTop - planSubtitleBottom, lessThan(32));

    // 5. OUR AI: sem DemoModeBanner e sem espaço vazio no topo
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('OUR AI')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DemoModeBanner), findsNothing);
    final pillTop =
        tester.getTopLeft(find.text('Resumo financeiro do casal')).dy;
    final aiSubtitleBottom = tester
        .getBottomLeft(find.textContaining('Análise Consciente de Privacidade'))
        .dy;
    expect(pillTop - aiSubtitleBottom, lessThan(32));

    // 6. Retorno para Início: permanece limpo sem balão técnico quando casal está completo
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Início')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DemoModeBanner), findsNothing);

    controller.dispose();
  });

  testWidgets(
      '12. Parte 2: Cartao Como foi nosso encontro em destaque na Home, persistencia pos-resposta, nao substituicao por evento futuro, sigilo, bloqueio cruzado e historico',
      (WidgetTester tester) async {
    final authRepo = InMemoryCoupleAuthRepository();
    final finRepo = InMemoryFinanceRepository();
    final goalsRepo = InMemoryGoalsRepository();
    final planRepo = InMemoryPlanningRepository();

    final controller = CoupleWorkspaceController(
      repository: authRepo,
      financeRepository: finRepo,
      goalsRepository: goalsRepo,
      planningRepository: planRepo,
      initialShowDemoData: false,
    );

    final bruno = await controller.signUp(
      displayName: 'Bruno',
      email: 'bruno.p2@ourspace.app',
      password: 'Password#123',
      partnerTheme: 'blue',
    );
    await controller.createCoupleSpace(spaceName: 'Nosso Espaço');
    final inv = await controller.generateInviteCode();
    await controller.signOut();

    final ana = await controller.signUp(
      displayName: 'Ana',
      email: 'ana.p2@ourspace.app',
      password: 'Password#456',
      partnerTheme: 'pink',
    );
    await controller.joinCoupleWithInvite(inv.code);

    // Loga como Bruno inicialmente
    await controller.signOut();
    await controller.signIn(
      email: 'bruno.p2@ourspace.app',
      password: 'Password#123',
    );

    final nowInitial = DateTime(2026, 11, 10, 12, 0);
    controller.setClockOverrideForTesting(nowInitial);

    await tester.pumpWidget(OurSpaceApp(controller: controller));
    await tester.pumpAndSettle();

    // Sem encontros concluídos -> nunca mostra cartão vazio ou fictício
    expect(controller.latestEncounterEvaluation, isNull);
    expect(
      find.byKey(const ValueKey('home_encounter_evaluation_card')),
      findsNothing,
    );

    // Encontro 1 já encerrado em 10/11/2026 09:00..11:00
    await controller.createDetailedPlanningEvent(
      title: 'Jantar na Cantina',
      description: 'Restaurante italiano aconchegante',
      eventDate: DateTime(2026, 11, 10),
      startTimeMinutes: 9 * 60,
      endTimeMinutes: 11 * 60,
      location: 'Cantina Bella',
      category: 'Encontro',
      responsibleUid: bruno.uid,
      visibility: VisibilityScope.shared,
    );
    await controller.reconcileEndedEncounters();
    await tester.pumpAndSettle();

    // Cartão em destaque aparece na parte superior da Home, após os cards de status e acima do medalhão
    final evalCard = find.byKey(const ValueKey('home_encounter_evaluation_card'));
    final medallion = find.byKey(const ValueKey('home_encounter_medallion'));
    expect(evalCard, findsOneWidget);
    expect(
      tester.getTopLeft(evalCard).dy,
      greaterThan(
        tester.getBottomLeft(find.text('Sem escala cadastrada').first).dy - 10,
      ),
    );
    // Rola levemente para garantir ambos renderizados no viewport de 800x600 e confirmar ordem vertical
    final homeScroll = find.byType(Scrollable).first;
    await tester.drag(homeScroll, const Offset(0, -220));
    await tester.pumpAndSettle();
    expect(medallion, findsOneWidget);
    if (evalCard.evaluate().isNotEmpty) {
      expect(
        tester.getTopLeft(evalCard).dy,
        lessThan(tester.getTopLeft(medallion).dy),
      );
    }
    await tester.drag(homeScroll, const Offset(0, 220));
    await tester.pumpAndSettle();
    expect(find.text('Como foi nosso encontro?'), findsOneWidget);
    expect(
      find.textContaining('Jantar na Cantina • 10/11/2026'),
      findsOneWidget,
    );
    expect(find.text('Bruno • Falta responder'), findsOneWidget);
    expect(find.text('Ana • Falta responder'), findsOneWidget);

    // Apenas Bruno envia sua avaliação -> sigilo preservado para Ana
    final req1 = controller.latestEncounterEvaluation!.request;
    await controller.submitMyEncounterEvaluation(
      request: req1,
      rating: 5,
      whatLikedMost: 'Conversa e massa deliciosa',
      likedTags: const ['Clima romântico', 'Conversa leve'],
      howFelt: 'Muito conectado',
      feelingTags: const ['Conectado(a)'],
      whatCouldBeBetter: 'Nada',
      improvementTags: const ['Tudo ótimo!'],
    );
    await tester.pumpAndSettle();

    expect(find.text('Em sigilo'), findsOneWidget);
    expect(find.text('Bruno • Já avaliou'), findsOneWidget);
    expect(find.text('Ana • Falta responder'), findsOneWidget);
    final brunoEval = controller.latestEncounterEvaluation!.myEvaluation!;

    // Troca sessão para Ana -> enxerga pendência em tempo real sem ver nota/conteúdo privado do Bruno
    await controller.signOut();
    await controller.signIn(
      email: 'ana.p2@ourspace.app',
      password: 'Password#456',
    );
    await tester.pumpAndSettle();

    final anaViewPending = controller.latestEncounterEvaluation!;
    expect(anaViewPending.isWaitingMyResponse, isTrue);
    expect(anaViewPending.partnerEvaluation, isNull);
    expect(anaViewPending.request.hasSubmitted(bruno.uid), isTrue);
    expect(find.text('Falta sua avaliação'), findsOneWidget);

    // Ana não pode sobrescrever avaliação de Bruno (mesmo ID de documento, outro autor)
    await expectLater(
      () => planRepo.submitEncounterEvaluation(
        request: anaViewPending.request,
        response: brunoEval.copyWith(
          authorUid: ana.uid,
          authorName: ana.displayName,
          rating: 1,
        ),
        partnerUids: [bruno.uid, ana.uid],
      ),
      throwsA(isA<CoupleSpaceException>()),
    );

    // Ana envia sua avaliação -> ambos visualizam relatório conjunto, que PERMANECE na Home
    await controller.submitMyEncounterEvaluation(
      request: anaViewPending.request,
      rating: 4,
      whatLikedMost: 'Clima romântico',
      likedTags: const ['Clima romântico'],
      howFelt: 'Feliz e leve',
      feelingTags: const ['Feliz e leve'],
      whatCouldBeBetter: 'Tudo ótimo!',
      improvementTags: const ['Tudo ótimo!'],
    );
    await tester.pumpAndSettle();

    expect(controller.latestEncounterEvaluation!.isCompletedByBoth, isTrue);
    expect(find.text('4.5 ★ • Concluída'), findsOneWidget);
    expect(find.text('♥ Clima romântico'), findsOneWidget);
    expect(find.text('Ver relatório completo'), findsOneWidget);

    // Verifica que Bruno também visualiza o relatório conjunto persistido na Home
    await controller.signOut();
    await controller.signIn(
      email: 'bruno.p2@ourspace.app',
      password: 'Password#123',
    );
    await tester.pumpAndSettle();
    expect(controller.latestEncounterEvaluation!.isCompletedByBoth, isTrue);
    expect(find.text('4.5 ★ • Concluída'), findsOneWidget);

    // Cadastra Encontro FUTURO #2 (13/11) -> NÃO substitui relatório de #1 enquanto #2 não terminar
    await controller.createDetailedPlanningEvent(
      title: 'Praia do Rosa',
      description: 'Sol e mar juntos',
      eventDate: DateTime(2026, 11, 13),
      startTimeMinutes: 9 * 60,
      endTimeMinutes: 17 * 60,
      location: 'Litoral Sul',
      category: 'Encontro',
      responsibleUid: ana.uid,
      visibility: VisibilityScope.shared,
    );
    await controller.reconcileEndedEncounters();
    await tester.pumpAndSettle();

    expect(
      controller.latestEncounterEvaluation!.request.eventTitle,
      'Jantar na Cantina',
    );
    expect(
      find.textContaining('Jantar na Cantina • 10/11/2026'),
      findsOneWidget,
    );
    expect(find.text('4.5 ★ • Concluída'), findsOneWidget);

    // Encontro #2 efetivamente termina -> relatório da Home atualiza para #2, preservando #1 no histórico
    final afterEncounter2 = DateTime(2026, 11, 13, 18, 0);
    controller.setClockOverrideForTesting(afterEncounter2);
    await controller.reconcileEndedEncounters();
    await tester.pumpAndSettle();

    expect(
      controller.latestEncounterEvaluation!.request.eventTitle,
      'Praia do Rosa',
    );
    expect(find.textContaining('Praia do Rosa • 13/11/2026'), findsOneWidget);
    expect(controller.encounterEvaluations.length, 2);
    expect(
      controller.encounterEvaluations.any(
        (e) =>
            e.request.eventTitle == 'Jantar na Cantina' &&
            e.isCompletedByBoth &&
            e.averageRating == 4.5,
      ),
      isTrue,
    );

    // Verifica histórico preservado na aba Planejamento -> Calendário
    final navBar = find.byType(NavigationBar);
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Planejamento')),
    );
    await tester.pumpAndSettle();
    final planningScroll = find
        .descendant(
          of: find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == 'PlanningOverviewScreen',
          ),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('10/11/2026 • 4.5 ★ • Ambos avaliaram'),
      180.0,
      scrollable: planningScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('Como foi nosso encontro? • Histórico'), findsOneWidget);
    expect(find.text('Jantar na Cantina'), findsWidgets);
    expect(find.text('10/11/2026 • 4.5 ★ • Ambos avaliaram'), findsOneWidget);

    controller.dispose();
  });

  testWidgets(
      '13. Parte 6: Interpretacao inteligente de temas na bolinha do proximo encontro e alternancia preservada para Saldo',
      (WidgetTester tester) async {
    const themeService = EncounterThemeService();
    final now = DateTime(2026, 11, 10, 12, 0);

    DetailedPlanningEventModel makeEvent({
      required String id,
      required String title,
      String description = '',
      String location = '',
      String category = 'Encontro',
      DateTime? eventDate,
      int startMinutes = 19 * 60,
      int endMinutes = 22 * 60,
    }) {
      return DetailedPlanningEventModel(
        id: id,
        coupleId: 'c1',
        title: title,
        description: description,
        eventDate: eventDate ?? DateTime(2026, 11, 14),
        startTimeMinutes: startMinutes,
        endTimeMinutes: endMinutes,
        location: location,
        category: category,
        ownerUid: 'u1',
        responsibleUid: 'u1',
        responsibleName: 'Bruno',
        participantUids: const ['u1', 'u2'],
        scope: VisibilityScope.shared,
        createdAt: now,
        updatedAt: now,
        updatedByUid: 'u1',
      );
    }

    // 1. Praia + emojis obrigatórios
    final beachSpec = themeService.resolveForEncounter(
      makeEvent(id: 'e1', title: 'Dia de sol na praia', description: 'Pé na areia'),
      referenceNow: now,
    );
    expect(beachSpec.type, EncounterThemeType.beach);
    expect(beachSpec.emojis, containsAll(['🏖️', '🌊', '☀️', '🐚']));

    // 2. Jantar romântico + emojis obrigatórios
    final dinnerSpec = themeService.resolveForEncounter(
      makeEvent(
        id: 'e2',
        title: 'Noite especial com vinho',
        description: 'Jantar à luz de velas em restaurante italiano',
      ),
      referenceNow: now,
    );
    expect(dinnerSpec.type, EncounterThemeType.romanticDinner);
    expect(dinnerSpec.emojis, containsAll(['🍷', '🍝', '🕯️', '❤️', '🌹']));

    // 3. Em casa + linguagem natural (inclusive assistindo filme em casa!) + emojis
    final homeSpec = themeService.resolveForEncounter(
      makeEvent(
        id: 'e3',
        title: 'Ficar agarradinhos no sofá',
        description: 'Cobertor, travesseiro e descansar em casa',
      ),
      referenceNow: now,
    );
    expect(homeSpec.type, EncounterThemeType.atHome);
    expect(homeSpec.emojis, containsAll(['🏠', '💤', '🌙', '🧸', '☁️']));

    final homeFilmSpec = themeService.resolveForEncounter(
      makeEvent(id: 'e3b', title: 'Vamos assistir a um filme em casa'),
      referenceNow: now,
    );
    expect(homeFilmSpec.type, EncounterThemeType.atHome);

    // 4. Cinema em linguagem natural SEM a palavra "cinema"
    final cinemaNatural = themeService.resolveForEncounter(
      makeEvent(id: 'e4', title: 'Vamos assistir a um filme juntos'),
      referenceNow: now,
    );
    expect(cinemaNatural.type, EncounterThemeType.cinema);
    expect(cinemaNatural.emojis, containsAll(['🎬', '🍿']));

    // 5. Passeio, Viagem, Café, Parque, Compras
    expect(
      themeService
          .resolveForEncounter(
            makeEvent(id: 'e5', title: 'Dar uma volta no centro histórico'),
            referenceNow: now,
          )
          .type,
      EncounterThemeType.outing,
    );
    expect(
      themeService
          .resolveForEncounter(
            makeEvent(
              id: 'e6',
              title: 'Fazer as malas para a pousada na serra',
            ),
            referenceNow: now,
          )
          .type,
      EncounterThemeType.travel,
    );
    expect(
      themeService
          .resolveForEncounter(
            makeEvent(id: 'e7', title: 'Brunch com croissant e cappuccino'),
            referenceNow: now,
          )
          .type,
      EncounterThemeType.cafe,
    );
    expect(
      themeService
          .resolveForEncounter(
            makeEvent(id: 'e8', title: 'Piquenique no gramado do bosque'),
            referenceNow: now,
          )
          .type,
      EncounterThemeType.park,
    );
    expect(
      themeService
          .resolveForEncounter(
            makeEvent(id: 'e9', title: 'Escolher presentes nas lojas do shopping'),
            referenceNow: now,
          )
          .type,
      EncounterThemeType.shopping,
    );

    // 6. Padrão romântico quando não identificado
    expect(
      themeService
          .resolveForEncounter(
            makeEvent(id: 'e10', title: 'Nosso tempo especial'),
            referenceNow: now,
          )
          .type,
      EncounterThemeType.defaultRomantic,
    );

    // 7. Exclusão de evento encerrado
    expect(
      themeService
          .resolveForEncounter(
            makeEvent(
              id: 'e11',
              title: 'Praia ontem',
              eventDate: DateTime(2026, 11, 9),
            ),
            referenceNow: now,
          )
          .type,
      EncounterThemeType.defaultRomantic,
    );

    // 8. Exclusão de eventos que NÃO são da categoria "Encontro"
    expect(
      themeService
          .resolveForEncounter(
            makeEvent(
              id: 'e12',
              title: 'Viagem para a praia a trabalho',
              category: 'Trabalho',
            ),
            referenceNow: now,
          )
          .type,
      EncounterThemeType.defaultRomantic,
    );

    // 9. Teste de Widget: renderização temática na Home, atualização dinâmica e alternância para Saldo
    final controller = CoupleWorkspaceController(
      repository: InMemoryCoupleAuthRepository(),
      financeRepository: InMemoryFinanceRepository(),
      goalsRepository: InMemoryGoalsRepository(),
      planningRepository: InMemoryPlanningRepository(),
      initialShowDemoData: true,
    );
    controller.setClockOverrideForTesting(now);

    // Limpa eventuais encontros futuros anteriores para isolar o teste
    for (final ev in controller.visibleDetailedPlanningEvents
        .where((e) => e.category == 'Encontro')
        .toList()) {
      await controller.deleteDetailedPlanningEvent(event: ev);
    }

    // Cria evento NÃO-Encontro futuro com palavra "Praia" (não deve tematizar!)
    await controller.createDetailedPlanningEvent(
      title: 'Reunião perto da praia',
      description: 'Categoria trabalho',
      eventDate: DateTime(2026, 11, 11),
      startTimeMinutes: 10 * 60,
      endTimeMinutes: 11 * 60,
      category: 'Trabalho',
      responsibleUid: controller.activeViewer.uid,
      visibility: VisibilityScope.shared,
    );

    await tester.pumpWidget(OurSpaceApp(controller: controller));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('medallion_theme_badge')),
      findsNothing,
    );

    // Cria próximo Encontro futuro natural ("Vamos assistir a um filme juntos")
    await controller.createDetailedPlanningEvent(
      title: 'Vamos assistir a um filme juntos',
      description: 'Sessão especial da noite',
      eventDate: DateTime(2026, 11, 15),
      startTimeMinutes: 20 * 60,
      endTimeMinutes: 22 * 60,
      category: 'Encontro',
      responsibleUid: controller.activeViewer.uid,
      visibility: VisibilityScope.shared,
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('medallion_theme_cinema')),
      findsOneWidget,
    );
    expect(find.text('Cinema'), findsOneWidget);
    expect(find.text('🎬 🍿'), findsOneWidget);
    expect(find.text('Faltam 5 dias.'), findsOneWidget);

    // Primeiro toque: garante visibilidade no viewport de teste e alterna para Saldo do Casal
    await tester.ensureVisible(
      find.byKey(const ValueKey('home_encounter_medallion')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home_encounter_medallion')));
    await tester.pumpAndSettle();
    expect(find.text('Saldo do Casal'), findsOneWidget);

    // Adiciona um encontro MAIS PRÓXIMO temático de Praia (12/11) enquanto está no modo Saldo
    await controller.createDetailedPlanningEvent(
      title: 'Domingo na Praia',
      description: 'Pé na areia e banho de mar',
      eventDate: DateTime(2026, 11, 12),
      startTimeMinutes: 9 * 60,
      endTimeMinutes: 17 * 60,
      category: 'Encontro',
      responsibleUid: controller.activeViewer.uid,
      visibility: VisibilityScope.shared,
    );
    await tester.pumpAndSettle();

    // Segundo toque: retorna à contagem regressiva já com o tema atualizado (Praia)
    await tester.ensureVisible(
      find.byKey(const ValueKey('home_encounter_medallion')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home_encounter_medallion')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('medallion_theme_beach')),
      findsOneWidget,
    );
    expect(find.text('Praia'), findsOneWidget);
    expect(find.text('🏖️ 🌊'), findsOneWidget);
    expect(find.text('Faltam 2 dias.'), findsOneWidget);

    controller.dispose();
  });
}
