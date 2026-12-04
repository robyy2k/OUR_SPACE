import 'package:flutter/material.dart';
import 'core/models/couple_preview_state.dart';
import 'core/navigation/main_navigation_shell.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_theme_controller.dart';

/// Widget raiz do aplicativo OUR SPACE.
class OurSpaceApp extends StatelessWidget {
  const OurSpaceApp({
    super.key,
    this.controller,
    this.themeModeOverride,
  });

  final CoupleWorkspaceController? controller;
  final ThemeMode? themeModeOverride;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppThemeController.instance,
      builder: (context, _) {
        final themeCtrl = AppThemeController.instance;
        return MaterialApp(
          title: 'OUR SPACE',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: themeCtrl.isChristmas
              ? AppTheme.christmasTheme
              : (themeCtrl.isAurora
                  ? AppTheme.auroraTheme
                  : AppTheme.darkTheme),
          themeMode: themeModeOverride ?? themeCtrl.themeMode,
          home: MainNavigationShell(controller: controller),
        );
      },
    );
  }
}
