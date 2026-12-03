import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../../../core/services/firebase_bootstrap_service.dart';
import '../../../../core/services/linux_firebase_auth_client.dart';
import '../../../../core/utils/platform_runtime.dart';
import '../models/our_ai_attachment_model.dart';
import '../models/our_ai_message_model.dart';
import '../models/our_ai_usage_model.dart';
import '../services/our_ai_tool_dispatcher_service.dart';
import '../services/our_ai_workspace_bridge.dart';

/// URL oficial do Cloudflare Worker Gateway publicada para o OUR SPACE.
const String kOurAiGatewayBaseUrl =
    'https://our-space-ai-gateway.robinhoraymond09.workers.dev';

/// Exceção tipada para falhas de autenticação, App Check, conexão, cota ou privacidade.
class OurAiGatewayException implements Exception {
  const OurAiGatewayException({
    required this.code,
    required this.message,
    this.statusCode,
  });

  final String code;
  final String message;
  final int? statusCode;

  bool get isAuthOrAppCheckError =>
      statusCode == 401 ||
      code.contains('AUTH') ||
      code.contains('APP_CHECK') ||
      code == 'UNAUTHENTICATED';

  bool get isQuotaOrRateLimitError =>
      statusCode == 429 ||
      code.contains('RATE_LIMIT') ||
      code.contains('QUOTA') ||
      code.contains('BUDGET');

  bool get isNetworkError =>
      code == 'NETWORK_ERROR' || code == 'GATEWAY_TIMEOUT';

  @override
  String toString() => message;
}

class OurAiGatewayHistoryTurn {
  const OurAiGatewayHistoryTurn({
    required this.role,
    required this.text,
    this.senderUid,
    this.senderName,
    this.partnerTheme,
  });

  final String role; // 'user' | 'assistant' | 'system'
  final String text;
  final String? senderUid;
  final String? senderName;
  final String? partnerTheme; // 'blue' | 'pink' | 'assistant'

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'role': role,
      'text': text,
    };
    if (senderUid != null && senderUid!.isNotEmpty) {
      map['senderUid'] = senderUid;
    }
    if (senderName != null && senderName!.isNotEmpty) {
      map['senderName'] = senderName;
    }
    if (partnerTheme != null && partnerTheme!.isNotEmpty) {
      map['partnerTheme'] = partnerTheme;
    }
    return map;
  }
}

class OurAiGatewayMemoryItem {
  const OurAiGatewayMemoryItem({
    required this.visibility,
    required this.category,
    required this.content,
  });

  final String visibility;
  final String category;
  final String content;

  Map<String, dynamic> toJson() => {
        'visibility': visibility,
        'category': category,
        'content': content,
      };
}

class OurAiGatewayContextPayload {
  const OurAiGatewayContextPayload({
    required this.coupleName,
    required this.partnerName,
    required this.partnerTheme,
    required this.privacyScopeNote,
    required this.includedVisibilityScopes,
    required this.memories,
    required this.moduleSnapshot,
    this.summaryText,
  });

  final String coupleName;
  final String partnerName;
  final String partnerTheme; // 'blue' | 'pink'
  final String privacyScopeNote;
  final List<String> includedVisibilityScopes;
  final String? summaryText;
  final List<OurAiGatewayMemoryItem> memories;
  final Map<String, dynamic> moduleSnapshot;

  Map<String, dynamic> toJson() => {
        'coupleName': coupleName,
        'partnerName': partnerName,
        'partnerTheme': partnerTheme,
        'privacyScopeNote': privacyScopeNote,
        'includedVisibilityScopes': includedVisibilityScopes,
        if (summaryText != null && summaryText!.trim().isNotEmpty)
          'summaryText': summaryText!.trim(),
        'memories': memories.map((m) => m.toJson()).toList(),
        'moduleSnapshot': moduleSnapshot,
      };
}

class OurAiGatewayImageAttachment {
  const OurAiGatewayImageAttachment({
    required this.mimeType,
    required this.base64Data,
    this.fileName,
  });

  final String mimeType;
  final String base64Data;
  final String? fileName;

  Map<String, dynamic> toJson() => {
        'mimeType': mimeType,
        'base64Data': base64Data,
        if (fileName != null && fileName!.trim().isNotEmpty)
          'fileName': fileName!.trim(),
      };
}

class OurAiGatewayRequest {
  const OurAiGatewayRequest({
    required this.clientMessageId,
    required this.coupleId,
    required this.threadKind,
    required this.userMessage,
    required this.history,
    required this.context,
    this.actorUid,
    this.reasoningEffort = 'low',
    this.tools,
    this.imageAttachment,
    this.activeAttachment,
    this.recentAttachments = const [],
  });

  final String clientMessageId;
  final String coupleId;
  final OurAiThreadKind threadKind;
  final String userMessage;
  final List<OurAiGatewayHistoryTurn> history;
  final OurAiGatewayContextPayload context;
  final String? actorUid;
  final String reasoningEffort;
  final List<Map<String, dynamic>>? tools;
  final OurAiGatewayImageAttachment? imageAttachment;
  final OurAiAttachmentModel? activeAttachment;
  final List<OurAiAttachmentModel> recentAttachments;

  Map<String, dynamic> toJson() => {
        'clientMessageId': clientMessageId,
        'coupleId': coupleId,
        'threadKind': threadKind.firestoreValue,
        'userMessage': userMessage,
        'history': history.map((h) => h.toJson()).toList(),
        'context': context.toJson(),
        'reasoningEffort': reasoningEffort,
        if (tools != null && tools!.isNotEmpty) 'tools': tools,
        if (imageAttachment != null)
          'imageAttachment': imageAttachment!.toJson(),
      };
}

class OurAiGatewayHealth {
  const OurAiGatewayHealth({
    required this.ok,
    required this.service,
    required this.mode,
    required this.model,
    required this.liveOpenAiEnabled,
    required this.firebaseProjectId,
  });

  final bool ok;
  final String service;
  final String mode;
  final String model;
  final bool liveOpenAiEnabled;
  final String firebaseProjectId;

  bool get liveAiEnabled => liveOpenAiEnabled;
  bool get isGeminiLive => mode == 'gemini_live' && liveOpenAiEnabled;

  factory OurAiGatewayHealth.fromJson(Map<String, dynamic> json) {
    final liveEnabled = (json['liveAiEnabled'] as bool?) ??
        (json['liveGeminiEnabled'] as bool?) ??
        (json['liveOpenAiEnabled'] as bool?) ??
        false;
    return OurAiGatewayHealth(
      ok: (json['ok'] as bool?) ?? false,
      service: (json['service'] as String?) ?? 'our-space-ai-gateway',
      mode: (json['mode'] as String?) ?? 'simulated',
      model: (json['model'] as String?) ?? 'gemini-2.5-flash',
      liveOpenAiEnabled: liveEnabled,
      firebaseProjectId: (json['firebaseProjectId'] as String?) ?? 'our-space-20d65',
    );
  }
}

class OurAiGatewayResponse {
  const OurAiGatewayResponse({
    required this.ok,
    required this.idempotentReplay,
    required this.provider,
    required this.model,
    required this.threadKind,
    required this.outputText,
    required this.tokenUsage,
    required this.sharedThreadPrivateFilterActive,
    this.quota,
    this.pendingActionJson,
    this.toolCalls = const [],
    this.handledByLocalDispatcher = false,
  });

  final bool ok;
  final bool idempotentReplay;
  final String provider;
  final String model;
  final OurAiThreadKind threadKind;
  final String outputText;
  final OurAiTokenUsage tokenUsage;
  final bool sharedThreadPrivateFilterActive;
  final OurAiQuotaSnapshot? quota;
  final String? pendingActionJson;
  final List<Map<String, dynamic>> toolCalls;
  final bool handledByLocalDispatcher;

  factory OurAiGatewayResponse.fromJson(Map<String, dynamic> json) {
    final usageMap = (json['usage'] as Map<String, dynamic>?) ?? const {};
    final costMap = (json['cost'] as Map<String, dynamic>?) ?? const {};
    final quotaMap = json['quota'] as Map<String, dynamic>?;
    final privacyMap =
        (json['privacyGuarantee'] as Map<String, dynamic>?) ?? const {};
    final rawToolCalls = json['toolCalls'] as List<dynamic>?;
    final parsedToolCalls = <Map<String, dynamic>>[];
    if (rawToolCalls != null) {
      for (final item in rawToolCalls) {
        if (item is Map) {
          parsedToolCalls.add(Map<String, dynamic>.from(item));
        }
      }
    }
    final provider = (json['provider'] as String?) ?? 'simulated';
    final model = (json['model'] as String?) ??
        (provider == 'gemini_generate_content'
            ? 'gemini-2.5-flash'
            : 'gpt-6-luna');
    final idempotentReplay = (json['idempotentReplay'] as bool?) ?? false;

    String? pendingActionJson;
    if (parsedToolCalls.isNotEmpty) {
      pendingActionJson = jsonEncode(parsedToolCalls.first);
    }

    return OurAiGatewayResponse(
      ok: (json['ok'] as bool?) ?? true,
      idempotentReplay: idempotentReplay,
      provider: provider,
      model: model,
      threadKind: OurAiThreadKind.fromFirestore(json['threadKind'] as String?),
      outputText: (json['outputText'] as String?) ?? '',
      tokenUsage: OurAiTokenUsage(
        provider: provider,
        model: model,
        inputTokens: (usageMap['inputTokens'] as num?)?.toInt() ?? 0,
        cachedInputTokens:
            (usageMap['cachedInputTokens'] as num?)?.toInt() ?? 0,
        outputTokens: (usageMap['outputTokens'] as num?)?.toInt() ?? 0,
        reasoningTokens: (usageMap['reasoningTokens'] as num?)?.toInt() ?? 0,
        estimatedCostUsd:
            (costMap['totalCostUsd'] as num?)?.toDouble() ?? 0.0,
        estimatedCostBrl:
            (costMap['totalCostBrl'] as num?)?.toDouble() ?? 0.0,
        idempotentReplay: idempotentReplay,
      ),
      sharedThreadPrivateFilterActive:
          (privacyMap['sharedThreadPrivateFilterActive'] as bool?) ?? false,
      quota: quotaMap != null ? OurAiQuotaSnapshot.fromJson(quotaMap) : null,
      pendingActionJson: pendingActionJson,
      toolCalls: parsedToolCalls,
    );
  }
}

/// Contrato do cliente de comunicação com o Gateway da OUR AI.
abstract class OurAiGatewayRepository {
  Future<OurAiGatewayHealth> checkHealth();

  Future<OurAiQuotaSnapshot> fetchUsage({required String coupleId});

  Future<OurAiGatewayResponse> respond({
    required OurAiGatewayRequest request,
  });
}

/// Validação local da barreira de privacidade compartilhada antes do envio ao servidor.
bool _containsPrivateMarkers(dynamic node, [int depth = 0]) {
  if (depth > 6 || node == null) return false;
  if (node is List) {
    return node.any((item) => _containsPrivateMarkers(item, depth + 1));
  }
  if (node is Map) {
    final vis = node['visibility'];
    final scope = node['scope'];
    if (vis == 'private' || scope == 'private') return true;
    for (final value in node.values) {
      if (_containsPrivateMarkers(value, depth + 1)) return true;
    }
  }
  return false;
}

/// Conector oficial ao Cloudflare Worker publicado (`our-space-ai-gateway.robinhoraymond09.workers.dev`).
///
/// Envia Firebase ID Token + Firebase App Check Token e preserva idempotência via `clientMessageId`.
class EdgeOpenAiGatewayRepository implements OurAiGatewayRepository {
  EdgeOpenAiGatewayRepository({
    this.baseUrl = kOurAiGatewayBaseUrl,
    http.Client? httpClient,
    Future<String?> Function()? idTokenProvider,
    Future<String?> Function()? appCheckTokenProvider,
    this.requestTimeout = const Duration(seconds: 35),
    this.respondTimeout = const Duration(seconds: 75),
  })  : _httpClient = httpClient ?? http.Client(),
        _idTokenProvider = idTokenProvider ?? _defaultIdTokenProvider,
        _appCheckTokenProvider =
            appCheckTokenProvider ?? _defaultAppCheckTokenProvider;

  final String baseUrl;
  final http.Client _httpClient;
  final Future<String?> Function() _idTokenProvider;
  final Future<String?> Function() _appCheckTokenProvider;
  final Duration requestTimeout;

  /// Prazo do `POST /v1/our-ai/respond`: deve ser MAIOR que o prazo total do
  /// Worker (60 s para o Gemini + autenticação/reserva), evitando que o Flutter
  /// cancele antes de receber o erro identificável do gateway.
  final Duration respondTimeout;

  static Future<String?> _defaultIdTokenProvider() async {
    if (isLinuxDesktopRuntime) {
      return LinuxFirebaseAuthClient.instance.getValidIdToken();
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return user.getIdToken();
  }

  static Future<String?> _defaultAppCheckTokenProvider() async {
    return FirebaseBootstrapService.getAppCheckTokenControlled();
  }

  Uri _buildUri(String path, [Map<String, String>? queryParams]) {
    final cleanBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
    final baseUri = Uri.parse('$cleanBase$path');
    if (queryParams == null || queryParams.isEmpty) return baseUri;
    return baseUri.replace(queryParameters: queryParams);
  }

  Future<Map<String, String>> _buildAuthHeaders() async {
    String? idToken;
    try {
      idToken = await _idTokenProvider();
    } catch (e) {
      throw OurAiGatewayException(
        statusCode: 401,
        code: 'AUTH_TOKEN_ERROR',
        message: 'Não foi possível obter seu token de sessão Firebase: $e',
      );
    }

    if (idToken == null || idToken.trim().isEmpty) {
      throw const OurAiGatewayException(
        statusCode: 401,
        code: 'UNAUTHENTICATED',
        message: 'Sessão não autenticada. Entre na sua conta para usar a OUR AI.',
      );
    }

    // Obtém o token do App Check com cache e cooldown controlado.
    // Se o dispositivo estiver em cooldown de Play Integrity (ex.: "Too many attempts"
    // em APK instalado fora da Play Store antes do cadastro do SHA-256), não aborta
    // localmente antes do POST — envia a requisição autenticada com Firebase ID Token
    // para que o Cloudflare Worker registre e valide a requisição.
    String? appCheckToken;
    try {
      appCheckToken = await _appCheckTokenProvider();
    } catch (_) {
      appCheckToken = null;
    }

    final headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Authorization': 'Bearer ${idToken.trim()}',
    };
    if (appCheckToken != null && appCheckToken.trim().isNotEmpty) {
      headers['X-Firebase-AppCheck'] = appCheckToken.trim();
    } else {
      headers['X-Firebase-AppCheck-Status'] = 'cooldown_or_unprovisioned';
    }
    return headers;
  }

  Map<String, dynamic> _decodeJsonObject(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    throw const OurAiGatewayException(
      code: 'INVALID_GATEWAY_RESPONSE',
      message: 'O gateway retornou uma resposta inválida (JSON malformado).',
    );
  }

  Never _throwFromHttpError(int statusCode, String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final code = (error['code'] as String?) ?? 'GATEWAY_HTTP_$statusCode';
          final message = (error['message'] as String?) ??
              'Falha na comunicação com o gateway (HTTP $statusCode).';
          throw OurAiGatewayException(
            statusCode: statusCode,
            code: code,
            message: message,
          );
        }
      }
    } catch (e) {
      if (e is OurAiGatewayException) rethrow;
    }
    throw OurAiGatewayException(
      statusCode: statusCode,
      code: 'GATEWAY_HTTP_$statusCode',
      message: 'O gateway da OUR AI retornou erro HTTP $statusCode.',
    );
  }

  @override
  Future<OurAiGatewayHealth> checkHealth() async {
    try {
      final res = await _httpClient
          .get(_buildUri('/health'))
          .timeout(requestTimeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        _throwFromHttpError(res.statusCode, res.body);
      }
      return OurAiGatewayHealth.fromJson(_decodeJsonObject(res.body));
    } on TimeoutException {
      throw const OurAiGatewayException(
        code: 'GATEWAY_TIMEOUT',
        message: 'Tempo esgotado ao verificar saúde do gateway.',
      );
    } on SocketException {
      throw const OurAiGatewayException(
        code: 'NETWORK_ERROR',
        message: 'Sem conexão com a internet para acessar o gateway OUR AI.',
      );
    } on http.ClientException catch (e) {
      throw OurAiGatewayException(
        code: 'NETWORK_ERROR',
        message: 'Falha de conexão com o gateway OUR AI: ${e.message}',
      );
    }
  }

  @override
  Future<OurAiQuotaSnapshot> fetchUsage({required String coupleId}) async {
    final headers = await _buildAuthHeaders();
    try {
      final res = await _httpClient
          .get(
            _buildUri('/v1/our-ai/usage', {'coupleId': coupleId}),
            headers: headers,
          )
          .timeout(requestTimeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        _throwFromHttpError(res.statusCode, res.body);
      }
      final json = _decodeJsonObject(res.body);
      final usageMap = json['usage'];
      if (usageMap is! Map<String, dynamic>) {
        throw const OurAiGatewayException(
          code: 'INVALID_GATEWAY_RESPONSE',
          message: 'Resposta de cota sem objeto "usage".',
        );
      }
      return OurAiQuotaSnapshot.fromJson(usageMap);
    } on TimeoutException {
      throw const OurAiGatewayException(
        code: 'GATEWAY_TIMEOUT',
        message: 'Tempo esgotado ao consultar cota da OUR AI.',
      );
    } on SocketException {
      throw const OurAiGatewayException(
        code: 'NETWORK_ERROR',
        message: 'Sem internet para consultar cota da OUR AI.',
      );
    } on http.ClientException catch (e) {
      throw OurAiGatewayException(
        code: 'NETWORK_ERROR',
        message: 'Erro de rede ao consultar cota da OUR AI: ${e.message}',
      );
    }
  }

  @override
  Future<OurAiGatewayResponse> respond({
    required OurAiGatewayRequest request,
  }) async {
    // Bloqueio defensivo local no chat compartilhado antes mesmo de sair do app
    if (request.threadKind == OurAiThreadKind.shared) {
      if (request.context.includedVisibilityScopes.contains('private') ||
          request.context.memories.any((m) => m.visibility == 'private') ||
          _containsPrivateMarkers(request.context.moduleSnapshot)) {
        throw const OurAiGatewayException(
          statusCode: 403,
          code: 'PRIVACY_BOUNDARY_VIOLATION',
          message:
              'Bloqueado localmente: dados privados nunca podem entrar no Chat Compartilhado.',
        );
      }
    }

    final headers = await _buildAuthHeaders();
    try {
      final res = await _httpClient
          .post(
            _buildUri('/v1/our-ai/respond'),
            headers: headers,
            body: jsonEncode(request.toJson()),
          )
          .timeout(respondTimeout);

      if (res.statusCode < 200 || res.statusCode >= 300) {
        _throwFromHttpError(res.statusCode, res.body);
      }

      final json = _decodeJsonObject(res.body);
      final parsedToolCalls = json['toolCalls'] as List?;
      final outputText = json['outputText'];
      if (json['ok'] != true ||
          outputText is! String ||
          (outputText.trim().isEmpty &&
              (parsedToolCalls == null || parsedToolCalls.isEmpty))) {
        throw const OurAiGatewayException(
          code: 'INVALID_GATEWAY_RESPONSE',
          message: 'Resposta do gateway incompleta ou fora do formato esperado.',
        );
      }
      return OurAiGatewayResponse.fromJson(json);
    } on OurAiGatewayException {
      rethrow;
    } on TimeoutException {
      throw const OurAiGatewayException(
        code: 'GATEWAY_TIMEOUT',
        message:
            'O gateway da OUR AI demorou para responder. Sua mensagem foi salva e você pode tentar novamente sem duplicar.',
      );
    } on SocketException {
      throw const OurAiGatewayException(
        code: 'NETWORK_ERROR',
        message:
            'Sem conexão com a internet no momento. Sua mensagem está salva; toque em tentar novamente quando reconectar.',
      );
    } on http.ClientException catch (e) {
      throw OurAiGatewayException(
        code: 'NETWORK_ERROR',
        message:
            'Não foi possível conectar ao gateway OUR AI (${e.message}). Você pode tentar novamente mantendo a idempotência.',
      );
    }
  }
}

/// Implementação simulada local da OUR AI para testes offline/automatizados e modo demo.
///
/// Respeita as mesmas travas de privacidade do gateway real, preserva idempotência por
/// `clientMessageId`, nunca realiza chamadas pagas e deixa explícito que está em modo simulado
/// sem simular execução real de ações no banco ou uso de GPT real.
class SimulatedOurAiGatewayRepository implements OurAiGatewayRepository {
  SimulatedOurAiGatewayRepository({
    this.simulatedDelay = Duration.zero,
    this.toolDispatcherService,
    this.workspaceBridgeProvider,
  });

  final Duration simulatedDelay;
  final OurAiToolDispatcherService? toolDispatcherService;
  final OurAiWorkspaceBridge? Function()? workspaceBridgeProvider;
  final Map<String, OurAiGatewayResponse> _idempotencyCache = {};
  int _coupleDailyCount = 0;
  final Map<String, int> _uidDailyCount = {};
  int _monthlyInputTokens = 0;
  int _monthlyOutputTokens = 0;

  @override
  Future<OurAiGatewayHealth> checkHealth() async {
    return const OurAiGatewayHealth(
      ok: true,
      service: 'our-space-ai-gateway-local-sim',
      mode: 'simulated',
      model: 'gpt-6-luna',
      liveOpenAiEnabled: false,
      firebaseProjectId: 'our-space-20d65',
    );
  }

  @override
  Future<OurAiQuotaSnapshot> fetchUsage({required String coupleId}) async {
    final now = DateTime.now();
    final dayKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final monthKey = OurAiUsageModel.formatMonthKey(now);
    return OurAiQuotaSnapshot(
      dayKey: dayKey,
      monthKey: monthKey,
      uidDailyRequestsUsed: _uidDailyCount.values.fold<int>(0, (a, b) => a + b),
      uidDailyRequestsLimit: 15,
      coupleDailyRequestsUsed: _coupleDailyCount,
      coupleDailyRequestsLimit: 25,
      coupleMonthlyRequests: _coupleDailyCount,
      coupleMonthlyInputTokens: _monthlyInputTokens,
      coupleMonthlyCachedInputTokens: 0,
      coupleMonthlyOutputTokens: _monthlyOutputTokens,
      coupleMonthlyReasoningTokens: 0,
      coupleMonthlyCostUsd: 0.0,
      coupleMonthlyCostBrl: 0.0,
      monthlyBudgetBrl: 40.0,
    );
  }

  @override
  Future<OurAiGatewayResponse> respond({
    required OurAiGatewayRequest request,
  }) async {
    if (simulatedDelay > Duration.zero) {
      await Future<void>.delayed(simulatedDelay);
    }

    if (request.userMessage.trim().isEmpty &&
        request.activeAttachment == null) {
      throw const OurAiGatewayException(
        statusCode: 400,
        code: 'INVALID_USER_MESSAGE',
        message: 'Digite uma mensagem antes de enviar para a OUR AI.',
      );
    }

    if (request.threadKind == OurAiThreadKind.shared) {
      if (request.context.includedVisibilityScopes.contains('private') ||
          request.context.memories.any((m) => m.visibility == 'private') ||
          _containsPrivateMarkers(request.context.moduleSnapshot)) {
        throw const OurAiGatewayException(
          statusCode: 403,
          code: 'PRIVACY_BOUNDARY_VIOLATION',
          message:
              'Memórias ou dados privados não podem ser enviados no Chat Compartilhado.',
        );
      }
    }

    final actorKey = '${request.coupleId}:${request.actorUid ?? 'anon'}';
    final idempKey = '$actorKey:${request.clientMessageId}';
    final cached = _idempotencyCache[idempKey];
    if (cached != null) {
      return OurAiGatewayResponse(
        ok: cached.ok,
        idempotentReplay: true,
        provider: cached.provider,
        model: cached.model,
        threadKind: cached.threadKind,
        outputText: cached.outputText,
        tokenUsage: OurAiTokenUsage(
          provider: cached.tokenUsage.provider,
          model: cached.tokenUsage.model,
          inputTokens: cached.tokenUsage.inputTokens,
          cachedInputTokens: cached.tokenUsage.cachedInputTokens,
          outputTokens: cached.tokenUsage.outputTokens,
          reasoningTokens: cached.tokenUsage.reasoningTokens,
          estimatedCostUsd: 0,
          estimatedCostBrl: 0,
          idempotentReplay: true,
        ),
        sharedThreadPrivateFilterActive: cached.sharedThreadPrivateFilterActive,
        quota: cached.quota,
        pendingActionJson: cached.pendingActionJson,
        handledByLocalDispatcher: cached.handledByLocalDispatcher,
      );
    }

    String text;
    String? pendingActionJson;
    var handledByLocalDispatcher = false;

    final bridge = workspaceBridgeProvider?.call();
    if (bridge != null) {
      final dispatcher = toolDispatcherService ?? OurAiToolDispatcherService();
      final dispatched = await dispatcher.processUserRequest(
        rawMessage: request.userMessage,
        bridge: bridge,
        threadKind: request.threadKind,
        activeAttachment: request.activeAttachment,
        recentAttachments: request.recentAttachments,
        isSimulatedMode: true,
      );
      if (dispatched.handled) {
        handledByLocalDispatcher = true;
        text = dispatched.replyText;
        pendingActionJson = dispatched.pendingActionJson;
      } else {
        text = _composeCoherentSimulatedReply(request);
      }
    } else {
      text = _composeCoherentSimulatedReply(request);
    }

    final estIn = (request.userMessage.length / 3.5).ceil() + 220;
    final estOut = (text.length / 3.5).ceil() + 30;
    _coupleDailyCount += 1;
    _uidDailyCount[actorKey] = (_uidDailyCount[actorKey] ?? 0) + 1;
    _monthlyInputTokens += estIn;
    _monthlyOutputTokens += estOut;

    final quota = await fetchUsage(coupleId: request.coupleId);
    final response = OurAiGatewayResponse(
      ok: true,
      idempotentReplay: false,
      provider: 'simulated',
      model: 'gpt-6-luna',
      threadKind: request.threadKind,
      outputText: text,
      tokenUsage: OurAiTokenUsage(
        provider: 'simulated',
        model: 'gpt-6-luna',
        inputTokens: estIn,
        cachedInputTokens: 120,
        outputTokens: estOut,
        reasoningTokens: 0,
        estimatedCostUsd: 0.0,
        estimatedCostBrl: 0.0,
      ),
      sharedThreadPrivateFilterActive:
          request.threadKind == OurAiThreadKind.shared,
      quota: quota,
      pendingActionJson: pendingActionJson,
      handledByLocalDispatcher: handledByLocalDispatcher,
    );

    _idempotencyCache[idempKey] = response;
    return response;
  }

  String _composeCoherentSimulatedReply(OurAiGatewayRequest request) {
    final lower = request.userMessage.toLowerCase();
    final ctx = request.context;
    final snapshot = ctx.moduleSnapshot;
    final finance = (snapshot['finance'] as Map<String, dynamic>?) ?? const {};
    final goals = (snapshot['goals'] as Map<String, dynamic>?) ?? const {};
    final planning =
        (snapshot['planning'] as Map<String, dynamic>?) ?? const {};

    final modeLabel = request.threadKind == OurAiThreadKind.shared
        ? 'Modo Simulado • Chat Compartilhado (${ctx.coupleName})'
        : 'Modo Simulado • Chat Individual (${ctx.partnerName})';

    final memCount = ctx.memories.length;
    final memHint = memCount > 0
        ? 'Considerei $memCount memória(s) autorizada(s) neste escopo.'
        : 'Nenhuma memória salva neste escopo ainda.';

    if (request.activeAttachment != null ||
        request.recentAttachments.isNotEmpty) {
      final att =
          request.activeAttachment ?? request.recentAttachments.first;
      final extracted = att.extractedText.trim();
      final textPreview = extracted.isEmpty
          ? 'Nenhum texto legível foi extraído localmente (${att.extractionEngine}). No modo simulado atual não há modelo visual externo ativo.'
          : 'Conteúdo extraído localmente (${att.extractionEngine}):\n${extracted.length <= 600 ? extracted : '${extracted.substring(0, 600)}...'}';
      return '[$modeLabel]\n'
          'Anexo analisado localmente: "${att.fileName}" (${att.kind.label}, ${att.formattedByteSize}).\n'
          '$textPreview';
    }

    if (lower.contains('finan') ||
        lower.contains('saldo') ||
        lower.contains('gast') ||
        lower.contains('despesa') ||
        lower.contains('orçamento')) {
      final sharedBal = finance['sharedBalance'] ?? 0;
      final monthlyExpenses = finance['monthlyExpenseTotal'] ?? 0;
      return '[$modeLabel]\n'
          'Com base apenas nos dados financeiros visíveis neste chat, o saldo compartilhado atual está em '
          'R\$ ${(sharedBal as num).toStringAsFixed(2)} e as despesas visíveis do mês somam '
          'R\$ ${(monthlyExpenses as num).toStringAsFixed(2)}. $memHint\n'
          '(Resposta simulada de validação — nenhuma alteração financeira foi gravada.)';
    }

    if (lower.contains('meta') || lower.contains('objetivo')) {
      final activeGoals = goals['activeCount'] ?? 0;
      final topGoal = goals['topGoalSummary'] ?? 'nenhuma meta ativa no momento';
      return '[$modeLabel]\n'
          'Vocês têm $activeGoals meta(s) ativa(s) visível(is) aqui (destaque: $topGoal). $memHint\n'
          '(Resposta simulada — sem chamadas reais à OpenAI.)';
    }

    if (lower.contains('folga') ||
        lower.contains('encontro') ||
        lower.contains('escala') ||
        lower.contains('rotina') ||
        lower.contains('agenda')) {
      final nextDayOff = planning['nextCommonDayOffLabel'] ??
          'sem folga conjunta mapeada no período';
      final nextEncounter =
          planning['nextEncounterLabel'] ?? 'nenhum encontro futuro cadastrado';
      return '[$modeLabel]\n'
          'No Planejamento visível: próxima folga em comum = $nextDayOff; '
          'próximo encontro = $nextEncounter. $memHint\n'
          '(Resposta simulada — nenhuma escala ou evento foi alterado automaticamente.)';
    }

    return '[$modeLabel]\n'
        'Recebi sua mensagem no OUR SPACE e li o contexto autorizado '
        '(${goals['activeCount'] ?? 0} meta(s), ${planning['pendingTasksCount'] ?? 0} tarefa(s) pendente(s), '
        '$memCount memória(s)). No modo simulado atual respondo usando apenas o contexto local autorizado.';
  }
}
