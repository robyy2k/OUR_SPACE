import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/platform_runtime.dart';

/// Modos visuais suportados pelo OUR SPACE.
enum AppVisualTheme {
  dark('dark', 'Preta (AMOLED)'),
  light('light', 'Branca (Clara)'),
  christmas('christmas', 'Tematizada (Natal)'),
  aurora('aurora', 'Aurora Boreal');

  const AppVisualTheme(this.code, this.label);

  final String code;
  final String label;
}

/// Controlador central de tema do OUR SPACE (Claro, Escuro AMOLED #000000 e Natal)
/// com persistência local independente por dispositivo (carregada antes do primeiro frame).
class AppThemeController extends ChangeNotifier {
  AppThemeController._();

  static final AppThemeController instance = AppThemeController._();

  static const MethodChannel _nativeChannel = MethodChannel(
    'br.com.ourspace.our_space/planning_native',
  );

  static const String themePromptSeenKey = 'theme_prompt_seen_v1_1_0';
  static const String releaseNotesSeenKey = 'release_notes_seen_v1_4_0';

  /// Diretório opcional sobrescritível em testes para validar persistência em disco.
  @visibleForTesting
  static Directory? storageDirectoryOverride;

  ThemeMode _themeMode = ThemeMode.light;
  AppVisualTheme _visualTheme = AppVisualTheme.light;
  bool _hasSeenThemePrompt = false;
  bool _hasSeenReleaseNotes = false;
  String _avatarFrameId = 'gold';

  ThemeMode get themeMode => _themeMode;
  AppVisualTheme get visualTheme => _visualTheme;
  bool get isChristmas => _visualTheme == AppVisualTheme.christmas;
  bool get isAurora => _visualTheme == AppVisualTheme.aurora;
  bool get hasSeenThemePrompt => _hasSeenThemePrompt;
  bool get hasSeenReleaseNotes => _hasSeenReleaseNotes;
  String get avatarFrameId => _avatarFrameId;

  bool isDarkActive(BuildContext context) {
    if (_themeMode == ThemeMode.dark) return true;
    if (_themeMode == ThemeMode.light) return false;
    return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
  }

  /// Carrega o tema salvo localmente no dispositivo antes de `runApp(...)`.
  Future<ThemeMode> loadSavedThemeMode() async {
    String? rawMode;
    bool? promptSeen;
    bool? releaseNotesSeen;

    // 1. Tenta ler das SharedPreferences nativas do Android (pula em testes com override)
    if (!kIsWeb &&
        storageDirectoryOverride == null &&
        defaultTargetPlatform == TargetPlatform.android) {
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

    // 2. Fallback / armazenamento local em arquivo JSON (Linux Desktop, testes e promptSeen)
    try {
      final file = _resolveLocalPrefsFile();
      if (file != null && file.existsSync()) {
        final decoded = jsonDecode(file.readAsStringSync());
        if (decoded is Map) {
          if (rawMode == null && decoded['themeMode'] is String) {
            rawMode = (decoded['themeMode'] as String).trim();
          }
          if (decoded[themePromptSeenKey] is bool) {
            promptSeen = decoded[themePromptSeenKey] as bool;
          }
          if (decoded[releaseNotesSeenKey] is bool) {
            releaseNotesSeen = decoded[releaseNotesSeenKey] as bool;
          }
          if (decoded['avatarFrameId'] is String &&
              (decoded['avatarFrameId'] as String).trim().isNotEmpty) {
            _avatarFrameId = (decoded['avatarFrameId'] as String).trim();
          }
        }
      }
    } catch (_) {}

    if (promptSeen != null) {
      _hasSeenThemePrompt = promptSeen;
    }
    if (releaseNotesSeen != null) {
      _hasSeenReleaseNotes = releaseNotesSeen;
    }

    final parsedVisual = _parseVisualTheme(rawMode);
    if (parsedVisual != null) {
      _visualTheme = parsedVisual;
      _themeMode = _themeModeForVisual(parsedVisual);
      notifyListeners();
      return _themeMode;
    }

    final parsed = _parseThemeMode(rawMode);
    if (parsed != null && _themeMode != parsed) {
      _themeMode = parsed;
      _visualTheme = parsed == ThemeMode.dark
          ? AppVisualTheme.dark
          : AppVisualTheme.light;
      notifyListeners();
    }
    return _themeMode;
  }

  void setVisualTheme(
    AppVisualTheme visual, {
    bool persist = true,
    bool markPromptSeen = false,
  }) {
    final nextMode = _themeModeForVisual(visual);
    final changed = _visualTheme != visual ||
        _themeMode != nextMode ||
        (markPromptSeen && !_hasSeenThemePrompt);
    _visualTheme = visual;
    _themeMode = nextMode;
    if (markPromptSeen) {
      _hasSeenThemePrompt = true;
    }
    if (changed) {
      notifyListeners();
    }
    if (persist) {
      unawaited(_persistPreferences());
    }
  }

  void markThemePromptSeen({bool persist = true}) {
    if (_hasSeenThemePrompt) return;
    _hasSeenThemePrompt = true;
    notifyListeners();
    if (persist) {
      unawaited(_persistPreferences());
    }
  }

  void markReleaseNotesSeen({bool persist = true}) {
    if (_hasSeenReleaseNotes) return;
    _hasSeenReleaseNotes = true;
    notifyListeners();
    if (persist) {
      unawaited(_persistPreferences());
    }
  }

  void setThemeMode(ThemeMode mode, {bool persist = true}) {
    final nextVisual =
        mode == ThemeMode.dark ? AppVisualTheme.dark : AppVisualTheme.light;
    if (_themeMode == mode && _visualTheme == nextVisual) {
      if (persist) {
        unawaited(_persistPreferences());
      }
      return;
    }
    _themeMode = mode;
    _visualTheme = nextVisual;
    notifyListeners();
    if (persist) {
      unawaited(_persistPreferences());
    }
  }

  void toggleLightDark(BuildContext context) {
    final nextMode =
        isDarkActive(context) ? ThemeMode.light : ThemeMode.dark;
    setThemeMode(nextMode);
  }

  /// Alterna rapidamente entre os 3 modos (Claro -> Escuro AMOLED -> Natal).
  void cycleVisualTheme() {
    switch (_visualTheme) {
      case AppVisualTheme.light:
        setVisualTheme(AppVisualTheme.dark);
        break;
      case AppVisualTheme.dark:
        setVisualTheme(AppVisualTheme.christmas);
        break;
      case AppVisualTheme.christmas:
      case AppVisualTheme.aurora:
        setVisualTheme(AppVisualTheme.light);
        break;
    }
  }

  void setAvatarFrameId(String frameId, {bool persist = true}) {
    final normalized = frameId.trim().isEmpty ? 'gold' : frameId.trim();
    if (_avatarFrameId == normalized) return;
    _avatarFrameId = normalized;
    notifyListeners();
    if (persist) {
      unawaited(_persistPreferences());
    }
  }

  void resetToDefault({bool clearStorage = true}) {
    final changed = _themeMode != ThemeMode.light ||
        _visualTheme != AppVisualTheme.light ||
        _hasSeenThemePrompt ||
        _hasSeenReleaseNotes;
    _themeMode = ThemeMode.light;
    _visualTheme = AppVisualTheme.light;
    _hasSeenThemePrompt = false;
    _hasSeenReleaseNotes = false;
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

  Future<void> _persistPreferences() async {
    final code = _visualTheme.code;

    try {
      final file = _resolveLocalPrefsFile();
      if (file != null) {
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(
          jsonEncode(<String, dynamic>{
            'themeMode': code,
            themePromptSeenKey: _hasSeenThemePrompt,
            releaseNotesSeenKey: _hasSeenReleaseNotes,
            'avatarFrameId': _avatarFrameId,
          }),
          flush: true,
        );
      }
    } catch (_) {}

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _nativeChannel.invokeMethod<dynamic>(
          'writeThemePreference',
          <String, dynamic>{'mode': code},
        );
      } catch (_) {}
      try {
        await _nativeChannel.invokeMethod<dynamic>(
          'setAppIconVariant',
          <String, dynamic>{'variant': isChristmas ? 'christmas' : 'default'},
        );
      } catch (_) {}
    }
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
        if (!kIsWeb && Platform.isLinux && !isRunningInFlutterTest) {
          final xdgDataHome = Platform.environment['XDG_DATA_HOME'];
          final baseDir = (xdgDataHome != null && xdgDataHome.trim().isNotEmpty)
              ? xdgDataHome.trim()
              : '$home${Platform.pathSeparator}.local${Platform.pathSeparator}share';
          final appDir = Directory(
            '$baseDir${Platform.pathSeparator}our_space',
          );
          if (!appDir.existsSync()) {
            appDir.createSync(recursive: true);
          }
          return File(
            '${appDir.path}${Platform.pathSeparator}theme_pref.json',
          );
        }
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

  static ThemeMode _themeModeForVisual(AppVisualTheme visual) {
    switch (visual) {
      case AppVisualTheme.light:
        return ThemeMode.light;
      case AppVisualTheme.dark:
      case AppVisualTheme.christmas:
      case AppVisualTheme.aurora:
        return ThemeMode.dark;
    }
  }

  static AppVisualTheme? _parseVisualTheme(String? raw) {
    switch (raw) {
      case 'dark':
        return AppVisualTheme.dark;
      case 'light':
        return AppVisualTheme.light;
      case 'christmas':
        return AppVisualTheme.christmas;
      case 'aurora':
        return AppVisualTheme.aurora;
      default:
        return null;
    }
  }

  static ThemeMode? _parseThemeMode(String? raw) {
    switch (raw) {
      case 'dark':
      case 'christmas':
      case 'aurora':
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
