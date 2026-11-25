import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../models/planning_event_model.dart';
import 'couple_routine_status_service.dart';

/// Temas visuais disponíveis para o medalhão/bolinha do Próximo Encontro na Home.
enum EncounterThemeType {
  beach(shortLabel: 'Praia'),
  romanticDinner(shortLabel: 'Jantar romântico'),
  atHome(shortLabel: 'Em casa'),
  cinema(shortLabel: 'Cinema'),
  outing(shortLabel: 'Passeio'),
  travel(shortLabel: 'Viagem'),
  cafe(shortLabel: 'Café'),
  park(shortLabel: 'Parque'),
  shopping(shortLabel: 'Compras'),
  defaultRomantic(shortLabel: 'Encontro especial');

  const EncounterThemeType({required this.shortLabel});

  final String shortLabel;
}

/// Especificação visual pastel e delicada para um tema de encontro no medalhão.
class EncounterThemeSpec {
  const EncounterThemeSpec({
    required this.type,
    required this.label,
    required this.emojis,
    required this.backgroundGradient,
    required this.ringColor,
    required this.accentTextColor,
    required this.badgeBackgroundColor,
    required this.petalPrimaryColor,
    required this.petalSecondaryColor,
    required this.motifColor,
  });

  final EncounterThemeType type;
  final String label;
  final List<String> emojis;
  final List<Color> backgroundGradient;
  final Color ringColor;
  final Color accentTextColor;
  final Color badgeBackgroundColor;
  final Color petalPrimaryColor;
  final Color petalSecondaryColor;
  final Color motifColor;

  /// Emojis principais exibidos na pílula superior de forma equilibrada.
  String get headerEmojiStrip => emojis.take(2).join(' ');

  /// Emoji discreto complementar para o rodapé/detalhe temático.
  String get accentEmoji => emojis.length > 2 ? emojis[2] : emojis.first;

  bool get isDefaultTheme => type == EncounterThemeType.defaultRomantic;

  /// Cor de identidade do tema usada para tingir superfícies no Dark Mode.
  Color get _darkTintSource =>
      isDefaultTheme ? AppColors.primaryPink : accentTextColor;

  /// Gradiente do medalhão respeitando o tema ativo (claro pastel / escuro AMOLED).
  List<Color> backgroundGradientOf(bool isDark) {
    if (!isDark) return backgroundGradient;
    return [
      AppColors.darkCardSurface,
      AppColors.darkElevatedSurface,
      Color.lerp(AppColors.darkElevatedSurface, _darkTintSource, 0.18)!,
    ];
  }

  /// Fundo translúcido do badge do tema no Dark Mode.
  Color badgeBackgroundOf(bool isDark) =>
      isDark ? _darkTintSource.withValues(alpha: 0.16) : badgeBackgroundColor;

  /// Texto de destaque legível sobre superfícies escuras.
  Color accentTextOf(bool isDark) =>
      isDark ? Color.lerp(_darkTintSource, Colors.white, 0.35)! : accentTextColor;

  /// Anel do medalhão harmonizado com o fundo escuro.
  Color ringColorOf(bool isDark) => isDark
      ? (isDefaultTheme
          ? AppColors.primaryPink.withValues(alpha: 0.45)
          : _darkTintSource.withValues(alpha: 0.65))
      : ringColor;

  static const EncounterThemeSpec defaultRomantic = EncounterThemeSpec(
    type: EncounterThemeType.defaultRomantic,
    label: 'Encontro especial',
    emojis: ['💕', '✨'],
    backgroundGradient: [
      Color(0xFFFFFFFF),
      Color(0xFFFFF8FB),
      Color(0xFFFCE8F0),
    ],
    ringColor: AppColors.pastelPink,
    accentTextColor: AppColors.primaryPink,
    badgeBackgroundColor: AppColors.pastelPink,
    petalPrimaryColor: Color(0xFFF37A96),
    petalSecondaryColor: AppColors.primaryBlue,
    motifColor: AppColors.primaryPink,
  );

  static const Map<EncounterThemeType, EncounterThemeSpec> catalog = {
    EncounterThemeType.beach: EncounterThemeSpec(
      type: EncounterThemeType.beach,
      label: 'Praia',
      emojis: ['🏖️', '🌊', '☀️', '🐚'],
      backgroundGradient: [
        Color(0xFFF5FCFE),
        Color(0xFFE7F7FA),
        Color(0xFFFFF6E8),
      ],
      ringColor: Color(0xFF77C9D9),
      accentTextColor: Color(0xFF1F7A8C),
      badgeBackgroundColor: Color(0xFFE2F5F9),
      petalPrimaryColor: Color(0xFF5DC1D4),
      petalSecondaryColor: Color(0xFFF0C77B),
      motifColor: Color(0xFF4FB8CE),
    ),
    EncounterThemeType.romanticDinner: EncounterThemeSpec(
      type: EncounterThemeType.romanticDinner,
      label: 'Jantar romântico',
      emojis: ['🍷', '🍝', '🕯️', '❤️', '🌹'],
      backgroundGradient: [
        Color(0xFFFFF8FA),
        Color(0xFFFCE9F0),
        Color(0xFFFFF3E4),
      ],
      ringColor: Color(0xFFDE869E),
      accentTextColor: Color(0xFF9C3A5A),
      badgeBackgroundColor: Color(0xFFF9E4EC),
      petalPrimaryColor: Color(0xFFCA5D7C),
      petalSecondaryColor: Color(0xFFE0B46C),
      motifColor: Color(0xFFC9607E),
    ),
    EncounterThemeType.atHome: EncounterThemeSpec(
      type: EncounterThemeType.atHome,
      label: 'Em casa',
      emojis: ['🏠', '💤', '🌙', '🧸', '☁️'],
      backgroundGradient: [
        Color(0xFFF9F7FF),
        Color(0xFFEEF0FC),
        Color(0xFFFCF0F6),
      ],
      ringColor: Color(0xFFA89EDB),
      accentTextColor: Color(0xFF5D5396),
      badgeBackgroundColor: Color(0xFFECE8FA),
      petalPrimaryColor: Color(0xFF9689CE),
      petalSecondaryColor: Color(0xFFF09AC1),
      motifColor: Color(0xFF8C7EC8),
    ),
    EncounterThemeType.cinema: EncounterThemeSpec(
      type: EncounterThemeType.cinema,
      label: 'Cinema',
      emojis: ['🎬', '🍿'],
      backgroundGradient: [
        Color(0xFFFAF6FF),
        Color(0xFFF3EAFD),
        Color(0xFFFFF8EC),
      ],
      ringColor: Color(0xFFB38CD8),
      accentTextColor: Color(0xFF6B4691),
      badgeBackgroundColor: Color(0xFFF1E7FA),
      petalPrimaryColor: Color(0xFFA074C9),
      petalSecondaryColor: Color(0xFFE9C373),
      motifColor: Color(0xFF976CC0),
    ),
    EncounterThemeType.outing: EncounterThemeSpec(
      type: EncounterThemeType.outing,
      label: 'Passeio',
      emojis: ['🌸', '🚶'],
      backgroundGradient: [
        Color(0xFFFFF9FC),
        Color(0xFFFDEEF5),
        Color(0xFFEEF4FF),
      ],
      ringColor: Color(0xFFF29BC0),
      accentTextColor: Color(0xFFC34A7C),
      badgeBackgroundColor: Color(0xFFFBE7F0),
      petalPrimaryColor: Color(0xFFF078B5),
      petalSecondaryColor: Color(0xFF8BB7FA),
      motifColor: Color(0xFFE870A8),
    ),
    EncounterThemeType.travel: EncounterThemeSpec(
      type: EncounterThemeType.travel,
      label: 'Viagem',
      emojis: ['✈️', '🧳'],
      backgroundGradient: [
        Color(0xFFF4F9FF),
        Color(0xFFE9F2FF),
        Color(0xFFF0FBF8),
      ],
      ringColor: Color(0xFF7CA7F5),
      accentTextColor: Color(0xFF2D63C2),
      badgeBackgroundColor: Color(0xFFE5EFFD),
      petalPrimaryColor: Color(0xFF5C8DF6),
      petalSecondaryColor: Color(0xFF7CD0BC),
      motifColor: Color(0xFF5386EC),
    ),
    EncounterThemeType.cafe: EncounterThemeSpec(
      type: EncounterThemeType.cafe,
      label: 'Café',
      emojis: ['☕', '🥐'],
      backgroundGradient: [
        Color(0xFFFFFBF7),
        Color(0xFFFCF2EA),
        Color(0xFFFCEEE9),
      ],
      ringColor: Color(0xFFD7A58A),
      accentTextColor: Color(0xFF875239),
      badgeBackgroundColor: Color(0xFFF7EAE1),
      petalPrimaryColor: Color(0xFFC88766),
      petalSecondaryColor: Color(0xFFE7B68A),
      motifColor: Color(0xFFBC7D5E),
    ),
    EncounterThemeType.park: EncounterThemeSpec(
      type: EncounterThemeType.park,
      label: 'Parque',
      emojis: ['🌳', '🌼'],
      backgroundGradient: [
        Color(0xFFF5FCF8),
        Color(0xFFEAF8F0),
        Color(0xFFFFFBEE),
      ],
      ringColor: Color(0xFF83CBAE),
      accentTextColor: Color(0xFF2D7B5A),
      badgeBackgroundColor: Color(0xFFE5F6ED),
      petalPrimaryColor: Color(0xFF66BA95),
      petalSecondaryColor: Color(0xFFE8C868),
      motifColor: Color(0xFF5BB08B),
    ),
    EncounterThemeType.shopping: EncounterThemeSpec(
      type: EncounterThemeType.shopping,
      label: 'Compras',
      emojis: ['🛍️', '✨'],
      backgroundGradient: [
        Color(0xFFFFF8FD),
        Color(0xFFFBEFFC),
        Color(0xFFFFF8EC),
      ],
      ringColor: Color(0xFFDF92CD),
      accentTextColor: Color(0xFF983A86),
      badgeBackgroundColor: Color(0xFFF8E6F6),
      petalPrimaryColor: Color(0xFFD972BD),
      petalSecondaryColor: Color(0xFFE6C36E),
      motifColor: Color(0xFFCF6BB4),
    ),
    EncounterThemeType.defaultRomantic: defaultRomantic,
  };
}

class _ThemeRule {
  const _ThemeRule(this.pattern, this.weight);

  final RegExp pattern;
  final int weight;
}

/// Serviço centralizado para interpretar em linguagem natural o tema do próximo
/// evento da categoria "Encontro".
class EncounterThemeService {
  const EncounterThemeService();

  static final Map<EncounterThemeType, List<_ThemeRule>> _rulesByTheme = {
    EncounterThemeType.beach: [
      _ThemeRule(RegExp(r'\bpraia(s|no|na)?\b'), 5),
      _ThemeRule(RegExp(r'\bpe na areia\b'), 5),
      _ThemeRule(RegExp(r'\bbeira\s*-?\s*mar\b'), 5),
      _ThemeRule(RegExp(r'\bbanho de mar\b'), 5),
      _ThemeRule(RegExp(r'\bagua de coco\b'), 4),
      _ThemeRule(RegExp(r'\blitoral\b'), 4),
      _ThemeRule(RegExp(r'\bareia\b'), 4),
      _ThemeRule(RegExp(r'\bmar\b'), 4),
      _ThemeRule(RegExp(r'\bondas?\b'), 3),
      _ThemeRule(RegExp(r'\bconch(a|as|inha|inhas)\b'), 3),
      _ThemeRule(RegExp(r'\bmergulh(o|ar)\b'), 3),
      _ThemeRule(RegExp(r'\borla\b'), 3),
      _ThemeRule(RegExp(r'\bsol e mar\b'), 4),
      _ThemeRule(RegExp(r'\bpraia\s+grande\b'), 5),
    ],
    EncounterThemeType.romanticDinner: [
      _ThemeRule(RegExp(r'\bjantar(zinho|es)?\b'), 5),
      _ThemeRule(RegExp(r'\ba luz de velas\b'), 6),
      _ThemeRule(RegExp(r'\bluz de velas\b'), 6),
      _ThemeRule(RegExp(r'\brestaurante\b'), 5),
      _ThemeRule(RegExp(r'\bbistro\b'), 5),
      _ThemeRule(RegExp(r'\bmesa para dois\b'), 5),
      _ThemeRule(RegExp(r'\bvinho(s)?\b'), 4),
      _ThemeRule(RegExp(r'\bfondue\b'), 4),
      _ThemeRule(RegExp(r'\bmassas?\b'), 4),
      _ThemeRule(RegExp(r'\bitalian[oa]\b'), 3),
      _ThemeRule(RegExp(r'\bsushi\b'), 4),
      _ThemeRule(RegExp(r'\bjapones\b'), 3),
      _ThemeRule(RegExp(r'\bpizzaria\b'), 4),
      _ThemeRule(RegExp(r'\bchurrascaria\b'), 4),
      _ThemeRule(RegExp(r'\bvelas\b'), 3),
      _ThemeRule(RegExp(r'\bcomemorar com jantar\b'), 5),
      _ThemeRule(RegExp(r'\bjantar romantico\b'), 6),
    ],
    EncounterThemeType.atHome: [
      _ThemeRule(RegExp(r'\bem casa\b'), 8),
      _ThemeRule(RegExp(r'\bfilminho em casa\b'), 8),
      _ThemeRule(RegExp(r'\bfilme(s)? em casa\b'), 8),
      _ThemeRule(RegExp(r'\bnoite em casa\b'), 7),
      _ThemeRule(RegExp(r'\bficar em casa\b'), 7),
      _ThemeRule(RegExp(r'\bdescansar em casa\b'), 7),
      _ThemeRule(RegExp(r'\bno sofa\b'), 7),
      _ThemeRule(RegExp(r'\bde pijama\b'), 6),
      _ThemeRule(RegExp(r'\bpijama\b'), 5),
      _ThemeRule(RegExp(r'\bcobertor(es)?\b'), 5),
      _ThemeRule(RegExp(r'\bedredom\b'), 5),
      _ThemeRule(RegExp(r'\btravesseiro(s)?\b'), 5),
      _ThemeRule(RegExp(r'\bdormir( juntos)?\b'), 5),
      _ThemeRule(RegExp(r'\bcochilo\b'), 5),
      _ThemeRule(RegExp(r'\bsoneca\b'), 5),
      _ThemeRule(RegExp(r'\bpreguicinha\b'), 5),
      _ThemeRule(RegExp(r'\bpreguica juntos\b'), 5),
      _ThemeRule(RegExp(r'\bmaratona de series\b'), 5),
      _ThemeRule(RegExp(r'\bno conforto de casa\b'), 8),
      _ThemeRule(RegExp(r'\bsofa\b'), 5),
    ],
    EncounterThemeType.cinema: [
      _ThemeRule(RegExp(r'\bcinema\b'), 7),
      _ThemeRule(RegExp(r'\bcine\b'), 6),
      _ThemeRule(RegExp(r'\bimax\b'), 6),
      _ThemeRule(RegExp(r'\bpipoca\b'), 4),
      _ThemeRule(RegExp(r'\btelona\b'), 5),
      _ThemeRule(RegExp(r'\bsessao( de cinema| da noite)?\b'), 4),
      _ThemeRule(RegExp(r'\bingresso(s)? de filme\b'), 5),
      _ThemeRule(RegExp(r'\bassistir( a)? um filme\b'), 4),
      _ThemeRule(RegExp(r'\bver(mos)? um filme\b'), 4),
      _ThemeRule(RegExp(r'\bassistir filme\b'), 4),
      _ThemeRule(RegExp(r'\bfilme(s)?\b'), 2),
      _ThemeRule(RegExp(r'\bestreia\b'), 3),
    ],
    EncounterThemeType.travel: [
      _ThemeRule(RegExp(r'\bviagem\b'), 6),
      _ThemeRule(RegExp(r'\bviajar\b'), 6),
      _ThemeRule(RegExp(r'\baeroporto\b'), 5),
      _ThemeRule(RegExp(r'\baviao\b'), 5),
      _ThemeRule(RegExp(r'\bembarque\b'), 5),
      _ThemeRule(RegExp(r'\bmalas?\b'), 4),
      _ThemeRule(RegExp(r'\bpousada\b'), 5),
      _ThemeRule(RegExp(r'\bhotel\b'), 4),
      _ThemeRule(RegExp(r'\bchale\b'), 5),
      _ThemeRule(RegExp(r'\bairbnb\b'), 4),
      _ThemeRule(RegExp(r'\bbate e volta\b'), 5),
      _ThemeRule(RegExp(r'\bserra\b'), 4),
      _ThemeRule(RegExp(r'\bmontanhas?\b'), 3),
      _ThemeRule(RegExp(r'\bfim de semana fora\b'), 5),
      _ThemeRule(RegExp(r'\bpegar a estrada\b'), 5),
      _ThemeRule(RegExp(r'\bhospedagem\b'), 4),
      _ThemeRule(RegExp(r'\bvoo\b'), 4),
      _ThemeRule(RegExp(r'\bferias\b'), 2),
    ],
    EncounterThemeType.cafe: [
      _ThemeRule(RegExp(r'\bcafeteria\b'), 6),
      _ThemeRule(RegExp(r'\bcafe da manha\b'), 6),
      _ThemeRule(RegExp(r'\bcafe da tarde\b'), 6),
      _ThemeRule(RegExp(r'\btomar(mos)? um cafe\b'), 6),
      _ThemeRule(RegExp(r'\bbrunch\b'), 6),
      _ThemeRule(RegExp(r'\bcroissant\b'), 5),
      _ThemeRule(RegExp(r'\bcappuccino\b'), 5),
      _ThemeRule(RegExp(r'\bespresso\b'), 4),
      _ThemeRule(RegExp(r'\bpadaria\b'), 4),
      _ThemeRule(RegExp(r'\bconfeitaria\b'), 4),
      _ThemeRule(RegExp(r'\bdoceria\b'), 4),
      _ThemeRule(RegExp(r'\bcoffee\b'), 5),
      _ThemeRule(RegExp(r'\bcafe\b'), 5),
    ],
    EncounterThemeType.park: [
      _ThemeRule(RegExp(r'\bparque\b'), 6),
      _ThemeRule(RegExp(r'\bpiquenique\b'), 6),
      _ThemeRule(RegExp(r'\bpicnic\b'), 6),
      _ThemeRule(RegExp(r'\bjardim botanico\b'), 5),
      _ThemeRule(RegExp(r'\bbosque\b'), 5),
      _ThemeRule(RegExp(r'\bgramado\b'), 4),
      _ThemeRule(RegExp(r'\btrilha\b'), 4),
      _ThemeRule(RegExp(r'\bar livre\b'), 3),
      _ThemeRule(RegExp(r'\bnatureza\b'), 3),
      _ThemeRule(RegExp(r'\barea verde\b'), 4),
      _ThemeRule(RegExp(r'\bandar de bicicleta\b'), 3),
    ],
    EncounterThemeType.shopping: [
      _ThemeRule(RegExp(r'\bcompras?\b'), 6),
      _ThemeRule(RegExp(r'\bcomprinhas?\b'), 6),
      _ThemeRule(RegExp(r'\bfazer compras\b'), 6),
      _ThemeRule(RegExp(r'\bshopping\b'), 4),
      _ThemeRule(RegExp(r'\bvitrines?\b'), 5),
      _ThemeRule(RegExp(r'\blojas?\b'), 4),
      _ThemeRule(RegExp(r'\bescolher presente(s)?\b'), 5),
      _ThemeRule(RegExp(r'\bcomprar presente(s)?\b'), 5),
    ],
    EncounterThemeType.outing: [
      _ThemeRule(RegExp(r'\bpasseio\b'), 6),
      _ThemeRule(RegExp(r'\bpassear\b'), 5),
      _ThemeRule(RegExp(r'\bdar uma volta\b'), 5),
      _ThemeRule(RegExp(r'\bcaminhada\b'), 4),
      _ThemeRule(RegExp(r'\bcaminhar juntos\b'), 4),
      _ThemeRule(RegExp(r'\bcentro historico\b'), 5),
      _ThemeRule(RegExp(r'\bmuseu\b'), 5),
      _ThemeRule(RegExp(r'\bexposicao\b'), 5),
      _ThemeRule(RegExp(r'\bteatro\b'), 5),
      _ThemeRule(RegExp(r'\bmirante\b'), 4),
      _ThemeRule(RegExp(r'\btomar sorvete\b'), 5),
      _ThemeRule(RegExp(r'\bsorveteria\b'), 4),
      _ThemeRule(RegExp(r'\bsorvete\b'), 3),
      _ThemeRule(RegExp(r'\bpor do sol\b'), 4),
      _ThemeRule(RegExp(r'\bfeirinha\b'), 4),
    ],
  };

  /// Remove acentos e normaliza para comparação em linguagem natural sem
  /// sensibilidade a maiúsculas.
  static String normalizeText(String input) {
    final lower = input.toLowerCase();
    const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const to = 'aaaaaeeeeiiiiooooouuuucn';
    final buf = StringBuffer();
    for (int i = 0; i < lower.length; i++) {
      final ch = lower[i];
      final idx = from.indexOf(ch);
      buf.write(idx >= 0 ? to[idx] : ch);
    }
    return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Resolve o tema diretamente para um [NextEncounterSummary].
  EncounterThemeSpec resolveForNextEncounter(
    NextEncounterSummary? summary, {
    required DateTime referenceNow,
  }) {
    if (summary == null) return EncounterThemeSpec.defaultRomantic;
    return resolveForEncounter(summary.event, referenceNow: referenceNow);
  }

  /// Interpreta o tema visual de um evento da rotina.
  /// - Só tematiza se for da categoria `"Encontro"`, não estiver cancelado e não tiver terminado.
  EncounterThemeSpec resolveForEncounter(
    DetailedPlanningEventModel? event, {
    required DateTime referenceNow,
  }) {
    if (event == null || event.isCancelled) {
      return EncounterThemeSpec.defaultRomantic;
    }
    if (event.category.trim().toLowerCase() != 'encontro') {
      return EncounterThemeSpec.defaultRomantic;
    }
    if (!event.endDateTime.isAfter(referenceNow.toLocal())) {
      return EncounterThemeSpec.defaultRomantic;
    }

    final normalizedTitle = normalizeText(event.title);
    final normalizedDescription = normalizeText(event.description);
    final normalizedLocation = normalizeText(event.location);

    final combined = '$normalizedTitle $normalizedDescription $normalizedLocation';
    if (combined.trim().isEmpty) {
      return EncounterThemeSpec.defaultRomantic;
    }

    final Map<EncounterThemeType, int> scores = {};
    for (final entry in _rulesByTheme.entries) {
      int score = 0;
      for (final rule in entry.value) {
        if (rule.pattern.hasMatch(normalizedTitle)) {
          score += rule.weight * 2;
        }
        if (normalizedDescription.isNotEmpty &&
            rule.pattern.hasMatch(normalizedDescription)) {
          score += rule.weight;
        }
        if (normalizedLocation.isNotEmpty &&
            rule.pattern.hasMatch(normalizedLocation)) {
          score += rule.weight;
        }
      }
      if (score > 0) {
        scores[entry.key] = score;
      }
    }

    if (scores.isEmpty) {
      return EncounterThemeSpec.defaultRomantic;
    }

    EncounterThemeType bestType = EncounterThemeType.defaultRomantic;
    int bestScore = 0;
    for (final entry in scores.entries) {
      if (entry.value > bestScore) {
        bestScore = entry.value;
        bestType = entry.key;
      }
    }

    return EncounterThemeSpec.catalog[bestType] ??
        EncounterThemeSpec.defaultRomantic;
  }
}
