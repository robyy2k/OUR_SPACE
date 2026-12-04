import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../features/auth_and_profile/presentation/screens/couple_account_screen.dart';
import '../../features/communication/presentation/screens/couple_chat_screen.dart';
import '../../features/communication/presentation/screens/notifications_center_screen.dart';
import '../../features/couple_experience/presentation/screens/experiences_and_activities_screen.dart';
import '../../features/couple_experience/presentation/widgets/sync_level_sheet.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/finance/presentation/screens/finance_overview_screen.dart';
import '../../features/goals/presentation/screens/goals_overview_screen.dart';
import '../../features/our_ai/presentation/screens/our_ai_screen.dart';
import '../../features/planning/presentation/screens/planning_overview_screen.dart';
import '../models/couple_preview_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme_controller.dart';
import '../utils/platform_runtime.dart';
import '../widgets/christmas_snowfall_overlay.dart';
import '../widgets/couple_avatar_widget.dart';
import '../widgets/our_space_logo.dart';
import '../widgets/release_notes_dialog.dart';
import '../widgets/theme_welcome_dialog.dart';

/// Estrutura principal com navegação inferior clara e delicada nas 5 áreas oficiais:
/// 1. Início
/// 2. Finanças
/// 3. Metas
/// 4. Planejamento
/// 5. OUR AI
class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({
    super.key,
    this.controller,
  });

  final CoupleWorkspaceController? controller;

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  static const MethodChannel _nativeChannel = MethodChannel(
    'br.com.ourspace.our_space/planning_native',
  );

  CoupleWorkspaceController? _ownedController;

  CoupleWorkspaceController get _effectiveController =>
      widget.controller ?? (_ownedController ??= CoupleWorkspaceController());

  @override
  void initState() {
    super.initState();
    _nativeChannel.setMethodCallHandler((call) async {
      if (call.method == 'onNotificationTapped' && call.arguments is Map) {
        final args = call.arguments as Map;
        final route = args['targetRoute'] as String?;
        if (route != null && route.isNotEmpty) {
          _openNotificationDestination(route);
        }
      }
      return null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkInitialNotificationLaunch();
      _maybeShowThemeWelcomeDialog();
    });
  }

  Future<void> _maybeShowThemeWelcomeDialog() async {
    if (!mounted || isRunningInFlutterTest) return;
    if (!AppThemeController.instance.hasSeenThemePrompt) {
      await showThemeWelcomeDialog(context);
    }
    if (mounted && !AppThemeController.instance.hasSeenReleaseNotes) {
      await showReleaseNotesDialog(context);
    }
    if (mounted) {
      await _ensureAndroidNotificationsReady();
    }
  }

  Future<void> _ensureAndroidNotificationsReady() async {
    if (kIsWeb || !Platform.isAndroid || isRunningInFlutterTest) return;
    final ctrl = _effectiveController;
    final notifService = ctrl.planningNotificationService;
    await notifService.createNotificationChannels();
    await notifService.requestNotificationPermission();
    final uid = ctrl.activeViewer.uid;
    if (ctrl.isAuthenticated && uid.isNotEmpty) {
      await ctrl.pushCoordinator.initializeForUser(
        uid: uid,
        preferencesReader: () => ctrl.notificationPreferences,
      );
    }
  }

  Future<void> _checkInitialNotificationLaunch() async {
    try {
      final raw = await _nativeChannel.invokeMethod<dynamic>(
        'consumeInitialNotificationLaunch',
      );
      if (raw is Map && raw['targetRoute'] is String) {
        _openNotificationDestination(raw['targetRoute'] as String);
      }
    } catch (_) {
      // Ambiente sem plugin nativo (testes/desktop)
    }
  }

  void _openNotificationDestination(String rawRoute) {
    if (!mounted) return;
    final controller = _effectiveController;
    controller.handleNotificationRoute(rawRoute);
    final pending = controller.consumePendingNotificationRoute();
    if (pending == null) return;
    if (pending == 'coupleChat') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CoupleChatScreen(controller: controller),
        ),
      );
    } else if (pending == 'dailyQuestion') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ExperiencesAndActivitiesScreen(
            controller: controller,
            initialTabIndex: 3,
          ),
        ),
      );
    } else if (pending == 'experiences') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ExperiencesAndActivitiesScreen(
            controller: controller,
            initialTabIndex: 0,
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  Widget _buildActiveScreen(int index) {
    final controller = _effectiveController;
    return switch (index) {
      0 => DashboardScreen(
          key: const ValueKey('tab_inicio'),
          controller: controller,
        ),
      1 => FinanceOverviewScreen(
          key: const ValueKey('tab_financas'),
          controller: controller,
        ),
      2 => GoalsOverviewScreen(
          key: const ValueKey('tab_metas'),
          controller: controller,
        ),
      3 => PlanningOverviewScreen(
          key: const ValueKey('tab_planejamento'),
          controller: controller,
        ),
      4 => OurAiScreen(
          key: const ValueKey('tab_our_ai'),
          controller: controller,
        ),
      _ => DashboardScreen(
          key: const ValueKey('tab_inicio_fallback'),
          controller: controller,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final controller = _effectiveController;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final currentIndex = controller.currentTabIndex;
        final screenWidth = MediaQuery.sizeOf(context).width;
        final isDesktopLayout = isLinuxDesktopRuntime
            ? screenWidth >= 760
            : screenWidth >= 840;

        final screenContent = Stack(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _buildActiveScreen(currentIndex),
            ),
            if (AppColors.isChristmas(context))
              const Positioned.fill(child: ChristmasSnowfallOverlay()),
          ],
        );

        if (isDesktopLayout) {
          return Scaffold(
            body: Row(
              children: [
                _DesktopSidebar(
                  controller: controller,
                  currentIndex: currentIndex,
                  expanded: screenWidth >= 1024,
                  onOpenChat: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            CoupleChatScreen(controller: controller),
                      ),
                    );
                  },
                  onOpenNotifications: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            NotificationsCenterScreen(controller: controller),
                      ),
                    );
                  },
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AppColors.borderOf(context),
                ),
                Expanded(child: screenContent),
              ],
            ),
          );
        }

        return Scaffold(
          body: screenContent,
          bottomNavigationBar: Builder(
            builder: (context) {
              final isDark = AppColors.isDark(context);
              final isChristmas = AppColors.isChristmas(context);
              final navSurface = isChristmas
                  ? AppColors.christmasCardSurface
                  : (isDark
                      ? AppColors.darkCardSurface
                      : AppColors.surfaceOf(context));
              final navBorder = AppColors.borderOf(context);
              final navIndicator = isChristmas
                  ? AppColors.christmasRed.withValues(alpha: 0.22)
                  : (isDark
                      ? AppColors.darkSoftBlue
                      : AppColors.badgePinkOf(context));
              final navActiveIcon = isChristmas
                  ? AppColors.christmasGold
                  : (isDark
                      ? AppColors.primaryBlue
                      : AppColors.primaryPink);
              final navTextPrimary = AppColors.textPrimaryOf(context);
              final navTextSecondary = AppColors.textSecondaryOf(context);

              return Container(
                decoration: BoxDecoration(
                  color: navSurface,
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0x45050A18)
                          : const Color(0x0F493B50),
                      blurRadius: 18,
                      offset: const Offset(0, -4),
                    ),
                  ],
                  border: Border(
                    top: BorderSide(
                      color: navBorder,
                      width: 1,
                    ),
                  ),
                ),
                child: NavigationBarTheme(
                  data: NavigationBarThemeData(
                    backgroundColor: navSurface,
                    indicatorColor: navIndicator,
                    labelTextStyle: WidgetStateProperty.resolveWith((states) {
                      final isSelected = states.contains(WidgetState.selected);
                      return TextStyle(
                        color: isSelected ? navTextPrimary : navTextSecondary,
                        fontSize: 11.5,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                      );
                    }),
                    iconTheme: WidgetStateProperty.resolveWith((states) {
                      final isSelected = states.contains(WidgetState.selected);
                      return IconThemeData(
                        color: isSelected ? navActiveIcon : navTextSecondary,
                        size: 22,
                      );
                    }),
                  ),
                  child: NavigationBar(
                    height: 68,
                    selectedIndex: currentIndex,
                    onDestinationSelected: controller.setTabIndex,
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: 'Início',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.account_balance_wallet_outlined),
                        selectedIcon: Icon(Icons.account_balance_wallet_rounded),
                        label: 'Finanças',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.donut_large_outlined),
                        selectedIcon: Icon(Icons.donut_large_rounded),
                        label: 'Metas',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.calendar_today_outlined),
                        selectedIcon: Icon(Icons.calendar_today_rounded),
                        label: 'Planejamento',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.chat_bubble_outline_rounded),
                        selectedIcon: Icon(Icons.chat_bubble_rounded),
                        label: 'OUR AI',
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.controller,
    required this.currentIndex,
    required this.expanded,
    required this.onOpenChat,
    required this.onOpenNotifications,
  });

  final CoupleWorkspaceController controller;
  final int currentIndex;
  final bool expanded;
  final VoidCallback onOpenChat;
  final VoidCallback onOpenNotifications;

  static const _items = [
    (
      label: 'Início',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    (
      label: 'Finanças',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
    ),
    (
      label: 'Metas',
      icon: Icons.donut_large_outlined,
      selectedIcon: Icons.donut_large_rounded,
    ),
    (
      label: 'Planejamento',
      icon: Icons.calendar_today_outlined,
      selectedIcon: Icons.calendar_today_rounded,
    ),
    (
      label: 'OUR AI',
      icon: Icons.chat_bubble_outline_rounded,
      selectedIcon: Icons.chat_bubble_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final isChristmas = AppColors.isChristmas(context);
    final surface = isChristmas
        ? AppColors.christmasCardSurface
        : (isDark ? AppColors.darkCardSurface : AppColors.surfaceOf(context));
    final textPrimary = AppColors.textPrimaryOf(context);
    final textSecondary = AppColors.textSecondaryOf(context);
    final activeBg = isChristmas
        ? AppColors.christmasRed.withValues(alpha: 0.18)
        : (isDark ? AppColors.darkSoftBlue : AppColors.badgePinkOf(context));
    final activeColor = isChristmas
        ? AppColors.christmasGold
        : (isDark ? AppColors.primaryBlue : AppColors.primaryPink);

    return Container(
      width: expanded ? 220 : 76,
      color: surface,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
      child: Column(
        crossAxisAlignment:
            expanded ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: expanded ? 8 : 0),
            child: Row(
              mainAxisAlignment:
                  expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                const OurSpaceLogo(size: 32),
                if (expanded) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'OUR SPACE',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: ListView.separated(
              itemCount: _items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, idx) {
                final item = _items[idx];
                final selected = currentIndex == idx;
                return Tooltip(
                  message: expanded ? '' : item.label,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => controller.setTabIndex(idx),
                    child: Container(
                      height: 44,
                      padding: EdgeInsets.symmetric(
                        horizontal: expanded ? 12 : 0,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? activeBg : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisAlignment: expanded
                            ? MainAxisAlignment.start
                            : MainAxisAlignment.center,
                        children: [
                          Icon(
                            selected ? item.selectedIcon : item.icon,
                            size: 21,
                            color: selected ? activeColor : textSecondary,
                          ),
                          if (expanded) ...[
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: selected ? textPrimary : textSecondary,
                                  fontSize: 13.5,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Divider(color: AppColors.borderOf(context), height: 20),
          _SidebarActionButton(
            expanded: expanded,
            icon: Icons.favorite_rounded,
            label: 'Toque Fantasma',
            color: AppColors.accentPinkOf(context),
            textColor: textPrimary,
            onTap: () => triggerPulseTouchAction(context, controller),
          ),
          const SizedBox(height: 4),
          _SidebarActionButton(
            expanded: expanded,
            icon: Icons.forum_outlined,
            label: 'Chat do Casal',
            color: AppColors.primaryPink,
            textColor: textPrimary,
            onTap: onOpenChat,
          ),
          const SizedBox(height: 4),
          _SidebarActionButton(
            expanded: expanded,
            icon: Icons.notifications_none_rounded,
            label: 'Notificações',
            color: AppColors.primaryBlue,
            textColor: textPrimary,
            onTap: onOpenNotifications,
          ),
          const SizedBox(height: 4),
          _SidebarActionButton(
            expanded: expanded,
            icon: AppColors.isChristmas(context)
                ? Icons.park_rounded
                : (isDark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined),
            label: 'Aparência',
            color: AppColors.isChristmas(context)
                ? AppColors.christmasGold
                : textSecondary,
            textColor: textPrimary,
            onTap: () => showThemeWelcomeDialog(context),
          ),
          const SizedBox(height: 6),
          Tooltip(
            message: expanded ? '' : 'Conta (${controller.activeViewer.displayName})',
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CoupleAccountScreen(controller: controller),
                  ),
                );
              },
              child: Container(
                height: 44,
                padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 0),
                child: Row(
                  mainAxisAlignment: expanded
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    CoupleAvatarWidget(
                      cacheKey: 'sidebar_${controller.activeViewer.uid}',
                      initials: controller.activeViewer.initials,
                      avatarBase64: controller.activeViewer.avatarBase64,
                      radius: 13,
                      isBlueTheme: controller.activeViewer.isBlueTheme,
                      showLuminousFrame: controller
                          .coupleExperienceController
                          .syncLevel
                          .hasAvatarFrames,
                      fontSize: 10,
                    ),
                    if (expanded) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          controller.activeViewer.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarActionButton extends StatelessWidget {
  const _SidebarActionButton({
    required this.expanded,
    required this.icon,
    required this.label,
    required this.color,
    required this.textColor,
    required this.onTap,
  });

  final bool expanded;
  final IconData icon;
  final String label;
  final Color color;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: expanded ? '' : label,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 0),
          child: Row(
            mainAxisAlignment:
                expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: color),
              if (expanded) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
