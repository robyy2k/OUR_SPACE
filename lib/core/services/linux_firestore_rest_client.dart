import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../utils/platform_runtime.dart';
import 'linux_firebase_auth_client.dart';

/// Adaptador oficial da Cloud Firestore REST API para Linux Desktop (plano Spark),
/// com leitura, escrita (`PATCH`/`POST`), exclusão e polling reativo leve (3-4s).
class LinuxFirestoreRestClient {
  LinuxFirestoreRestClient._({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  static final LinuxFirestoreRestClient instance = LinuxFirestoreRestClient._();

  final http.Client _http;

  String get _baseUrl =>
      'https://firestore.googleapis.com/v1/projects/${LinuxFirebaseAuthClient.instance.projectId}/databases/(default)/documents';

  Future<Map<String, String>> _authHeaders() async {
    final token = await LinuxFirebaseAuthClient.instance.getValidIdToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// Lê um documento pelo caminho relativo (ex.: `couples/c1` ou `users/u1`).
  Future<Map<String, dynamic>?> getDocument(String docPath) async {
    final headers = await _authHeaders();
    final res = await _http.get(Uri.parse('$_baseUrl/$docPath'), headers: headers);
    if (res.statusCode == 404) return null;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('Firestore REST GET ($docPath): ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    return decodeDocumentFields(decoded);
  }

  /// Lista documentos de uma coleção (ex.: `couples/c1/memories`).
  Future<List<Map<String, dynamic>>> listCollection(
    String collectionPath, {
    int pageSize = 200,
  }) async {
    final headers = await _authHeaders();
    final res = await _http.get(
      Uri.parse('$_baseUrl/$collectionPath?pageSize=$pageSize'),
      headers: headers,
    );
    if (res.statusCode == 404) return const [];
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('Firestore REST LIST ($collectionPath): ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final docs = decoded['documents'] as List<dynamic>? ?? const [];
    return docs.whereType<Map<String, dynamic>>().map((doc) {
      final name = doc['name'] as String? ?? '';
      final id = name.split('/').last;
      final fields = decodeDocumentFields(doc);
      fields['id'] ??= id;
      return fields;
    }).toList();
  }

  /// Cria ou sobrescreve um documento (`PATCH` com ou sem `updateMask`).
  Future<void> setDocument(
    String docPath,
    Map<String, dynamic> data, {
    List<String>? updateMaskFields,
  }) async {
    final headers = await _authHeaders();
    final maskQuery = (updateMaskFields != null && updateMaskFields.isNotEmpty)
        ? '?${updateMaskFields.map((f) => 'updateMask.fieldPaths=${Uri.encodeComponent(f)}').join('&')}'
        : '';
    final res = await _http.patch(
      Uri.parse('$_baseUrl/$docPath$maskQuery'),
      headers: headers,
      body: jsonEncode({'fields': encodeFields(data)}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('Firestore REST PATCH ($docPath): ${res.statusCode} ${res.body}');
    }
  }

  /// Exclui um documento.
  Future<void> deleteDocument(String docPath) async {
    final headers = await _authHeaders();
    final res = await _http.delete(
      Uri.parse('$_baseUrl/$docPath'),
      headers: headers,
    );
    if (res.statusCode == 404) return;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('Firestore REST DELETE ($docPath): ${res.statusCode}');
    }
  }

  /// Polling reativo leve (a cada 4s) apenas quando autenticado fora de `FLUTTER_TEST`.
  /// Cancela o timer automaticamente quando o stream é fechado.
  Stream<List<Map<String, dynamic>>> watchCollection(
    String collectionPath, {
    Duration interval = const Duration(seconds: 4),
  }) {
    late final StreamController<List<Map<String, dynamic>>> controller;
    Timer? timer;

    Future<void> fetchOnce() async {
      if (controller.isClosed) return;
      if (LinuxFirebaseAuthClient.instance.currentSession == null) return;
      try {
        final items = await listCollection(collectionPath);
        if (!controller.isClosed) {
          controller.add(items);
        }
      } catch (e) {
        if (!controller.isClosed) {
          controller.addError(e);
        }
      }
    }

    controller = StreamController<List<Map<String, dynamic>>>(
      onListen: () {
        fetchOnce();
        if (isLinuxDesktopRuntime) {
          timer = Timer.periodic(interval, (_) => fetchOnce());
        }
      },
      onCancel: () {
        timer?.cancel();
        timer = null;
      },
    );

    return controller.stream;
  }

  // =========================================================================
  // CONVERSÃO FIRESTORE REST VALUE <-> DART
  // =========================================================================

  static Map<String, dynamic> decodeDocumentFields(Map<String, dynamic> doc) {
    final rawFields = doc['fields'] as Map<String, dynamic>? ?? const {};
    return rawFields.map((k, v) => MapEntry(k, decodeValue(v)));
  }

  static dynamic decodeValue(dynamic value) {
    if (value is! Map<String, dynamic>) return null;
    if (value.containsKey('nullValue')) return null;
    if (value.containsKey('booleanValue')) return value['booleanValue'] as bool;
    if (value.containsKey('integerValue')) {
      return int.tryParse('${value['integerValue']}') ?? 0;
    }
    if (value.containsKey('doubleValue')) {
      return (value['doubleValue'] as num).toDouble();
    }
    if (value.containsKey('stringValue')) return value['stringValue'] as String;
    if (value.containsKey('timestampValue')) {
      return DateTime.tryParse('${value['timestampValue']}');
    }
    if (value.containsKey('arrayValue')) {
      final arr = value['arrayValue'] as Map<String, dynamic>;
      final vals = arr['values'] as List<dynamic>? ?? const [];
      return vals.map(decodeValue).toList();
    }
    if (value.containsKey('mapValue')) {
      final map = value['mapValue'] as Map<String, dynamic>;
      final fields = map['fields'] as Map<String, dynamic>? ?? const {};
      return fields.map((k, v) => MapEntry(k, decodeValue(v)));
    }
    return null;
  }

  static Map<String, dynamic> encodeFields(Map<String, dynamic> data) {
    final result = <String, dynamic>{};
    for (final entry in data.entries) {
      result[entry.key] = encodeValue(entry.value);
    }
    return result;
  }

  static Map<String, dynamic> encodeValue(dynamic value) {
    if (value == null) return const {'nullValue': null};
    if (value is bool) return {'booleanValue': value};
    if (value is int) return {'integerValue': value.toString()};
    if (value is double) return {'doubleValue': value};
    if (value is num) return {'doubleValue': value.toDouble()};
    if (value is DateTime) {
      return {'timestampValue': value.toUtc().toIso8601String()};
    }
    if (value is String) return {'stringValue': value};
    if (value is List) {
      return {
        'arrayValue': {
          'values': value.map(encodeValue).toList(),
        },
      };
    }
    if (value is Map) {
      final fields = <String, dynamic>{};
      value.forEach((k, v) {
        fields['$k'] = encodeValue(v);
      });
      return {
        'mapValue': {'fields': fields},
      };
    }
    return {'stringValue': '$value'};
  }
}
