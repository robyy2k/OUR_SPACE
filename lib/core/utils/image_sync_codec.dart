import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../features/our_ai/data/services/our_ai_attachment_native_channel.dart';

/// Resultado de uma foto comprimida pronta para ir ao Firestore.
@immutable
class CompressedMemoryPhoto {
  const CompressedMemoryPhoto({
    required this.base64Data,
    required this.mimeType,
    required this.width,
    required this.height,
    required this.byteLength,
  });

  final String base64Data;
  final String mimeType;
  final int width;
  final int height;
  final int byteLength;
}

/// Erro identificável quando a foto não pode ser comprimida dentro dos limites.
class ImageSyncCodecException implements Exception {
  const ImageSyncCodecException(this.message);
  final String message;

  @override
  String toString() => 'ImageSyncCodecException: $message';
}

/// Compressão e cache de fotos das Memórias sincronizadas 100% pelo Firestore
/// (plano gratuito Spark, sem Firebase Storage).
///
/// - Maior lado da imagem <= [maxDimension] (900px).
/// - Bytes codificados <= [maxEncodedBytes] (220 KB), bem abaixo de 1 MiB/doc.
/// - No Android usa o compressor JPEG nativo (`prepareImageForGateway`, com
///   correção de EXIF); em testes/desktop cai para um redimensionamento
///   puro `dart:ui` (PNG) com reduções progressivas até caber no limite.
abstract final class ImageSyncCodec {
  static const int maxDimension = 900;
  static const int maxEncodedBytes = 220 * 1024;
  static const int maxFirestoreBase64Length = 450000;

  static const int avatarMaxDimension = 256;
  static const int avatarMaxEncodedBytes = 35 * 1024;
  static const int avatarMaxBase64Length = 52000;

  /// Base64 de 220 KB ≈ 300.373 caracteres (inclui folga para padding).
  static const int maxBase64Chars = (maxEncodedBytes * 4 + 2) ~/ 3 + 4;
  static const int avatarMaxBase64Chars =
      (avatarMaxEncodedBytes * 4 + 2) ~/ 3 + 4;

  static const List<int> _fallbackDimensions = [900, 680, 520, 400, 300, 220, 160];
  static const List<int> _avatarFallbackDimensions = [256, 192, 144, 112, 84, 64];
  static const List<int> _nativeJpegQualities = [76, 64];
  static const List<int> _avatarNativeJpegQualities = [80, 68, 56];

  static const int _cacheMaxEntries = 48;
  static final LinkedHashMap<String, Uint8List> _decodeCache =
      LinkedHashMap<String, Uint8List>();
  static final LinkedHashMap<String, MemoryImage> _avatarProviderCache =
      LinkedHashMap<String, MemoryImage>();

  /// Comprime um arquivo local (galeria/câmera) para foto de perfil (`256x256`, `< 35 KB`).
  static Future<CompressedMemoryPhoto> compressAvatarForFirestore(
    String filePath, {
    OurAiAttachmentNativeChannel? nativeChannel,
  }) =>
      _compressFileWithLimits(
        filePath,
        nativeChannel: nativeChannel,
        targetMaxDimension: avatarMaxDimension,
        targetMaxBytes: avatarMaxEncodedBytes,
        targetMaxBase64Chars: avatarMaxBase64Chars,
        targetMaxFirestoreBase64: avatarMaxBase64Length,
        nativeQualities: _avatarNativeJpegQualities,
        fallbackDimensions: _avatarFallbackDimensions,
      );

  /// Redimensiona e comprime bytes de foto de perfil (`<= 256px`, `< 35 KB`).
  static Future<CompressedMemoryPhoto> compressAvatarBytesForFirestore(
    Uint8List rawBytes,
  ) =>
      _compressBytesWithLimits(
        rawBytes,
        targetMaxDimension: avatarMaxDimension,
        targetMaxBytes: avatarMaxEncodedBytes,
        targetMaxFirestoreBase64: avatarMaxBase64Length,
        fallbackDimensions: _avatarFallbackDimensions,
      );

  /// Comprime um arquivo local (galeria/câmera) para sincronização via Firestore.
  static Future<CompressedMemoryPhoto> compressFileForFirestore(
    String filePath, {
    OurAiAttachmentNativeChannel? nativeChannel,
  }) =>
      _compressFileWithLimits(
        filePath,
        nativeChannel: nativeChannel,
        targetMaxDimension: maxDimension,
        targetMaxBytes: maxEncodedBytes,
        targetMaxBase64Chars: maxBase64Chars,
        targetMaxFirestoreBase64: maxFirestoreBase64Length,
        nativeQualities: _nativeJpegQualities,
        fallbackDimensions: _fallbackDimensions,
      );

  static Future<CompressedMemoryPhoto> _compressFileWithLimits(
    String filePath, {
    OurAiAttachmentNativeChannel? nativeChannel,
    required int targetMaxDimension,
    required int targetMaxBytes,
    required int targetMaxBase64Chars,
    required int targetMaxFirestoreBase64,
    required List<int> nativeQualities,
    required List<int> fallbackDimensions,
  }) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final channel = nativeChannel ?? OurAiAttachmentNativeChannel();
      for (final quality in nativeQualities) {
        try {
          final prepared = await channel.prepareImageForGateway(
            filePath,
            maxDimension: targetMaxDimension,
            jpegQuality: quality,
            maxBase64Chars: targetMaxBase64Chars,
            includeMicroThumbnail: false,
          );
          final data = prepared.base64Data;
          if (data.isNotEmpty &&
              _isWithinCustomLimits(
                data,
                maxBytes: targetMaxBytes,
                maxBase64Length: targetMaxFirestoreBase64,
              )) {
            return CompressedMemoryPhoto(
              base64Data: data,
              mimeType: prepared.mimeType,
              width: prepared.width,
              height: prepared.height,
              byteLength: base64Decode(data).length,
            );
          }
        } catch (e) {
          debugPrint('[ImageSyncCodec] Compressão nativa indisponível: $e');
          break;
        }
      }
    }
    final raw = await File(filePath).readAsBytes();
    return _compressBytesWithLimits(
      raw,
      targetMaxDimension: targetMaxDimension,
      targetMaxBytes: targetMaxBytes,
      targetMaxFirestoreBase64: targetMaxFirestoreBase64,
      fallbackDimensions: fallbackDimensions,
    );
  }

  /// Redimensiona e codifica bytes de imagem usando apenas `dart:ui`.
  static Future<CompressedMemoryPhoto> compressBytesForFirestore(
    Uint8List rawBytes,
  ) =>
      _compressBytesWithLimits(
        rawBytes,
        targetMaxDimension: maxDimension,
        targetMaxBytes: maxEncodedBytes,
        targetMaxFirestoreBase64: maxFirestoreBase64Length,
        fallbackDimensions: _fallbackDimensions,
      );

  static Future<CompressedMemoryPhoto> _compressBytesWithLimits(
    Uint8List rawBytes, {
    required int targetMaxDimension,
    required int targetMaxBytes,
    required int targetMaxFirestoreBase64,
    required List<int> fallbackDimensions,
  }) async {
    if (rawBytes.isEmpty) {
      throw const ImageSyncCodecException('Imagem vazia.');
    }
    final probe = await _decodeSize(rawBytes);
    final longest = probe.$1 > probe.$2 ? probe.$1 : probe.$2;

    for (final target in fallbackDimensions) {
      final side = longest < target ? longest : target;
      final scale = side / longest;
      final w = (probe.$1 * scale).round().clamp(1, targetMaxDimension);
      final h = (probe.$2 * scale).round().clamp(1, targetMaxDimension);

      final codec = await ui.instantiateImageCodec(
        rawBytes,
        targetWidth: w,
        targetHeight: h,
      );
      ui.Image? image;
      try {
        final frame = await codec.getNextFrame();
        image = frame.image;
        final byteData =
            await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData == null) continue;
        final bytes = byteData.buffer.asUint8List();
        if (bytes.length <= targetMaxBytes) {
          final b64 = base64Encode(bytes);
          if (b64.length <= targetMaxFirestoreBase64) {
            return CompressedMemoryPhoto(
              base64Data: b64,
              mimeType: 'image/png',
              width: image.width,
              height: image.height,
              byteLength: bytes.length,
            );
          }
        }
      } finally {
        image?.dispose();
        codec.dispose();
      }
    }
    final kb = (targetMaxBytes / 1024).round();
    throw ImageSyncCodecException(
      'Não foi possível comprimir a foto abaixo de $kb KB.',
    );
  }

  static Future<(int, int)> _decodeSize(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      final size = (frame.image.width, frame.image.height);
      frame.image.dispose();
      if (size.$1 <= 0 || size.$2 <= 0) {
        throw const ImageSyncCodecException('Imagem inválida.');
      }
      return size;
    } finally {
      codec.dispose();
    }
  }

  /// Valida se o Base64 respeita os limites (bytes e regra do Firestore).
  static bool isWithinLimits(String base64Data) => _isWithinCustomLimits(
        base64Data,
        maxBytes: maxEncodedBytes,
        maxBase64Length: maxFirestoreBase64Length,
      );

  static bool _isWithinCustomLimits(
    String base64Data, {
    required int maxBytes,
    required int maxBase64Length,
  }) {
    if (base64Data.isEmpty || base64Data.length > maxBase64Length) {
      return false;
    }
    try {
      return base64Decode(base64Data).length <= maxBytes;
    } catch (_) {
      return false;
    }
  }

  /// Retorna `MemoryImage` em cache LRU para avatares em Base64 (economiza RAM).
  static MemoryImage? cachedAvatarProvider({
    required String cacheKey,
    required String? avatarBase64,
  }) {
    if (avatarBase64 == null || avatarBase64.isEmpty) return null;
    final key = '$cacheKey#${avatarBase64.length}#${avatarBase64.hashCode}';
    final hit = _avatarProviderCache.remove(key);
    if (hit != null) {
      _avatarProviderCache[key] = hit;
      return hit;
    }
    final bytes = decodePhotoCached(
      cacheKey: 'avatar_$cacheKey',
      photoBase64: avatarBase64,
    );
    if (bytes == null) return null;
    final provider = MemoryImage(bytes);
    _avatarProviderCache[key] = provider;
    while (_avatarProviderCache.length > _cacheMaxEntries) {
      _avatarProviderCache.remove(_avatarProviderCache.keys.first);
    }
    return provider;
  }

  /// Decodifica com cache LRU para não repetir `base64Decode` a cada rebuild.
  static Uint8List? decodePhotoCached({
    required String cacheKey,
    required String? photoBase64,
  }) {
    if (photoBase64 == null || photoBase64.isEmpty) return null;
    final key = '$cacheKey#${photoBase64.length}#${photoBase64.hashCode}';
    final hit = _decodeCache.remove(key);
    if (hit != null) {
      _decodeCache[key] = hit; // reinsere como mais recente
      return hit;
    }
    final Uint8List bytes;
    try {
      bytes = base64Decode(photoBase64);
    } catch (_) {
      return null;
    }
    if (bytes.isEmpty) return null;
    _decodeCache[key] = bytes;
    while (_decodeCache.length > _cacheMaxEntries) {
      _decodeCache.remove(_decodeCache.keys.first);
    }
    return bytes;
  }

  @visibleForTesting
  static int get cachedEntryCount => _decodeCache.length;

  @visibleForTesting
  static void clearCache() {
    _decodeCache.clear();
    _avatarProviderCache.clear();
  }
}
