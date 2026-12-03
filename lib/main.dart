import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app.dart';
import 'core/services/firebase_bootstrap_service.dart';
import 'core/theme/app_theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Carrega a preferência local de Tema (Claro / Escuro AMOLED) antes do 1º frame
  await AppThemeController.instance.loadSavedThemeMode();

  await FirebaseBootstrapService.initialize();

  if (kIsWeb || !Platform.isLinux) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
  }

  runApp(const OurSpaceApp());
}
