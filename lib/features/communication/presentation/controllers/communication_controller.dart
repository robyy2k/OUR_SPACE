import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../planning/data/services/planning_notification_service.dart';
import '../../data/models/couple_chat_message_model.dart';
import '../../data/models/in_app_notification_model.dart';
import '../../data/models/partner_presence_model.dart';
import '../../data/repositories/communication_repository.dart';

/// Lembrete local agendado no dispositivo (sem duplicação e com atualização de data/hora).
class ScheduledDeviceReminder {
  const ScheduledDeviceReminder({
    required this.recordId,
    required this.title,
    required this.body,
    required this.scheduledFor,
  });

  final String recordId;
  final String title;
  final String body;
  final DateTime scheduledFor;

  String get dedupSignature =>
      '${recordId}_${scheduledFor.millisecondsSinceEpoch}';
}

/// Controlador da Etapa 6 — Chat do Casal, Interações, Presença Responsável,
/// Centro de Notificações Internas e Lembretes Locais no Dispositivo.
class CommunicationController extends ChangeNotifier {
  CommunicationController({
    CommunicationRepository? repository,
    PlanningNotificationService? localNotificationService,
    this.pageSize = 30,
  })  : _repo = repository ?? CommunicationRepository(),
        _localNotificationService =
            localNotificationService ?? PlanningNotificationService();

  final CommunicationRepository _repo;
  final PlanningNotificationService _localNotificationService;
  final int pageSize;

  String? _activeCoupleId;
  String? _activeUserUid;
  String? _partnerUid;

  // Chat do casal (mensagens em memória/sincronizadas + paginação)
  List<CoupleChatMessageModel> _allMessages = <CoupleChatMessageModel>[];
  int _visibleCount = 30;
  bool _hasMoreRemoteHistory = false;
  bool _isLoadingMore = false;
  bool _isReconnecting = false;
  String? _lastError;

  // Presença controlada por UID + throttle para evitar gravações excessivas
  final Map<String, PartnerPresenceModel> _presenceByUid = {};
  final Map<String, DateTime> _lastPresenceWriteAtByUid = {};

  // Notificações internas + dedupKey para evitar notificações duplicadas
  /// Deduplicação em memória para não disparar duas vezes o alerta nativo Android.
  final Set<String> _dispatchedNativeNotifKeys = <String>{};

  /// Hook opcional para inspeção em testes automatizados quando um alerta nativo é disparado.
  void Function(InAppNotificationModel notification)? onNativeNotificationDispatched;

  bool _isChatScreenOpen = false;
  DateTime? _sessionStartedAt;
  final Set<String> _seenMessageIdsInSession = <String>{};

  void setChatScreenOpen(bool open) {
    _isChatScreenOpen = open;
  }

  List<InAppNotificationModel> _notifications = <InAppNotificationModel>[];
  final Set<String> _emittedDedupKeys = <String>{};

  // Preferências privadas por UID
  final Map<String, CommunicationPreferencesModel> _prefsByUid = {};

  // Lembretes locais do dispositivo indexados por recordId (evita alarmes repetidos)
  final Map<String, ScheduledDeviceReminder> _scheduledRemindersByRecordId = {};

  StreamSubscription<List<CoupleChatMessageModel>>? _messagesSub;
  StreamSubscription<Map<String, PartnerPresenceModel>>? _presenceSub;
  StreamSubscription<List<InAppNotificationModel>>? _notificationsSub;
  StreamSubscription<CommunicationPreferencesModel>? _prefsSub;

  // ===========================================================================
  // SESSÃO FIRESTORE
  // ===========================================================================

  void bindAuthenticatedSession({
    required String? userUid,
    required String? coupleId,
    required String? partnerUid,
  }) {
    final changed = _activeUserUid != userUid ||
        _activeCoupleId != coupleId ||
        _partnerUid != partnerUid;
    if (!changed) return;

    _cancelStreams();
    _activeUserUid = userUid;
    _activeCoupleId = coupleId;
    _partnerUid = partnerUid;
    _lastError = null;
    _isReconnecting = false;

    if (userUid == null || userUid.isEmpty) {
      notifyListeners();
      return;
    }

    _activeUserUid = userUid;
    _partnerUid = partnerUid;
    _sessionStartedAt = DateTime.now();
    _seenMessageIdsInSession.clear();

    _prefsSub = _repo.watchPreferences(userUid).listen(
      (prefs) {
        _prefsByUid[userUid] = prefs;
        notifyListeners();
      },
      onError: (_) {},
    );

    if (coupleId != null && coupleId.isNotEmpty) {
      _messagesSub = _repo
          .watchLatestMessages(coupleId: coupleId, limit: pageSize)
          .listen(
        (remoteMsgs) {
          _isReconnecting = false;
          _lastError = null;
          _mergeRemoteMessages(remoteMsgs);
          _notifyIncomingRemoteMessages(remoteMsgs, userUid);
          _hasMoreRemoteHistory = remoteMsgs.length >= pageSize;
          notifyListeners();
        },
        onError: (Object e) {
          _isReconnecting = true;
          _lastError = 'Conexão instável no chat. Tentando reconectar...';
          notifyListeners();
        },
      );

      _presenceSub = _repo.watchCouplePresence(coupleId: coupleId).listen(
        (map) {
          _presenceByUid
            ..clear()
            ..addAll(map);
          notifyListeners();
        },
        onError: (_) {},
      );

      _notificationsSub = _repo
          .watchNotifications(coupleId: coupleId, recipientUid: userUid)
          .listen(
        (items) {
          _notifications = items;
          for (final n in items) {
            _emittedDedupKeys.add(n.dedupKey);
            if (!n.isRead && n.actorUid != userUid) {
              unawaited(dispatchNativeAlertIfNeeded(n));
            }
          }
          notifyListeners();
        },
        onError: (_) {},
      );

      unawaited(recordHeartbeat(uid: userUid, isOnline: true, force: true));
    }

    notifyListeners();
  }

  void _mergeRemoteMessages(List<CoupleChatMessageModel> remote) {
    final byId = <String, CoupleChatMessageModel>{
      for (final m in _allMessages) m.id: m,
    };
    for (final m in remote) {
      byId[m.id] = m;
    }
    final merged = byId.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    _allMessages = merged;
  }

  void _notifyIncomingRemoteMessages(
    List<CoupleChatMessageModel> remoteMsgs,
    String currentUserUid,
  ) {
    final startedAt = _sessionStartedAt;
    for (final m in remoteMsgs) {
      final isFirstSeen = _seenMessageIdsInSession.add(m.id);
      if (!isFirstSeen) continue;
      if (m.senderUid == currentUserUid || _isChatScreenOpen) continue;
      if (startedAt == null || !m.createdAt.isAfter(startedAt)) continue;

      final prefs = preferencesFor(currentUserUid);
      if (!prefs.deviceLocalRemindersEnabled) continue;

      final dedupKey = 'chat_msg_${m.id}';
      if (_dispatchedNativeNotifKeys.contains(dedupKey)) continue;
      _dispatchedNativeNotifKeys.add(dedupKey);

      unawaited(
        _localNotificationService.showLocalNotification(
          preferences: PlanningNotificationPreferences(
            notificationsEnabled: prefs.deviceLocalRemindersEnabled,
          ),
          uniqueKey: dedupKey,
          title: m.senderName.trim().isNotEmpty
              ? m.senderName.trim()
              : 'Nova mensagem',
          body: m.text.trim().isNotEmpty ? m.text.trim() : 'Enviou um anexo',
          channelId: PlanningNotificationService.chatChannelId,
          targetRoute: NotificationTargetRoute.coupleChat.firestoreValue,
          targetRecordId: m.id,
        ),
      );
    }
  }

  void _cancelStreams() {
    _messagesSub?.cancel();
    _presenceSub?.cancel();
    _notificationsSub?.cancel();
    _prefsSub?.cancel();
    _messagesSub = null;
    _presenceSub = null;
    _notificationsSub = null;
    _prefsSub = null;
  }

  // ===========================================================================
  // 1. CHAT DO CASAL & INTERAÇÕES
  // ===========================================================================

  bool get isLoadingMore => _isLoadingMore;
  bool get isReconnecting => _isReconnecting;
  String? get lastError => _lastError;

  int get totalMessagesCount => _allMessages.length;

  bool get hasMoreHistory =>
      _hasMoreRemoteHistory || _allMessages.length > _visibleCount;

  /// Retorna a janela paginada atual de mensagens (ordenadas da mais antiga à mais recente).
  List<CoupleChatMessageModel> visibleMessages({
    bool onlyFavorites = false,
    String? viewerUid,
  }) {
    Iterable<CoupleChatMessageModel> source = _allMessages;
    if (onlyFavorites && viewerUid != null) {
      source = source.where((m) => !m.isDeleted && m.isFavoritedBy(viewerUid));
    }
    final list = source.toList(growable: false);
    if (list.length <= _visibleCount) {
      return List.unmodifiable(list);
    }
    return List.unmodifiable(list.sublist(list.length - _visibleCount));
  }

  /// Paginação de mensagens antigas (em memória e via Firestore `startAfter`).
  Future<int> loadOlderMessages() async {
    if (_isLoadingMore) return 0;
    _isLoadingMore = true;
    notifyListeners();

    int loaded = 0;
    try {
      if (_allMessages.length > _visibleCount) {
        final prev = _visibleCount;
        _visibleCount = (_visibleCount + pageSize).clamp(0, _allMessages.length);
        loaded = _visibleCount - prev;
      } else if (_activeCoupleId != null &&
          _allMessages.isNotEmpty &&
          _hasMoreRemoteHistory) {
        final oldest = _allMessages.first.createdAt;
        final older = await _repo.fetchOlderMessages(
          coupleId: _activeCoupleId!,
          beforeCreatedAt: oldest,
          limit: pageSize,
        );
        if (older.isEmpty) {
          _hasMoreRemoteHistory = false;
        } else {
          _mergeRemoteMessages(older);
          _visibleCount += older.length;
          loaded = older.length;
          _hasMoreRemoteHistory = older.length >= pageSize;
        }
      }
    } catch (_) {
      _lastError = 'Não foi possível carregar mensagens anteriores.';
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
    return loaded;
  }

  /// Contador de mensagens não lidas enviadas pelo outro parceiro.
  int unreadMessagesCountFor(String viewerUid) {
    return _allMessages
        .where(
          (m) =>
              !m.isDeleted &&
              m.senderUid != viewerUid &&
              !m.isReadBy(viewerUid),
        )
        .length;
  }

  /// Envia mensagem de texto (ou conteúdo compartilhado por referência).
  Future<CoupleChatMessageModel> sendMessage({
    required String text,
    required String senderUid,
    required String senderName,
    String? recipientUid,
    CoupleChatMessageModel? replyTo,
    SharedContentReference? sharedContent,
    bool simulateFailureForTest = false,
    DateTime? now,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && sharedContent == null) {
      throw ArgumentError('Informe uma mensagem ou conteúdo para enviar.');
    }

    final ts = now ?? DateTime.now();
    final id = 'msg_${ts.microsecondsSinceEpoch}_${_allMessages.length}';
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : 'Compartilhou ${sharedContent!.type.label}: ${sharedContent.title}';

    final optimistic = CoupleChatMessageModel(
      id: id,
      senderUid: senderUid,
      senderName: senderName.trim().isEmpty ? 'Integrante' : senderName.trim(),
      text: effectiveText,
      createdAt: ts,
      replyToMessageId: replyTo?.id,
      replyToSenderName: replyTo?.senderName,
      replyToPreview: replyTo != null
          ? (replyTo.isDeleted
              ? 'Mensagem removida'
              : replyTo.text.length > 80
                  ? '${replyTo.text.substring(0, 80)}…'
                  : replyTo.text)
          : null,
      readByUids: [senderUid],
      sharedContent: sharedContent,
      deliveryStatus: ChatDeliveryStatus.sending,
    );

    _allMessages = [..._allMessages, optimistic];
    if (_visibleCount < _allMessages.length) {
      _visibleCount = _allMessages.length;
    }
    _lastError = null;
    notifyListeners();

    try {
      if (simulateFailureForTest) {
        throw StateError('Falha simulada de rede ao enviar mensagem.');
      }

      final delivered = optimistic.copyWith(deliveryStatus: ChatDeliveryStatus.sent);
      if (_activeCoupleId != null && _activeUserUid != null) {
        await _repo.saveMessage(
          coupleId: _activeCoupleId!,
          message: delivered,
        );
      }

      _replaceMessage(delivered);
      notifyListeners();

      final targetRecipient = recipientUid ?? _partnerUid;
      if (targetRecipient != null &&
          targetRecipient.isNotEmpty &&
          targetRecipient != senderUid) {
        await emitNotification(
          recipientUid: targetRecipient,
          actorUid: senderUid,
          actorName: delivered.senderName,
          type: replyTo != null
              ? InAppNotificationType.messageReply
              : InAppNotificationType.newMessage,
          title: replyTo != null
              ? '${delivered.senderName} respondeu sua mensagem'
              : 'Nova mensagem de ${delivered.senderName}',
          body: delivered.text.length > 90
              ? '${delivered.text.substring(0, 90)}…'
              : delivered.text,
          dedupKey: 'chat_msg_${delivered.id}',
          targetRoute: NotificationTargetRoute.coupleChat,
          targetRecordId: delivered.id,
        );
      }

      return delivered;
    } catch (_) {
      final failed = optimistic.copyWith(deliveryStatus: ChatDeliveryStatus.failed);
      _replaceMessage(failed);
      _lastError = 'Falha ao enviar mensagem. Toque em tentar novamente.';
      notifyListeners();
      return failed;
    }
  }

  /// Tenta reenviar uma mensagem que falhou.
  Future<CoupleChatMessageModel> retryMessage({
    required String messageId,
    String? recipientUid,
  }) async {
    final idx = _allMessages.indexWhere((m) => m.id == messageId);
    if (idx < 0) throw StateError('Mensagem não encontrada.');
    final prev = _allMessages[idx];
    final delivered = prev.copyWith(deliveryStatus: ChatDeliveryStatus.sent);

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repo.saveMessage(
        coupleId: _activeCoupleId!,
        message: delivered,
      );
    }
    _replaceMessage(delivered);
    _lastError = null;
    notifyListeners();
    return delivered;
  }

  /// Edita apenas a própria mensagem (bloqueia edição de mensagens de terceiros).
  Future<CoupleChatMessageModel> editMessage({
    required String messageId,
    required String newText,
    required String actorUid,
  }) async {
    final trimmed = newText.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('O texto da mensagem não pode ficar vazio.');
    }
    final idx = _allMessages.indexWhere((m) => m.id == messageId);
    if (idx < 0) throw StateError('Mensagem não encontrada.');
    final prev = _allMessages[idx];
    if (prev.senderUid != actorUid) {
      throw StateError('Você só pode editar suas próprias mensagens.');
    }
    if (prev.isDeleted) {
      throw StateError('Não é possível editar uma mensagem excluída.');
    }

    final updated = prev.copyWith(
      text: trimmed,
      editedAt: DateTime.now(),
    );
    _replaceMessage(updated);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repo.saveMessage(
        coupleId: _activeCoupleId!,
        message: updated,
      );
    }
    return updated;
  }

  /// Exclui apenas a própria mensagem (soft-delete para manter integridade de respostas).
  Future<CoupleChatMessageModel> deleteMessage({
    required String messageId,
    required String actorUid,
  }) async {
    final idx = _allMessages.indexWhere((m) => m.id == messageId);
    if (idx < 0) throw StateError('Mensagem não encontrada.');
    final prev = _allMessages[idx];
    if (prev.senderUid != actorUid) {
      throw StateError('Você só pode excluir suas próprias mensagens.');
    }

    final deleted = prev.copyWith(
      text: 'Mensagem excluída',
      isDeleted: true,
      editedAt: DateTime.now(),
    );
    _replaceMessage(deleted);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repo.saveMessage(
        coupleId: _activeCoupleId!,
        message: deleted,
      );
    }
    return deleted;
  }

  /// Adiciona ou remove reação rápida com emoji.
  Future<CoupleChatMessageModel> toggleReaction({
    required String messageId,
    required String emoji,
    required String actorUid,
    required String actorName,
  }) async {
    final idx = _allMessages.indexWhere((m) => m.id == messageId);
    if (idx < 0) throw StateError('Mensagem não encontrada.');
    final prev = _allMessages[idx];
    if (prev.isDeleted) return prev;

    final nextReactions = Map<String, String>.from(prev.reactions);
    final added = nextReactions[actorUid] != emoji;
    if (!added) {
      nextReactions.remove(actorUid);
    } else {
      nextReactions[actorUid] = emoji;
    }

    final updated = prev.copyWith(reactions: nextReactions);
    _replaceMessage(updated);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repo.updateMessageInteraction(
        coupleId: _activeCoupleId!,
        messageId: messageId,
        reactions: nextReactions,
      );
    }

    if (added && prev.senderUid != actorUid) {
      await emitNotification(
        recipientUid: prev.senderUid,
        actorUid: actorUid,
        actorName: actorName,
        type: InAppNotificationType.messageReaction,
        title: '$actorName reagiu $emoji à sua mensagem',
        body: prev.text.length > 70 ? '${prev.text.substring(0, 70)}…' : prev.text,
        dedupKey: 'react_${messageId}_${actorUid}_$emoji',
        targetRoute: NotificationTargetRoute.coupleChat,
        targetRecordId: messageId,
      );
    }

    return updated;
  }

  /// Favorita ou desfavorita uma mensagem para o usuário atual.
  Future<CoupleChatMessageModel> toggleFavoriteMessage({
    required String messageId,
    required String actorUid,
  }) async {
    final idx = _allMessages.indexWhere((m) => m.id == messageId);
    if (idx < 0) throw StateError('Mensagem não encontrada.');
    final prev = _allMessages[idx];

    final nextFavs = List<String>.from(prev.favoritedByUids);
    if (nextFavs.contains(actorUid)) {
      nextFavs.remove(actorUid);
    } else {
      nextFavs.add(actorUid);
    }

    final updated = prev.copyWith(favoritedByUids: nextFavs);
    _replaceMessage(updated);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      await _repo.updateMessageInteraction(
        coupleId: _activeCoupleId!,
        messageId: messageId,
        favoritedByUids: nextFavs,
      );
    }
    return updated;
  }

  /// Marca como lidas todas as mensagens recebidas pelo usuário (confirmação de leitura).
  Future<int> markAllMessagesAsRead(String viewerUid) async {
    int updatedCount = 0;
    final nextList = <CoupleChatMessageModel>[];

    for (final m in _allMessages) {
      if (m.senderUid != viewerUid && !m.isReadBy(viewerUid)) {
        final nextReads = <String>{...m.readByUids, viewerUid}.toList();
        final updated = m.copyWith(readByUids: nextReads);
        nextList.add(updated);
        updatedCount++;
        if (_activeCoupleId != null && _activeUserUid != null) {
          unawaited(
            _repo.updateMessageInteraction(
              coupleId: _activeCoupleId!,
              messageId: m.id,
              readByUids: nextReads,
            ),
          );
        }
      } else {
        nextList.add(m);
      }
    }

    if (updatedCount > 0) {
      _allMessages = nextList;
      notifyListeners();
    }
    return updatedCount;
  }

  void _replaceMessage(CoupleChatMessageModel updated) {
    final idx = _allMessages.indexWhere((m) => m.id == updated.id);
    if (idx >= 0) {
      _allMessages = List<CoupleChatMessageModel>.from(_allMessages)
        ..[idx] = updated;
    }
  }

  // ===========================================================================
  // 2. PRESENÇA E ÚLTIMA ATIVIDADE (COM THROTTLE E CONTROLE DE PRIVACIDADE)
  // ===========================================================================

  PartnerPresenceModel? presenceFor(String uid) => _presenceByUid[uid];

  PresenceStatus presenceStatusFor(String uid, {DateTime? now}) {
    final model = _presenceByUid[uid];
    if (model == null) return PresenceStatus.offline;
    return model.effectiveStatus(now: now);
  }

  String presenceLabelFor(String uid, {DateTime? now}) {
    final model = _presenceByUid[uid];
    if (model == null) return 'Sem atividade recente registrada';
    return model.formattedLabel(now: now);
  }

  /// Atualiza a presença do usuário com throttle mínimo de 30s para evitar
  /// gravações excessivas no Firestore Spark.
  Future<bool> recordHeartbeat({
    required String uid,
    required bool isOnline,
    DateTime? now,
    bool force = false,
  }) async {
    final refNow = now ?? DateTime.now();
    final lastWrite = _lastPresenceWriteAtByUid[uid];
    final prev = _presenceByUid[uid];

    if (!force &&
        lastWrite != null &&
        prev != null &&
        prev.isOnlineFlag == isOnline &&
        refNow.difference(lastWrite) < PartnerPresenceModel.minWriteInterval) {
      return false;
    }

    final prefs = preferencesFor(uid);
    final updated = PartnerPresenceModel(
      uid: uid,
      isOnlineFlag: isOnline,
      lastActiveAt: refNow,
      showLastActivity: prefs.showLastActivity,
      updatedAt: refNow,
    );

    _presenceByUid[uid] = updated;
    _lastPresenceWriteAtByUid[uid] = refNow;
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repo.upsertPresence(
          coupleId: _activeCoupleId!,
          presence: updated,
        );
      } catch (_) {}
    }
    return true;
  }

  // ===========================================================================
  // 3. CENTRO DE NOTIFICAÇÕES INTERNAS & PREFERÊNCIAS
  // ===========================================================================

  CommunicationPreferencesModel preferencesFor(String uid) =>
      _prefsByUid[uid] ?? const CommunicationPreferencesModel();

  Future<void> updatePreferences({
    required String uid,
    required CommunicationPreferencesModel preferences,
  }) async {
    _prefsByUid[uid] = preferences;
    final currentPresence = _presenceByUid[uid];
    if (currentPresence != null &&
        currentPresence.showLastActivity != preferences.showLastActivity) {
      _presenceByUid[uid] = currentPresence.copyWith(
        showLastActivity: preferences.showLastActivity,
        updatedAt: DateTime.now(),
      );
      if (_activeCoupleId != null && _activeUserUid != null) {
        unawaited(
          _repo.upsertPresence(
            coupleId: _activeCoupleId!,
            presence: _presenceByUid[uid]!,
          ),
        );
      }
    }
    notifyListeners();

    if (_activeUserUid != null) {
      try {
        await _repo.savePreferences(uid: uid, preferences: preferences);
      } catch (_) {}
    }
  }

  List<InAppNotificationModel> notificationsFor(String recipientUid) {
    final list = _notifications
        .where((n) => n.recipientUid == recipientUid)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(list);
  }

  int unreadNotificationsCountFor(String recipientUid) {
    return _notifications
        .where((n) => n.recipientUid == recipientUid && !n.isRead)
        .length;
  }

  /// Emite notificação interna deduplicada, respeitando as preferências da categoria.
  /// Nunca aceita dados privados de terceiros.
  Future<InAppNotificationModel?> emitNotification({
    required String recipientUid,
    required String actorUid,
    required String actorName,
    required InAppNotificationType type,
    required String title,
    required String body,
    required String dedupKey,
    required NotificationTargetRoute targetRoute,
    String? targetRecordId,
    DateTime? now,
  }) async {
    if (recipientUid.isEmpty || recipientUid == actorUid) return null;
    if (_emittedDedupKeys.contains(dedupKey)) return null;

    final recipientPrefs = preferencesFor(recipientUid);
    if (!recipientPrefs.isCategoryEnabled(type)) return null;

    final ts = now ?? DateTime.now();
    final notification = InAppNotificationModel(
      id: 'notif_${ts.microsecondsSinceEpoch}_${_notifications.length}',
      recipientUid: recipientUid,
      actorUid: actorUid,
      actorName: actorName.trim().isEmpty ? 'Parceiro' : actorName.trim(),
      type: type,
      title: title.trim(),
      body: body.trim(),
      dedupKey: dedupKey,
      targetRoute: targetRoute,
      targetRecordId: targetRecordId,
      isRead: false,
      createdAt: ts,
    );

    _emittedDedupKeys.add(dedupKey);
    _notifications = [notification, ..._notifications];
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repo.saveNotification(
          coupleId: _activeCoupleId!,
          notification: notification,
        );
      } catch (_) {}
    } else if (_activeUserUid == recipientUid) {
      // Modo local/preview sem Firestore: ainda exercita disparo + deduplicação nativa.
      await dispatchNativeAlertIfNeeded(notification);
    }
    return notification;
  }

  /// Dispara notificação nativa estilo WhatsApp no Android para eventos recebidos
  /// do parceiro (Chat, Metas, Pergunta Diária, etc.), com deduplicação estrita.
  Future<bool> dispatchNativeAlertIfNeeded(
    InAppNotificationModel notification,
  ) async {
    if (notification.isRead) return false;
    if (_isChatScreenOpen &&
        notification.type == InAppNotificationType.newMessage) {
      return false;
    }
    final key = notification.dedupKey.isNotEmpty
        ? notification.dedupKey
        : notification.id;
    if (_dispatchedNativeNotifKeys.contains(key)) return false;

    final prefs = preferencesFor(notification.recipientUid);
    if (!prefs.deviceLocalRemindersEnabled ||
        !prefs.isCategoryEnabled(notification.type)) {
      return false;
    }

    _dispatchedNativeNotifKeys.add(key);

    final String channelId;
    switch (notification.type) {
      case InAppNotificationType.newMessage:
      case InAppNotificationType.messageReply:
      case InAppNotificationType.messageReaction:
        channelId = PlanningNotificationService.chatChannelId;
        break;
      case InAppNotificationType.newGoal:
        channelId = PlanningNotificationService.goalsChannelId;
        break;
      case InAppNotificationType.dailyQuestionAnswered:
        channelId = PlanningNotificationService.dailyQuestionChannelId;
        break;
      case InAppNotificationType.sharedActivity:
      case InAppNotificationType.newMemory:
      case InAppNotificationType.newSpecialDate:
      case InAppNotificationType.coupleUpdate:
        channelId = PlanningNotificationService.planningChannelId;
        break;
    }

    final dispatched = await _localNotificationService.showLocalNotification(
      preferences: PlanningNotificationPreferences(
        notificationsEnabled: prefs.deviceLocalRemindersEnabled,
      ),
      uniqueKey: key,
      title: notification.title,
      body: notification.body,
      channelId: channelId,
      targetRoute: notification.targetRoute.firestoreValue,
      targetRecordId: notification.targetRecordId,
    );
    if (dispatched) {
      onNativeNotificationDispatched?.call(notification);
    }
    return dispatched;
  }

  Future<void> markNotificationRead(String notificationId) async {
    final idx = _notifications.indexWhere((n) => n.id == notificationId);
    if (idx < 0 || _notifications[idx].isRead) return;

    _notifications = List<InAppNotificationModel>.from(_notifications)
      ..[idx] = _notifications[idx].copyWith(isRead: true);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repo.markNotificationRead(
          coupleId: _activeCoupleId!,
          notificationId: notificationId,
        );
      } catch (_) {}
    }
  }

  Future<void> markAllNotificationsRead(String recipientUid) async {
    bool changed = false;
    final next = <InAppNotificationModel>[];
    for (final n in _notifications) {
      if (n.recipientUid == recipientUid && !n.isRead) {
        next.add(n.copyWith(isRead: true));
        changed = true;
        if (_activeCoupleId != null && _activeUserUid != null) {
          unawaited(
            _repo.markNotificationRead(
              coupleId: _activeCoupleId!,
              notificationId: n.id,
            ),
          );
        }
      } else {
        next.add(n);
      }
    }
    if (changed) {
      _notifications = next;
      notifyListeners();
    }
  }

  Future<void> deleteNotification(String notificationId) async {
    final idx = _notifications.indexWhere((n) => n.id == notificationId);
    if (idx < 0) return;

    _notifications = List<InAppNotificationModel>.from(_notifications)
      ..removeAt(idx);
    notifyListeners();

    if (_activeCoupleId != null && _activeUserUid != null) {
      try {
        await _repo.deleteNotification(
          coupleId: _activeCoupleId!,
          notificationId: notificationId,
        );
      } catch (_) {}
    }
  }

  // ===========================================================================
  // 4. LEMBRETES LOCAIS DO DISPOSITIVO (ANDROID — SEM CLOUD FUNCTIONS)
  // ===========================================================================

  Map<String, ScheduledDeviceReminder> get scheduledDeviceReminders =>
      Map.unmodifiable(_scheduledRemindersByRecordId);

  /// Agenda ou reagenda um lembrete local no dispositivo para um evento/atividade.
  /// - Evita alarmes duplicados para o mesmo `(recordId, scheduledFor)`.
  /// - Atualiza corretamente quando data ou horário são alterados.
  /// - Respeita `deviceLocalRemindersEnabled == false`.
  Future<bool> scheduleOrUpdateLocalReminder({
    required String userUid,
    required String recordId,
    required String title,
    required String body,
    required DateTime scheduledFor,
    DateTime? now,
  }) async {
    final prefs = preferencesFor(userUid);
    if (!prefs.deviceLocalRemindersEnabled) {
      _scheduledRemindersByRecordId.remove(recordId);
      notifyListeners();
      return false;
    }

    final refNow = now ?? DateTime.now();
    if (scheduledFor.isBefore(refNow.subtract(const Duration(minutes: 1)))) {
      return false;
    }

    final candidate = ScheduledDeviceReminder(
      recordId: recordId,
      title: title.trim(),
      body: body.trim(),
      scheduledFor: scheduledFor,
    );

    final existing = _scheduledRemindersByRecordId[recordId];
    if (existing != null &&
        existing.dedupSignature == candidate.dedupSignature) {
      return false; // Já agendado para esta exata data/hora
    }

    _scheduledRemindersByRecordId[recordId] = candidate;
    notifyListeners();

    await _localNotificationService.showLocalNotification(
      preferences: PlanningNotificationPreferences(
        notificationsEnabled: prefs.deviceLocalRemindersEnabled,
      ),
      uniqueKey: 'local_rem_${candidate.dedupSignature}',
      title: candidate.title,
      body: candidate.body,
    );
    return true;
  }

  void cancelLocalReminder(String recordId) {
    if (_scheduledRemindersByRecordId.remove(recordId) != null) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _cancelStreams();
    super.dispose();
  }
}
