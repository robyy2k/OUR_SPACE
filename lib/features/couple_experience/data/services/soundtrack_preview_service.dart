import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../../../core/utils/platform_runtime.dart';

/// Metadados públicos de capa e prévia de áudio (30s) extraídos do Spotify.
class SoundtrackPreviewMetadata {
  const SoundtrackPreviewMetadata({
    this.previewAudioUrl,
    this.coverUrl,
  });

  final String? previewAudioUrl;
  final String? coverUrl;

  bool get hasAny =>
      (previewAudioUrl != null && previewAudioUrl!.isNotEmpty) ||
      (coverUrl != null && coverUrl!.isNotEmpty);
}

/// Serviço leve que busca `coverUrl` (`open.spotify.com/oembed`) e URL de
/// prévia MP3 de 30s (`open.spotify.com/embed/track/<id>`) sem API key.
class SoundtrackPreviewService {
  SoundtrackPreviewService({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final http.Client _http;

  /// Extrai o ID da faixa de URLs `https://open.spotify.com/track/<id>` ou `spotify:track:<id>`.
  static String? extractTrackId(String spotifyUrl) {
    final trimmed = spotifyUrl.trim();
    if (trimmed.startsWith('spotify:track:')) {
      final id = trimmed.substring('spotify:track:'.length).split('?').first.trim();
      return id.isEmpty ? null : id;
    }
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || !parsed.host.contains('spotify.com')) return null;
    final segments = parsed.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length >= 2 && segments[0] == 'track') {
      final id = segments[1].trim();
      return id.isEmpty ? null : id;
    }
    return null;
  }

  Future<SoundtrackPreviewMetadata> fetchMetadata(String spotifyUrl) async {
    final trackId = extractTrackId(spotifyUrl);
    if (trackId == null) return const SoundtrackPreviewMetadata();

    String? coverUrl;
    String? previewAudioUrl;

    // 1. Capa oficial via endpoint público oEmbed
    try {
      final oembedUri = Uri.https(
        'open.spotify.com',
        '/oembed',
        {'url': 'https://open.spotify.com/track/$trackId'},
      );
      final resp = await _http.get(oembedUri).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body);
        if (json is Map && json['thumbnail_url'] is String) {
          final thumb = (json['thumbnail_url'] as String).trim();
          if (thumb.startsWith('http') && thumb.length <= 500) {
            coverUrl = thumb;
          }
        }
      }
    } catch (e) {
      debugPrint('[SoundtrackPreview] Falha no oEmbed: $e');
    }

    // 2. Prévia MP3 (30s) via página embed pública do track
    try {
      final embedUri = Uri.https('open.spotify.com', '/embed/track/$trackId');
      final resp = await _http.get(embedUri).timeout(const Duration(seconds: 7));
      if (resp.statusCode == 200) {
        previewAudioUrl = extractPreviewUrlFromEmbedHtml(resp.body);
      }
    } catch (e) {
      debugPrint('[SoundtrackPreview] Falha ao buscar embed: $e');
    }

    return SoundtrackPreviewMetadata(
      previewAudioUrl: previewAudioUrl,
      coverUrl: coverUrl,
    );
  }

  /// Extrai a URL `https://p.scdn.co/mp3-preview/...` do HTML do embed do Spotify.
  @visibleForTesting
  static String? extractPreviewUrlFromEmbedHtml(String html) {
    final normalized = html.replaceAll(r'\/', '/').replaceAll(r'\u002F', '/');
    final directScn = RegExp(
      r'https://p\.scdn\.co/mp3-preview/[A-Za-z0-9_\-\?\=\&]+',
    ).firstMatch(normalized);
    if (directScn != null) {
      final url = directScn.group(0)!.trim();
      if (url.length <= 500) return url;
    }
    final audioPreviewJson = RegExp(
      r'"audioPreview"\s*:\s*\{\s*"url"\s*:\s*"(https://[^"]+)"',
    ).firstMatch(normalized);
    if (audioPreviewJson != null) {
      final url = audioPreviewJson.group(1)!.trim();
      if (url.length <= 500) return url;
    }
    return null;
  }
}

/// Reprodutor leve de prévia MP3 (30s) compatível com Android (`MediaPlayer`)
/// e Linux Desktop (`mpv` / `ffplay` / `cvlc`).
class SoundtrackAudioPlayer {
  SoundtrackAudioPlayer._();

  static final SoundtrackAudioPlayer instance = SoundtrackAudioPlayer._();

  static const MethodChannel _nativeChannel = MethodChannel(
    'br.com.ourspace.our_space/planning_native',
  );

  final ValueNotifier<String?> playingTrackId = ValueNotifier<String?>(null);
  final ValueNotifier<bool> isLoading = ValueNotifier<bool>(false);
  Process? _linuxProcess;

  Future<bool> togglePlay({
    required String trackId,
    required String previewUrl,
  }) async {
    if (playingTrackId.value == trackId) {
      await stop();
      return true;
    }

    await stop();
    if (isRunningInFlutterTest) {
      playingTrackId.value = trackId;
      return true;
    }

    isLoading.value = true;
    try {
      if (isLinuxDesktopRuntime) {
        final started = await _startLinuxPlayer(previewUrl, trackId);
        return started;
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final ok = await _nativeChannel
            .invokeMethod<bool>('playAudioPreview', {'url': previewUrl})
            .timeout(const Duration(seconds: 10));
        if (ok == true) {
          playingTrackId.value = trackId;
          return true;
        }
      }
      return false;
    } catch (e) {
      debugPrint('[SoundtrackAudioPlayer] Erro ao tocar prévia: $e');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> _startLinuxPlayer(String url, String trackId) async {
    final candidates = <List<String>>[
      ['mpv', '--no-video', '--really-quiet', url],
      ['ffplay', '-nodisp', '-autoexit', '-loglevel', 'quiet', url],
      ['cvlc', '--play-and-exit', '--quiet', url],
    ];
    for (final cmd in candidates) {
      try {
        final proc = await Process.start(cmd.first, cmd.sublist(1));
        _linuxProcess = proc;
        playingTrackId.value = trackId;
        proc.exitCode.then((_) {
          if (_linuxProcess == proc) {
            _linuxProcess = null;
            if (playingTrackId.value == trackId) {
              playingTrackId.value = null;
            }
          }
        });
        return true;
      } catch (_) {
        // Tenta o próximo player disponível no Linux.
      }
    }
    return false;
  }

  Future<void> stop() async {
    playingTrackId.value = null;
    if (_linuxProcess != null) {
      try {
        _linuxProcess!.kill();
      } catch (_) {}
      _linuxProcess = null;
    }
    if (!isRunningInFlutterTest &&
        !isLinuxDesktopRuntime &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _nativeChannel
            .invokeMethod<bool>('stopAudioPreview')
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
  }
}
