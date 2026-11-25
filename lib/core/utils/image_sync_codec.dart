import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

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

  /// Base64 de 220 KB ≈ 300.373 caracteres (inclui folga para padding).
  static const int maxBase64Chars = (maxEncodedBytes * 4 + 2) ~/ 3 + 4;

  static const List<int> _fallbackDimensions = [900, 680, 520, 400, 300, 220, 160];
  static const List<int> _nativeJpegQualities = [76, 64];

  static const int _cacheMaxEntries = 48;
  static final LinkedHashMap<String, Uint8List> _decodeCache =
      LinkedHashMap<String, Uint8List>();

  /// Comprime um arquivo local (galeria/câmera) para sincronização via Firestore.
  static Future<CompressedMemoryPhoto> compressFileForFirestore(
    String filePath, {
    OurAiAttachmentNativeChannel? nativeChannel,
  }) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final channel = nativeChannel ?? OurAiAttachmentNativeChannel();
      for (final quality in _nativeJpegQualities) {
        try {
          final prepared = await channel.prepareImageForGateway(
            filePath,
            maxDimension: maxDimension,
            jpegQuality: quality,
            maxBase64Chars: maxBase64Chars,
            includeMicroThumbnail: false,
          );
          final data = prepared.base64Data;
          if (data.isNotEmpty && isWithinLimits(data)) {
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
    return compressBytesForFirestore(raw);
  }

  /// Redimensiona e codifica bytes de imagem usando apenas `dart:ui`.
  static Future<CompressedMemoryPhoto> compressBytesForFirestore(
    Uint8List rawBytes,
  ) async {
    if (rawBytes.isEmpty) {
      throw const ImageSyncCodecException('Imagem vazia.');
    }
    final probe = await _decodeSize(rawBytes);
    final longest = probe.$1 > probe.$2 ? probe.$1 : probe.$2;

    for (final target in _fallbackDimensions) {
      final side = longest < target ? longest : target;
      final scale = side / longest;
      final w = (probe.$1 * scale).round().clamp(1, maxDimension);
      final h = (probe.$2 * scale).round().clamp(1, maxDimension);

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
        if (bytes.length <= maxEncodedBytes) {
          final b64 = base64Encode(bytes);
          if (b64.length <= maxFirestoreBase64Length) {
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
    throw const ImageSyncCodecException(
      'Não foi possível comprimir a foto abaixo de 220 KB.',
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
  static bool isWithinLimits(String base64Data) {
    if (base64Data.isEmpty || base64Data.length > maxFirestoreBase64Length) {
      return false;
    }
    try {
      return base64Decode(base64Data).length <= maxEncodedBytes;
    } catch (_) {
      return false;
    }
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
  static void clearCache() => _decodeCache.clear();
}
