import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/app.dart';
import 'package:our_space/core/models/couple_preview_state.dart';
import 'package:our_space/features/auth_and_profile/data/repositories/couple_auth_repository.dart';
import 'package:our_space/features/finance/data/repositories/finance_repository.dart';
import 'package:our_space/features/goals/data/repositories/goals_repository.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_attachment_model.dart';
import 'package:our_space/features/our_ai/data/models/our_ai_message_model.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_gateway_repository.dart';
import 'package:our_space/features/our_ai/data/repositories/our_ai_repository.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_attachment_native_channel.dart';
import 'package:our_space/features/our_ai/data/services/our_ai_attachment_processor_service.dart';
import 'package:our_space/features/our_ai/presentation/widgets/our_ai_attachment_card.dart';
import 'package:our_space/features/planning/data/repositories/planning_repository.dart';

// 1x1 transparent PNG base64 válidos para teste visual de thumbnail sem dependência externa
const String _kValid1x1PngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

OurAiAttachmentProcessorService _buildMockAttachmentProcessor({
  required Future<dynamic> Function(String method, [dynamic args]) onInvoke,
  Future<Uint8List> Function(String filePath)? readFileBytesFn,
}) {
  final channel = OurAiAttachmentNativeChannel(invoker: onInvoke);
  return OurAiAttachmentProcessorService(
    nativeChannel: channel,
    readFileBytesFn: readFileBytesFn,
  );
}

Future<CoupleWorkspaceController> _bootstrapCoupleSession({
  OurAiAttachmentProcessorService? attachmentProcessor,
  OurAiRepository? sharedAiRepo,
  FinanceRepository? sharedFinanceRepo,
  GoalsRepository? sharedGoalsRepo,
  PlanningRepository? sharedPlanningRepo,
  CoupleAuthRepository? sharedAuthRepo,
  OurAiGatewayRepository? simulatedGateway,
  bool bootstrapAccounts = true,
  bool signInAsPartnerB = false,
}) async {
  final authRepo = sharedAuthRepo ?? InMemoryCoupleAuthRepository();
  final finRepo = sharedFinanceRepo ?? InMemoryFinanceRepository();
  final goalsRepo = sharedGoalsRepo ?? InMemoryGoalsRepository();
  final planRepo = sharedPlanningRepo ?? InMemoryPlanningRepository();
  final ourAiRepo = sharedAiRepo ?? InMemoryOurAiRepository();

  final controller = CoupleWorkspaceController(
    repository: authRepo,
    financeRepository: finRepo,
    goalsRepository: goalsRepo,
    planningRepository: planRepo,
    ourAiRepository: ourAiRepo,
    ourAiGatewayRepository:
        simulatedGateway ?? SimulatedOurAiGatewayRepository(),
    ourAiSimulatedGatewayRepository:
        simulatedGateway ?? SimulatedOurAiGatewayRepository(),
    ourAiAttachmentProcessorService: attachmentProcessor,
    initialShowDemoData: false,
  );

  if (bootstrapAccounts) {
    await controller.signUp(
      displayName: 'Bruno',
      email: 'bruno.5c@ourspace.app',
      password: 'Password#123',
      partnerTheme: 'blue',
    );
    await controller.createCoupleSpace(spaceName: 'Nosso Espaço 5C');
    final invite = await controller.generateInviteCode();
    await controller.signOut();

    await controller.signUp(
      displayName: 'Ana',
      email: 'ana.5c@ourspace.app',
      password: 'Password#456',
      partnerTheme: 'pink',
    );
    await controller.joinCoupleWithInvite(invite.code);
    await controller.signOut();
  }

  await controller.signIn(
    email: signInAsPartnerB ? 'ana.5c@ourspace.app' : 'bruno.5c@ourspace.app',
    password: signInAsPartnerB ? 'Password#456' : 'Password#123',
  );
  controller.setClockOverrideForTesting(DateTime(2026, 11, 11, 15, 30));
  return controller;
}

void main() {
  testWidgets(
    '1. Subfase 5C UI: selecionar documento/planilha, ver prévia, remover e enviar anexo sem texto',
    (WidgetTester tester) async {
      final csvBytes = Uint8List.fromList(
        utf8.encode('Item,Valor\nCafe,18.50\nPadaria,32.00\n'),
      );

      final processor = _buildMockAttachmentProcessor(
        readFileBytesFn: (_) async => csvBytes,
        onInvoke: (method, [args]) async {
          if (method == 'pickAttachmentFile') {
            return {
              'cancelled': false,
              'fileName': 'gastos_semana.csv',
              'mimeType': 'text/csv',
              'kind': 'spreadsheet',
              'byteSize': csvBytes.length,
              'sha256': 'a1' * 32,
              'relativePath': 'couple_1/individual/test.csv',
              'filePath': '/mock/test.csv',
            };
          }
          if (method == 'prunePrivateAttachmentCache') {
            return {'deletedCount': 0, 'keptCount': 0};
          }
          return null;
        },
      );

      final controller = await _bootstrapCoupleSession(
        attachmentProcessor: processor,
      );

      await tester.pumpWidget(OurSpaceApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OUR AI'));
      await tester.pumpAndSettle();

      // Abre menu de anexos e escolhe documento
      await tester.tap(find.byKey(const ValueKey('our_ai_attach_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('our_ai_pick_camera')), findsOneWidget);
      expect(find.byKey(const ValueKey('our_ai_pick_gallery')), findsOneWidget);
      expect(find.byKey(const ValueKey('our_ai_pick_document')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('our_ai_pick_document')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pumpAndSettle();

      // Verifica barra de prévia pré-envio
      expect(
        find.byKey(const ValueKey('our_ai_attachment_preview_bar')),
        findsOneWidget,
      );
      expect(find.text('gastos_semana.csv'), findsOneWidget);

      // Remove a prévia
      await tester.tap(
        find.byKey(const ValueKey('our_ai_remove_pending_attachment')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('our_ai_attachment_preview_bar')),
        findsNothing,
      );

      // Seleciona novamente e envia SEM digitar texto no campo de mensagem
      await tester.tap(find.byKey(const ValueKey('our_ai_attach_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('our_ai_pick_document')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      // Garante rolagem caso o primeiro card tenha subido fora da viewport
      if (find.byType(OurAiAttachmentCard).evaluate().isEmpty &&
          find.byType(ListView).evaluate().isNotEmpty) {
        await tester.drag(find.byType(ListView).last, const Offset(0, 300));
        await tester.pumpAndSettle();
      }
      expect(
        controller.ourAiController.privateMessages.any(
          (m) => m.attachmentJson != null,
        ),
        isTrue,
        reason: 'Mensagens privadas: ${controller.ourAiController.privateMessages.map((m) => '${m.id}:${m.text}:${m.attachmentJson != null}').toList()} | err=${controller.ourAiController.lastErrorMessage}',
      );
      expect(find.byType(OurAiAttachmentCard), findsOneWidget);
      expect(
        find.textContaining('Original salvo localmente neste aparelho'),
        findsOneWidget,
      );
      expect(
        find.textContaining('leitura local no dispositivo'),
        findsOneWidget,
      );
      expect(find.textContaining('Padaria'), findsWidgets);

      // Faz pergunta de acompanhamento no turno seguinte sobre o anexo
      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        'Quantas abas tem esse arquivo?',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('gastos_semana.csv'), findsWidgets);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      controller.dispose();
    },
  );

  testWidgets(
    '2. Honestidade quando não há texto extraível (imagem vazia) + bloqueio de IA sem @ourai no Chat Compartilhado',
    (WidgetTester tester) async {
      final processor = _buildMockAttachmentProcessor(
        onInvoke: (method, [args]) async {
          if (method == 'pickAttachmentFile') {
            return {
              'cancelled': false,
              'fileName': 'foto_paisagem.jpg',
              'mimeType': 'image/jpeg',
              'kind': 'image',
              'byteSize': 20480,
              'sha256': 'b2' * 32,
              'relativePath': 'couple_1/shared/foto_paisagem.jpg',
              'filePath': '/data/local/tmp/foto_paisagem.jpg',
            };
          }
          if (method == 'recognizeTextFromFilePath') {
            return {
              'rawText': '',
              'lines': <String>[],
              'structuredLines': <Map<String, dynamic>>[],
            };
          }
          if (method == 'prepareImageForGateway') {
            return {
              'mimeType': 'image/jpeg',
              'base64Data': _kValid1x1PngBase64,
              'microThumbnailBase64': _kValid1x1PngBase64,
              'width': 480,
              'height': 360,
              'jpegQuality': 80,
            };
          }
          if (method == 'prunePrivateAttachmentCache') {
            return {'deletedCount': 0, 'keptCount': 0};
          }
          return null;
        },
      );

      final controller = await _bootstrapCoupleSession(
        attachmentProcessor: processor,
      );

      await tester.pumpWidget(OurSpaceApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OUR AI'));
      await tester.pumpAndSettle();

      // Muda para Chat Compartilhado SEM ativar IA explícita
      await tester.tap(find.byKey(const ValueKey('our_ai_mode_shared')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('our_ai_attach_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('our_ai_pick_camera')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        'Olha nossa foto da viagem!',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      // Mensagem + anexo sincronizados no Chat Compartilhado SEM chamar a OUR AI automaticamente
      expect(
        controller.ourAiController.sharedMessages
            .where((m) => m.isFromAi),
        isEmpty,
      );
      expect(find.text('Olha nossa foto da viagem!'), findsOneWidget);

      // Agora pergunta explicitamente com @ourai no Chat Compartilhado
      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        '@ourai o que aparece nessa imagem?',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      expect(
        controller.ourAiController.sharedMessages.last.text,
        contains('Não há texto legível extraído localmente'),
      );
      expect(
        find.textContaining('Não há texto legível extraído localmente'),
        findsOneWidget,
      );
      expect(
        find.textContaining(RegExp('modo simulado|resposta simulada', caseSensitive: false)),
        findsWidgets,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      controller.dispose();
    },
  );

  testWidgets(
    '3. Nota fiscal / Comprovante gera prévia EDITÁVEL e confirmável em Finanças sem gravar automaticamente',
    (WidgetTester tester) async {
      final processor = _buildMockAttachmentProcessor(
        onInvoke: (method, [args]) async {
          if (method == 'pickAttachmentFile') {
            return {
              'cancelled': false,
              'fileName': 'cupom_supermercado.jpg',
              'mimeType': 'image/jpeg',
              'kind': 'image',
              'byteSize': 48500,
              'sha256': 'c3' * 32,
              'relativePath': 'couple_1/individual/cupom.jpg',
              'filePath': '/data/local/tmp/cupom.jpg',
            };
          }
          if (method == 'recognizeTextFromFilePath') {
            return {
              'rawText':
                  'SUPERMERCADO ESTRELA LTDA\nCUPOM FISCAL NFC-E\nCNPJ 12.345.678/0001-99\nDATA: 09/11/2026\nARROZ 5KG 29,90\nCAFE 18,00\nVALOR TOTAL R\$ 145,90',
              'lines': [
                'SUPERMERCADO ESTRELA LTDA',
                'CUPOM FISCAL NFC-E',
                'CNPJ 12.345.678/0001-99',
                'DATA: 09/11/2026',
                'ARROZ 5KG 29,90',
                'CAFE 18,00',
                'VALOR TOTAL R\$ 145,90',
              ],
              'structuredLines': <Map<String, dynamic>>[],
            };
          }
          if (method == 'prepareImageForGateway') {
            return {
              'mimeType': 'image/jpeg',
              'base64Data': _kValid1x1PngBase64,
              'microThumbnailBase64': _kValid1x1PngBase64,
              'width': 480,
              'height': 640,
              'jpegQuality': 80,
            };
          }
          if (method == 'prunePrivateAttachmentCache') {
            return {'deletedCount': 0, 'keptCount': 0};
          }
          return null;
        },
      );

      final controller = await _bootstrapCoupleSession(
        attachmentProcessor: processor,
      );

      await tester.pumpWidget(OurSpaceApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OUR AI'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('our_ai_attach_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('our_ai_pick_camera')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        'Lance esse comprovante nas despesas',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      // NÃO deve ter salvo nada ainda em Finanças
      expect(controller.visibleDetailedTransactions, isEmpty);
      expect(find.text('Prévia: Nova Despesa'), findsOneWidget);
      expect(find.textContaining('145,90'), findsWidgets);
      expect(find.textContaining('SUPERMERCADO ESTRELA LTDA'), findsWidgets);

      // Abre editor da prévia e altera valor + título
      final editBtn = find.text('Editar valores / categoria');
      expect(editBtn, findsOneWidget);
      await tester.ensureVisible(editBtn);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('our_ai_edit_finance_title')),
        'Mercado Estrela (Editado)',
      );
      await tester.enterText(
        find.byKey(const ValueKey('our_ai_edit_finance_amount')),
        '150,00',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('our_ai_edit_finance_submit')),
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_edit_finance_submit')));
      await tester.pumpAndSettle();

      // Ainda NÃO gravou antes da confirmação explícita
      expect(controller.visibleDetailedTransactions, isEmpty);
      expect(find.textContaining('Mercado Estrela (Editado)'), findsWidgets);
      expect(find.textContaining('150,00'), findsWidgets);

      // Confirma explicitamente a nova prévia editada
      await tester.ensureVisible(find.text('Confirmar').last);
      await tester.tap(find.text('Confirmar').last);
      await tester.pumpAndSettle();

      expect(controller.visibleDetailedTransactions.length, 1);
      final saved = controller.visibleDetailedTransactions.first;
      expect(saved.title, 'Mercado Estrela (Editado)');
      expect(saved.amount, closeTo(150.0, 0.01));
      expect(saved.categoryName, 'Alimentação');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      controller.dispose();
    },
  );

  testWidgets(
    '4. Segurança & Privacidade cruzada: anexos e comprovantes privados de A nunca vazam para B nem para o Chat Compartilhado',
    (WidgetTester tester) async {
      final sharedAuth = InMemoryCoupleAuthRepository();
      final sharedFin = InMemoryFinanceRepository();
      final sharedGoals = InMemoryGoalsRepository();
      final sharedPlan = InMemoryPlanningRepository();
      final sharedAi = InMemoryOurAiRepository();

      final brunoCtrl = await _bootstrapCoupleSession(
        sharedAuthRepo: sharedAuth,
        sharedFinanceRepo: sharedFin,
        sharedGoalsRepo: sharedGoals,
        sharedPlanningRepo: sharedPlan,
        sharedAiRepo: sharedAi,
        bootstrapAccounts: true,
      );

      // Bruno envia anexo super secreto no Chat Individual
      final secretAtt = OurAiAttachmentModel(
        id: 'att_secret_bruno',
        fileName: 'surpresa_alianca_segredo.pdf',
        mimeType: 'application/pdf',
        kind: OurAiAttachmentKind.pdf,
        byteSize: 2048,
        sha256: 'd4' * 32,
        localCacheRelativePath: 'couple/individual/secret.pdf',
        extractionStatus: OurAiAttachmentExtractionStatus.ready,
        extractionEngine: 'pdf_mlkit_ocr',
        extractedText: 'Orcamento anel solitario segredo: Valor total R\$ 2.500,00',
        createdAt: DateTime(2026, 11, 11, 16, 0),
        pageCount: 1,
        processedPages: 1,
      );
      brunoCtrl.ourAiController.attachPreparedBundle(
        OurAiProcessedAttachmentBundle(
          attachment: secretAtt,
          localFilePath: '',
        ),
      );
      await brunoCtrl.ourAiController.sendMessage('Resuma esse documento');
      await tester.pump(const Duration(milliseconds: 50));

      // Verifica que a thread compartilhada tem 0 anexos de Bruno
      expect(
        brunoCtrl.ourAiController.sharedMessages
            .where((m) => m.attachmentJson != null),
        isEmpty,
      );

      // Bruno envia um documento compartilhado no Chat Compartilhado (sem chamar IA)
      brunoCtrl.ourAiController.setThreadKind(OurAiThreadKind.shared);
      final sharedAtt = OurAiAttachmentModel(
        id: 'att_shared_viagem',
        fileName: 'roteiro_gramado.txt',
        mimeType: 'text/plain',
        kind: OurAiAttachmentKind.document,
        byteSize: 512,
        sha256: 'e5' * 32,
        localCacheRelativePath: 'couple/shared/roteiro_gramado.txt',
        extractionStatus: OurAiAttachmentExtractionStatus.ready,
        extractionEngine: 'utf8_text',
        extractedText: 'Dia 1: Lago Negro\nDia 2: Rua Coberta',
        createdAt: DateTime(2026, 11, 11, 16, 5),
      );
      brunoCtrl.ourAiController.attachPreparedBundle(
        OurAiProcessedAttachmentBundle(
          attachment: sharedAtt,
          localFilePath: '',
        ),
      );
      await brunoCtrl.ourAiController.sendMessage('Roteiro da viagem!');
      await tester.pump(const Duration(milliseconds: 50));

      // Ana faz login no aparelho dela
      final anaCtrl = await _bootstrapCoupleSession(
        sharedAuthRepo: sharedAuth,
        sharedFinanceRepo: sharedFin,
        sharedGoalsRepo: sharedGoals,
        sharedPlanningRepo: sharedPlan,
        sharedAiRepo: sharedAi,
        bootstrapAccounts: false,
        signInAsPartnerB: true,
      );
      await tester.pump(const Duration(milliseconds: 50));

      // Ana NÃO pode ver nada do anexo privado de Bruno nem perguntar por ele no Chat Individual ou Compartilhado
      expect(anaCtrl.ourAiController.privateMessages, isEmpty);
      await anaCtrl.ourAiController.sendMessage('Resuma surpresa_alianca_segredo.pdf');
      await tester.pump(const Duration(milliseconds: 50));
      final anaPrivateReplies =
          anaCtrl.ourAiController.privateMessages.map((m) => m.text).join('\n');
      expect(anaPrivateReplies, isNot(contains('2.500,00')));
      expect(anaPrivateReplies, isNot(contains('anel solitario')));

      // No Chat Compartilhado, Ana vê o cartão de roteiro_gramado.txt SEM botão falso de download
      // e com indicação clara de que o original ficou no aparelho de Bruno
      anaCtrl.ourAiController.setThreadKind(OurAiThreadKind.shared);
      await tester.pumpWidget(OurSpaceApp(controller: anaCtrl));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OUR AI'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('our_ai_mode_shared')));
      await tester.pumpAndSettle();

      expect(find.text('roteiro_gramado.txt'), findsOneWidget);
      expect(
        find.textContaining('original fica no aparelho de Bruno'),
        findsOneWidget,
      );
      expect(find.textContaining('Baixar'), findsNothing);
      expect(find.textContaining('surpresa_alianca_segredo'), findsNothing);

      // Ana ainda pode consultar o texto sincronizado de roteiro_gramado no Chat Compartilhado
      await tester.enterText(
        find.byKey(const ValueKey('our_ai_message_input')),
        '@ourai resuma esse arquivo',
      );
      await tester.tap(find.byKey(const ValueKey('our_ai_send_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Lago Negro'), findsWidgets);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      brunoCtrl.dispose();
      anaCtrl.dispose();
    },
  );

  testWidgets(
    '5. Layout responsivo sem overflow em tela estreita (320px x 640px) em todas as abas e formulário',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = await _bootstrapCoupleSession();
      await tester.pumpWidget(OurSpaceApp(controller: controller));
      await tester.pumpAndSettle();

      for (final tab in ['Início', 'Finanças', 'Metas', 'Planejamento', 'OUR AI']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
      }

      // Abre Memórias da OUR AI em tela 320px (verifica Wrap de badges sem overflow)
      await controller.ourAiController.sendMessage(
        'Lembre na memoria que preferimos cafés artesanais pela manhã.',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('our_ai_memories_button')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      controller.dispose();
    },
  );

  testWidgets(
    '6. Layout responsivo em 320px também na Gestão de Conta/Casal e formulário de Finanças',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = await _bootstrapCoupleSession();
      await tester.pumpWidget(OurSpaceApp(controller: controller));
      await tester.pumpAndSettle();

      // Abre Conta & Espaço do Casal em tela 320px
      await tester.tap(find.byKey(const ValueKey('header_account_button')));
      await tester.pumpAndSettle();
      expect(find.text('Registro Rápido'), findsOneWidget);
      expect(find.text('Salvar registro'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Abre Finanças -> Nova Despesa (verifica Wrap do SegmentedButton em 320px)
      await tester.tap(find.text('Finanças'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('add_expense_button')));
      await tester.pumpAndSettle();
      expect(find.text('Nova Despesa'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      controller.dispose();
    },
  );

  testWidgets(
    '7. Exclusão da Subfase 5B: enviar escala na OUR AI resume texto localmente sem importar turnos automaticamente',
    (WidgetTester tester) async {
      final controller = await _bootstrapCoupleSession();
      final initialShiftsCount = controller.visibleWorkShifts.length;
      final initialEventsCount = controller.visibleEvents.length;

      final scheduleAtt = OurAiAttachmentModel(
        id: 'att_escala_no_5b',
        fileName: 'escala_novembro.txt',
        mimeType: 'text/plain',
        kind: OurAiAttachmentKind.document,
        byteSize: 256,
        sha256: 'f6' * 32,
        localCacheRelativePath: 'couple/individual/escala.txt',
        extractionStatus: OurAiAttachmentExtractionStatus.ready,
        extractionEngine: 'utf8_text',
        extractedText: '01/11 FOLGA\n02/11 TURNO 08:00 - 17:00\n03/11 FOLGA',
        createdAt: DateTime(2026, 11, 11, 16, 20),
      );
      controller.ourAiController.attachPreparedBundle(
        OurAiProcessedAttachmentBundle(
          attachment: scheduleAtt,
          localFilePath: '',
        ),
      );

      await controller.ourAiController.sendMessage('Resuma esse arquivo');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final reply = controller.ourAiController.privateMessages.last;
      expect(reply.isFromAi, isTrue);
      expect(reply.pendingActionJson, isNull);
      expect(reply.text, contains('01/11 FOLGA'));
      expect(controller.visibleWorkShifts.length, initialShiftsCount);
      expect(controller.visibleEvents.length, initialEventsCount);

      controller.dispose();
    },
  );
}
