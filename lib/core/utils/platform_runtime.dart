import 'dart:io';

import 'package:flutter/foundation.dart';

/// Indica se o código está rodando dentro da suíte `flutter_test`.
bool get isRunningInFlutterTest =>
    !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

/// Indica se o aplicativo está rodando no binário Linux Desktop real (fora de testes).
bool get isLinuxDesktopRuntime =>
    !kIsWeb && Platform.isLinux && !isRunningInFlutterTest;
