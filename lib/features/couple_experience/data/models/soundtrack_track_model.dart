import 'package:cloud_firestore/cloud_firestore.dart';

/// Faixa musical da "Trilha Sonora de Vocês" (`/couples/{coupleId}/soundtrack/{trackId}`).
class SoundtrackTrackModel {
  const SoundtrackTrackModel({
    required this.id,
    required this.coupleId,
    required this.title,
    required this.artist,
    required this.spotifyUrl,
    this.dedicationNote = '',
    this.aiMeaningSummary,
    this.previewAudioUrl,
    this.coverUrl,
    required this.addedByUid,
    required this.addedByName,
    required this.createdAt,
  });

  final String id;
  final String coupleId;
  final String title;
  final String artist;
  final String spotifyUrl;
  final String dedicationNote;
  final String? aiMeaningSummary;
  final String? previewAudioUrl;
  final String? coverUrl;
  final String addedByUid;
  final String addedByName;
  final DateTime createdAt;

  SoundtrackTrackModel copyWith({
    String? aiMeaningSummary,
    bool clearAiMeaning = false,
    String? previewAudioUrl,
    String? coverUrl,
  }) {
    return SoundtrackTrackModel(
      id: id,
      coupleId: coupleId,
      title: title,
      artist: artist,
      spotifyUrl: spotifyUrl,
      dedicationNote: dedicationNote,
      aiMeaningSummary: clearAiMeaning
          ? null
          : (aiMeaningSummary ?? this.aiMeaningSummary),
      previewAudioUrl: previewAudioUrl ?? this.previewAudioUrl,
      coverUrl: coverUrl ?? this.coverUrl,
      addedByUid: addedByUid,
      addedByName: addedByName,
      createdAt: createdAt,
    );
  }

  /// Normaliza um link/URI do Spotify ou gera busca automática pelo título + artista.
  static String buildSpotifyUrl({
    String? rawUrl,
    required String title,
    required String artist,
  }) {
    final trimmed = rawUrl?.trim() ?? '';
    if (trimmed.startsWith('https://open.spotify.com/') ||
        trimmed.startsWith('http://open.spotify.com/') ||
        trimmed.startsWith('spotify:')) {
      return trimmed;
    }
    final query = Uri.encodeComponent('${title.trim()} ${artist.trim()}'.trim());
    return 'https://open.spotify.com/search/$query';
  }

  /// Converte link `https://open.spotify.com/...` para URI nativa `spotify:...`.
  static Uri? toNativeSpotifyUri(String url) {
    final trimmed = url.trim();
    if (trimmed.startsWith('spotify:')) {
      return Uri.tryParse(trimmed);
    }
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || !parsed.host.contains('spotify.com')) return null;
    final segments = parsed.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length >= 2) {
      final kind = segments[0];
      final value = segments[1];
      if (kind == 'track' ||
          kind == 'album' ||
          kind == 'playlist' ||
          kind == 'artist' ||
          kind == 'episode' ||
          kind == 'show') {
        return Uri.parse('spotify:$kind:$value');
      }
      if (kind == 'search') {
        return Uri.parse('spotify:search:$value');
      }
    }
    return null;
  }

  Map<String, dynamic> toFirestoreMap({String? coupleIdOverride}) {
    final trimmedAiMeaning = aiMeaningSummary?.trim();
    final trimmedPreview = previewAudioUrl?.trim();
    final trimmedCover = coverUrl?.trim();
    return {
      'id': id,
      'coupleId': coupleIdOverride ?? coupleId,
      'title': title.trim(),
      'artist': artist.trim(),
      'spotifyUrl': spotifyUrl.trim(),
      'dedicationNote': dedicationNote.trim(),
      if (trimmedAiMeaning != null && trimmedAiMeaning.isNotEmpty)
        'aiMeaningSummary': trimmedAiMeaning,
      if (trimmedPreview != null && trimmedPreview.isNotEmpty)
        'previewAudioUrl': trimmedPreview,
      if (trimmedCover != null && trimmedCover.isNotEmpty)
        'coverUrl': trimmedCover,
      'addedByUid': addedByUid,
      'addedByName': addedByName.trim(),
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  Map<String, dynamic> toRestMap({String? coupleIdOverride}) {
    final trimmedAiMeaning = aiMeaningSummary?.trim();
    final trimmedPreview = previewAudioUrl?.trim();
    final trimmedCover = coverUrl?.trim();
    return {
      'id': id,
      'coupleId': coupleIdOverride ?? coupleId,
      'title': title.trim(),
      'artist': artist.trim(),
      'spotifyUrl': spotifyUrl.trim(),
      'dedicationNote': dedicationNote.trim(),
      if (trimmedAiMeaning != null && trimmedAiMeaning.isNotEmpty)
        'aiMeaningSummary': trimmedAiMeaning,
      if (trimmedPreview != null && trimmedPreview.isNotEmpty)
        'previewAudioUrl': trimmedPreview,
      if (trimmedCover != null && trimmedCover.isNotEmpty)
        'coverUrl': trimmedCover,
      'addedByUid': addedByUid,
      'addedByName': addedByName.trim(),
      'createdAt': createdAt,
    };
  }

  factory SoundtrackTrackModel.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    final rawCreated = data['createdAt'];
    DateTime createdAt;
    if (rawCreated is DateTime) {
      createdAt = rawCreated;
    } else if (rawCreated is Timestamp) {
      createdAt = rawCreated.toDate();
    } else if (rawCreated is String) {
      createdAt = DateTime.tryParse(rawCreated) ?? DateTime.now();
    } else {
      createdAt = DateTime.now();
    }

    final rawAiMeaning = (data['aiMeaningSummary'] as String?)?.trim();
    final rawPreview = (data['previewAudioUrl'] as String?)?.trim();
    final rawCover = (data['coverUrl'] as String?)?.trim();
    return SoundtrackTrackModel(
      id: (data['id'] as String?) ?? id,
      coupleId: (data['coupleId'] as String?) ?? '',
      title: (data['title'] as String?) ?? '',
      artist: (data['artist'] as String?) ?? '',
      spotifyUrl: (data['spotifyUrl'] as String?) ?? '',
      dedicationNote: (data['dedicationNote'] as String?) ?? '',
      aiMeaningSummary:
          (rawAiMeaning != null && rawAiMeaning.isNotEmpty) ? rawAiMeaning : null,
      previewAudioUrl:
          (rawPreview != null && rawPreview.isNotEmpty) ? rawPreview : null,
      coverUrl: (rawCover != null && rawCover.isNotEmpty) ? rawCover : null,
      addedByUid: (data['addedByUid'] as String?) ?? '',
      addedByName: (data['addedByName'] as String?) ?? 'Seu par',
      createdAt: createdAt,
    );
  }
}
