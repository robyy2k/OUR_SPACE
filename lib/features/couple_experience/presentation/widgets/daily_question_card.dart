import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../data/models/daily_question_model.dart';
import '../../data/models/special_date_model.dart';

/// Cartão compacto da Pergunta Diária do Casal (Daily Question) na Home.
///
/// Garante sigilo mútuo: enquanto apenas um integrante respondeu, o outro vê
/// apenas que o par já respondeu ("responda para revelar!"), nunca o texto.
/// Quando ambos respondem, as duas respostas são reveladas simultaneamente.
class DailyQuestionHomeCard extends StatelessWidget {
  const DailyQuestionHomeCard({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  Color _categoryAccentColor(DailyQuestionCategory category) {
    switch (category) {
      case DailyQuestionCategory.leve:
        return AppColors.primaryBlue;
      case DailyQuestionCategory.romantica:
        return AppColors.primaryPink;
      case DailyQuestionCategory.profunda:
        return AppColors.successMint;
      case DailyQuestionCategory.intima:
        return AppColors.warningAmber;
    }
  }

  IconData _categoryIcon(DailyQuestionCategory category) {
    switch (category) {
      case DailyQuestionCategory.leve:
        return Icons.wb_sunny_outlined;
      case DailyQuestionCategory.romantica:
        return Icons.favorite_border_rounded;
      case DailyQuestionCategory.profunda:
        return Icons.auto_awesome_outlined;
      case DailyQuestionCategory.intima:
        return Icons.local_fire_department_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;

    return ListenableBuilder(
      listenable: Listenable.merge([controller, exp]),
      builder: (context, _) {
        final viewer = controller.activeViewer;
        final partner = controller.companionViewer;
        final view = exp.currentDailyQuestionView(
          viewerUid: viewer.uid,
          partnerUid: partner.uid,
          viewerName: viewer.displayName,
          partnerName: partner.displayName,
        );
        final accent = _categoryAccentColor(view.category);
        final isDark = AppColors.isDark(context);

        return OurSpaceGlassCard(
          key: const ValueKey('daily_question_home_card'),
          padding: const EdgeInsets.all(15),
          useGradientBorder: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cabeçalho: selo Pergunta do Dia + Categoria + Histórico
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: AppColors.coupleGradient,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.forum_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Pergunta Diária do Casal',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimaryOf(context),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(
                                  alpha: isDark ? 0.22 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _categoryIcon(view.category),
                                    size: 11,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      view.category.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: accent,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.badgeBlueOf(context),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '+25 pts sintonia',
                                style: TextStyle(
                                  color: AppColors.accentBlueOf(context),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          view.isRevealed
                              ? 'Respostas reveladas de hoje!'
                              : 'Sigilo mútuo até os dois responderem',
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('daily_question_history_btn'),
                    tooltip: 'Histórico de perguntas',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showDailyQuestionHistorySheet(
                      context: context,
                      controller: controller,
                    ),
                    icon: Icon(
                      Icons.history_rounded,
                      size: 19,
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Texto da pergunta
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.elevatedSurfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderOf(context)),
                ),
                child: Text(
                  view.questionText,
                  key: const ValueKey('daily_question_text'),
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // Status de cada integrante
              Row(
                children: [
                  Expanded(
                    child: _PartnerAnswerStatusChip(
                      key: const ValueKey('daily_question_viewer_status'),
                      name: viewer.displayName,
                      hasAnswered: view.viewerHasAnswered,
                      accentColor: AppColors.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PartnerAnswerStatusChip(
                      key: const ValueKey('daily_question_partner_status'),
                      name: partner.displayName,
                      hasAnswered: view.partnerHasAnswered,
                      accentColor: AppColors.primaryPink,
                    ),
                  ),
                ],
              ),

              // Banner de sigilo quando apenas 1 respondeu
              if (!view.isRevealed &&
                  (view.partnerHasAnswered || view.viewerHasAnswered)) ...[
                const SizedBox(height: 10),
                Container(
                  key: const ValueKey('daily_question_secrecy_banner'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.softPinkOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.primaryPink.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 16,
                        color: AppColors.primaryPink,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          view.partnerHasAnswered && !view.viewerHasAnswered
                              ? 'Seu par já respondeu — responda para revelar!'
                              : 'Sua resposta está guardada em sigilo. Aguardando ${partner.displayName} responder para revelar!',
                          style: TextStyle(
                            color: AppColors.textPrimaryOf(context),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Respostas reveladas quando AMBOS responderam
              if (view.isRevealed) ...[
                const SizedBox(height: 12),
                Container(
                  key: const ValueKey('daily_question_revealed_box'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.softBlueOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primaryBlue.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _RevealedAnswerTile(
                        authorName: viewer.displayName,
                        answerText: view.viewerAnswerText ?? '',
                        accentColor: AppColors.primaryBlue,
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Divider(height: 1),
                      ),
                      _RevealedAnswerTile(
                        authorName: partner.displayName,
                        answerText: view.partnerAnswerText ?? '',
                        accentColor: AppColors.primaryPink,
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // Ações: Responder/Editar, Pular pergunta e Consentimento de perguntas íntimas
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('daily_question_answer_btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => showDailyQuestionAnswerSheet(
                      context: context,
                      controller: controller,
                    ),
                    icon: Icon(
                      view.viewerHasAnswered
                          ? Icons.edit_note_rounded
                          : Icons.send_rounded,
                      size: 16,
                    ),
                    label: Text(
                      view.viewerHasAnswered
                          ? 'Editar resposta'
                          : 'Responder agora',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (!view.isRevealed && view.remainingSkips > 0)
                    OutlinedButton.icon(
                      key: const ValueKey('daily_question_skip_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimaryOf(context),
                        visualDensity: VisualDensity.compact,
                        side: BorderSide(color: AppColors.borderOf(context)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        try {
                          await exp.skipDailyQuestion(
                            actorUid: viewer.uid,
                            partnerUid: partner.uid,
                          );
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  e.toString().replaceFirst('Bad state: ', ''),
                                ),
                              ),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.shuffle_rounded, size: 15),
                      label: Text(
                        'Pular (${view.remainingSkips})',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  InkWell(
                    key: const ValueKey('daily_question_intimate_consent_btn'),
                    borderRadius: BorderRadius.circular(999),
                    onTap: () async {
                      try {
                        await exp.setIntimateQuestionsConsent(
                          actorUid: viewer.uid,
                          partnerUid: partner.uid,
                          allow: !view.viewerConsentedIntimate,
                        );
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                e.toString().replaceFirst('Bad state: ', ''),
                              ),
                            ),
                          );
                        }
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: view.isIntimateUnlockedForCouple
                            ? AppColors.warningAmber.withValues(alpha: 0.16)
                            : AppColors.elevatedSurfaceOf(context),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: view.viewerConsentedIntimate
                              ? AppColors.warningAmber.withValues(alpha: 0.6)
                              : AppColors.borderOf(context),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            view.isIntimateUnlockedForCouple
                                ? Icons.local_fire_department_rounded
                                : Icons.lock_person_outlined,
                            size: 13,
                            color: view.viewerConsentedIntimate
                                ? AppColors.warningAmber
                                : AppColors.textSecondaryOf(context),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              view.isIntimateUnlockedForCouple
                                  ? 'Íntimas: Ativas (2/2)'
                                  : view.viewerConsentedIntimate
                                      ? 'Íntimas: Aguardando par (1/2)'
                                      : 'Íntimas: Desativadas',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textSecondaryOf(context),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PartnerAnswerStatusChip extends StatelessWidget {
  const _PartnerAnswerStatusChip({
    super.key,
    required this.name,
    required this.hasAnswered,
    required this.accentColor,
  });

  final String name;
  final bool hasAnswered;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurfaceOf(context),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: hasAnswered
              ? accentColor.withValues(alpha: 0.5)
              : AppColors.borderOf(context),
        ),
      ),
      child: Row(
        children: [
          Icon(
            hasAnswered
                ? Icons.check_circle_rounded
                : Icons.hourglass_bottom_rounded,
            size: 14,
            color: hasAnswered
                ? accentColor
                : AppColors.textSecondaryOf(context),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              hasAnswered ? '$name respondeu' : '$name pendente',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RevealedAnswerTile extends StatelessWidget {
  const _RevealedAnswerTile({
    required this.authorName,
    required this.answerText,
    required this.accentColor,
  });

  final String authorName;
  final String answerText;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: accentColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              authorName,
              style: TextStyle(
                color: accentColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          answerText,
          style: TextStyle(
            color: AppColors.textPrimaryOf(context),
            fontSize: 13,
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

/// Modal para responder ou atualizar a resposta da Pergunta Diária.
Future<void> showDailyQuestionAnswerSheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
}) async {
  final exp = controller.coupleExperienceController;
  final viewer = controller.activeViewer;
  final partner = controller.companionViewer;
  final currentView = exp.currentDailyQuestionView(
    viewerUid: viewer.uid,
    partnerUid: partner.uid,
    viewerName: viewer.displayName,
    partnerName: partner.displayName,
  );

  final textController = TextEditingController(
    text: currentView.viewerAnswerText ?? '',
  );
  bool isSaving = false;
  String? errorMessage;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                6,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sua resposta de hoje',
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(ctx),
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    currentView.questionText,
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(ctx),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Sua resposta fica em sigilo até que ${partner.displayName} também responda.',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(ctx),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const ValueKey('daily_question_answer_input'),
                    controller: textController,
                    maxLines: 4,
                    minLines: 2,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      hintText: 'Escreva com carinho o que você pensa...',
                    ),
                  ),
                  if (errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMessage!,
                      style: const TextStyle(
                        color: AppColors.alertCoral,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed:
                            isSaving ? null : () => Navigator.of(ctx).pop(),
                        child: const Text('Cancelar'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        key: const ValueKey('daily_question_submit_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: isSaving
                            ? null
                            : () async {
                                final text = textController.text.trim();
                                if (text.isEmpty) {
                                  setModalState(() {
                                    errorMessage =
                                        'Escreva sua resposta antes de salvar.';
                                  });
                                  return;
                                }
                                setModalState(() {
                                  isSaving = true;
                                  errorMessage = null;
                                });
                                try {
                                  final alreadyAwarded = exp
                                      .currentDailyQuestionSession(
                                        viewerUid: viewer.uid,
                                        partnerUid: partner.uid,
                                      )
                                      .pointsAwarded;
                                  final updatedSession =
                                      await exp.submitDailyQuestionAnswer(
                                    actorUid: viewer.uid,
                                    actorName: viewer.displayName,
                                    partnerUid: partner.uid,
                                    answerText: text,
                                  );
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                  if (!alreadyAwarded &&
                                      updatedSession.pointsAwarded &&
                                      context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          '💬 Pergunta do Dia concluída juntos! +25 pts de sintonia ✨',
                                        ),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  final msg = e
                                      .toString()
                                      .replaceFirst('Bad state: ', '');
                                  if (ctx.mounted) {
                                    setModalState(() {
                                      isSaving = false;
                                      errorMessage = msg;
                                    });
                                  }
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(msg)),
                                    );
                                  }
                                }
                              },
                        icon: const Icon(Icons.lock_clock_rounded, size: 16),
                        label: const Text('Salvar resposta'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Modal com o histórico de Perguntas Diárias respondidas pelo casal.
Future<void> showDailyQuestionHistorySheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
}) async {
  final exp = controller.coupleExperienceController;
  final viewer = controller.activeViewer;
  final partner = controller.companionViewer;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.68,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (ctx, scrollController) {
          final history = exp.dailyQuestionHistoryFor(
            viewerUid: viewer.uid,
            partnerUid: partner.uid,
            viewerName: viewer.displayName,
            partnerName: partner.displayName,
          );

          return Padding(
            key: const ValueKey('daily_question_history_sheet'),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Histórico de Perguntas Diárias',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(ctx),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Memórias das conversas diárias do casal. Respostas pendentes permanecem em sigilo até ambos responderem.',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(ctx),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: history.isEmpty
                      ? Center(
                          child: Text(
                            'Nenhuma pergunta respondida ainda.\nResponda à pergunta de hoje para inaugurar o histórico!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(ctx),
                              fontSize: 13,
                            ),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          itemCount: history.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (ctx, index) {
                            final item = history[index];
                            final parsedDate =
                                CivilDateUtils.parseIso(item.dateKey);
                            final dateLabel = parsedDate != null
                                ? CivilDateUtils.formatBr(parsedDate)
                                : item.dateKey;

                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.elevatedSurfaceOf(ctx),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.borderOf(ctx),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        dateLabel,
                                        style: const TextStyle(
                                          color: AppColors.primaryBlue,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '• ${item.category.label}',
                                        style: TextStyle(
                                          color: AppColors.textSecondaryOf(ctx),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const Spacer(),
                                      Icon(
                                        item.isRevealed
                                            ? Icons.lock_open_rounded
                                            : Icons.lock_outline_rounded,
                                        size: 15,
                                        color: item.isRevealed
                                            ? AppColors.successMint
                                            : AppColors.primaryPink,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    item.questionText,
                                    style: TextStyle(
                                      color: AppColors.textPrimaryOf(ctx),
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  if (item.isRevealed) ...[
                                    _RevealedAnswerTile(
                                      authorName: item.viewerName,
                                      answerText: item.viewerAnswerText ?? '',
                                      accentColor: AppColors.primaryBlue,
                                    ),
                                    const Padding(
                                      padding:
                                          EdgeInsets.symmetric(vertical: 6),
                                      child: Divider(height: 1),
                                    ),
                                    _RevealedAnswerTile(
                                      authorName: item.partnerName,
                                      answerText: item.partnerAnswerText ?? '',
                                      accentColor: AppColors.primaryPink,
                                    ),
                                  ] else ...[
                                    Text(
                                      item.viewerHasAnswered
                                          ? 'Sua resposta: "${item.viewerAnswerText}"\n(Aguardando ${item.partnerName} responder para revelar a dele(a).)'
                                          : '${item.partnerName} já respondeu — responda a pergunta desse dia para revelar!',
                                      style: TextStyle(
                                        color: AppColors.textSecondaryOf(ctx),
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
