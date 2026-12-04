import 'package:flutter/foundation.dart';

import '../../../our_ai/data/models/our_ai_message_model.dart';
import '../../../our_ai/data/repositories/our_ai_gateway_repository.dart';
import '../models/soundtrack_track_model.dart';

/// Resultado da interpretação romântica de uma faixa pela OUR AI.
class SoundtrackMeaningResult {
  const SoundtrackMeaningResult({
    required this.summary,
    required this.fromAi,
  });

  final String summary;
  final bool fromAi;
}

/// Serviço leve que gera um resumo curto, caloroso e romântico sobre uma
/// música da Trilha Sonora do casal usando o gateway Gemini da OUR AI.
class SoundtrackAiMeaningService {
  SoundtrackAiMeaningService({OurAiGatewayRepository? gateway})
      : _gateway = gateway ?? EdgeOpenAiGatewayRepository();

  final OurAiGatewayRepository _gateway;

  /// Gera interpretação curta (2 a 3 frases) sobre a música e seu significado
  /// como dedicatória para o casal, com fallback elegante se offline.
  Future<SoundtrackMeaningResult> generateTrackMeaning({
    required String coupleId,
    required SoundtrackTrackModel track,
    String coupleName = 'Nosso Espaço',
    String partnerName = 'Seu par',
    String partnerTheme = 'blue',
    String? actorUid,
  }) async {
    final title = track.title.trim();
    final artist = track.artist.trim();
    final dedication = track.dedicationNote.trim();

    if (coupleId.trim().isEmpty || coupleId.startsWith('preview_')) {
      return SoundtrackMeaningResult(
        summary: buildOfflineFallback(title: title, artist: artist),
        fromAi: false,
      );
    }

    final promptBuffer = StringBuffer()
      ..writeln(
        'Analise a música "$title" de $artist e escreva um resumo curto, caloroso e direto (2 a 3 frases, máximo 480 caracteres) em português do Brasil.',
      )
      ..writeln(
        'Explique brevemente: (1) sobre o que a música fala e (2) como ela funciona como dedicatória especial para um casal.',
      );
    if (dedication.isNotEmpty) {
      promptBuffer.writeln('Dedicatória escrita por ${track.addedByName}: "$dedication".');
    }
    promptBuffer.write('Responda apenas com o texto do resumo, sem títulos ou marcadores.');

    try {
      final response = await _gateway.respond(
        request: OurAiGatewayRequest(
          clientMessageId:
              'soundtrack_${track.id}_${DateTime.now().millisecondsSinceEpoch}',
          coupleId: coupleId,
          threadKind: OurAiThreadKind.shared,
          userMessage: promptBuffer.toString(),
          history: const [],
          actorUid: actorUid,
          reasoningEffort: 'low',
          context: OurAiGatewayContextPayload(
            coupleName: coupleName,
            partnerName: partnerName,
            partnerTheme: partnerTheme,
            privacyScopeNote: 'Apenas dados compartilhados da trilha sonora do casal.',
            includedVisibilityScopes: const ['shared'],
            memories: const [],
            moduleSnapshot: {
              'feature': 'couple_soundtrack',
              'trackTitle': title,
              'trackArtist': artist,
            },
          ),
        ),
      );

      final cleaned = _sanitizeSummary(response.outputText);
      if (cleaned.isNotEmpty) {
        return SoundtrackMeaningResult(summary: cleaned, fromAi: true);
      }
    } catch (e) {
      debugPrint('[SoundtrackAiMeaning] Falha ao consultar OUR AI: $e');
    }

    return SoundtrackMeaningResult(
      summary: buildOfflineFallback(title: title, artist: artist),
      fromAi: false,
    );
  }

  static String buildOfflineFallback({
    required String title,
    required String artist,
  }) {
    final safeTitle = title.trim().isEmpty ? 'Essa música' : '"${title.trim()}"';
    final safeArtist = artist.trim().isEmpty ? 'esse artista' : artist.trim();
    return '$safeTitle, de $safeArtist, guarda um clima especial para a história de vocês. '
        'Como dedicatória, ela transforma um momento comum em lembrança compartilhada e reforça o carinho entre os dois.';
  }

  static String _sanitizeSummary(String raw) {
    final collapsed = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.isEmpty) return '';
    if (collapsed.length <= 580) return collapsed;
    return '${collapsed.substring(0, 577).trimRight()}...';
  }
}
