import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Efeitos sonoros leves da Casa 2D (madeira ao posicionar móvel, caixa de
/// entrega abrindo e sininho suave de coração ao abraçar).
class HouseSoundService {
  HouseSoundService._();

  static final HouseSoundService instance = HouseSoundService._();

  final Map<String, String> _cachedPaths = {};

  bool get _isTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Future<void> playWoodSnap({required bool muted}) =>
      _playAsset('assets/sounds/wood_snap.wav', muted: muted);

  Future<void> playDeliveryUnbox({required bool muted}) =>
      _playAsset('assets/sounds/delivery_unbox.wav', muted: muted);

  Future<void> playHeartChime({required bool muted}) =>
      _playAsset('assets/sounds/heart_chime.wav', muted: muted);

  Future<void> _playAsset(String assetPath, {required bool muted}) async {
    if (muted || _isTest || kIsWeb) return;
    if (Platform.isLinux) {
      try {
        final filePath = await _materializeAsset(assetPath);
        if (filePath == null) return;
        await Process.start('paplay', [filePath]).catchError(
          (_) => Process.start('aplay', ['-q', filePath]),
        );
      } catch (_) {}
      return;
    }
    try {
      await SystemSound.play(SystemSoundType.click);
      await HapticFeedback.lightImpact();
    } catch (_) {}
  }

  Future<String?> _materializeAsset(String assetPath) async {
    final cached = _cachedPaths[assetPath];
    if (cached != null && File(cached).existsSync()) return cached;
    try {
      final data = await rootBundle.load(assetPath);
      final name = assetPath.split('/').last;
      final out = File('${Directory.systemTemp.path}/our_space_$name');
      await out.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      _cachedPaths[assetPath] = out.path;
      return out.path;
    } catch (_) {
      return null;
    }
  }
}
