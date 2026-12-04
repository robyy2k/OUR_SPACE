import 'package:flutter/material.dart';
import 'app_theme_controller.dart';

/// Paleta oficial clara e delicada do projeto OUR SPACE
/// (inspirada na linguagem visual editorial suave, floral e limpa).
abstract final class AppColors {
  /// Fundo branco rosado muito suave para as telas: #FFF8FB
  static const Color softBlushBackground = Color(0xFFFFF8FB);

  /// Rosa pastel oficial: #FCE8F0
  static const Color pastelPink = Color(0xFFFCE8F0);

  /// Azul suave oficial: #E7EEFF
  static const Color softBlue = Color(0xFFE7EEFF);

  /// Branco puro para cards e superfícies: #FFFFFF
  static const Color pureWhite = Color(0xFFFFFFFF);

  /// Azul principal: #397BFA
  static const Color primaryBlue = Color(0xFF397BFA);

  /// Rosa principal: #F078B5
  static const Color primaryPink = Color(0xFFF078B5);

  /// Texto escuro principal (ameixa/chumbo suave): #493B50
  static const Color textPrimary = Color(0xFF493B50);

  /// Texto secundário suave: #85748D
  static const Color textSecondary = Color(0xFF85748D);

  /// Borda muito leve para divisores e contornos: #F3E5ED
  static const Color subtleBorder = Color(0xFFF3E5ED);

  // =========================================================================
  // PALETA OFICIAL DARK MODE AMOLED OUR SPACE (#000000)
  // =========================================================================

  /// Preto puro AMOLED oficial do Dark Mode: #000000
  static const Color amoledBlackBackground = Color(0xFF000000);

  /// Fundo principal do Dark Mode oficial (evoluído para Preto Puro AMOLED #000000)
  static const Color darkNavyBackground = amoledBlackBackground;

  /// Card nível 1 no Dark Mode AMOLED: #0D1117
  static const Color darkCardSurface = Color(0xFF0D1117);

  /// Borda sutil (1px) do card nível 1 no Dark Mode: #1E2634
  static const Color darkSubtleBorder = Color(0xFF1E2634);

  /// Card nível 2 / superfície elevada / inputs no Dark Mode: #161B24
  static const Color darkElevatedSurface = Color(0xFF161B24);

  /// Borda do card nível 2 / inputs no Dark Mode: #263042
  static const Color darkElevatedBorder = Color(0xFF263042);

  /// Texto principal branco nítido (WCAG AA+) no Dark Mode AMOLED: #F8FAFC
  static const Color darkTextPrimary = Color(0xFFF8FAFC);

  /// Texto secundário cinza claro legível (WCAG AA+) no Dark Mode AMOLED: #CBD5E1
  static const Color darkTextSecondary = Color(0xFFCBD5E1);

  /// Legenda / texto auxiliar no Dark Mode AMOLED: #8B98A9
  static const Color darkTextMuted = Color(0xFF8B98A9);

  /// Verde esmeralda legível no Dark Mode
  static const Color darkSuccessEmerald = Color(0xFF34D399);

  /// Azul suave no Dark Mode AMOLED
  static const Color darkSoftBlue = Color(0xFF121D33);

  /// Rosa suave no Dark Mode AMOLED
  static const Color darkSoftPink = Color(0xFF241322);

  /// Sombra natural para cards no Dark Mode
  static const List<BoxShadow> darkCardShadow = [
    BoxShadow(
      color: Color(0x40050A18),
      blurRadius: 20,
      spreadRadius: 0,
      offset: Offset(0, 6),
    ),
  ];

  // =========================================================================
  // PALETA OFICIAL NATALINA OUR SPACE (#07110E + Esmeralda + Vermelho + Ouro)
  // =========================================================================

  static const Color christmasBackground = Color(0xFF07110E);
  static const Color christmasCardSurface = Color(0xFF0E1F1A);
  static const Color christmasElevatedSurface = Color(0xFF152B24);
  static const Color christmasBorder = Color(0xFF234238);
  static const Color christmasTextPrimary = Color(0xFFF8FAFC);
  static const Color christmasTextSecondary = Color(0xFFCBD5E1);
  static const Color christmasRed = Color(0xFFE11D48);
  static const Color christmasEmerald = Color(0xFF10B981);
  static const Color christmasGold = Color(0xFFF59E0B);

  // =========================================================================
  // PALETA SECRETA AURORA BOREAL (Nível 4 - 200+ pts de sintonia)
  // =========================================================================

  static const Color auroraBackground = Color(0xFF050B14);
  static const Color auroraCardSurface = Color(0xFF0C1726);
  static const Color auroraElevatedSurface = Color(0xFF132236);
  static const Color auroraBorder = Color(0xFF1E344D);
  static const Color auroraTeal = Color(0xFF2DD4BF);
  static const Color auroraViolet = Color(0xFFA855F7);

  // =========================================================================
  // HELPERS SENSÍVEIS AO TEMA ATIVO (LIGHT / DARK / CHRISTMAS / AURORA)
  // =========================================================================

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static bool isChristmas(BuildContext context) =>
      isDark(context) && AppThemeController.instance.isChristmas;

  static bool isAurora(BuildContext context) =>
      isDark(context) && AppThemeController.instance.isAurora;

  static Color backgroundOf(BuildContext context) {
    if (isChristmas(context)) return christmasBackground;
    if (isAurora(context)) return auroraBackground;
    return isDark(context) ? darkNavyBackground : softBlushBackground;
  }

  static Color surfaceOf(BuildContext context) {
    if (isChristmas(context)) return christmasCardSurface;
    if (isAurora(context)) return auroraCardSurface;
    return isDark(context) ? darkCardSurface : pureWhite;
  }

  static Color elevatedSurfaceOf(BuildContext context) {
    if (isChristmas(context)) return christmasElevatedSurface;
    if (isAurora(context)) return auroraElevatedSurface;
    return isDark(context) ? darkElevatedSurface : pureWhite;
  }

  static Color borderOf(BuildContext context) {
    if (isChristmas(context)) return christmasBorder;
    if (isAurora(context)) return auroraBorder;
    return isDark(context) ? darkSubtleBorder : subtleBorder;
  }

  static Color textPrimaryOf(BuildContext context) {
    if (isChristmas(context)) return christmasTextPrimary;
    return isDark(context) ? darkTextPrimary : textPrimary;
  }

  static Color textSecondaryOf(BuildContext context) {
    if (isChristmas(context)) return christmasTextSecondary;
    return isDark(context) ? darkTextSecondary : textSecondary;
  }

  static Color accentBlueOf(BuildContext context) {
    if (isChristmas(context)) return christmasEmerald;
    if (isAurora(context)) return auroraTeal;
    return primaryBlue;
  }

  static Color accentPinkOf(BuildContext context) {
    if (isChristmas(context)) return christmasRed;
    if (isAurora(context)) return auroraViolet;
    return primaryPink;
  }

  static Color softBlueOf(BuildContext context) {
    if (isChristmas(context)) return christmasEmerald.withValues(alpha: 0.14);
    if (isAurora(context)) return auroraTeal.withValues(alpha: 0.14);
    return isDark(context) ? darkSoftBlue : softBlue;
  }

  static Color softPinkOf(BuildContext context) {
    if (isChristmas(context)) return christmasRed.withValues(alpha: 0.14);
    if (isAurora(context)) return auroraViolet.withValues(alpha: 0.14);
    return isDark(context) ? darkSoftPink : pastelPink;
  }

  static Color elevatedBorderOf(BuildContext context) {
    if (isChristmas(context)) return christmasBorder;
    if (isAurora(context)) return auroraBorder;
    return isDark(context) ? darkElevatedBorder : subtleBorder;
  }

  static Color textMutedOf(BuildContext context) =>
      isDark(context) ? darkTextMuted : textSecondary;

  /// Card rosado suave (claro) ou card nível 2 (escuro/natal/aurora).
  static Color softPinkCardOf(BuildContext context) {
    if (isChristmas(context)) return christmasElevatedSurface;
    if (isAurora(context)) return auroraElevatedSurface;
    return isDark(context) ? darkElevatedSurface : softBlushBackground;
  }

  /// Badge azul/esmeralda/aurora translúcido harmonizado com o tema ativo.
  static Color badgeBlueOf(BuildContext context) {
    if (isChristmas(context)) return christmasEmerald.withValues(alpha: 0.16);
    if (isAurora(context)) return auroraTeal.withValues(alpha: 0.16);
    return isDark(context) ? primaryBlue.withValues(alpha: 0.14) : softBlue;
  }

  /// Badge rosa/vermelho/violeta translúcido harmonizado com o tema ativo.
  static Color badgePinkOf(BuildContext context) {
    if (isChristmas(context)) return christmasRed.withValues(alpha: 0.16);
    if (isAurora(context)) return auroraViolet.withValues(alpha: 0.16);
    return isDark(context) ? primaryPink.withValues(alpha: 0.14) : pastelPink;
  }

  static List<BoxShadow> cardShadowOf(BuildContext context) =>
      isDark(context) ? darkCardShadow : softCardShadow;

  /// Sombra natural e leve para cards brancos
  static const List<BoxShadow> softCardShadow = [
    BoxShadow(
      color: Color(0x12493B50),
      blurRadius: 22,
      spreadRadius: 0,
      offset: Offset(0, 7),
    ),
    BoxShadow(
      color: Color(0x0AF078B5),
      blurRadius: 10,
      spreadRadius: 0,
      offset: Offset(0, 2),
    ),
  ];

  /// Sombra circular destacada para o medalhão central
  static const List<BoxShadow> medallionShadow = [
    BoxShadow(
      color: Color(0x1C493B50),
      blurRadius: 30,
      spreadRadius: 2,
      offset: Offset(0, 10),
    ),
    BoxShadow(
      color: Color(0x1AF078B5),
      blurRadius: 18,
      spreadRadius: 0,
      offset: Offset(0, 4),
    ),
  ];

  /// Compatibilidade semântica com referências antigas e componentes
  static const Color navyBackground = softBlushBackground;
  static const Color secondaryBackground = pureWhite;
  static const Color cardWhite = pureWhite;
  static const Color backgroundSnowPink = softBlushBackground;
  static const Color borderSoftRose = subtleBorder;
  static const Color textMuted = textSecondary;
  static const Color successMint = Color(0xFF4DB6AC);
  static const Color alertCoral = Color(0xFFE57373);
  static const Color cardSurface = pureWhite;
  static const Color cardBorder = subtleBorder;
  static const Color softPinkCard = softBlushBackground;
  static const Color softBlueCard = softBlue;
  static const Color softPinkPill = pastelPink;
  static const Color softBluePill = softBlue;
  static const Color dangerCoral = alertCoral;
  static const Color warningAmber = Color(0xFFF4A261);

  /// Gradiente suave pastel (Rosa pastel -> Azul suave)
  static const LinearGradient softPastelGradient = LinearGradient(
    colors: [pastelPink, softBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Gradiente de acento delicado (Azul principal -> Rosa principal)
  static const LinearGradient coupleGradient = LinearGradient(
    colors: [primaryBlue, primaryPink],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient subtleSurfaceGradient = const LinearGradient(
    colors: [pastelPink, softBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
