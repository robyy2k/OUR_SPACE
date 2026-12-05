import 'dart:io';

import 'package:flutter/services.dart';

/// Servidor HTTP loopback (100% offline em `127.0.0.1`) para servir os assets
/// Three.js (`assets/tree_3d/`) e modelos Blender `.glb` (`assets/models_3d/`)
/// sem bloqueios de CORS em Android WebView e Linux WebKitGTK.
class TreeAssetHttpServer {
  TreeAssetHttpServer._();

  static final TreeAssetHttpServer instance = TreeAssetHttpServer._();

  HttpServer? _server;
  int? _port;
  Future<String>? _startingFuture;

  Future<String> ensureStarted() {
    if (_server != null && _port != null) {
      return Future.value('http://127.0.0.1:$_port/assets/tree_3d/index.html');
    }
    _startingFuture ??= _startInternal();
    return _startingFuture!;
  }

  Future<String> _startInternal() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    _port = server.port;
    server.listen(_handleRequest);
    return 'http://127.0.0.1:$_port/assets/tree_3d/index.html';
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final rawPath = request.uri.path;
    final cleanPath = rawPath.startsWith('/') ? rawPath.substring(1) : rawPath;

    if (!cleanPath.startsWith('assets/tree_3d/') &&
        !cleanPath.startsWith('assets/models_3d/')) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }

    try {
      final data = await rootBundle.load(cleanPath);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      request.response.headers.set('Access-Control-Allow-Origin', '*');
      request.response.headers.set('Cache-Control', 'public, max-age=3600');
      request.response.headers.contentType = _contentTypeFor(cleanPath);
      request.response.add(bytes);
    } catch (_) {
      request.response.statusCode = HttpStatus.notFound;
    } finally {
      await request.response.close();
    }
  }

  ContentType _contentTypeFor(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.html')) return ContentType.html;
    if (lower.endsWith('.js')) {
      return ContentType('application', 'javascript', charset: 'utf-8');
    }
    if (lower.endsWith('.wasm')) return ContentType('application', 'wasm');
    if (lower.endsWith('.glb')) return ContentType('model', 'gltf-binary');
    if (lower.endsWith('.gltf')) return ContentType.json;
    if (lower.endsWith('.css')) return ContentType('text', 'css');
    return ContentType.binary;
  }
}
