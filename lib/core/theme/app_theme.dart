import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';

/// Configuração Material 3 personalizada (Light Mode Editorial & Floral) do OUR SPACE.
abstract final class AppTheme {
  static ThemeData get lightTheme {
    const colorScheme = ColorScheme.light(
      primary: AppColors.primaryPink,
      secondary: AppColors.primaryBlue,
      surface: AppColors.pureWhite,
      onPrimary: AppColors.pureWhite,
      onSecondary: AppColors.pureWhite,
      onSurface: AppColors.textPrimary,
      onSurfaceVariant: AppColors.textSecondary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.softBlushBackground,
      colorScheme: colorScheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: AppColors.textPrimary),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          systemNavigationBarColor: AppColors.pureWhite,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 26,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        titleLarge: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 17.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleMedium: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 15,
          height: 1.45,
        ),
        bodyMedium: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 13.5,
          height: 1.4,
        ),
        labelMedium: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.pureWhite,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(
            color: AppColors.subtleBorder,
            width: 1,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.pureWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.pureWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      dividerColor: AppColors.subtleBorder,
    );
  }

  /// Dark Mode AMOLED oficial do OUR SPACE (#000000 + Azul #397BFA + Rosa #F078B5).
  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      primary: AppColors.primaryBlue,
      secondary: AppColors.primaryPink,
      surface: AppColors.amoledBlackBackground,
      surfaceContainer: AppColors.darkCardSurface,
      surfaceContainerHigh: AppColors.darkElevatedSurface,
      onPrimary: AppColors.pureWhite,
      onSecondary: AppColors.pureWhite,
      onSurface: AppColors.darkTextPrimary,
      onSurfaceVariant: AppColors.darkTextSecondary,
      outline: AppColors.darkSubtleBorder,
      outlineVariant: AppColors.darkElevatedBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.amoledBlackBackground,
      colorScheme: colorScheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: AppColors.darkTextPrimary),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: AppColors.darkCardSurface,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        titleTextStyle: TextStyle(
          color: AppColors.darkTextPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: AppColors.darkTextPrimary,
          fontSize: 26,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        titleLarge: TextStyle(
          color: AppColors.darkTextPrimary,
          fontSize: 17.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleMedium: TextStyle(
          color: AppColors.darkTextPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(
          color: AppColors.darkTextPrimary,
          fontSize: 15,
          height: 1.45,
        ),
        bodyMedium: TextStyle(
          color: AppColors.darkTextSecondary,
          fontSize: 13.5,
          height: 1.4,
        ),
        bodySmall: TextStyle(
          color: AppColors.darkTextMuted,
          fontSize: 12,
          height: 1.35,
        ),
        labelMedium: TextStyle(
          color: AppColors.darkTextMuted,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkCardSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(
            color: AppColors.darkSubtleBorder,
            width: 1,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkCardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkCardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkElevatedSurface,
        hintStyle: const TextStyle(color: AppColors.darkTextMuted),
        labelStyle: const TextStyle(color: AppColors.darkTextSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkElevatedBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkElevatedBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
        ),
      ),
      dividerColor: AppColors.darkSubtleBorder,
      dividerTheme: const DividerThemeData(
        color: AppColors.darkSubtleBorder,
        thickness: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.darkElevatedSurface,
        selectedColor: AppColors.primaryPink.withValues(alpha: 0.18),
        labelStyle: const TextStyle(color: AppColors.darkTextSecondary),
        side: const BorderSide(color: AppColors.darkElevatedBorder),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: AppColors.darkElevatedSurface,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: AppColors.darkTextPrimary),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.darkElevatedSurface,
        contentTextStyle: TextStyle(color: AppColors.darkTextPrimary),
        actionTextColor: AppColors.primaryPink,
        behavior: SnackBarBehavior.floating,
      ),
      datePickerTheme: const DatePickerThemeData(
        backgroundColor: AppColors.darkCardSurface,
        surfaceTintColor: Colors.transparent,
        headerForegroundColor: AppColors.darkTextPrimary,
      ),
      timePickerTheme: const TimePickerThemeData(
        backgroundColor: AppColors.darkCardSurface,
      ),
      listTileTheme: const ListTileThemeData(
        textColor: AppColors.darkTextPrimary,
        iconColor: AppColors.darkTextSecondary,
      ),
    );
  }

  /// Tema Natalino oficial do OUR SPACE (#07110E + Esmeralda + Vermelho + Ouro).
  static ThemeData get christmasTheme {
    final base = darkTheme;
    const colorScheme = ColorScheme.dark(
      primary: AppColors.christmasRed,
      secondary: AppColors.christmasEmerald,
      tertiary: AppColors.christmasGold,
      surface: AppColors.christmasBackground,
      surfaceContainer: AppColors.christmasCardSurface,
      surfaceContainerHigh: AppColors.christmasElevatedSurface,
      onPrimary: AppColors.pureWhite,
      onSecondary: AppColors.pureWhite,
      onSurface: AppColors.christmasTextPrimary,
      onSurfaceVariant: AppColors.christmasTextSecondary,
      outline: AppColors.christmasBorder,
      outlineVariant: AppColors.christmasBorder,
    );

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.christmasBackground,
      colorScheme: colorScheme,
      appBarTheme: base.appBarTheme.copyWith(
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: AppColors.christmasCardSurface,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.christmasCardSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(
            color: AppColors.christmasBorder,
            width: 1,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.christmasCardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.christmasCardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      dividerColor: AppColors.christmasBorder,
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.christmasElevatedSurface,
        selectedColor: AppColors.christmasRed.withValues(alpha: 0.22),
        labelStyle: const TextStyle(color: AppColors.christmasTextSecondary),
        side: const BorderSide(color: AppColors.christmasBorder),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: AppColors.christmasElevatedSurface,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: AppColors.christmasTextPrimary),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.christmasElevatedSurface,
        contentTextStyle: TextStyle(color: AppColors.christmasTextPrimary),
        actionTextColor: AppColors.christmasGold,
        behavior: SnackBarBehavior.floating,
      ),
      datePickerTheme: const DatePickerThemeData(
        backgroundColor: AppColors.christmasCardSurface,
        surfaceTintColor: Colors.transparent,
        headerForegroundColor: AppColors.christmasTextPrimary,
      ),
      timePickerTheme: const TimePickerThemeData(
        backgroundColor: AppColors.christmasCardSurface,
      ),
    );
  }

  /// Tema Secreto Aurora Boreal (Nível 4 - 200+ pts de sintonia).
  static ThemeData get auroraTheme {
    final base = darkTheme;
    const colorScheme = ColorScheme.dark(
      primary: AppColors.auroraTeal,
      secondary: AppColors.auroraViolet,
      tertiary: AppColors.auroraTeal,
      surface: AppColors.auroraBackground,
      surfaceContainer: AppColors.auroraCardSurface,
      surfaceContainerHigh: AppColors.auroraElevatedSurface,
      onPrimary: AppColors.auroraBackground,
      onSecondary: AppColors.pureWhite,
      onSurface: AppColors.darkTextPrimary,
      onSurfaceVariant: AppColors.darkTextSecondary,
      outline: AppColors.auroraBorder,
      outlineVariant: AppColors.auroraBorder,
    );

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.auroraBackground,
      colorScheme: colorScheme,
      appBarTheme: base.appBarTheme.copyWith(
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: AppColors.auroraCardSurface,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.auroraCardSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(
            color: AppColors.auroraBorder,
            width: 1,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.auroraCardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.auroraCardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      dividerColor: AppColors.auroraBorder,
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.auroraElevatedSurface,
        selectedColor: AppColors.auroraTeal.withValues(alpha: 0.22),
        labelStyle: const TextStyle(color: AppColors.darkTextSecondary),
        side: const BorderSide(color: AppColors.auroraBorder),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: AppColors.auroraElevatedSurface,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: AppColors.darkTextPrimary),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.auroraElevatedSurface,
        contentTextStyle: TextStyle(color: AppColors.darkTextPrimary),
        actionTextColor: AppColors.auroraTeal,
        behavior: SnackBarBehavior.floating,
      ),
      datePickerTheme: const DatePickerThemeData(
        backgroundColor: AppColors.auroraCardSurface,
        surfaceTintColor: Colors.transparent,
        headerForegroundColor: AppColors.darkTextPrimary,
      ),
      timePickerTheme: const TimePickerThemeData(
        backgroundColor: AppColors.auroraCardSurface,
      ),
    );
  }
}
