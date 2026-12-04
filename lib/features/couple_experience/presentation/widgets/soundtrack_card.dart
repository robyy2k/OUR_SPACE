import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/christmas_accents.dart';
import '../../data/models/soundtrack_track_model.dart';
import '../../data/services/soundtrack_preview_service.dart';

/// Card "🎵 Trilha Sonora de Vocês" integrado ao Spotify.
class SoundtrackCard extends StatelessWidget {
  const SoundtrackCard({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  Future<void> _openInSpotify(BuildContext context, String rawUrl) async {
    final nativeUri = SoundtrackTrackModel.toNativeSpotifyUri(rawUrl);
    final webUri = Uri.tryParse(rawUrl);

    var launched = false;
    if (nativeUri != null) {
      try {
        launched = await launchUrl(
          nativeUri,
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        launched = false;
      }
    }
    if (!launched && webUri != null) {
      try {
        launched = await launchUrl(
          webUri,
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        launched = false;
      }
    }
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível abrir o Spotify neste dispositivo.'),
        ),
      );
    }
  }

  Future<void> _showAddTrackDialog(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final artistCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🎵 Adicionar à Trilha do Casal'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nome da música *',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: artistCtrl,
                decoration: const InputDecoration(
                  labelText: 'Artista *',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'Link do Spotify (opcional)',
                  hintText: 'https://open.spotify.com/track/...',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Dedicatória curta (opcional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Fixar música'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    if (titleCtrl.text.trim().isEmpty || artistCtrl.text.trim().isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Informe pelo menos o nome da música e o artista.'),
          ),
        );
      }
      return;
    }

    try {
      await controller.coupleExperienceController.addSoundtrackTrack(
        title: titleCtrl.text.trim(),
        artist: artistCtrl.text.trim(),
        rawSpotifyUrl: urlCtrl.text.trim(),
        dedicationNote: noteCtrl.text.trim(),
        addedByUid: controller.activeViewer.uid,
        addedByName: controller.activeViewer.displayName,
      );
    } catch (e) {
      if (context.mounted) {
        final raw = e.toString();
        final is403 = raw.contains('PERMISSION_DENIED') ||
            raw.contains('permission-denied') ||
            raw.contains('403');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              is403
                  ? 'Permissão negada no Firestore (403). Publique as regras atualizadas em firebase/firestore.rules.'
                  : 'Não foi possível salvar a música: $e',
            ),
          ),
        );
      }
    }
  }

  Future<void> _togglePreviewAudio(
    BuildContext context,
    SoundtrackTrackModel track,
  ) async {
    final player = SoundtrackAudioPlayer.instance;
    if (player.playingTrackId.value == track.id) {
      await player.stop();
      return;
    }

    var resolved = track;
    if (resolved.previewAudioUrl == null ||
        resolved.previewAudioUrl!.trim().isEmpty) {
      resolved = await controller.coupleExperienceController
          .fetchAndCacheSoundtrackPreview(track);
    }

    final previewUrl = resolved.previewAudioUrl?.trim();
    if (previewUrl == null || previewUrl.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Prévia de 30s indisponível para esta faixa no Spotify. Toque em "Ouvir no Spotify".',
            ),
          ),
        );
      }
      return;
    }

    final started = await player.togglePlay(
      trackId: resolved.id,
      previewUrl: previewUrl,
    );
    if (!started && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível reproduzir a prévia neste dispositivo.',
          ),
        ),
      );
    }
  }

  Future<void> _showAiMeaningDialog(
    BuildContext context,
    SoundtrackTrackModel track,
  ) async {
    final existing = track.aiMeaningSummary?.trim() ?? '';
    final future = existing.isNotEmpty
        ? Future.value(
            (summary: existing, fromAi: true),
          )
        : controller.coupleExperienceController
            .ensureSoundtrackTrackMeaning(
              track,
              coupleName: controller.coupleSpace?.name ?? 'Nosso Espaço',
              partnerName: controller.otherPartnerProfile.displayName,
              partnerTheme:
                  controller.activeViewer.isBlueTheme ? 'blue' : 'pink',
            )
            .then((r) => (summary: r.summary, fromAi: r.fromAi));

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.auto_awesome_rounded,
              color: AppColors.primaryPink,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${track.title} — ${track.artist}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: FutureBuilder<({String summary, bool fromAi})>(
          future: future,
          builder: (_, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text('OUR AI interpretando a música para vocês...'),
                    ),
                  ],
                ),
              );
            }
            final data = snap.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data?.summary ??
                      'Uma música especial na trilha sonora de vocês dois.',
                  style: const TextStyle(fontSize: 13.5, height: 1.45),
                ),
                if (data != null && !data.fromAi) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Modo offline: conecte-se para salvar a análise personalizada da OUR AI.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondaryOf(ctx),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  Future<void> _showHistorySheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return ListenableBuilder(
          listenable: controller.coupleExperienceController,
          builder: (ctx, _) {
            final tracks = controller.coupleExperienceController.soundtrackTracks;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '🎵 Mural da Trilha Sonora',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {
                            Navigator.of(sheetCtx).pop();
                            _showAddTrackDialog(context);
                          },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Nova'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (tracks.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Text('Nenhuma música adicionada ainda.'),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 380),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: tracks.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final t = tracks[idx];
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.elevatedSurfaceOf(ctx),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppColors.borderOf(ctx),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${t.title} — ${t.artist}',
                                          style: TextStyle(
                                            color: AppColors.textPrimaryOf(ctx),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (t.dedicationNote.isNotEmpty)
                                          Text(
                                            '"${t.dedicationNote}"',
                                            style: TextStyle(
                                              color: AppColors.textSecondaryOf(
                                                ctx,
                                              ),
                                              fontSize: 11.5,
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                         Text(
                                          'Por ${t.addedByName}',
                                          style: TextStyle(
                                            color:
                                                AppColors.textSecondaryOf(ctx),
                                            fontSize: 10.5,
                                          ),
                                        ),
                                        if (t.aiMeaningSummary != null &&
                                            t.aiMeaningSummary!.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            '✨ ${t.aiMeaningSummary!}',
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: AppColors.textSecondaryOf(
                                                ctx,
                                              ),
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Ver significado com OUR AI',
                                    icon: const Icon(
                                      Icons.auto_awesome_rounded,
                                      color: AppColors.primaryPink,
                                      size: 19,
                                    ),
                                    onPressed: () =>
                                        _showAiMeaningDialog(context, t),
                                  ),
                                  IconButton(
                                    tooltip: 'Ouvir no Spotify',
                                    icon: const Icon(
                                      Icons.play_circle_fill_rounded,
                                      color: Color(0xFF1DB954),
                                    ),
                                    onPressed: () =>
                                        _openInSpotify(context, t.spotifyUrl),
                                  ),
                                  IconButton(
                                    tooltip: 'Remover',
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () => controller
                                        .coupleExperienceController
                                        .deleteSoundtrackTrack(t.id),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller.coupleExperienceController,
      builder: (context, _) {
        final exp = controller.coupleExperienceController;
        final featured = exp.featuredSoundtrackTrack;

        return Container(
          key: const ValueKey('soundtrack_card'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.borderOf(context)),
            boxShadow: AppColors.cardShadowOf(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.music_note_rounded,
                    size: 18,
                    color: Color(0xFF1DB954),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Trilha Sonora de Vocês',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _showHistorySheet(context),
                    child: const Text(
                      'Histórico',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (featured == null)
                Text(
                  'Fixe a música do momento com dedicatória e abra direto no Spotify.',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12,
                  ),
                )
              else ...[
                Row(
                  children: [
                    if (featured.coverUrl != null &&
                        featured.coverUrl!.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          featured.coverUrl!,
                          width: 46,
                          height: 46,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${featured.title} — ${featured.artist}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (featured.dedicationNote.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              '"${featured.dedicationNote}" • ${featured.addedByName}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textSecondaryOf(context),
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (featured.aiMeaningSummary != null &&
                    featured.aiMeaningSummary!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.elevatedSurfaceOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: Text(
                      '✨ ${featured.aiMeaningSummary!}',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (featured != null)
                    ChristmasButtonAccent(
                      cornerEmoji: '✨',
                      child: FilledButton.icon(
                        key: const ValueKey('open_spotify_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1DB954),
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () =>
                            _openInSpotify(context, featured.spotifyUrl),
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: const Text(
                          'Ouvir no Spotify',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  if (featured != null)
                    ValueListenableBuilder<String?>(
                      valueListenable: SoundtrackAudioPlayer.instance.playingTrackId,
                      builder: (context, playingId, _) {
                        final isPlaying = playingId == featured.id;
                        return ChristmasButtonAccent(
                          cornerEmoji: '❄️',
                          child: OutlinedButton.icon(
                            key: const ValueKey('soundtrack_preview_btn'),
                            onPressed: () => _togglePreviewAudio(context, featured),
                            icon: Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.headphones_rounded,
                              size: 16,
                            ),
                            label: Text(
                              isPlaying ? 'Pausar prévia' : 'Ouvir prévia (30s)',
                            ),
                          ),
                        );
                      },
                    ),
                  if (featured != null &&
                      (featured.aiMeaningSummary == null ||
                          featured.aiMeaningSummary!.isEmpty))
                    OutlinedButton.icon(
                      key: const ValueKey('soundtrack_ai_meaning_btn'),
                      onPressed: () =>
                          _showAiMeaningDialog(context, featured),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('Ver significado com OUR AI'),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('add_soundtrack_btn'),
                    onPressed: () => _showAddTrackDialog(context),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(
                      featured == null ? 'Fixar música' : 'Trocar música',
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
