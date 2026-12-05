import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:our_space/app.dart';
import 'package:our_space/core/theme/app_colors.dart';
import 'package:our_space/core/theme/app_theme.dart';
import 'package:our_space/core/theme/app_theme_controller.dart';
import 'package:our_space/core/widgets/our_space_logo.dart';
import 'package:our_space/core/widgets/release_notes_dialog.dart';
import 'package:our_space/core/widgets/theme_welcome_dialog.dart';
import 'package:our_space/core/widgets/floral_decorations.dart';
import 'package:our_space/features/planning/data/services/encounter_theme_service.dart';

void main() {
  late Directory tempThemeDir;

  setUp(() {
    tempThemeDir = Directory.systemTemp.createTempSync('our_space_theme_test_');
    AppThemeController.storageDirectoryOverride = tempThemeDir;
    AppThemeController.instance.resetToDefault();
  });

  tearDown(() {
    AppThemeController.instance.resetToDefault();
    AppThemeController.storageDirectoryOverride = null;
    if (tempThemeDir.existsSync()) {
      tempThemeDir.deleteSync(recursive: true);
    }
  });

  test('1. Paleta oficial OUR SPACE preserva Azul #397BFA, Rosa #F078B5 e Dark Mode AMOLED #000000', () {
    expect(AppColors.primaryBlue, const Color(0xFF397BFA));
    expect(AppColors.primaryPink, const Color(0xFFF078B5));
    expect(AppColors.amoledBlackBackground, const Color(0xFF000000));
    expect(AppColors.darkNavyBackground, const Color(0xFF000000));
    expect(AppColors.darkCardSurface, const Color(0xFF0D1117));
    expect(AppColors.darkSubtleBorder, const Color(0xFF1E2634));
    expect(AppColors.darkElevatedSurface, const Color(0xFF161B24));
    expect(AppColors.darkElevatedBorder, const Color(0xFF263042));
    expect(AppColors.darkTextPrimary, const Color(0xFFF8FAFC));
    expect(AppColors.darkTextSecondary, const Color(0xFFCBD5E1));
    expect(AppColors.darkTextMuted, const Color(0xFF8B98A9));

    final dark = AppTheme.darkTheme;
    expect(dark.brightness, Brightness.dark);
    expect(dark.scaffoldBackgroundColor, const Color(0xFF000000));
    expect(dark.colorScheme.surface, const Color(0xFF000000));
    expect(dark.colorScheme.primary, const Color(0xFF397BFA));
    expect(dark.colorScheme.secondary, const Color(0xFFF078B5));
  });

  testWidgets(
    '2. Logotipo exclusivo OUR SPACE e alternância Claro/Escuro AMOLED #000000 funcionam ao vivo na Home',
    (WidgetTester tester) async {
      await tester.pumpWidget(const OurSpaceApp());
      await tester.pumpAndSettle();

      // Verifica presença do logotipo exclusivo
      expect(find.byType(OurSpaceLogo), findsOneWidget);

      // Inicia em Light Mode
      final lightContext = tester.element(find.byType(OurSpaceLogo));
      expect(Theme.of(lightContext).brightness, Brightness.light);

      // Alterna para Dark Mode AMOLED (#000000) tocando no botão do cabeçalho
      final toggleBtn = find.byKey(const ValueKey('theme_mode_toggle_btn'));
      expect(toggleBtn, findsOneWidget);
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();

      final darkContext = tester.element(find.byType(OurSpaceLogo));
      expect(Theme.of(darkContext).brightness, Brightness.dark);
      expect(
        Theme.of(darkContext).scaffoldBackgroundColor,
        const Color(0xFF000000),
      );

      // Volta para Light Mode
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      final restoredContext = tester.element(find.byType(OurSpaceLogo));
      expect(Theme.of(restoredContext).brightness, Brightness.light);
    },
  );

  testWidgets(
    '3. Layout responsivo em 320px renderiza sem overflow no Dark Mode #101B38',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const OurSpaceApp(
          themeModeOverride: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(OurSpaceLogo), findsOneWidget);
      expect(find.text('OUR SPACE'), findsOneWidget);
      expect(find.byType(FloralHeroMedallion), findsOneWidget);

      // Verifica que EncounterThemeSpec no Dark Mode usa superfícies escuras (#0D1117 / #161B24) em vez de pastéis claros
      for (final spec in EncounterThemeSpec.catalog.values) {
        final darkGradient = spec.backgroundGradientOf(true);
        expect(darkGradient.first, AppColors.darkCardSurface);
        expect(darkGradient[1], AppColors.darkElevatedSurface);
      }
    },
  );

  test(
    '4. Persistência local do Modo Escuro carrega ThemeMode.dark antes do primeiro frame',
    () async {
      expect(AppThemeController.instance.themeMode, ThemeMode.light);

      // Usuário escolhe Modo Escuro no aparelho -> grava no storage local do dispositivo
      AppThemeController.instance.setThemeMode(ThemeMode.dark);
      expect(AppThemeController.instance.themeMode, ThemeMode.dark);

      // Simula reinicialização do app em memória sem apagar o arquivo local
      AppThemeController.instance.resetToDefault(clearStorage: false);
      expect(AppThemeController.instance.themeMode, ThemeMode.light);

      // Antes de runApp(...), loadSavedThemeMode() restaura ThemeMode.dark
      final loaded = await AppThemeController.instance.loadSavedThemeMode();
      expect(loaded, ThemeMode.dark);
      expect(AppThemeController.instance.themeMode, ThemeMode.dark);
    },
  );

  test(
    '5. Persistência dos 3 modos visuais (dark, light, christmas) e tokens natalinos',
    () async {
      AppThemeController.instance.setVisualTheme(AppVisualTheme.christmas);
      expect(AppThemeController.instance.visualTheme, AppVisualTheme.christmas);
      expect(AppThemeController.instance.isChristmas, isTrue);

      AppThemeController.instance.resetToDefault(clearStorage: false);
      expect(AppThemeController.instance.isChristmas, isFalse);

      await AppThemeController.instance.loadSavedThemeMode();
      expect(AppThemeController.instance.visualTheme, AppVisualTheme.christmas);
      expect(AppThemeController.instance.isChristmas, isTrue);
      expect(AppTheme.christmasTheme.scaffoldBackgroundColor, AppColors.christmasBackground);
    },
  );

  testWidgets(
    '6. Modal pós-atualização permite escolher tema Natal, marca flag e renderiza logo natalina',
    (tester) async {
      AppThemeController.instance.resetToDefault(clearStorage: true);
      expect(AppThemeController.instance.hasSeenThemePrompt, isFalse);

      await tester.pumpWidget(
        ListenableBuilder(
          listenable: AppThemeController.instance,
          builder: (context, _) {
            final ctrl = AppThemeController.instance;
            return MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: ctrl.isChristmas
                  ? AppTheme.christmasTheme
                  : AppTheme.darkTheme,
              themeMode: ctrl.themeMode,
              home: Builder(
                builder: (ctx) => Scaffold(
                  backgroundColor: AppColors.backgroundOf(ctx),
                  body: Column(
                    children: [
                      const OurSpaceLogo(size: 40),
                      ElevatedButton(
                        key: const ValueKey('open_welcome_btn'),
                        onPressed: () => showThemeWelcomeDialog(ctx),
                        child: const Text('Abrir'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );

      await tester.tap(find.byKey(const ValueKey('open_welcome_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Escolha seu visual'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('theme_option_christmas')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar visual'));
      await tester.pumpAndSettle();

      expect(AppThemeController.instance.visualTheme, AppVisualTheme.christmas);
      expect(AppThemeController.instance.hasSeenThemePrompt, isTrue);
      expect(find.byType(OurSpaceLogo), findsOneWidget);
    },
  );

  testWidgets(
    '7. Modal de Nota de Atualização (v1.4.0) exibe novidades e persiste release_notes_seen_v1_4_0',
    (tester) async {
      AppThemeController.instance.resetToDefault(clearStorage: true);
      expect(AppThemeController.instance.hasSeenReleaseNotes, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                key: const ValueKey('open_notes_btn'),
                onPressed: () => showReleaseNotesDialog(ctx),
                child: const Text('Novidades'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('open_notes_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Novidades do OUR SPACE'), findsOneWidget);
      expect(find.text('Versão 1.4.0'), findsOneWidget);
      expect(
        find.text('Árvore 3D Real estilo Blender com Arrastar-e-Soltar'),
        findsOneWidget,
      );
      expect(find.text('Níveis de Sintonia & Desbloqueios'), findsOneWidget);
      await tester.tap(find.text('Entendi, vamos lá!'));
      await tester.pumpAndSettle();

      expect(AppThemeController.instance.hasSeenReleaseNotes, isTrue);
      AppThemeController.instance.resetToDefault(clearStorage: false);
      await AppThemeController.instance.loadSavedThemeMode();
      expect(AppThemeController.instance.hasSeenReleaseNotes, isTrue);
    },
  );
}
