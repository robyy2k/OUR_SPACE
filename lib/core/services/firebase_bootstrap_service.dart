import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../../firebase_options.dart';

/// Serviço central responsável por inicializar e validar a conexão com o
/// Firebase (Core, Auth, App Check e Cloud Firestore) no Android, incluindo
/// cache, deduplicação (single-flight) e cooldown exponencial de tokens
/// App Check para evitar o erro `[firebase_app_check/unknown] Too many attempts`.
class FirebaseBootstrapService {
  FirebaseBootstrapService._();

  static bool _isInitialized = false;
  static bool _appCheckActivated = false;
  static String? _initializationError;

  // Cache e controle de renovação do token App Check (evita chamadas repetidas)
  static const Duration _tokenCacheTtl = Duration(minutes: 45);
  static String? _cachedAppCheckToken;
  static DateTime? _cachedTokenExpiresAt;
  static Future<String?>? _inFlightTokenFetch;
  static DateTime? _cooldownUntil;
  static int _consecutiveTokenFailures = 0;
  static String? _lastAppCheckError;

  static bool get isInitialized => _isInitialized || Firebase.apps.isNotEmpty;
  static bool get isAppCheckActivated => _appCheckActivated;
  static String? get initializationError => _initializationError;
  static String? get lastAppCheckError => _lastAppCheckError;
  static DateTime? get appCheckCooldownUntil => _cooldownUntil;

  static bool isInAppCheckCooldown({DateTime? now}) {
    if (_cooldownUntil == null) return false;
    return (now ?? DateTime.now()).isBefore(_cooldownUntil!);
  }

  static String get connectedProjectId {
    if (Firebase.apps.isNotEmpty) {
      return Firebase.app().options.projectId;
    }
    return DefaultFirebaseOptions.android.projectId;
  }

  /// Inicializa o Firebase utilizando as opções oficiais geradas do `google-services.json`.
  static Future<void> initialize() async {
    if (!kIsWeb && Platform.isLinux) {
      _isInitialized = false;
      _appCheckActivated = false;
      _initializationError = null;
      return;
    }
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }

      // Garante que as instâncias de Auth e Firestore estão prontas com persistência offline ativa
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
      );
      final _ = FirebaseAuth.instance;

      try {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: kDebugMode
              ? const AndroidDebugProvider()
              : const AndroidPlayIntegrityProvider(),
        );
        // Mantém o auto-refresh em segundo plano do SDK nativo desativado no startup;
        // a obtenção e renovação de tokens são controladas por `getAppCheckTokenControlled`
        // (cache de 45 min + single-flight + cooldown), evitando loops de `Too many attempts`.
        await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(false);
        _appCheckActivated = true;
      } catch (e) {
        // Não bloqueia Core/Auth/Firestore se App Check ainda estiver em provisionamento.
        _appCheckActivated = false;
        _lastAppCheckError = e.toString();
        debugPrint('Aviso ao ativar Firebase App Check: $e');
      }

      _isInitialized = true;
      _initializationError = null;
    } catch (e, stack) {
      _isInitialized = false;
      _initializationError = e.toString();
      debugPrint('Erro ao inicializar Firebase: $e\n$stack');
    }
  }

  static Duration _computeBackoff(int failures, String errorText) {
    if (errorText.toLowerCase().contains('too many attempts')) {
      return const Duration(minutes: 5);
    }
    if (failures <= 1) return const Duration(minutes: 1);
    if (failures == 2) return const Duration(minutes: 3);
    return const Duration(minutes: 5);
  }

  /// Obtém o token do Firebase App Check de forma controlada:
  /// 1. Retorna token em cache se ainda for válido (TTL de 45 min).
  /// 2. Respeita janela de cooldown após falha (`Too many attempts` / Play Integrity),
  ///    evitando martelar o SDK nativo.
  /// 3. Deduplica chamadas simultâneas (single-flight).
  static Future<String?> getAppCheckTokenControlled({
    bool forceRefresh = false,
    DateTime? now,
    Future<String?> Function(bool forceRefresh)? tokenFetcherForTest,
  }) async {
    final refNow = now ?? DateTime.now();

    if (!forceRefresh &&
        _cachedAppCheckToken != null &&
        _cachedTokenExpiresAt != null &&
        refNow.isBefore(_cachedTokenExpiresAt!)) {
      return _cachedAppCheckToken;
    }

    if (_cooldownUntil != null && refNow.isBefore(_cooldownUntil!)) {
      return null;
    }

    if (_inFlightTokenFetch != null) {
      return _inFlightTokenFetch;
    }

    final fetcher = tokenFetcherForTest ??
        (bool refresh) => FirebaseAppCheck.instance.getToken(refresh);

    final future = () async {
      try {
        // Nunca força refresh de rede (true) por padrão para não disparar
        // múltiplas atestações seguidas no Play Integrity.
        final token = await fetcher(false);
        final trimmed = token?.trim();
        if (trimmed != null && trimmed.isNotEmpty) {
          _cachedAppCheckToken = trimmed;
          _cachedTokenExpiresAt = refNow.add(_tokenCacheTtl);
          _consecutiveTokenFailures = 0;
          _cooldownUntil = null;
          _lastAppCheckError = null;
          return trimmed;
        }
        _consecutiveTokenFailures += 1;
        _lastAppCheckError = 'Token App Check vazio retornado pelo provider.';
        _cooldownUntil = refNow.add(
          _computeBackoff(_consecutiveTokenFailures, _lastAppCheckError!),
        );
        return null;
      } catch (e) {
        _consecutiveTokenFailures += 1;
        _lastAppCheckError = e.toString();
        _cooldownUntil = refNow.add(
          _computeBackoff(_consecutiveTokenFailures, _lastAppCheckError!),
        );
        // Se o SDK nativo entrou em "Too many attempts", pausa o auto-refresh
        // em segundo plano para interromper o loop de tentativas do SDK Android.
        if (tokenFetcherForTest == null &&
            _lastAppCheckError!.toLowerCase().contains('too many attempts')) {
          try {
            await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(false);
          } catch (_) {}
        }
        return null;
      } finally {
        _inFlightTokenFetch = null;
      }
    }();

    _inFlightTokenFetch = future;
    return future;
  }

  @visibleForTesting
  static void resetAppCheckTokenStateForTest() {
    _cachedAppCheckToken = null;
    _cachedTokenExpiresAt = null;
    _inFlightTokenFetch = null;
    _cooldownUntil = null;
    _consecutiveTokenFailures = 0;
    _lastAppCheckError = null;
  }
}
