import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/couple_avatar_widget.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../../couple_experience/presentation/screens/experiences_and_activities_screen.dart';
import '../../../couple_experience/presentation/screens/memories_and_timeline_screen.dart';
import '../../../couple_experience/presentation/widgets/special_dates_sheet.dart';
import '../../data/models/couple_chat_message_model.dart';
import '../../data/models/partner_presence_model.dart';

/// Tela do Chat do Casal em tempo real (Etapa 6).
class CoupleChatScreen extends StatefulWidget {
  const CoupleChatScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<CoupleChatScreen> createState() => _CoupleChatScreenState();
}

class _CoupleChatScreenState extends State<CoupleChatScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  CoupleChatMessageModel? _replyingTo;
  CoupleChatMessageModel? _editingMessage;
  bool _onlyFavorites = false;
  int _lastMessageCount = 0;

  static const List<String> _quickEmojis = ['❤️', '😂', '😍', '👍', '🎉'];

  @override
  void initState() {
    super.initState();
    widget.controller.communicationController.setChatScreenOpen(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final uid = widget.controller.activeViewer.uid;
      widget.controller.communicationController.markAllMessagesAsRead(uid);
      widget.controller.communicationController.recordHeartbeat(
        uid: uid,
        isOnline: true,
      );
    });
  }

  @override
  void dispose() {
    widget.controller.communicationController.setChatScreenOpen(false);
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _handleSend() async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;

    final comm = widget.controller.communicationController;
    final viewer = widget.controller.activeViewer;
    final partner = widget.controller.companionViewer;

    if (_editingMessage != null) {
      final target = _editingMessage!;
      setState(() => _editingMessage = null);
      _inputController.clear();
      await comm.editMessage(
        messageId: target.id,
        newText: text,
        actorUid: viewer.uid,
      );
      return;
    }

    final reply = _replyingTo;
    setState(() => _replyingTo = null);
    _inputController.clear();

    await comm.sendMessage(
      text: text,
      senderUid: viewer.uid,
      senderName: viewer.displayName,
      recipientUid: partner.uid,
      replyTo: reply,
    );
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final comm = widget.controller.communicationController;
    return AnimatedBuilder(
      animation: Listenable.merge([widget.controller, comm]),
      builder: (context, _) {
        final viewer = widget.controller.activeViewer;
        final partner = widget.controller.companionViewer;
        final messages = comm.visibleMessages(
          onlyFavorites: _onlyFavorites,
          viewerUid: viewer.uid,
        );

        if (messages.length > _lastMessageCount) {
          _lastMessageCount = messages.length;
          _scrollToBottom();
          if (comm.unreadMessagesCountFor(viewer.uid) > 0) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              comm.markAllMessagesAsRead(viewer.uid);
            });
          }
        }

        final presenceStatus = comm.presenceStatusFor(partner.uid);
        final presenceLabel = comm.presenceLabelFor(partner.uid);
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final muted =
            isDark ? AppColors.darkTextSecondary : AppColors.textSecondaryOf(context);

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Row(
              children: [
                CoupleAvatarWidget(
                  cacheKey: 'chat_${partner.uid}',
                  initials: partner.initials,
                  avatarBase64: partner.avatarBase64,
                  radius: 17,
                  isBlueTheme: partner.isBlueTheme,
                  showLuminousFrame: widget
                      .controller
                      .coupleExperienceController
                      .syncLevel
                      .hasAvatarFrames,
                  accentColor: AppColors.primaryPink,
                  backgroundColor:
                      AppColors.primaryPink.withValues(alpha: 0.2),
                  fontSize: 12,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        partner.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _presenceDotColor(presenceStatus, muted),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              presenceLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: muted),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: _onlyFavorites
                    ? 'Mostrar todas as mensagens'
                    : 'Filtrar mensagens favoritas',
                icon: Icon(
                  _onlyFavorites
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: _onlyFavorites ? Colors.amber : null,
                ),
                onPressed: () =>
                    setState(() => _onlyFavorites = !_onlyFavorites),
              ),
            ],
          ),
          body: Column(
            children: [
              if (comm.isReconnecting || comm.lastError != null)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  color: Colors.amber.withValues(alpha: 0.16),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.wifi_off_rounded,
                        size: 16,
                        color: Colors.amber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          comm.lastError ??
                              'Reconectando ao chat do casal...',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: messages.isEmpty
                        ? _buildEmptyState(muted)
                        : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                        itemCount: messages.length + (comm.hasMoreHistory ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (comm.hasMoreHistory && index == 0) {
                            return Center(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: TextButton.icon(
                                  onPressed: comm.isLoadingMore
                                      ? null
                                      : () => comm.loadOlderMessages(),
                                  icon: comm.isLoadingMore
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.history_rounded,
                                          size: 16),
                                  label: Text(
                                    comm.isLoadingMore
                                        ? 'Carregando...'
                                        : 'Carregar mensagens anteriores',
                                  ),
                                ),
                              ),
                            );
                          }

                          final msgIndex =
                              comm.hasMoreHistory ? index - 1 : index;
                          final msg = messages[msgIndex];
                          final prev =
                              msgIndex > 0 ? messages[msgIndex - 1] : null;
                          final showDateHeader = prev == null ||
                              !_isSameDay(prev.createdAt, msg.createdAt);

                          return Column(
                            children: [
                              if (showDateHeader)
                                _buildDateSeparator(msg.createdAt, muted),
                               _buildMessageBubble(
                                context: context,
                                message: msg,
                                isMe: msg.senderUid == viewer.uid,
                                viewerUid: viewer.uid,
                                partner: partner,
                                showLuminousFrame: widget
                                    .controller
                                    .coupleExperienceController
                                    .syncLevel
                                    .hasAvatarFrames,
                                muted: muted,
                              ),
                            ],
                          );
                        },
                      ),
                  ),
                ),
              ),
              _buildComposer(context, isDark, muted),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(Color muted) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: OurSpaceGlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 38,
                color: AppColors.primaryBlue,
              ),
              const SizedBox(height: 10),
              Text(
                _onlyFavorites
                    ? 'Nenhuma mensagem favorita ainda'
                    : 'Comecem a conversa do casal',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _onlyFavorites
                    ? 'Toque em uma mensagem para favoritar momentos especiais.'
                    : 'Enviem mensagens, reajam com emojis ou compartilhem memórias, atividades e datas especiais.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateSeparator(DateTime date, Color muted) {
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    final String label;
    if (_isSameDay(date, now)) {
      label = 'Hoje';
    } else if (_isSameDay(date, yesterday)) {
      label = 'Ontem';
    } else {
      label =
          '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.primaryBlue.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: muted,
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble({
    required BuildContext context,
    required CoupleChatMessageModel message,
    required bool isMe,
    required String viewerUid,
    required PartnerProfile partner,
    required bool showLuminousFrame,
    required Color muted,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bubbleColor = isMe
        ? AppColors.primaryBlue.withValues(alpha: isDark ? 0.34 : 0.16)
        : AppColors.primaryPink.withValues(alpha: isDark ? 0.24 : 0.14);
    final hh = message.createdAt.hour.toString().padLeft(2, '0');
    final mm = message.createdAt.minute.toString().padLeft(2, '0');

    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * (isMe ? 0.82 : 0.72),
      ),
      child: GestureDetector(
          onLongPress: () => _showMessageActions(context, message, isMe),
          onTap: () => _showMessageActions(context, message, isMe),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(isMe ? 16 : 4),
                bottomRight: Radius.circular(isMe ? 4 : 16),
              ),
              border: Border.all(
                color: (isMe ? AppColors.primaryBlue : AppColors.primaryPink)
                    .withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.replyToPreview != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(7),
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
                      borderRadius: BorderRadius.circular(8),
                      border: const Border(
                        left: BorderSide(
                          color: AppColors.primaryPink,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message.replyToSenderName ?? 'Resposta',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryPink,
                          ),
                        ),
                        Text(
                          message.replyToPreview!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: muted),
                        ),
                      ],
                    ),
                  ),
                ],
                if (message.sharedContent != null && !message.isDeleted) ...[
                  _buildSharedContentCard(context, message.sharedContent!),
                  const SizedBox(height: 6),
                ],
                Text(
                  message.text,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontStyle:
                        message.isDeleted ? FontStyle.italic : FontStyle.normal,
                    color: message.isDeleted ? muted : null,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$hh:$mm',
                      style: TextStyle(fontSize: 10.5, color: muted),
                    ),
                    if (message.isEdited && !message.isDeleted) ...[
                      const SizedBox(width: 5),
                      Text(
                        'editada',
                        style: TextStyle(
                          fontSize: 10,
                          fontStyle: FontStyle.italic,
                          color: muted,
                        ),
                      ),
                    ],
                    if (message.isFavoritedBy(viewerUid)) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.star_rounded,
                        size: 13,
                        color: Colors.amber,
                      ),
                    ],
                    if (isMe) ...[
                      const SizedBox(width: 5),
                      _buildDeliveryIcon(message),
                    ],
                  ],
                ),
                if (message.deliveryStatus == ChatDeliveryStatus.failed) ...[
                  const SizedBox(height: 4),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 28),
                    ),
                    onPressed: () => widget.controller.communicationController
                        .retryMessage(messageId: message.id),
                    icon: const Icon(
                      Icons.refresh_rounded,
                      size: 14,
                      color: Colors.redAccent,
                    ),
                    label: const Text(
                      'Tentar novamente',
                      style: TextStyle(fontSize: 11.5, color: Colors.redAccent),
                    ),
                  ),
                ],
                if (message.reactions.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 4,
                    children: [
                      for (final emoji in message.reactions.values.toSet())
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.1)
                                : Colors.white.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );

    if (isMe) {
      return Align(
        alignment: Alignment.centerRight,
        child: bubble,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4, right: 6),
            child: CoupleAvatarWidget(
              cacheKey: 'chat_bubble_${partner.uid}',
              initials: partner.initials,
              avatarBase64: partner.avatarBase64,
              radius: 13,
              isBlueTheme: partner.isBlueTheme,
              showLuminousFrame: showLuminousFrame,
              fontSize: 10,
            ),
          ),
          Flexible(child: bubble),
        ],
      ),
    );
  }

  Widget _buildSharedContentCard(
    BuildContext context,
    SharedContentReference ref,
  ) {
    final IconData icon;
    switch (ref.type) {
      case SharedContentRefType.memory:
        icon = Icons.photo_library_outlined;
        break;
      case SharedContentRefType.activity:
        icon = Icons.explore_rounded;
        break;
      case SharedContentRefType.specialDate:
        icon = Icons.cake_outlined;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primaryBlue),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ref.type.label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryBlue,
                  ),
                ),
                Text(
                  ref.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                if (ref.subtitle.isNotEmpty)
                  Text(
                    ref.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _openSharedContent(context, ref),
            child: const Text('Abrir'),
          ),
        ],
      ),
    );
  }

  void _openSharedContent(BuildContext context, SharedContentReference ref) {
    switch (ref.type) {
      case SharedContentRefType.memory:
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                MemoriesAndTimelineScreen(controller: widget.controller),
          ),
        );
        break;
      case SharedContentRefType.activity:
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                ExperiencesAndActivitiesScreen(controller: widget.controller),
          ),
        );
        break;
      case SharedContentRefType.specialDate:
        showSpecialDatesSheet(
          context: context,
          controller: widget.controller,
        );
        break;
    }
  }

  Widget _buildDeliveryIcon(CoupleChatMessageModel message) {
    switch (message.deliveryStatus) {
      case ChatDeliveryStatus.sending:
        return const Icon(Icons.schedule_rounded, size: 13);
      case ChatDeliveryStatus.failed:
        return const Icon(
          Icons.error_outline_rounded,
          size: 14,
          color: Colors.redAccent,
        );
      case ChatDeliveryStatus.sent:
        final readByPartner = message.isReadByOtherThanSender();
        return Icon(
          readByPartner ? Icons.done_all_rounded : Icons.done_rounded,
          size: 14,
          color: readByPartner ? AppColors.primaryBlue : null,
        );
    }
  }

  Widget _buildComposer(BuildContext context, bool isDark, Color muted) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkCardSurface : AppColors.surfaceOf(context),
          border: Border(
            top: BorderSide(
              color: isDark ? AppColors.darkSubtleBorder : AppColors.borderOf(context),
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyingTo != null || _editingMessage != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _editingMessage != null
                            ? 'Editando mensagem: ${_editingMessage!.text}'
                            : 'Respondendo a ${_replyingTo!.senderName}: ${_replyingTo!.text}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () {
                        setState(() {
                          _replyingTo = null;
                          _editingMessage = null;
                        });
                      },
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                IconButton(
                  tooltip: 'Compartilhar memória, atividade ou data especial',
                  padding: const EdgeInsets.all(4),
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: const Icon(
                    Icons.add_circle_outline_rounded,
                    color: AppColors.primaryPink,
                  ),
                  onPressed: () => _openSharePicker(context),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: Focus(
                        onKeyEvent: (node, event) {
                          if (event is KeyDownEvent &&
                              event.logicalKey == LogicalKeyboardKey.enter &&
                              !HardwareKeyboard.instance.isShiftPressed) {
                            _handleSend();
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        },
                        child: TextField(
                          controller: _inputController,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.newline,
                          onSubmitted: (_) => _handleSend(),
                          decoration: InputDecoration(
                            hintText: _editingMessage != null
                                ? 'Editar mensagem...'
                                : 'Escreva uma mensagem...',
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  tooltip: 'Enviar',
                  onPressed: _handleSend,
                  icon: Icon(
                    _editingMessage != null
                        ? Icons.check_rounded
                        : Icons.send_rounded,
                    size: 18,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showMessageActions(
    BuildContext context,
    CoupleChatMessageModel message,
    bool isMe,
  ) async {
    if (message.isDeleted) return;
    final comm = widget.controller.communicationController;
    final viewer = widget.controller.activeViewer;

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final emoji in _quickEmojis)
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          comm.toggleReaction(
                            messageId: message.id,
                            emoji: emoji,
                            actorUid: viewer.uid,
                            actorName: viewer.displayName,
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 24),
                          ),
                        ),
                      ),
                  ],
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.reply_rounded),
                  title: const Text('Responder'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    setState(() {
                      _editingMessage = null;
                      _replyingTo = message;
                    });
                  },
                ),
                ListTile(
                  leading: Icon(
                    message.isFavoritedBy(viewer.uid)
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                  ),
                  title: Text(
                    message.isFavoritedBy(viewer.uid)
                        ? 'Remover dos favoritos'
                        : 'Favoritar mensagem',
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    comm.toggleFavoriteMessage(
                      messageId: message.id,
                      actorUid: viewer.uid,
                    );
                  },
                ),
                if (isMe) ...[
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Editar mensagem'),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      setState(() {
                        _replyingTo = null;
                        _editingMessage = message;
                        _inputController.text = message.text;
                      });
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.redAccent,
                    ),
                    title: const Text('Excluir mensagem'),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      comm.deleteMessage(
                        messageId: message.id,
                        actorUid: viewer.uid,
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openSharePicker(BuildContext context) async {
    final exp = widget.controller.coupleExperienceController;
    final viewer = widget.controller.activeViewer;
    final partner = widget.controller.companionViewer;
    final memories =
        exp.visibleMemoriesFor(viewer.uid, forSharedContext: true);
    final activities =
        exp.visibleActivitiesFor(viewer.uid, forSharedContext: true);
    final dates = exp.visibleSpecialDatesFor(viewer.uid);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Compartilhar no Chat (por referência)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Memórias',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (memories.isEmpty)
                    const ListTile(
                      dense: true,
                      title: Text('Nenhuma memória compartilhada cadastrada.'),
                    )
                  else
                    for (final m in memories.take(5))
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.photo_library_outlined),
                        title: Text(m.title),
                        subtitle: Text(m.eventDateIso),
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          await widget.controller.communicationController
                              .sendMessage(
                            text: 'Olha essa memória: ${m.title}',
                            senderUid: viewer.uid,
                            senderName: viewer.displayName,
                            recipientUid: partner.uid,
                            sharedContent: SharedContentReference(
                              type: SharedContentRefType.memory,
                              refId: m.id,
                              title: m.title,
                              subtitle: m.eventDateIso,
                            ),
                          );
                        },
                      ),
                  const Divider(),
                  const Text(
                    'Atividades',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (activities.isEmpty)
                    const ListTile(
                      dense: true,
                      title: Text('Nenhuma atividade compartilhada cadastrada.'),
                    )
                  else
                    for (final a in activities.take(5))
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.explore_rounded),
                        title: Text(a.title),
                        subtitle: Text(a.status.label),
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          await widget.controller.communicationController
                              .sendMessage(
                            text: 'Vamos nessa atividade: ${a.title}',
                            senderUid: viewer.uid,
                            senderName: viewer.displayName,
                            recipientUid: partner.uid,
                            sharedContent: SharedContentReference(
                              type: SharedContentRefType.activity,
                              refId: a.id,
                              title: a.title,
                              subtitle: a.plannedDateIso ?? a.status.label,
                            ),
                          );
                        },
                      ),
                  const Divider(),
                  const Text(
                    'Datas Especiais',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (dates.isEmpty)
                    const ListTile(
                      dense: true,
                      title: Text('Nenhuma data especial cadastrada.'),
                    )
                  else
                    for (final d in dates.take(5))
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.cake_outlined),
                        title: Text(d.title),
                        subtitle: Text(d.dateIso),
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          await widget.controller.communicationController
                              .sendMessage(
                            text: 'Lembrete da nossa data especial: ${d.title}',
                            senderUid: viewer.uid,
                            senderName: viewer.displayName,
                            recipientUid: partner.uid,
                            sharedContent: SharedContentReference(
                              type: SharedContentRefType.specialDate,
                              refId: d.id,
                              title: d.title,
                              subtitle: d.dateIso,
                            ),
                          );
                        },
                      ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Color _presenceDotColor(PresenceStatus status, Color muted) {
    switch (status) {
      case PresenceStatus.online:
        return const Color(0xFF10B981);
      case PresenceStatus.recentlySeen:
        return Colors.amber;
      case PresenceStatus.offline:
      case PresenceStatus.hidden:
        return muted;
    }
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
