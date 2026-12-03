import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../firebase_options.dart';
import '../utils/platform_runtime.dart';

/// Sessão autenticada persistida localmente no Linux Desktop.
class LinuxAuthSession {
  const LinuxAuthSession({
    required this.uid,
    required this.email,
    required this.idToken,
    required this.refreshToken,
    required this.expiresAt,
    this.displayName = '',
  });

  final String uid;
  final String email;
  final String idToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String displayName;

  bool get isExpired =>
      DateTime.now().isAfter(expiresAt.subtract(const Duration(minutes: 2)));

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'email': email,
        'idToken': idToken,
        'refreshToken': refreshToken,
        'expiresAt': expiresAt.toIso8601String(),
        'displayName': displayName,
      };

  static LinuxAuthSession? fromJson(Map<String, dynamic> json) {
    final uid = json['uid'] as String?;
    final email = json['email'] as String?;
    final idToken = json['idToken'] as String?;
    final refreshToken = json['refreshToken'] as String?;
    final expiresRaw = json['expiresAt'] as String?;
    if (uid == null ||
        email == null ||
        idToken == null ||
        refreshToken == null ||
        expiresRaw == null) {
      return null;
    }
    final expiresAt = DateTime.tryParse(expiresRaw);
    if (expiresAt == null) return null;
    return LinuxAuthSession(
      uid: uid,
      email: email,
      idToken: idToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt,
      displayName: (json['displayName'] as String?) ?? '',
    );
  }
}

/// Cliente oficial da Firebase Auth REST API para Linux Desktop (plano Spark),
/// com persistência em `~/.local/share/our_space/auth_session.json` (`0600`)
/// e refresh automático de `idToken`.
class LinuxFirebaseAuthClient {
  LinuxFirebaseAuthClient._({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  static final LinuxFirebaseAuthClient instance = LinuxFirebaseAuthClient._();

  final http.Client _http;
  LinuxAuthSession? _session;

  String get apiKey => DefaultFirebaseOptions.android.apiKey;
  String get projectId => DefaultFirebaseOptions.android.projectId;

  LinuxAuthSession? get currentSession => _session;
  String? get currentUid => _session?.uid;
  String? get currentEmail => _session?.email;

  /// Carrega a sessão salva em `~/.local/share/our_space/auth_session.json`.
  Future<LinuxAuthSession?> restoreSession() async {
    if (!isLinuxDesktopRuntime) return null;
    try {
      final file = _resolveSessionFile();
      if (file == null || !file.existsSync()) return null;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, dynamic>) {
        final parsed = LinuxAuthSession.fromJson(decoded);
        if (parsed != null) {
          _session = parsed;
          if (_session!.isExpired) {
            await refreshIdToken();
          }
          return _session;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<LinuxAuthSession> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse(
      'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$apiKey',
    );
    final res = await _http.post(
      uri,
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'password': password,
        'returnSecureToken': true,
      }),
    );
    final data = _decodeAuthResponse(res);
    final session = _sessionFromAuthPayload(data, fallbackEmail: email.trim());
    await _saveSession(session);
    return session;
  }

  Future<LinuxAuthSession> signUpWithPassword({
    required String email,
    required String password,
    String displayName = '',
  }) async {
    final uri = Uri.parse(
      'https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=$apiKey',
    );
    final res = await _http.post(
      uri,
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'password': password,
        'returnSecureToken': true,
      }),
    );
    final data = _decodeAuthResponse(res);
    final session = _sessionFromAuthPayload(
      data,
      fallbackEmail: email.trim(),
      displayName: displayName,
    );
    await _saveSession(session);
    return session;
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final uri = Uri.parse(
      'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$apiKey',
    );
    final res = await _http.post(
      uri,
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({
        'requestType': 'PASSWORD_RESET',
        'email': email.trim(),
      }),
    );
    _decodeAuthResponse(res);
  }

  Future<String?> getValidIdToken() async {
    final s = _session;
    if (s == null) return null;
    if (!s.isExpired) return s.idToken;
    return refreshIdToken();
  }

  Future<String?> refreshIdToken() async {
    final s = _session;
    if (s == null) return null;
    final uri = Uri.parse(
      'https://securetoken.googleapis.com/v1/token?key=$apiKey',
    );
    final res = await _http.post(
      uri,
      headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
      body: 'grant_type=refresh_token&refresh_token=${Uri.encodeComponent(s.refreshToken)}',
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return null;
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final nextToken = data['id_token'] as String?;
    final nextRefresh = (data['refresh_token'] as String?) ?? s.refreshToken;
    final expiresIn = int.tryParse('${data['expires_in'] ?? 3600}') ?? 3600;
    if (nextToken == null) return null;
    final updated = LinuxAuthSession(
      uid: s.uid,
      email: s.email,
      idToken: nextToken,
      refreshToken: nextRefresh,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
      displayName: s.displayName,
    );
    await _saveSession(updated);
    return updated.idToken;
  }

  Future<void> signOut() async {
    _session = null;
    try {
      final file = _resolveSessionFile();
      if (file != null && file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {}
  }

  LinuxAuthSession _sessionFromAuthPayload(
    Map<String, dynamic> data, {
    required String fallbackEmail,
    String displayName = '',
  }) {
    final expiresIn = int.tryParse('${data['expiresIn'] ?? 3600}') ?? 3600;
    return LinuxAuthSession(
      uid: data['localId'] as String,
      email: (data['email'] as String?) ?? fallbackEmail,
      idToken: data['idToken'] as String,
      refreshToken: data['refreshToken'] as String,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
      displayName: (data['displayName'] as String?) ?? displayName,
    );
  }

  Map<String, dynamic> _decodeAuthResponse(http.Response res) {
    final decoded = jsonDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300 && decoded is Map<String, dynamic>) {
      return decoded;
    }
    String message = 'Erro de autenticação Firebase (${res.statusCode}).';
    if (decoded is Map && decoded['error'] is Map) {
      final errMsg = (decoded['error'] as Map)['message']?.toString() ?? '';
      if (errMsg.contains('INVALID_LOGIN_CREDENTIALS') ||
          errMsg.contains('INVALID_PASSWORD') ||
          errMsg.contains('EMAIL_NOT_FOUND')) {
        message = 'E-mail ou senha incorretos.';
      } else if (errMsg.contains('EMAIL_EXISTS')) {
        message = 'Este e-mail já está cadastrado.';
      } else if (errMsg.contains('WEAK_PASSWORD')) {
        message = 'A senha deve ter pelo menos 6 caracteres.';
      } else if (errMsg.isNotEmpty) {
        message = errMsg;
      }
    }
    throw StateError(message);
  }

  Future<void> _saveSession(LinuxAuthSession session) async {
    _session = session;
    if (!isLinuxDesktopRuntime) return;
    try {
      final file = _resolveSessionFile();
      if (file == null) return;
      if (!file.parent.existsSync()) {
        file.parent.createSync(recursive: true);
      }
      file.writeAsStringSync(jsonEncode(session.toJson()));
      await Process.run('chmod', ['600', file.path]);
    } catch (_) {}
  }

  static File? _resolveSessionFile() {
    try {
      final home = Platform.environment['HOME'];
      if (home == null || home.trim().isEmpty) return null;
      final xdgDataHome = Platform.environment['XDG_DATA_HOME'];
      final baseDir = (xdgDataHome != null && xdgDataHome.trim().isNotEmpty)
          ? xdgDataHome.trim()
          : '$home/.local/share';
      return File('$baseDir/our_space/auth_session.json');
    } catch (_) {
      return null;
    }
  }
}
