import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../features/communication/presentation/screens/couple_chat_screen.dart';
import '../../features/couple_experience/presentation/screens/experiences_and_activities_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/finance/presentation/screens/finance_overview_screen.dart';
import '../../features/goals/presentation/screens/goals_overview_screen.dart';
import '../../features/our_ai/presentation/screens/our_ai_screen.dart';
import '../../features/planning/presentation/screens/planning_overview_screen.dart';
import '../models/couple_preview_state.dart';
import '../theme/app_colors.dart';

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
    });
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

        return Scaffold(
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: _buildActiveScreen(currentIndex),
          ),
          bottomNavigationBar: Builder(
            builder: (context) {
              final isDark = AppColors.isDark(context);
              final navSurface = isDark
                  ? AppColors.darkCardSurface
                  : AppColors.surfaceOf(context);
              final navBorder = AppColors.borderOf(context);
              final navIndicator = isDark
                  ? AppColors.darkSoftBlue
                  : AppColors.badgePinkOf(context);
              final navActiveIcon = isDark
                  ? AppColors.primaryBlue
                  : AppColors.primaryPink;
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
