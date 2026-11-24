import 'package:flutter/material.dart';

/// Controlador central de tema do OUR SPACE (Claro, Escuro #101B38 e Sistema).
class AppThemeController extends ChangeNotifier {
  AppThemeController._();

  static final AppThemeController instance = AppThemeController._();

  ThemeMode _themeMode = ThemeMode.light;

  ThemeMode get themeMode => _themeMode;

  bool isDarkActive(BuildContext context) {
    if (_themeMode == ThemeMode.dark) return true;
    if (_themeMode == ThemeMode.light) return false;
    return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
  }

  void toggleLightDark(BuildContext context) {
    final nextMode =
        isDarkActive(context) ? ThemeMode.light : ThemeMode.dark;
    setThemeMode(nextMode);
  }

  void resetToDefault() {
    if (_themeMode == ThemeMode.light) return;
    _themeMode = ThemeMode.light;
    notifyListeners();
  }
}
