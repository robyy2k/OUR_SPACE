import 'package:flutter/material.dart';
import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme_controller.dart';
import '../../../../core/utils/platform_runtime.dart';
import '../../../../core/widgets/audit_detail_sheet.dart';
import '../../../../core/widgets/christmas_accents.dart';
import '../../../../core/widgets/couple_avatar_widget.dart';
import '../../../../core/widgets/couple_profiles_bar.dart';
import '../../../../core/widgets/demo_mode_banner.dart';
import '../../../../core/widgets/floral_decorations.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../../../core/widgets/our_space_logo.dart';
import '../../../../core/widgets/theme_welcome_dialog.dart';
import '../../../../core/widgets/scope_badge.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../auth_and_profile/presentation/screens/couple_account_screen.dart';
import '../../../communication/presentation/screens/couple_chat_screen.dart';
import '../../../communication/presentation/screens/notifications_center_screen.dart';
import '../../../couple_experience/data/models/daily_vibe_model.dart';
import '../../../couple_experience/data/models/routine_status_model.dart';
import '../../../couple_experience/presentation/widgets/flash_challenge_card.dart';
import '../../../couple_experience/presentation/widgets/soundtrack_card.dart';
import '../../../couple_experience/presentation/widgets/sync_level_sheet.dart';
import '../../../couple_experience/data/models/home_layout_config_model.dart';
import '../../../couple_experience/presentation/screens/experiences_and_activities_screen.dart';
import '../../../couple_experience/presentation/screens/memories_and_timeline_screen.dart';
import '../../../couple_experience/presentation/screens/partner_guide_screen.dart';
import '../../../couple_experience/presentation/screens/shared_lists_screen.dart';
import '../../../couple_experience/presentation/screens/wishlist_screen.dart';
import '../../../couple_experience/presentation/widgets/days_together_card.dart';
import '../../../couple_experience/presentation/widgets/home_customize_sheet.dart';
import '../../../couple_experience/presentation/widgets/special_dates_sheet.dart';
import '../../../goals/data/models/detailed_goal_model.dart';
import '../../../goals/presentation/widgets/goal_detail_and_contributions_sheet.dart';
import '../../../planning/data/models/encounter_evaluation_model.dart';
import '../../../planning/data/services/couple_routine_status_service.dart';
import '../../../planning/data/services/encounter_theme_service.dart';
import '../../../planning/presentation/widgets/planning_modals_and_sheets.dart';

/// Dashboard Principal (Início) com estética clara, floral discreta, medalhão
/// circular central e cards brancos suaves.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _obscureBalances = false;
  int _medallionMode = 0; // 0 = Próximo Encontro/Folga, 1 = Saldo do Casal

  String _greetingMessage() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Bom dia';
    if (hour < 18) return 'Boa tarde';
    return 'Boa noite';
  }

  String _formatCurrency(double value) {
    if (_obscureBalances) return 'R\$ •••••';
    final isNegative = value < 0;
    final absVal = value.abs().toStringAsFixed(2).replaceAll('.', ',');
    return '${isNegative ? '- ' : ''}R\$ $absVal';
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final goals = controller.visibleGoals;
    final events = controller.visibleEvents;
    final activities = controller.visibleActivities;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            // Ornamento floral discreto no canto superior direito
            const Positioned(
              top: 0,
              right: -8,
              child: TopRightFloralHeader(width: 175, height: 74),
            ),

            LayoutBuilder(
              builder: (context, constraints) {
                final horizontalPadding =
                    constraints.maxWidth > 600 ? 28.0 : 18.0;

                return ListenableBuilder(
                  listenable: Listenable.merge([
                    controller.coupleExperienceController,
                    controller.communicationController,
                  ]),
                  builder: (context, _) {
                    final homeLayout = controller.coupleExperienceController
                        .homeLayoutFor(controller.activeViewer.uid);
                    final unreadChatCount = controller.communicationController
                        .unreadMessagesCountFor(controller.activeViewer.uid);
                    final unreadNotifCount = controller.communicationController
                        .unreadNotificationsCountFor(
                          controller.activeViewer.uid,
                        );
                    final isWideDesktop = constraints.maxWidth >= 840;
                    final rightColumnMaxWidth = isWideDesktop
                        ? ((constraints.maxWidth.clamp(840.0, 1160.0) -
                                    horizontalPadding * 2 -
                                    24) *
                                7 /
                                12)
                            .toDouble()
                        : constraints.maxWidth;

                    final headerWidgets = <Widget>[
                    // Cabeçalho limpo com Saudação e Ícones Compactos
                    Row(
                      children: [
                        const OurSpaceLogo(size: 36),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'OUR SPACE',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              Text(
                                '${_greetingMessage()} • ${controller.activeViewer.displayName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('pulse_touch_btn'),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(5),
                          constraints: const BoxConstraints(
                            minWidth: 31,
                            minHeight: 31,
                          ),
                          tooltip: 'Toque Fantasma: Pensando em você',
                          onPressed: () =>
                              triggerPulseTouchAction(context, controller),
                          icon: Icon(
                            Icons.favorite_rounded,
                            color: AppColors.accentPinkOf(context),
                            size: 18,
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('header_couple_chat_button'),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(5),
                          constraints: const BoxConstraints(
                            minWidth: 31,
                            minHeight: 31,
                          ),
                          tooltip: 'Chat do Casal',
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    CoupleChatScreen(controller: controller),
                              ),
                            );
                          },
                          icon: Badge(
                            isLabelVisible: unreadChatCount > 0,
                            label: Text('$unreadChatCount'),
                            child: const Icon(
                              Icons.chat_bubble_outline_rounded,
                              color: AppColors.primaryBlue,
                              size: 18,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('header_notifications_button'),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(5),
                          constraints: const BoxConstraints(
                            minWidth: 31,
                            minHeight: 31,
                          ),
                          tooltip: 'Notificações',
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => NotificationsCenterScreen(
                                  controller: controller,
                                ),
                              ),
                            );
                          },
                          icon: Badge(
                            isLabelVisible: unreadNotifCount > 0,
                            label: Text('$unreadNotifCount'),
                            child: const Icon(
                              Icons.notifications_outlined,
                              color: AppColors.primaryPink,
                              size: 18,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('theme_mode_toggle_btn'),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(5),
                          constraints: const BoxConstraints(
                            minWidth: 31,
                            minHeight: 31,
                          ),
                          tooltip: 'Escolher visual do app',
                          onPressed: () {
                            if (isRunningInFlutterTest) {
                              AppThemeController.instance
                                  .toggleLightDark(context);
                            } else {
                              showThemeWelcomeDialog(context);
                            }
                          },
                          icon: Icon(
                            AppColors.isChristmas(context)
                                ? Icons.park_rounded
                                : (AppColors.isDark(context)
                                    ? Icons.light_mode_rounded
                                    : Icons.dark_mode_outlined),
                            color: AppColors.isChristmas(context)
                                ? AppColors.christmasGold
                                : (AppColors.isDark(context)
                                    ? AppColors.primaryPink
                                    : AppColors.textPrimaryOf(context)),
                            size: 18,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(5),
                          constraints: const BoxConstraints(
                            minWidth: 31,
                            minHeight: 31,
                          ),
                          tooltip: _obscureBalances
                              ? 'Mostrar valores'
                              : 'Ocultar valores',
                          onPressed: () {
                            setState(() {
                              _obscureBalances = !_obscureBalances;
                            });
                          },
                          icon: Icon(
                            _obscureBalances
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: AppColors.textPrimaryOf(context),
                            size: 18,
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('header_account_button'),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          tooltip: 'Conta & Espaço do Casal',
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => CoupleAccountScreen(
                                  controller: controller,
                                ),
                              ),
                            );
                          },
                          icon: CoupleAvatarWidget(
                            cacheKey: 'home_header_${controller.activeViewer.uid}',
                            initials: controller.activeViewer.initials,
                            avatarBase64: controller.activeViewer.avatarBase64,
                            radius: 15,
                            isBlueTheme: controller.activeViewer.isBlueTheme,
                            showLuminousFrame: controller
                                .coupleExperienceController
                                .syncLevel
                                .hasAvatarFrames,
                            accentColor: controller.isAuthenticated
                                ? AppColors.primaryBlue
                                : AppColors.primaryPink,
                            backgroundColor: controller.isAuthenticated
                                ? AppColors.softBlueOf(context)
                                : AppColors.softPinkOf(context),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // 1. Banner compacto apenas se deslogado ou espaço incompleto (nunca mostra status técnico Firebase)
                    if (!(controller.isAuthenticated &&
                        (controller.coupleSpace?.isComplete ?? false))) ...[
                      DemoModeBanner(controller: controller),
                      const SizedBox(height: 12),
                    ],
                    ];

                    final leftWidgets = <Widget>[
                    // 2. Identificação dos dois perfis
                    CoupleProfilesBar(controller: controller),
                    const SizedBox(height: 10),
                    _SyncLevelProgressPill(controller: controller),
                    const SizedBox(height: 14),

                    // 2B. Cards Visuais de Status ao Vivo (Seção 3: Azul & Rosa)
                    _CoupleLiveStatusRow(
                      controller: controller,
                      blueStatus: controller.bluePartnerStatus,
                      pinkStatus: controller.pinkPartnerStatus,
                    ),

                    // 2B-bis. Detector de Clima & Modo "Noite Leve" (v1.2.0)
                    _LightNightModeDetectorBanner(controller: controller),

                    // 2C. Cartão em Destaque "Como foi nosso encontro?" (PARTE 2)
                    // Fica logo abaixo dos cards de status e próximo ao medalhão
                    // do próximo encontro; permanece visível até um novo encontro
                    // terminar e ter sua avaliação criada.
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: controller.latestEncounterEvaluation == null
                          ? const SizedBox.shrink(
                              key: ValueKey('no_encounter_eval_home_card'),
                            )
                          : Padding(
                              key: ValueKey(
                                'eval_home_${controller.latestEncounterEvaluation!.request.id}_${controller.latestEncounterEvaluation!.request.normalizedSubmittedUids.length}_${controller.latestEncounterEvaluation!.isCompletedByBoth}_${controller.latestEncounterEvaluation!.hasUnlockedPartnerDetails}',
                              ),
                              padding: const EdgeInsets.only(top: 16),
                              child: _EncounterEvaluationHomeCard(
                                controller: controller,
                                summary: controller.latestEncounterEvaluation!,
                              ),
                            ),
                    ),

                    const SizedBox(height: 18),

                    // 3. Medalhão Circular Central Temático (Contagem Regressiva / Saldo do Casal)
                    Center(
                      child: GestureDetector(
                        key: const ValueKey('home_encounter_medallion'),
                        onTap: () {
                          setState(() {
                            _medallionMode = _medallionMode == 0 ? 1 : 0;
                          });
                        },
                        child: Builder(
                          builder: (context) {
                            final nextEnc = controller.nextSharedEncounter;
                            final avail = controller.availabilityReport;
                            final encTheme = controller.nextEncounterTheme;
                            final bool showThemedCountdown =
                                _medallionMode == 0 && nextEnc != null;

                            return ChristmasBallonAccent(
                              showBorder: false,
                              topLeftEmoji: '🎄',
                              topRightEmoji: '❄️',
                              child: FloralHeroMedallion(
                                key: ValueKey(
                                  'medallion_theme_${showThemedCountdown ? encTheme.type.name : "balance_or_default"}',
                                ),
                              size: 222,
                              themeSpec: showThemedCountdown
                                  ? encTheme
                                  : EncounterThemeSpec.defaultRomantic,
                              showThemeMotif: showThemedCountdown,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 260),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                child: Column(
                                  key: ValueKey(
                                    'medallion_mode_${_medallionMode}_${nextEnc?.event.id ?? "none"}_${encTheme.type.name}',
                                  ),
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (_medallionMode == 0) ...[
                                      if (nextEnc != null) ...[
                                        Container(
                                          key: const ValueKey(
                                            'medallion_theme_badge',
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                encTheme.badgeBackgroundOf(AppColors.isDark(context)),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: encTheme.ringColorOf(AppColors.isDark(context))
                                                  .withValues(alpha: 0.45),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                encTheme.headerEmojiStrip,
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                encTheme.label,
                                                style: TextStyle(
                                                  color:
                                                      encTheme.accentTextOf(AppColors.isDark(context)),
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          nextEnc.isInProgress
                                              ? '♥'
                                              : '${nextEnc.daysRemaining}',
                                          style: TextStyle(
                                            color: nextEnc.isInProgress
                                                ? encTheme.accentTextOf(AppColors.isDark(context))
                                                : AppColors.textPrimaryOf(context),
                                            fontSize: 40,
                                            fontWeight: FontWeight.w500,
                                            height: 1.0,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                          ),
                                          child: Text(
                                            nextEnc.countdownHeadline,
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: encTheme.accentTextOf(AppColors.isDark(context)),
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              height: 1.18,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                          ),
                                          child: Text(
                                            '${nextEnc.event.title} ${encTheme.accentEmoji}',
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: AppColors.textPrimaryOf(context),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ] else ...[
                                        Text(
                                          avail.daysUntilNextCommonDayOff !=
                                                  null
                                              ? '${avail.daysUntilNextCommonDayOff}'
                                              : '—',
                                          style: TextStyle(
                                            color: AppColors.textPrimaryOf(context),
                                            fontSize: 44,
                                            fontWeight: FontWeight.w400,
                                            height: 1.0,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          avail.daysUntilNextCommonDayOff !=
                                                  null
                                              ? (avail.daysUntilNextCommonDayOff ==
                                                      0
                                                  ? 'Hoje é folga\nem comum!'
                                                  : 'dias até a próxima\nfolga conjunta')
                                              : 'Agende o próximo\nencontro do casal',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: AppColors.textPrimaryOf(context),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            height: 1.25,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          avail.nextAvailableDateSlot != null
                                              ? 'Janela livre em ${avail.hoursUntilNextAvailableDateSlot ?? 0}h'
                                              : 'Toque para ver saldo',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: AppColors.primaryPink,
                                            fontSize: 11.0,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ] else ...[
                                      Text(
                                        'Saldo do Casal',
                                        style: TextStyle(
                                          color: AppColors.textSecondaryOf(context),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          _formatCurrency(
                                            controller.sharedBalance,
                                          ),
                                          style: TextStyle(
                                            color: AppColors.textPrimaryOf(context),
                                            fontSize: 26,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      const Text(
                                        'Toque para ver o próximo\nencontro do casal',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: AppColors.primaryBlue,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        _DotIndicator(
                                          isActive: _medallionMode == 0,
                                        ),
                                        const SizedBox(width: 6),
                                        _DotIndicator(
                                          isActive: _medallionMode == 1,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            );
                          },
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    // 3B. Contador de Dias Juntos & Próximo Marco (Etapa 2)
                    DaysTogetherCard(controller: controller),
                    const SizedBox(height: 12),
                    FlashChallengeCard(controller: controller),
                    const SizedBox(height: 12),
                    SoundtrackCard(controller: controller),
                    const SizedBox(height: 16),
                    ];

                    final rightWidgets = <Widget>[
                    // Barra de personalização da Home Modular (Etapa 2)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'PAINEL DO CASAL',
                            style: TextStyle(
                              color: AppColors.textSecondaryOf(context),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('open_home_customize_btn'),
                          tooltip: 'Personalizar painel',
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          onPressed: () => showHomeCustomizeSheet(
                            context: context,
                            controller: controller,
                          ),
                          icon: const Icon(
                            Icons.tune_rounded,
                            size: 17,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Grade Modular Personalizável (lazy no ListView; 1 e 2 colunas responsivas)
                    ..._buildModularHomeRows(
                      context: context,
                      controller: controller,
                      layout: homeLayout,
                      maxWidth: rightColumnMaxWidth,
                      goals: goals,
                      events: events,
                      activities: activities,
                    ),
                    ];

                    if (isWideDesktop) {
                      return SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          16,
                          horizontalPadding,
                          28,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1160),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ...headerWidgets,
                                const SizedBox(height: 4),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 5,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: leftWidgets,
                                      ),
                                    ),
                                    const SizedBox(width: 24),
                                    Expanded(
                                      flex: 7,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: rightWidgets,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }

                    return ListView(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        12,
                        horizontalPadding,
                        28,
                      ),
                      children: [
                        ...headerWidgets,
                        ...leftWidgets,
                        ...rightWidgets,
                      ],
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildModularHomeRows({
    required BuildContext context,
    required CoupleWorkspaceController controller,
    required HomeLayoutConfig layout,
    required double maxWidth,
    required List<GoalItem> goals,
    required List<PlanningEventItem> events,
    required List<ActivityLogItem> activities,
  }) {
    final visible = layout.visibleDefinitions;
    if (visible.isEmpty) {
      return [
        _EmptyWhiteStateCard(
          message: 'Todos os cartões modulares estão ocultos no momento.',
          actionLabel: 'Restaurar padrão',
          onTap: () => controller.coupleExperienceController
              .resetHomeLayoutToDefault(userUid: controller.activeViewer.uid),
        ),
      ];
    }

    final allowTwoColumns = maxWidth >= 360;
    final rows = <Widget>[];
    int i = 0;

    while (i < visible.length) {
      final current = visible[i];
      final hasNextHalf = allowTwoColumns &&
          layout.widthFor(current.id) == HomeCardWidth.half &&
          i + 1 < visible.length &&
          layout.widthFor(visible[i + 1].id) == HomeCardWidth.half;

      if (hasNextHalf) {
        final next = visible[i + 1];
        rows.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: KeyedSubtree(
                  key: ValueKey('modular_slot_${current.id.id}'),
                  child: _buildModularCard(
                    context: context,
                    id: current.id,
                    controller: controller,
                    goals: goals,
                    events: events,
                    activities: activities,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: KeyedSubtree(
                  key: ValueKey('modular_slot_${next.id.id}'),
                  child: _buildModularCard(
                    context: context,
                    id: next.id,
                    controller: controller,
                    goals: goals,
                    events: events,
                    activities: activities,
                  ),
                ),
              ),
            ],
          ),
        );
        i += 2;
      } else {
        rows.add(
          KeyedSubtree(
            key: ValueKey('modular_slot_${current.id.id}'),
            child: _buildModularCard(
              context: context,
              id: current.id,
              controller: controller,
              goals: goals,
              events: events,
              activities: activities,
            ),
          ),
        );
        i += 1;
      }

      if (i < visible.length) {
        rows.add(const SizedBox(height: 16));
      }
    }

    return rows;
  }

  Widget _buildModularCard({
    required BuildContext context,
    required HomeCardId id,
    required CoupleWorkspaceController controller,
    required List<GoalItem> goals,
    required List<PlanningEventItem> events,
    required List<ActivityLogItem> activities,
  }) {
    switch (id) {
      case HomeCardId.financeSummary:
        return ChristmasBallonAccent(
          topLeftEmoji: '🎄',
          topRightEmoji: '✨',
          child: _FinancialSummaryWhiteCard(
            controller: controller,
            formatCurrency: _formatCurrency,
            onNavigateToFinance: () => controller.setTabIndex(1),
          ),
        );
      case HomeCardId.planningDayOff:
        return ChristmasBallonAccent(
          topLeftEmoji: '❄️',
          topRightEmoji: '✨',
          child: _FloatingCalendarHighlightCard(
            controller: controller,
            isDemoMode: controller.showDemoData,
            onNavigateToPlanning: () => controller.setTabIndex(3),
          ),
        );
      case HomeCardId.specialDates:
        return SpecialDatesHomeCard(controller: controller);
      case HomeCardId.partnerGuide:
        return PartnerGuideHomeCard(controller: controller);
      case HomeCardId.sharedLists:
        return SharedListsHomeCard(controller: controller);
      case HomeCardId.wishlist:
        return WishlistHomeCard(controller: controller);
      case HomeCardId.memories:
        return MemoriesHomeCard(controller: controller);
      case HomeCardId.experiences:
        return ExperiencesHomeCard(controller: controller);
      case HomeCardId.goalsProgress:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: 'Metas em Andamento',
              subtitle: 'Progresso conjunto, próxima conquista e acumulado',
              icon: Icons.donut_large_rounded,
              actionLabel: 'Mostrar tudo',
              onActionTap: () => controller.setTabIndex(2),
            ),
            const SizedBox(height: 12),
            if (goals.isEmpty)
              _EmptyWhiteStateCard(
                message: 'Nenhuma meta carregada no estado limpo.',
                actionLabel: 'Ir para Metas',
                onTap: () => controller.setTabIndex(2),
              )
            else ...[
              OurSpaceGlassCard(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ACUMULADO EM METAS COMPARTILHADAS',
                                style: TextStyle(
                                  color: AppColors.textSecondaryOf(context),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _formatCurrency(
                                  controller.goalsDashboardSummary
                                      .totalAccumulatedInSharedGoals,
                                ),
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.softPinkOf(context),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${controller.goalsDashboardSummary.sharedInProgressGoals.length} compartilhada(s)',
                            style: const TextStyle(
                              color: AppColors.primaryPink,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (controller.goalsDashboardSummary.nextGoalToReach !=
                        null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Próxima conquista: ${controller.goalsDashboardSummary.nextGoalToReach!.title} '
                        '(${controller.goalsDashboardSummary.nextGoalToReach!.displayPercentage}%)',
                        style: const TextStyle(
                          color: AppColors.primaryBlue,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              ...controller.visibleDetailedGoals
                  .where((g) => !g.isArchived)
                  .take(4)
                  .map(
                    (goal) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _GoalCircularTile(
                        goal: goal,
                        controller: controller,
                        formatCurrency: _formatCurrency,
                      ),
                    ),
                  ),
            ],
          ],
        );
      case HomeCardId.upcomingEvents:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: 'Próximos Compromissos',
              subtitle: 'Encontros, rotina e agenda compartilhada',
              icon: Icons.calendar_today_rounded,
              actionLabel: 'Planejamento',
              onActionTap: () => controller.setTabIndex(3),
            ),
            const SizedBox(height: 12),
            if (events.isEmpty)
              _EmptyWhiteStateCard(
                message: 'Sem compromissos exibidos no estado limpo.',
                actionLabel: 'Abrir Agenda',
                onTap: () => controller.setTabIndex(3),
              )
            else
              ...events.map(
                (event) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _EventEditorialTile(
                    event: event,
                    controller: controller,
                  ),
                ),
              ),
          ],
        );
      case HomeCardId.recentActivities:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: 'Atividades Recentes',
              subtitle: 'Histórico com criador e última alteração',
              icon: Icons.history_rounded,
              actionLabel: 'OUR AI',
              onActionTap: () => controller.setTabIndex(4),
            ),
            const SizedBox(height: 12),
            if (activities.isEmpty)
              _EmptyWhiteStateCard(
                message: 'Nenhuma movimentação registrada ainda.',
                actionLabel: 'Ver Demo',
                onTap: controller.toggleDemoData,
              )
            else
              OurSpaceGlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < activities.length; i++) ...[
                      _ActivityEditorialRow(
                        item: activities[i],
                        controller: controller,
                      ),
                      if (i < activities.length - 1) const Divider(height: 20),
                    ],
                  ],
                ),
              ),
          ],
        );
    }
  }
}

class _DotIndicator extends StatelessWidget {
  const _DotIndicator({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: isActive ? 8 : 6,
      height: isActive ? 8 : 6,
      decoration: BoxDecoration(
        color: isActive ? AppColors.primaryPink : AppColors.badgePinkOf(context),
        shape: BoxShape.circle,
      ),
    );
  }
}

class _FinancialSummaryWhiteCard extends StatelessWidget {
  const _FinancialSummaryWhiteCard({
    required this.controller,
    required this.formatCurrency,
    required this.onNavigateToFinance,
  });

  final CoupleWorkspaceController controller;
  final String Function(double) formatCurrency;
  final VoidCallback onNavigateToFinance;

  @override
  Widget build(BuildContext context) {
    return OurSpaceGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  'Saldo Compartilhado do Casal',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: onNavigateToFinance,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    children: [
                      Text(
                        'Mostrar tudo',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: AppColors.textSecondaryOf(context),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            formatCurrency(controller.sharedBalance),
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontSize: 27,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _PastelBalancePill(
                  label: 'Individual (Azul)',
                  amountText: formatCurrency(controller.partnerABalance),
                  backgroundColor: AppColors.badgeBlueOf(context),
                  dotColor: AppColors.primaryBlue,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PastelBalancePill(
                  label: 'Individual (Rosa)',
                  amountText: formatCurrency(controller.partnerBBalance),
                  backgroundColor: AppColors.badgePinkOf(context),
                  dotColor: AppColors.primaryPink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PastelBalancePill extends StatelessWidget {
  const _PastelBalancePill({
    required this.label,
    required this.amountText,
    required this.backgroundColor,
    required this.dotColor,
  });

  final String label;
  final String amountText;
  final Color backgroundColor;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            amountText,
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingCalendarHighlightCard extends StatelessWidget {
  const _FloatingCalendarHighlightCard({
    required this.controller,
    required this.isDemoMode,
    required this.onNavigateToPlanning,
  });

  final CoupleWorkspaceController controller;
  final bool isDemoMode;
  final VoidCallback onNavigateToPlanning;

  String _shortDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final availability = controller.availabilityReport;
    final nextEncounter = controller.nextSharedEncounter;
    final nextOff = availability.nextCommonDayOff;
    final nextSlot = availability.nextAvailableDateSlot;
    final nextEvent = controller.nextUpcomingCommitment;
    final nextTask = controller.nextPendingTask;
    final weekEvents = controller.eventsForWeekOf(controller.currentLocalTime);
    final specialDates = controller.upcomingBirthdaysAndSpecialDates;

    final String mainHeadline;
    final String subHeadline;
    final String badgeDayText;

    if (nextEncounter != null) {
      mainHeadline =
          '${nextEncounter.countdownHeadline} ${nextEncounter.event.title}';
      subHeadline = nextEncounter.countdownSubtitle;
      badgeDayText = '${nextEncounter.event.eventDate.day}';
    } else if (nextOff != null) {
      final days = availability.daysUntilNextCommonDayOff ?? 0;
      mainHeadline = days == 0
          ? 'Folga Conjunta Hoje (${_shortDate(nextOff)})'
          : 'Próxima Folga em Comum: ${_shortDate(nextOff)} (em ${days}d)';
      subHeadline = nextSlot != null
          ? 'Janela livre: ${_shortDate(nextSlot.date)} (${nextSlot.window.formattedRange})'
          : '${availability.totalSharedDaysOffInMonth} folga(s) em comum neste mês';
      badgeDayText = '${nextOff.day}';
    } else {
      mainHeadline = 'Configure as folgas do casal em Planejamento';
      subHeadline =
          availability.missingScheduleMessage ??
          'Toque para marcar folgas no calendário ou agendar um encontro';
      badgeDayText = '${controller.currentLocalTime.day}';
    }

    return InkWell(
      onTap: onNavigateToPlanning,
      borderRadius: BorderRadius.circular(22),
      child: OurSpaceGlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nextEncounter != null
                            ? 'PRÓXIMO ENCONTRO & CONTAGEM REGRESSIVA'
                            : 'PRÓXIMA FOLGA CONJUNTA & ROTINA',
                        style: const TextStyle(
                          color: AppColors.primaryPink,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        mainHeadline,
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subHeadline,
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 12.0,
                        ),
                      ),
                      if (nextEncounter != null && nextOff != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Próxima folga em comum: ${_shortDate(nextOff)} (${availability.daysUntilNextCommonDayOff == 0 ? "hoje" : "em ${availability.daysUntilNextCommonDayOff}d"})',
                          style: const TextStyle(
                            color: AppColors.primaryBlue,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // Selo circular de calendário inspirado na 2ª tela de referência
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: AppColors.badgePinkOf(context),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x1AF078B5),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: AppColors.primaryPink.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: double.infinity,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: AppColors.primaryPink,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(7),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: Text(
                                badgeDayText,
                                style: TextStyle(
                                  color: AppColors.textPrimaryOf(context),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: AppColors.borderOf(context)),
            const SizedBox(height: 10),
            // Seção 8: Próximo compromisso, próxima tarefa pendente, resumo da semana e datas especiais
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _DashboardPlanningPill(
                  icon: Icons.event_rounded,
                  label: nextEvent != null
                      ? 'Próx. compromisso: ${nextEvent.title} (${_shortDate(nextEvent.eventDate)})'
                      : 'Sem compromissos pendentes',
                  color: AppColors.primaryPink,
                ),
                _DashboardPlanningPill(
                  icon: Icons.task_alt_rounded,
                  label: nextTask != null
                      ? 'Próx. tarefa: ${nextTask.title}'
                      : 'Tarefas em dia',
                  color: AppColors.primaryBlue,
                ),
                _DashboardPlanningPill(
                  icon: Icons.date_range_rounded,
                  label:
                      'Semana: ${weekEvents.length} evento(s) • ${controller.overdueTasks.length} atrasada(s)',
                  color: AppColors.textSecondaryOf(context),
                ),
                if (specialDates.isNotEmpty)
                  _DashboardPlanningPill(
                    icon: Icons.cake_rounded,
                    label:
                        'Data especial: ${specialDates.first.title} (${_shortDate(specialDates.first.eventDate)})',
                    color: AppColors.primaryPink,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardPlanningPill extends StatelessWidget {
  const _DashboardPlanningPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.softPinkCardOf(context),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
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
    );
  }
}

class _GoalCircularTile extends StatelessWidget {
  const _GoalCircularTile({
    required this.goal,
    required this.controller,
    required this.formatCurrency,
  });

  final DetailedGoalModel goal;
  final CoupleWorkspaceController controller;
  final String Function(double) formatCurrency;

  @override
  Widget build(BuildContext context) {
    final pct = goal.displayPercentage;
    final isBlue = goal.audit.ownerUid == CoupleWorkspaceController.partnerA.uid;
    final status = goal.visualStatus();

    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => GoalDetailAndContributionsSheet.show(
        context,
        controller: controller,
        goalId: goal.id,
      ),
      child: OurSpaceGlassCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            SoftCircularRingIndicator(
              progress: goal.clampedProgress,
              size: 58,
              strokeWidth: 6.5,
              activeColor: goal.accentColor,
              trackColor: isBlue ? AppColors.badgeBlueOf(context) : AppColors.badgePinkOf(context),
              centerChild: Text(
                '$pct%',
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Text(
                        goal.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      ScopeBadge(scope: goal.audit.visibility),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatCurrency(goal.currentAmount)} de ${formatCurrency(goal.targetAmount)} • ${status.label}',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${goal.deadlineLabel} • Últ. ed.: ${controller.resolveUserName(goal.audit.updatedBy)}',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EventEditorialTile extends StatelessWidget {
  const _EventEditorialTile({
    required this.event,
    required this.controller,
  });

  final PlanningEventItem event;
  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => showAuditDetailSheet(
        context: context,
        title: event.title,
        subtitle: event.locationOrNote,
        audit: event.audit,
        controller: controller,
      ),
      child: OurSpaceGlassCard(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.badgeBlueOf(context),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.favorite_border_rounded,
                color: AppColors.primaryBlue,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${event.dateTimeLabel} • ${event.locationOrNote}',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textSecondaryOf(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityEditorialRow extends StatelessWidget {
  const _ActivityEditorialRow({
    required this.item,
    required this.controller,
  });

  final ActivityLogItem item;
  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    final creator = controller.resolveUserName(item.audit.createdBy);
    final updater = controller.resolveUserName(item.audit.updatedBy);

    return InkWell(
      onTap: () => showAuditDetailSheet(
        context: context,
        title: item.actionTitle,
        subtitle: 'Módulo: ${item.moduleName}',
        audit: item.audit,
        controller: controller,
      ),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.badgePinkOf(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.check_circle_outline_rounded,
                size: 17,
                color: AppColors.primaryPink,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.actionTitle,
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Criado: $creator • Últ. alteração: $updater (${item.timeAgoLabel})',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ScopeBadge(scope: item.audit.visibility),
          ],
        ),
      ),
    );
  }
}

class _EmptyWhiteStateCard extends StatelessWidget {
  const _EmptyWhiteStateCard({
    required this.message,
    required this.actionLabel,
    required this.onTap,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OurSpaceGlassCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const Icon(
            Icons.auto_awesome_outlined,
            color: AppColors.primaryPink,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onTap,
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

class _LightNightModeDetectorBanner extends StatelessWidget {
  const _LightNightModeDetectorBanner({required this.controller});

  final CoupleWorkspaceController controller;

  bool _isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;
    final blueVibe = exp.dailyVibeFor(controller.bluePartnerProfile.uid);
    final pinkVibe = exp.dailyVibeFor(controller.pinkPartnerProfile.uid);
    if (blueVibe == null || pinkVibe == null) {
      return const SizedBox.shrink();
    }

    final now = DateTime.now();
    if (!_isSameCalendarDay(blueVibe.updatedAt, now) ||
        !_isSameCalendarDay(pinkVibe.updatedAt, now)) {
      return const SizedBox.shrink();
    }

    final blueHeavy = DailyMoodOption.fromKey(blueVibe.moodKey).isHeavyMood;
    final pinkHeavy = DailyMoodOption.fromKey(pinkVibe.moodKey).isHeavyMood;
    if (!blueHeavy || !pinkHeavy) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        key: const ValueKey('light_night_mode_banner'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.elevatedSurfaceOf(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppColors.accentPinkOf(context).withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.nights_stay_rounded,
                  size: 18,
                  color: AppColors.accentPinkOf(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Plano Noite Leve sugerido ✨',
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Vocês dois marcaram um dia puxado hoje. Que tal desacelerar sem cobrança de tarefas?',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () async {
                    await controller.communicationController.sendMessage(
                      text:
                          'Ei amor, vi que hoje foi puxado pra nós dois. Vamos fazer uma Noite Leve sem cobranças hoje? 🫂💜',
                      senderUid: controller.activeViewer.uid,
                      senderName: controller.activeViewer.displayName,
                      recipientUid: controller.companionViewer.uid,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Mensagem carinhosa enviada no Chat!'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.favorite_rounded, size: 15),
                  label: const Text('Enviar carinho'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    controller.setTabIndex(4);
                  },
                  icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                  label: const Text('Sugestão na OUR AI'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RoutineStatusPill extends StatelessWidget {
  const _RoutineStatusPill({
    required this.memberUid,
    required this.routine,
    required this.isCurrentUser,
    required this.themeColor,
    this.onSelectRoutine,
  });

  final String memberUid;
  final PartnerRoutineStatus? routine;
  final bool isCurrentUser;
  final Color themeColor;
  final void Function(PartnerRoutineStatus status)? onSelectRoutine;

  @override
  Widget build(BuildContext context) {
    final label = routine != null
        ? '${routine!.emoji} ${routine!.label}'
        : '🟢 Definir turno';
    final pill = Container(
      key: ValueKey('routine_status_pill_$memberUid'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurfaceOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: themeColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (isCurrentUser) ...[
            const SizedBox(width: 2),
            Icon(
              Icons.expand_more_rounded,
              size: 13,
              color: AppColors.textSecondaryOf(context),
            ),
          ],
        ],
      ),
    );

    if (!isCurrentUser || onSelectRoutine == null) {
      return pill;
    }

    return PopupMenuButton<PartnerRoutineStatus>(
      tooltip: 'Atualizar rotina / turno',
      padding: EdgeInsets.zero,
      onSelected: onSelectRoutine,
      itemBuilder: (context) => PartnerRoutineStatus.values
          .map(
            (opt) => PopupMenuItem<PartnerRoutineStatus>(
              value: opt,
              child: Text('${opt.emoji} ${opt.label}'),
            ),
          )
          .toList(),
      child: pill,
    );
  }
}

class _CoupleLiveStatusRow extends StatelessWidget {
  const _CoupleLiveStatusRow({
    required this.controller,
    required this.blueStatus,
    required this.pinkStatus,
  });

  final CoupleWorkspaceController controller;
  final PartnerStatusSnapshot blueStatus;
  final PartnerStatusSnapshot pinkStatus;

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;
    return ListenableBuilder(
      listenable: exp,
      builder: (context, _) {
        final viewerUid = controller.activeViewer.uid;
        final showLuminous = exp.syncLevel.hasAvatarFrames;
        final blueProfile = controller.bluePartnerProfile;
        final pinkProfile = controller.pinkPartnerProfile;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _SinglePartnerStatusCard(
                status: blueStatus,
                partnerProfile: blueProfile,
                showLuminousFrame: showLuminous,
                vibe: exp.dailyVibeFor(blueStatus.memberUid),
                routineStatus: exp.routineStatusFor(blueStatus.memberUid),
                isCurrentUser: blueStatus.memberUid == viewerUid,
                onTapMyVibe: blueStatus.memberUid == viewerUid
                    ? () => showDailyVibePickerSheet(
                          context: context,
                          controller: controller,
                        )
                    : null,
                onSelectRoutine: blueStatus.memberUid == viewerUid
                    ? (next) => exp.setRoutineStatus(
                          memberUid: blueStatus.memberUid,
                          status: next,
                        )
                    : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SinglePartnerStatusCard(
                status: pinkStatus,
                partnerProfile: pinkProfile,
                showLuminousFrame: showLuminous,
                vibe: exp.dailyVibeFor(pinkStatus.memberUid),
                routineStatus: exp.routineStatusFor(pinkStatus.memberUid),
                isCurrentUser: pinkStatus.memberUid == viewerUid,
                onTapMyVibe: pinkStatus.memberUid == viewerUid
                    ? () => showDailyVibePickerSheet(
                          context: context,
                          controller: controller,
                        )
                    : null,
                onSelectRoutine: pinkStatus.memberUid == viewerUid
                    ? (next) => exp.setRoutineStatus(
                          memberUid: pinkStatus.memberUid,
                          status: next,
                        )
                    : null,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SinglePartnerStatusCard extends StatelessWidget {
  const _SinglePartnerStatusCard({
    required this.status,
    required this.partnerProfile,
    this.showLuminousFrame = false,
    this.vibe,
    this.routineStatus,
    this.isCurrentUser = false,
    this.onTapMyVibe,
    this.onSelectRoutine,
  });

  final PartnerStatusSnapshot status;
  final PartnerProfile partnerProfile;
  final bool showLuminousFrame;
  final DailyVibeModel? vibe;
  final PartnerRoutineStatus? routineStatus;
  final bool isCurrentUser;
  final VoidCallback? onTapMyVibe;
  final void Function(PartnerRoutineStatus status)? onSelectRoutine;

  String _shortDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final bool isBlue = status.isBlueTheme;
    final Color themeColor = isBlue ? AppColors.primaryBlue : AppColors.primaryPink;

    Color stateColor;
    Color stateBg;
    IconData stateIcon;
    switch (status.state) {
      case PartnerAvailabilityState.inDate:
        stateColor = AppColors.primaryPink;
        stateBg = AppColors.badgePinkOf(context);
        stateIcon = Icons.favorite_rounded;
        break;
      case PartnerAvailabilityState.working:
        stateColor = AppColors.primaryBlue;
        stateBg = AppColors.badgeBlueOf(context);
        stateIcon = Icons.work_outline_rounded;
        break;
      case PartnerAvailabilityState.free:
        stateColor = AppColors.successMint;
        stateBg = AppColors.successMint.withValues(alpha: 0.14);
        stateIcon = Icons.wb_sunny_outlined;
        break;
      case PartnerAvailabilityState.noScheduleData:
        stateColor = AppColors.textMutedOf(context);
        stateBg = AppColors.softPinkCardOf(context);
        stateIcon = Icons.help_outline_rounded;
        break;
    }

    return GestureDetector(
      key: ValueKey('partner_status_card_${status.memberUid}'),
      onTap: onTapMyVibe,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: status.isInDate
              ? AppColors.softPinkCardOf(context)
              : AppColors.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: status.isInDate
                ? AppColors.primaryPink
                : themeColor.withValues(alpha: 0.28),
            width: status.isInDate ? 1.6 : 1.0,
          ),
          boxShadow: status.isInDate
              ? [
                  BoxShadow(
                    color: AppColors.primaryPink.withValues(alpha: 0.16),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ]
              : AppColors.cardShadowOf(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CoupleAvatarWidget(
                  cacheKey: 'status_${partnerProfile.uid}',
                  initials: partnerProfile.initials,
                  avatarBase64: partnerProfile.avatarBase64,
                  radius: 11,
                  isBlueTheme: isBlue,
                  showLuminousFrame: showLuminousFrame,
                  fontSize: 9,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    status.memberName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (isCurrentUser)
                  Icon(
                    Icons.mood_rounded,
                    size: 15,
                    color: themeColor.withValues(alpha: 0.85),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: stateBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(stateIcon, size: 12.5, color: stateColor),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      status.state.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: stateColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (vibe != null) ...[
              const SizedBox(height: 6),
              Container(
                key: ValueKey('partner_vibe_badge_${status.memberUid}'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.elevatedSurfaceOf(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: themeColor.withValues(alpha: 0.30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${vibe!.emoji} ${vibe!.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (vibe!.note.isNotEmpty)
                      Text(
                        vibe!.note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              ),
            ] else if (isCurrentUser) ...[
              const SizedBox(height: 6),
              Text(
                'Toque para definir seu humor de hoje',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: themeColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (routineStatus != null || isCurrentUser) ...[
              const SizedBox(height: 6),
              _RoutineStatusPill(
                memberUid: status.memberUid,
                routine: routineStatus,
                isCurrentUser: isCurrentUser,
                themeColor: themeColor,
                onSelectRoutine: onSelectRoutine,
              ),
            ],
            const SizedBox(height: 6),
            Text(
              status.statusDetail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 10.5,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              status.nextCommitment != null
                  ? 'Próx.: ${status.nextCommitment!.title} (${_shortDate(status.nextCommitment!.eventDate)})'
                  : 'Próx. compromisso: nenhum',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              status.nextDayOff != null
                  ? 'Próx. folga: ${_shortDate(status.nextDayOff!)}'
                  : 'Folga: não cadastrada',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: status.nextDayOff != null
                    ? themeColor
                    : AppColors.textMutedOf(context),
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet compacto para escolher com 1 toque o Humor / Vibe do Dia + frase curta opcional (<= 80 chars).
Future<void> showDailyVibePickerSheet({
  required BuildContext context,
  required CoupleWorkspaceController controller,
}) async {
  final exp = controller.coupleExperienceController;
  final viewer = controller.activeViewer;
  final existing = exp.dailyVibeFor(viewer.uid);
  DailyMoodOption selectedMood = existing?.moodOption ?? DailyMoodOption.calm;
  final noteCtrl = TextEditingController(text: existing?.note ?? '');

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
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Como está sua vibe hoje?',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(ctx),
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Seu par verá seu humor atualizado em tempo real na Home.',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(ctx),
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final opt in DailyMoodOption.values)
                          ChoiceChip(
                            key: ValueKey('vibe_chip_${opt.moodKey}'),
                            label: Text('${opt.emoji} ${opt.label}'),
                            selected: selectedMood == opt,
                            onSelected: (_) =>
                                setModalState(() => selectedMood = opt),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      key: const ValueKey('daily_vibe_note_field'),
                      controller: noteCtrl,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Frase curta opcional (até 80 caracteres)',
                        hintText: 'Ex.: Chego em casa às 19h ❤️',
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const ValueKey('save_daily_vibe_btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: viewer.isBlueTheme
                            ? AppColors.primaryBlue
                            : AppColors.primaryPink,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        await exp.updateMyDailyVibe(
                          actorUid: viewer.uid,
                          mood: selectedMood,
                          note: noteCtrl.text,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Atualizar minha vibe'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );

  noteCtrl.dispose();
}

class _EncounterEvaluationHomeCard extends StatelessWidget {
  const _EncounterEvaluationHomeCard({
    required this.controller,
    required this.summary,
  });

  final CoupleWorkspaceController controller;
  final EncounterEvaluationSummary summary;

  void _openEvaluationSheet(BuildContext context) {
    PlanningModalsAndSheets.showEncounterEvaluationSheet(
      context,
      controller: controller,
      summary: summary,
    );
  }

  @override
  Widget build(BuildContext context) {
    final req = summary.request;
    final dateText = PlanningModalsAndSheets.formatShortDate(req.eventStartAt);
    final blue = controller.bluePartnerProfile;
    final pink = controller.pinkPartnerProfile;
    final me = controller.activeViewer;
    final other = controller.otherPartnerProfile;

    final bool blueHasPendingPartner = pink.uid.startsWith('pending_');
    final bool blueSubmitted = req.hasSubmitted(blue.uid);
    final bool pinkSubmitted = !blueHasPendingPartner && req.hasSubmitted(pink.uid);

    final String statusBadgeLabel;
    final Color statusBadgeBg;
    final Color statusBadgeFg;
    final String summaryMessage;
    final String ctaLabel;
    final IconData ctaIcon;

    if (summary.hasUnlockedPartnerDetails) {
      final avg = summary.averageRating ?? 5.0;
      statusBadgeLabel = '${avg.toStringAsFixed(1)} ★ • Concluída';
      statusBadgeBg = AppColors.successMint.withValues(alpha: 0.16);
      statusBadgeFg = AppColors.isDark(context)
          ? AppColors.darkSuccessEmerald
          : const Color(0xFF1F7A5A);
      summaryMessage =
          'Média do casal: ${avg.toStringAsFixed(1)} de 5 estrelas. Confira as impressões e destaques compartilhados.';
      ctaLabel = 'Ver relatório completo';
      ctaIcon = Icons.auto_awesome_rounded;
    } else if (summary.isAwaitingPartnerUnlock) {
      statusBadgeLabel = 'Concluída • Ambos responderam';
      statusBadgeBg = AppColors.successMint.withValues(alpha: 0.16);
      statusBadgeFg = AppColors.isDark(context)
          ? AppColors.darkSuccessEmerald
          : const Color(0xFF1F7A5A);
      summaryMessage =
          'Vocês dois já enviaram a avaliação! As respostas completas de ${other.displayName} serão exibidas assim que os aparelhos sincronizarem a liberação.';
      ctaLabel = 'Ver minha avaliação';
      ctaIcon = Icons.check_circle_rounded;
    } else if (summary.isWaitingMyResponse) {
      statusBadgeLabel = 'Falta sua avaliação';
      statusBadgeBg = AppColors.badgePinkOf(context);
      statusBadgeFg = AppColors.primaryPink;
      if (req.normalizedSubmittedUids.isEmpty) {
        final missingNames = blueHasPendingPartner
            ? blue.displayName
            : '${blue.displayName} e ${pink.displayName}';
        summaryMessage =
            'O encontro terminou! Falta a avaliação de $missingNames.';
      } else {
        summaryMessage =
            '${other.displayName} já enviou • Falta a resposta de ${me.displayName} para revelar o resultado (sigilo preservado).';
      }
      ctaLabel = 'Avaliar agora';
      ctaIcon = Icons.rate_review_rounded;
    } else {
      statusBadgeLabel = 'Em sigilo';
      statusBadgeBg = AppColors.badgeBlueOf(context);
      statusBadgeFg = AppColors.primaryBlue;
      summaryMessage =
          'Sua avaliação está salva • Falta a avaliação de ${other.displayName} para desbloquear o resultado conjunto.';
      ctaLabel = 'Lembrar ${other.displayName}';
      ctaIcon = Icons.notifications_active_outlined;
    }

    final highlights = summary.sharedHighlights;

    return Container(
      key: const ValueKey('home_encounter_evaluation_card'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.surfaceOf(context),
            AppColors.softPinkCardOf(context),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.primaryPink.withValues(alpha: 0.36),
          width: 1.35,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryPink.withValues(alpha: 0.12),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => _openEvaluationSheet(context),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.badgePinkOf(context),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        summary.isCompletedByBoth
                            ? Icons.auto_awesome_rounded
                            : Icons.favorite_rounded,
                        color: AppColors.primaryPink,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Como foi nosso encontro?',
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${req.eventTitle} • $dateText${req.eventLocation.isNotEmpty ? " • ${req.eventLocation}" : ""}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.primaryPink,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: statusBadgeBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        statusBadgeLabel,
                        style: TextStyle(
                          color: statusBadgeFg,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                Text(
                  summaryMessage,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                if (!summary.hasUnlockedPartnerDetails) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _PartnerEvaluationStatusPill(
                        name: blue.displayName,
                        responded: blueSubmitted,
                        accentColor: AppColors.primaryBlue,
                        tintColor: AppColors.badgeBlueOf(context),
                      ),
                      if (!blueHasPendingPartner)
                        _PartnerEvaluationStatusPill(
                          name: pink.displayName,
                          responded: pinkSubmitted,
                          accentColor: AppColors.primaryPink,
                          tintColor: AppColors.badgePinkOf(context),
                        ),
                    ],
                  ),
                ] else ...[
                  Row(
                    children: [
                      ...List.generate(5, (index) {
                        final threshold = index + 1;
                        final avg = summary.averageRating ?? 5.0;
                        return Icon(
                          avg >= threshold
                              ? Icons.star_rounded
                              : (avg >= threshold - 0.5
                                  ? Icons.star_half_rounded
                                  : Icons.star_outline_rounded),
                          size: 18,
                          color: const Color(0xFFE59E23),
                        );
                      }),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${summary.myEvaluation!.authorName}: ${summary.myEvaluation!.rating}★ • ${summary.partnerEvaluation!.authorName}: ${summary.partnerEvaluation!.rating}★',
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
                  if (highlights.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: highlights.take(4).map((tag) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.elevatedSurfaceOf(context),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AppColors.badgePinkOf(context),
                            ),
                          ),
                          child: Text(
                            '♥ $tag',
                            style: const TextStyle(
                              color: AppColors.primaryPink,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ] else ...[
                    const SizedBox(height: 6),
                    const Text(
                      'Impressões liberadas para os dois — toque para ler as mensagens completas.',
                      style: TextStyle(
                        color: AppColors.primaryBlue,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const ValueKey('home_encounter_eval_cta_button'),
                    onPressed: () => _openEvaluationSheet(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: summary.isWaitingPartner
                          ? AppColors.primaryBlue
                          : AppColors.primaryPink,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: Icon(ctaIcon, size: 17),
                    label: Text(
                      ctaLabel,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PartnerEvaluationStatusPill extends StatelessWidget {
  const _PartnerEvaluationStatusPill({
    required this.name,
    required this.responded,
    required this.accentColor,
    required this.tintColor,
  });

  final String name;
  final bool responded;
  final Color accentColor;
  final Color tintColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: responded ? tintColor : Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: responded
              ? accentColor.withValues(alpha: 0.45)
              : AppColors.borderOf(context),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            responded ? Icons.check_circle_rounded : Icons.schedule_rounded,
            size: 13,
            color: responded ? accentColor : AppColors.textMutedOf(context),
          ),
          const SizedBox(width: 5),
          Text(
            responded ? '$name • Já avaliou' : '$name • Falta responder',
            style: TextStyle(
              color: responded ? accentColor : AppColors.textSecondaryOf(context),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncLevelProgressPill extends StatelessWidget {
  const _SyncLevelProgressPill({required this.controller});

  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller.coupleExperienceController,
      builder: (context, _) {
        final level = controller.coupleExperienceController.syncLevel;
        final accentBlue = AppColors.accentBlueOf(context);
        return InkWell(
          key: const ValueKey('home_sync_level_pill'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => showSyncLevelMapDialog(context, controller),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.surfaceOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderOf(context)),
            ),
            child: Row(
              children: [
                Text(level.emoji, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Nível ${level.level} • ${level.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimaryOf(context),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${level.syncPoints} pts',
                            style: TextStyle(
                              color: accentBlue,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: level.progressToNextLevel,
                          minHeight: 4.5,
                          backgroundColor:
                              AppColors.elevatedSurfaceOf(context),
                          color: accentBlue,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.textSecondaryOf(context),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
