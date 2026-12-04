import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/floral_decorations.dart';
import '../../../communication/presentation/screens/couple_chat_screen.dart';
import '../../../couple_experience/presentation/screens/experiences_and_activities_screen.dart';
import '../../data/models/our_ai_message_model.dart';
import '../../data/models/our_ai_pending_action_model.dart';
import '../../data/services/our_ai_attachment_native_channel.dart';
import '../controllers/our_ai_chat_controller.dart';
import '../widgets/our_ai_attachment_preview_bar.dart';
import '../widgets/our_ai_editable_finance_preview_sheet.dart';
import '../widgets/our_ai_memory_sheet.dart';
import '../widgets/our_ai_message_bubble.dart';

/// Tela oficial da OUR AI (Fase 3):
/// - Alternância clara entre Chat Individual (privado) e Chat Compartilhado (casal).
/// - Histórico persistente no Firestore e sincronização em tempo real.
/// - No Chat Compartilhado, mensagens normais entre integrantes não acionam a IA;
///   a IA só responde quando explicitamente solicitada.
/// - Painel completo de memórias privadas e compartilhadas.
class OurAiScreen extends StatefulWidget {
  const OurAiScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<OurAiScreen> createState() => _OurAiScreenState();
}

class _OurAiScreenState extends State<OurAiScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  int _lastRenderedMessageCount = 0;

  OurAiChatController get _aiController => widget.controller.ourAiController;

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottomIfNeeded(int count) {
    if (count == _lastRenderedMessageCount) return;
    _lastRenderedMessageCount = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _handleSubmitted({bool forceAskAi = false}) async {
    final text = _inputController.text.trim();
    if (text.isEmpty && _aiController.pendingAttachment == null) return;
    _inputController.clear();
    await _aiController.sendMessage(text, forceAskAi: forceAskAi);
  }

  Future<void> _sendQuickPrompt(String promptText) async {
    await _aiController.sendMessage(promptText, forceAskAi: true);
  }

  Future<void> _showBudgetItineraryDialog(
    BuildContext context, {
    required bool isShared,
  }) async {
    final budgetCtrl = TextEditingController(text: '150');
    final dayCtrl = TextEditingController(text: 'Sábado à noite');
    var preference = 'Passeio ao ar livre';
    const options = [
      'Passeio ao ar livre',
      'Jantar especial',
      'Programa em casa',
      'Surpresa econômica',
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('✨ Roteiro com Orçamento'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: budgetCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Orçamento máximo (R\$)',
                    prefixText: 'R\$ ',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dayCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Dia / Turno',
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: options.map((opt) {
                    return ChoiceChip(
                      label: Text(opt, style: const TextStyle(fontSize: 12)),
                      selected: preference == opt,
                      onSelected: (_) => setModalState(() => preference = opt),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Gerar roteiro'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    final budget = budgetCtrl.text.trim().isEmpty ? '150' : budgetCtrl.text.trim();
    final day = dayCtrl.text.trim().isEmpty ? 'fim de semana' : dayCtrl.text.trim();
    await _sendQuickPrompt(
      'Monte um roteiro estruturado de $preference para nós dois ($day) '
      'com orçamento máximo de R\$ $budget, incluindo estimativa de custos '
      'em cada etapa.',
    );
  }

  Future<void> _saveItineraryToPlanning(
    BuildContext context,
    String text, {
    required bool isShared,
  }) async {
    final firstLine = text
        .split('\n')
        .map((e) => e.replaceAll('#', '').replaceAll('*', '').trim())
        .firstWhere((e) => e.isNotEmpty, orElse: () => 'Roteiro OUR AI');
    final title = firstLine.length > 56
        ? '${firstLine.substring(0, 53)}...'
        : firstLine;
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    await widget.controller.createDetailedPlanningEvent(
      title: title,
      description: text.trim(),
      eventDate: DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
      startTimeMinutes: 19 * 60,
      endTimeMinutes: 22 * 60,
      category: 'Encontro',
      visibility:
          isShared ? VisibilityScope.shared : VisibilityScope.privateScope,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Roteiro salvo na aba Planejamento!'),
        ),
      );
    }
  }

  Future<void> _handlePendingActionConfirm(
    BuildContext context,
    OurAiChatController ai,
    OurAiMessageModel message,
  ) async {
    final outcome = await ai.confirmPendingAction(message);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(outcome.message),
        backgroundColor:
            outcome.accepted ? AppColors.successMint : AppColors.alertCoral,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handlePendingActionCancel(
    BuildContext context,
    OurAiChatController ai,
    OurAiMessageModel message,
  ) async {
    final outcome = await ai.cancelPendingAction(message);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(outcome.message),
        backgroundColor:
            outcome.accepted ? AppColors.textSecondaryOf(context) : AppColors.alertCoral,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handlePendingActionEdit(
    BuildContext context,
    OurAiChatController ai,
    OurAiMessageModel message,
  ) async {
    final action =
        OurAiPendingActionModel.tryFromJsonString(message.pendingActionJson);
    if (action == null) return;
    final bridge = ai.workspaceBridgeProvider?.call();
    final categories =
        bridge?.financeCategories.map((c) => c.name).toList() ?? const <String>[];

    final edited = await showOurAiEditableFinancePreviewSheet(
      context: context,
      action: action,
      availableCategories: categories,
    );
    if (edited == null || !context.mounted) return;

    final outcome = await ai.replacePendingFinanceAction(
      originalMessage: message,
      isIncome: edited.isIncome,
      title: edited.title,
      amount: edited.amount,
      categoryName: edited.categoryName,
      transactionDate: edited.transactionDate,
      visibility: edited.visibility,
      splitMode: edited.splitMode,
      notes: edited.notes,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(outcome.message),
        backgroundColor:
            outcome.accepted ? AppColors.primaryBlue : AppColors.alertCoral,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showAttachmentPickerSheet(OurAiChatController ai) async {
    final source = await showModalBottomSheet<OurAiAttachmentPickerSource>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Enviar anexo para a OUR AI',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'O conteúdo é lido localmente no dispositivo. Apenas texto extraído, metadados e miniatura leve vão para o histórico sincronizado.',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  key: const ValueKey('our_ai_pick_camera'),
                  leading: CircleAvatar(
                    backgroundColor: AppColors.badgePinkOf(context),
                    child: Icon(
                      Icons.photo_camera_outlined,
                      color: AppColors.primaryPink,
                    ),
                  ),
                  title: const Text(
                    'Tirar foto (alta resolução)',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Ideal para cupons fiscais, notas ou documentos impressos',
                  ),
                  onTap: () =>
                      Navigator.of(ctx).pop(OurAiAttachmentPickerSource.camera),
                ),
                ListTile(
                  key: const ValueKey('our_ai_pick_gallery'),
                  leading: CircleAvatar(
                    backgroundColor: AppColors.badgeBlueOf(context),
                    child: Icon(
                      Icons.photo_library_outlined,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                  title: const Text(
                    'Escolher imagem da galeria',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('Fotos e capturas de tela (PNG, JPG, WEBP)'),
                  onTap: () =>
                      Navigator.of(ctx).pop(OurAiAttachmentPickerSource.gallery),
                ),
                ListTile(
                  key: const ValueKey('our_ai_pick_document'),
                  leading: CircleAvatar(
                    backgroundColor: AppColors.backgroundOf(context),
                    child: Icon(
                      Icons.description_outlined,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  title: const Text(
                    'Documento ou planilha',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'PDF (até 6 pág.), XLSX, ODS, CSV, TSV, DOCX e TXT (até 10 MB)',
                  ),
                  onTap: () => Navigator.of(ctx)
                      .pop(OurAiAttachmentPickerSource.document),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (source == null || !mounted) return;
    await ai.pickPendingAttachment(source);
  }

  void _openMemoryPanel() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OurAiMemorySheet(controller: _aiController),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workspace = widget.controller;
    final ai = _aiController;

    return ListenableBuilder(
      listenable: Listenable.merge([workspace, ai]),
      builder: (context, _) {
        final isShared = ai.activeThreadKind == OurAiThreadKind.shared;
        final messages = ai.activeMessages;
        final viewer = workspace.activeViewer;
        _scrollToBottomIfNeeded(messages.length);

        return Scaffold(
          body: SafeArea(
            child: Stack(
              children: [
                const Positioned(
                  top: 0,
                  right: -8,
                  child: TopRightFloralHeader(width: 175, height: 74),
                ),
                Column(
                  children: [
                    // Cabeçalho + Ação do Painel de Memórias
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              gradient: AppColors.softPastelGradient,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.primaryPink
                                    .withValues(alpha: 0.25),
                              ),
                            ),
                            child: const Icon(
                              Icons.auto_awesome_rounded,
                              color: AppColors.primaryPink,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 7,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'OUR AI',
                                      style: TextStyle(
                                        color: AppColors.textPrimaryOf(context),
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: ai.isLiveAiActive
                                            ? AppColors.badgeBlueOf(context)
                                            : AppColors.surfaceOf(context),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: ai.isLiveAiActive
                                              ? AppColors.primaryBlue
                                                  .withValues(alpha: 0.35)
                                              : AppColors.borderOf(context),
                                        ),
                                      ),
                                      child: Text(
                                        ai.isLiveAiActive
                                            ? 'Online'
                                            : 'Modo Local',
                                        style: TextStyle(
                                          color: ai.isLiveAiActive
                                              ? AppColors.primaryBlue
                                              : AppColors.textSecondaryOf(context),
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  'Análise Consciente de Privacidade • ${viewer.displayName}',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textSecondaryOf(context),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            key: const ValueKey('our_ai_memories_button'),
                            onTap: ai.canChat ? _openMemoryPanel : null,
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceOf(context),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: AppColors.primaryPink
                                      .withValues(alpha: 0.35),
                                ),
                                boxShadow: AppColors.softCardShadow,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.psychology_alt_rounded,
                                    size: 15,
                                    color: AppColors.primaryPink,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Memórias (${ai.allAccessibleMemories.length})',
                                    style: TextStyle(
                                      color: AppColors.textPrimaryOf(context),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Sugestões rápidas contextuais logo abaixo do cabeçalho
                    if (ai.canChat) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 32,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            _QuickPromptPill(
                              label: '✨ Montar Roteiro com Orçamento',
                              isBlue: false,
                              onTap: () => _showBudgetItineraryDialog(
                                context,
                                isShared: isShared,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _QuickPromptPill(
                              label: 'Resumo financeiro do casal',
                              isBlue: true,
                              onTap: () => _sendQuickPrompt(
                                isShared
                                    ? 'Qual o resumo financeiro compartilhado do casal?'
                                    : 'Qual o meu resumo financeiro visível neste mês?',
                              ),
                            ),
                            const SizedBox(width: 8),
                            _QuickPromptPill(
                              label: 'Sugestão para próxima folga',
                              isBlue: false,
                              onTap: () => _sendQuickPrompt(
                                'Qual nossa próxima folga em comum e próximo encontro?',
                              ),
                            ),
                            const SizedBox(width: 8),
                            _QuickPromptPill(
                              label: 'Projeção das metas',
                              isBlue: true,
                              onTap: () => _sendQuickPrompt(
                                'Como está o andamento das metas visíveis?',
                              ),
                            ),
                            const SizedBox(width: 8),
                            _QuickPromptPill(
                              label: 'Abrir Chat do Casal',
                              isBlue: false,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => CoupleChatScreen(
                                    controller: workspace,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _QuickPromptPill(
                              label: 'Experiências & Roleta',
                              isBlue: true,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      ExperiencesAndActivitiesScreen(
                                    controller: workspace,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 6),

                    // Alternância Individual vs Compartilhado (Casal)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderOf(context)),
                          boxShadow: AppColors.softCardShadow,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _ModeTabButton(
                                key: const ValueKey('our_ai_mode_individual'),
                                icon: Icons.lock_outline_rounded,
                                label: 'Individual',
                                isSelected: !isShared,
                                accentColor: AppColors.primaryPink,
                                onTap: () => ai
                                    .setThreadKind(OurAiThreadKind.individual),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _ModeTabButton(
                                key: const ValueKey('our_ai_mode_shared'),
                                icon: Icons.favorite_rounded,
                                label: 'Casal',
                                isSelected: isShared,
                                accentColor: AppColors.primaryBlue,
                                onTap: () =>
                                    ai.setThreadKind(OurAiThreadKind.shared),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 6),

                    // Faixa compacta de privacidade do modo ativo
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isShared
                              ? AppColors.badgeBlueOf(context).withValues(alpha: 0.65)
                              : AppColors.badgePinkOf(context).withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (isShared
                                    ? AppColors.primaryBlue
                                    : AppColors.primaryPink)
                                .withValues(alpha: 0.22),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isShared
                                  ? Icons.people_alt_rounded
                                  : Icons.shield_outlined,
                              size: 13.5,
                              color: isShared
                                  ? AppColors.primaryBlue
                                  : AppColors.primaryPink,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                isShared
                                    ? 'Chat do casal • Sem memórias/notas privadas nem reservas secretas'
                                    : 'Privado de ${viewer.displayName} • Seu par não vê este chat',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 4),

                    // Etapa 7 — Sugestões contextuais proativas (exibidas quando a conversa está vazia ou recolhível)
                    if (ai.canChat &&
                        messages.isEmpty &&
                        ai.proactiveSuggestionsEnabled &&
                        ai.proactiveSuggestions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.primaryBlue.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.tips_and_updates_outlined,
                                size: 15,
                                color: AppColors.primaryBlue,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: InkWell(
                                  onTap: () => _sendQuickPrompt(
                                    ai.proactiveSuggestions.first.promptToAsk,
                                  ),
                                  child: Text(
                                    ai.proactiveSuggestions.first.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimaryOf(context),
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Desativar sugestões contextuais',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 26,
                                  minHeight: 26,
                                ),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 15,
                                ),
                                onPressed: () =>
                                    ai.setProactiveSuggestionsEnabled(false),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Etapa 7 — Resumo de etapas da última orquestração de ferramentas
                    if (ai.lastOrchestrationSteps.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryPink.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Orquestração: ${ai.lastOrchestrationSteps.length} etapa(s) concluída(s)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                        ),
                      ),

                    // Área principal de mensagens / carregamento / estado vazio
                    Expanded(
                      child: !ai.canChat
                          ? _NoCoupleSpaceState(
                              onGoHome: () => workspace.setTabIndex(0),
                            )
                          : ai.isLoadingThread && messages.isEmpty
                              ? const Center(
                                  child: CircularProgressIndicator(
                                    color: AppColors.primaryPink,
                                  ),
                                )
                              : messages.isEmpty
                                  ? _EmptyChatState(
                                      isShared: isShared,
                                      viewerName: viewer.displayName,
                                    )
                                  : Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 820,
                                        ),
                                        child: ListView.builder(
                                          controller: _scrollController,
                                          padding: const EdgeInsets.fromLTRB(
                                            18,
                                            6,
                                            18,
                                            16,
                                          ),
                                          itemCount: messages.length,
                                          itemBuilder: (context, index) {
                                            final msg = messages[index];
                                            final isRetryable =
                                                ai.failedRetryMessage?.id ==
                                                    msg.id;
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 12,
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  OurAiMessageBubble(
                                                    message: msg,
                                                    currentViewerUid:
                                                        viewer.uid,
                                                    isSharedThread: isShared,
                                                    now: workspace
                                                        .currentLocalTime,
                                                    isRetryableError:
                                                        isRetryable,
                                                    onRetry: isRetryable
                                                        ? () => ai
                                                            .retryFailedMessage(
                                                                msg)
                                                        : null,
                                                    isActionBusy:
                                                        ai.isActionBusy,
                                                    onConfirmAction: (target) =>
                                                        _handlePendingActionConfirm(
                                                      context,
                                                      ai,
                                                      target,
                                                    ),
                                                    onCancelAction: (target) =>
                                                        _handlePendingActionCancel(
                                                      context,
                                                      ai,
                                                      target,
                                                    ),
                                                    onEditAction: (target) =>
                                                        _handlePendingActionEdit(
                                                      context,
                                                      ai,
                                                      target,
                                                    ),
                                                  ),
                                                  if (msg.senderRole ==
                                                          OurAiSenderRole
                                                              .assistant &&
                                                      (msg.text
                                                              .contains('R\$') ||
                                                          msg.text
                                                              .toLowerCase()
                                                              .contains(
                                                                'roteiro',
                                                              )))
                                                    Align(
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      child: TextButton.icon(
                                                        onPressed: () =>
                                                            _saveItineraryToPlanning(
                                                          context,
                                                          msg.text,
                                                          isShared: isShared,
                                                        ),
                                                        icon: const Icon(
                                                          Icons
                                                              .event_available_rounded,
                                                          size: 16,
                                                        ),
                                                        label: const Text(
                                                          'Salvar na aba Planejamento',
                                                          style: TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            );
                                        },
                                      ),
                                    ),
                                  ),
                    ),

                    // Indicador de resposta da OUR AI
                    if (ai.isSending)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceOf(context),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color:
                                  AppColors.primaryPink.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.primaryPink,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text(
                                'OUR AI está preparando a resposta...',
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Banner de erro de autenticação, conexão ou limite
                    if (ai.lastErrorMessage != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceOf(context),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color:
                                  AppColors.alertCoral.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: AppColors.alertCoral,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  ai.lastErrorMessage!,
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(context),
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              if (ai.failedRetryMessage != null)
                                TextButton(
                                  onPressed: ai.isSending
                                      ? null
                                      : () => ai.retryFailedMessage(),
                                  child: const Text('Reenviar'),
                                ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: AppColors.textSecondaryOf(context),
                                ),
                                onPressed: ai.clearError,
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Barra inferior de mensagem + controle explícito no Chat Compartilhado
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        border: Border(
                          top: BorderSide(color: AppColors.borderOf(context)),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isShared && ai.canChat) ...[
                            InkWell(
                              key: const ValueKey(
                                'our_ai_shared_ask_ai_toggle',
                              ),
                              onTap: () => ai.setAskAiInSharedThread(
                                !ai.askAiInSharedThread,
                              ),
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  color: ai.askAiInSharedThread
                                      ? AppColors.badgePinkOf(context)
                                      : AppColors.backgroundOf(context),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: ai.askAiInSharedThread
                                        ? AppColors.primaryPink
                                            .withValues(alpha: 0.45)
                                        : AppColors.borderOf(context),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      ai.askAiInSharedThread
                                          ? Icons.auto_awesome_rounded
                                          : Icons.chat_bubble_outline_rounded,
                                      size: 15,
                                      color: ai.askAiInSharedThread
                                          ? AppColors.primaryPink
                                          : AppColors.textSecondaryOf(context),
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        ai.askAiInSharedThread
                                            ? 'Solicitando resposta da OUR AI nesta mensagem'
                                            : 'Conversando só entre o casal (toque para chamar a OUR AI)',
                                        style: TextStyle(
                                          color: ai.askAiInSharedThread
                                              ? AppColors.primaryPink
                                              : AppColors.textSecondaryOf(context),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      ai.askAiInSharedThread
                                          ? Icons.toggle_on_rounded
                                          : Icons.toggle_off_outlined,
                                      size: 22,
                                      color: ai.askAiInSharedThread
                                          ? AppColors.primaryPink
                                          : AppColors.textSecondaryOf(context),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          OurAiAttachmentPreviewBar(
                            isProcessing: ai.isProcessingAttachment,
                            processingSource: ai.processingAttachmentSource,
                            bundle: ai.pendingAttachment,
                            onRemove: ai.clearPendingAttachment,
                          ),
                          Row(
                            children: [
                              IconButton(
                                key: const ValueKey('our_ai_attach_button'),
                                onPressed: (ai.canChat &&
                                        !ai.isSending &&
                                        !ai.isProcessingAttachment)
                                    ? () => _showAttachmentPickerSheet(ai)
                                    : null,
                                tooltip: 'Anexar imagem, PDF ou documento',
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.attach_file_rounded,
                                  color: (ai.canChat &&
                                          !ai.isSending &&
                                          !ai.isProcessingAttachment)
                                      ? AppColors.primaryBlue
                                      : AppColors.textSecondaryOf(context)
                                          .withValues(alpha: 0.45),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.backgroundOf(context),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: AppColors.borderOf(context),
                                    ),
                                  ),
                                  child: Focus(
                                    onKeyEvent: (node, event) {
                                      if (event is KeyDownEvent &&
                                          event.logicalKey ==
                                              LogicalKeyboardKey.enter &&
                                          !HardwareKeyboard
                                              .instance.isShiftPressed) {
                                        _handleSubmitted();
                                        return KeyEventResult.handled;
                                      }
                                      return KeyEventResult.ignored;
                                    },
                                    child: TextField(
                                      key: const ValueKey(
                                        'our_ai_message_input',
                                      ),
                                      controller: _inputController,
                                      enabled: ai.canChat && !ai.isSending,
                                      minLines: 1,
                                      maxLines: 3,
                                      textInputAction: TextInputAction.newline,
                                      onSubmitted: (_) => _handleSubmitted(),
                                    style: TextStyle(
                                      color: AppColors.textPrimaryOf(context),
                                      fontSize: 13.5,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: isShared
                                          ? (ai.askAiInSharedThread
                                              ? 'Pergunte à OUR AI no chat do casal...'
                                              : 'Envie uma mensagem para seu par (ou use @ourai)...')
                                          : 'Pergunte à OUR AI no seu espaço privado...',
                                      hintStyle: TextStyle(
                                        color: AppColors.textSecondaryOf(context),
                                        fontSize: 12.5,
                                      ),
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        vertical: 11,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              ),
                              const SizedBox(width: 8),
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: _inputController,
                                builder: (_, value, _) {
                                  final hasDraft =
                                      value.text.trim().isNotEmpty ||
                                          ai.pendingAttachment != null;
                                  final canSend = ai.canChat &&
                                      !ai.isSending &&
                                      !ai.isProcessingAttachment;
                                  return InkWell(
                                    key: const ValueKey('our_ai_send_button'),
                                    onTap: canSend
                                        ? () => _handleSubmitted()
                                        : null,
                                    borderRadius: BorderRadius.circular(999),
                                    child: Opacity(
                                      opacity:
                                          (canSend && hasDraft) ? 1.0 : 0.45,
                                      child: Container(
                                        width: 42,
                                        height: 42,
                                        decoration: const BoxDecoration(
                                          gradient: AppColors.coupleGradient,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          Icons.send_rounded,
                                          color: AppColors.surfaceOf(context),
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    super.key,
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected ? accentColor : AppColors.textSecondaryOf(context),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isSelected ? accentColor : AppColors.textSecondaryOf(context),
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChatState extends StatelessWidget {
  const _EmptyChatState({
    required this.isShared,
    required this.viewerName,
  });

  final bool isShared;
  final String viewerName;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.borderOf(context)),
            boxShadow: AppColors.softCardShadow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: const BoxDecoration(
                  gradient: AppColors.softPastelGradient,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isShared
                      ? Icons.favorite_rounded
                      : Icons.auto_awesome_rounded,
                  color: isShared
                      ? AppColors.primaryBlue
                      : AppColors.primaryPink,
                  size: 26,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isShared
                    ? 'Chat Compartilhado do Casal'
                    : 'Chat Individual de $viewerName',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isShared
                    ? 'Vocês dois podem conversar aqui em tempo real. Quando quiserem ajuda com finanças, metas ou folgas conjuntas, ative "Chamar OUR AI" ou mencione @ourai.'
                    : 'Aqui suas mensagens e memórias privadas ficam protegidas só para você, usando também os dados compartilhados do casal como apoio.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoCoupleSpaceState extends StatelessWidget {
  const _NoCoupleSpaceState({required this.onGoHome});

  final VoidCallback onGoHome;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.borderOf(context)),
            boxShadow: AppColors.softCardShadow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.diversity_1_rounded,
                color: AppColors.primaryPink,
                size: 38,
              ),
              const SizedBox(height: 12),
              Text(
                'Espaço do Casal necessário',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Crie ou entre no Espaço do Casal pela tela Início para ativar a sincronização individual e compartilhada da OUR AI.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryPink,
                ),
                onPressed: onGoHome,
                child: const Text('Ir para Início'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickPromptPill extends StatelessWidget {
  const _QuickPromptPill({
    required this.label,
    required this.isBlue,
    required this.onTap,
  });

  final String label;
  final bool isBlue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = isBlue ? AppColors.badgeBlueOf(context) : AppColors.badgePinkOf(context);
    final accent = isBlue ? AppColors.primaryBlue : AppColors.primaryPink;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: accent.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome_rounded, size: 13, color: accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
