/// Idiomas suportados pela personalidade do OUR AI.
enum OurAiLanguage {
  pt,
  en,
  es,
}

/// Diferenciação explícita entre fato confirmado no app e hipótese/sugestão.
enum OurAiStatementEpistemicKind {
  confirmedFact,
  suggestionOrHypothesis,
}

/// Configuração modular de personalidade do OUR AI (Etapa 7).
/// Pode ser personalizada futuramente sem alterar o núcleo de orquestração.
class OurAiPersonalityProfile {
  const OurAiPersonalityProfile({
    this.assistantName = 'OUR AI',
    this.tone = 'natural, acolhedor e objetivo',
    this.avoidRepetitiveOpeners = true,
    this.transparentAboutLimitations = true,
    this.strictlyDistinguishFactsFromSuggestions = true,
  });

  final String assistantName;
  final String tone;
  final bool avoidRepetitiveOpeners;
  final bool transparentAboutLimitations;
  final bool strictlyDistinguishFactsFromSuggestions;
}

/// Serviço de personalidade, detecção de idioma e sanitização de dados sensíveis.
class OurAiPersonalityService {
  const OurAiPersonalityService({
    this.profile = const OurAiPersonalityProfile(),
  });

  final OurAiPersonalityProfile profile;

  /// Detecta o idioma predominante da mensagem do usuário (PT-BR padrão).
  OurAiLanguage detectLanguage(String userText) {
    final lower = userText.toLowerCase();
    final enHits = RegExp(
      r'\b(what|when|how much|plan|budget|next|day off|goals|list|date|please|can you)\b',
    ).allMatches(lower).length;
    final esHits = RegExp(
      r'\b(cuando|cuanto|presupuesto|metas|lista|cita|por favor|puedes|nuestro)\b',
    ).allMatches(lower).length;
    final ptHits = RegExp(
      r'\b(quando|quanto|folga|encontro|metas|lista|compras|aniversário|aniversario|datas|atividades|planeje|orçamento|orcamento)\b',
    ).allMatches(lower).length;

    if (enHits > ptHits && enHits >= esHits && enHits >= 2) {
      return OurAiLanguage.en;
    }
    if (esHits > ptHits && esHits > enHits && esHits >= 2) {
      return OurAiLanguage.es;
    }
    return OurAiLanguage.pt;
  }

  /// Verifica se um texto contém padrões sensíveis que não devem ser gravados
  /// automaticamente em memória (senhas, cartões, CPF, tokens).
  static bool containsSensitiveData(String text) {
    final lower = text.toLowerCase();
    if (RegExp(r'\b(senha|password|pin|cvv|token|chave\s+privada)\b')
        .hasMatch(lower)) {
      return true;
    }
    // Padrão de cartão de crédito (13 a 19 dígitos separados ou juntos)
    if (RegExp(r'(?:\d[ -]*?){13,19}').hasMatch(text)) {
      return true;
    }
    // Padrão de CPF formatado (000.000.000-00)
    if (RegExp(r'\b\d{3}\.\d{3}\.\d{3}-\d{2}\b').hasMatch(text)) {
      return true;
    }
    return false;
  }

  /// Sanitiza um trecho de contexto antes do envio ao gateway, removendo
  /// potenciais segredos e garantindo limites de tamanho.
  static String sanitizeContextSnippet(String raw, {int maxChars = 400}) {
    var clean = raw
        .replaceAll(RegExp(r'\b\d{3}\.\d{3}\.\d{3}-\d{2}\b'), '[CPF OMITIDO]')
        .replaceAll(RegExp(r'(?:\d[ -]*?){13,19}'), '[NÚMERO SENSÍVEL OMITIDO]')
        .trim();
    if (clean.length > maxChars) {
      clean = '${clean.substring(0, maxChars)}…';
    }
    return clean;
  }

  /// Formata uma resposta estruturada separando fatos confirmados de sugestões.
  String formatStructuredResponse({
    required OurAiLanguage language,
    required List<String> confirmedFacts,
    List<String> suggestions = const [],
    List<String> limitations = const [],
    String? nextStepPrompt,
  }) {
    final buf = StringBuffer();

    final factsHeader = switch (language) {
      OurAiLanguage.en => 'Confirmed from your OUR SPACE data:',
      OurAiLanguage.es => 'Datos confirmados en OUR SPACE:',
      OurAiLanguage.pt => 'Fatos confirmados no OUR SPACE:',
    };
    final suggestionsHeader = switch (language) {
      OurAiLanguage.en => 'Suggestions (ideas, not scheduled yet):',
      OurAiLanguage.es => 'Sugerencias (ideas, aún no agendadas):',
      OurAiLanguage.pt => 'Sugestões (ideias — nada foi criado ainda):',
    };
    final limitationsHeader = switch (language) {
      OurAiLanguage.en => 'Notes / limitations:',
      OurAiLanguage.es => 'Notas / limitaciones:',
      OurAiLanguage.pt => 'Observações / limitações:',
    };

    if (confirmedFacts.isNotEmpty) {
      buf.writeln(factsHeader);
      for (final fact in confirmedFacts) {
        buf.writeln('• $fact');
      }
    }

    if (suggestions.isNotEmpty) {
      if (buf.isNotEmpty) buf.writeln();
      buf.writeln(suggestionsHeader);
      for (final sug in suggestions) {
        buf.writeln('• $sug');
      }
    }

    if (limitations.isNotEmpty && profile.transparentAboutLimitations) {
      if (buf.isNotEmpty) buf.writeln();
      buf.writeln(limitationsHeader);
      for (final lim in limitations) {
        buf.writeln('• $lim');
      }
    }

    if (nextStepPrompt != null && nextStepPrompt.trim().isNotEmpty) {
      if (buf.isNotEmpty) buf.writeln();
      buf.writeln(nextStepPrompt.trim());
    }

    return buf.toString().trim();
  }
}
