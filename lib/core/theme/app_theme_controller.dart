import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Controlador central de tema do OUR SPACE (Claro, Escuro AMOLED #000000 e Sistema)
/// com persistência local independente por dispositivo (carregada antes do primeiro frame).
class AppThemeController extends ChangeNotifier {
  AppThemeController._();

  static final AppThemeController instance = AppThemeController._();

  static const MethodChannel _nativeChannel = MethodChannel(
    'br.com.ourspace.our_space/planning_native',
  );

  /// Diretório opcional sobrescritível em testes para validar persistência em disco.
  @visibleForTesting
  static Directory? storageDirectoryOverride;

  ThemeMode _themeMode = ThemeMode.light;

  ThemeMode get themeMode => _themeMode;

  bool isDarkActive(BuildContext context) {
    if (_themeMode == ThemeMode.dark) return true;
    if (_themeMode == ThemeMode.light) return false;
    return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
  }

  /// Carrega o [ThemeMode] salvo localmente no dispositivo antes de `runApp(...)`.
  Future<ThemeMode> loadSavedThemeMode() async {
    String? rawMode;

    // 1. Tenta ler das SharedPreferences nativas do Android
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final res = await _nativeChannel.invokeMethod<dynamic>(
          'readThemePreference',
        );
        if (res is String && res.trim().isNotEmpty) {
          rawMode = res.trim();
        }
      } catch (_) {
        // Fallback para arquivo JSON local
      }
    }

    // 2. Fallback / armazenamento local em arquivo JSON
    if (rawMode == null) {
      try {
        final file = _resolveLocalPrefsFile();
        if (file != null && file.existsSync()) {
          final decoded = jsonDecode(file.readAsStringSync());
          if (decoded is Map && decoded['themeMode'] is String) {
            rawMode = (decoded['themeMode'] as String).trim();
          }
        }
      } catch (_) {}
    }

    final parsed = _parseThemeMode(rawMode);
    if (parsed != null && _themeMode != parsed) {
      _themeMode = parsed;
      notifyListeners();
    }
    return _themeMode;
  }

  void setThemeMode(ThemeMode mode, {bool persist = true}) {
    if (_themeMode == mode) {
      if (persist) {
        unawaited(_persistThemeMode(mode));
      }
      return;
    }
    _themeMode = mode;
    notifyListeners();
    if (persist) {
      unawaited(_persistThemeMode(mode));
    }
  }

  void toggleLightDark(BuildContext context) {
    final nextMode =
        isDarkActive(context) ? ThemeMode.light : ThemeMode.dark;
    setThemeMode(nextMode);
  }

  void resetToDefault({bool clearStorage = true}) {
    final changed = _themeMode != ThemeMode.light;
    _themeMode = ThemeMode.light;
    if (clearStorage) {
      try {
        final file = _resolveLocalPrefsFile();
        if (file != null && file.existsSync()) {
          file.deleteSync();
        }
      } catch (_) {}
    }
    if (changed) {
      notifyListeners();
    }
  }

  Future<void> _persistThemeMode(ThemeMode mode) async {
    final code = _themeModeToCode(mode);

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _nativeChannel.invokeMethod<dynamic>(
          'writeThemePreference',
          <String, dynamic>{'mode': code},
        );
      } catch (_) {}
    }

    try {
      final file = _resolveLocalPrefsFile();
      if (file != null) {
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(
          jsonEncode(<String, dynamic>{'themeMode': code}),
          flush: true,
        );
      }
    } catch (_) {}
  }

  static File? _resolveLocalPrefsFile() {
    try {
      final overrideDir = storageDirectoryOverride;
      if (overrideDir != null) {
        return File(
          '${overrideDir.path}${Platform.pathSeparator}our_space_theme_pref.json',
        );
      }
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'];
      if (home != null && home.trim().isNotEmpty) {
        return File(
          '$home${Platform.pathSeparator}.our_space_theme_pref.json',
        );
      }
      return File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}our_space_theme_pref.json',
      );
    } catch (_) {
      return null;
    }
  }

  static String _themeModeToCode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.light:
        return 'light';
      case ThemeMode.system:
        return 'system';
    }
  }

  static ThemeMode? _parseThemeMode(String? raw) {
    switch (raw) {
      case 'dark':
        return ThemeMode.dark;
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      default:
        return null;
    }
  }
}
