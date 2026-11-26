import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../../couple_experience/presentation/screens/experiences_and_activities_screen.dart';
import '../../../couple_experience/presentation/screens/memories_and_timeline_screen.dart';
import '../../../couple_experience/presentation/widgets/special_dates_sheet.dart';
import '../../data/models/in_app_notification_model.dart';
import 'couple_chat_screen.dart';

/// Centro de Notificações Internas e Preferências de Comunicação (Etapa 6).
class NotificationsCenterScreen extends StatelessWidget {
  const NotificationsCenterScreen({
    super.key,
    required this.controller,
    this.initialTabIndex = 0,
  });

  final CoupleWorkspaceController controller;
  final int initialTabIndex;

  @override
  Widget build(BuildContext context) {
    final comm = controller.communicationController;
    return AnimatedBuilder(
      animation: Listenable.merge([controller, comm]),
      builder: (context, _) {
        final uid = controller.activeViewer.uid;
        final notifications = comm.notificationsFor(uid);
        final unreadCount = comm.unreadNotificationsCountFor(uid);
        final prefs = comm.preferencesFor(uid);
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final muted =
            isDark ? AppColors.darkTextSecondary : AppColors.textSecondaryOf(context);

        return DefaultTabController(
          length: 2,
          initialIndex: initialTabIndex.clamp(0, 1),
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                unreadCount > 0
                    ? 'Notificações ($unreadCount)'
                    : 'Notificações',
              ),
              actions: [
                if (unreadCount > 0)
                  TextButton(
                    onPressed: () => comm.markAllNotificationsRead(uid),
                    child: const Text('Ler todas'),
                  ),
              ],
              bottom: const TabBar(
                tabs: [
                  Tab(icon: Icon(Icons.notifications_outlined), text: 'Avisos'),
                  Tab(icon: Icon(Icons.tune_rounded), text: 'Preferências'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _buildNotificationsTab(context, notifications, muted),
                _buildPreferencesTab(context, uid, prefs, muted),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNotificationsTab(
    BuildContext context,
    List<InAppNotificationModel> items,
    Color muted,
  ) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: OurSpaceGlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.notifications_none_rounded, size: 38, color: muted),
                const SizedBox(height: 8),
                const Text(
                  'Tudo em dia por aqui',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'Novas mensagens, respostas, reações e atualizações do casal aparecerão neste centro.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: muted),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = items[index];
        return OurSpaceGlassCard(
          padding: const EdgeInsets.all(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () async {
              await controller.communicationController
                  .markNotificationRead(item.id);
              if (!context.mounted) return;
              _navigateToTarget(context, item.targetRoute);
            },
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: (item.isRead
                            ? AppColors.primaryBlue
                            : AppColors.primaryPink)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _iconForType(item.type),
                    size: 18,
                    color: item.isRead
                        ? AppColors.primaryBlue
                        : AppColors.primaryPink,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: item.isRead
                                    ? FontWeight.w600
                                    : FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          if (!item.isRead)
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(left: 6),
                              decoration: const BoxDecoration(
                                color: AppColors.primaryPink,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      if (item.body.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          item.body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        item.type.label,
                        style: TextStyle(fontSize: 10.5, color: muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Excluir notificação',
                  padding: const EdgeInsets.all(4),
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  onPressed: () => controller.communicationController
                      .deleteNotification(item.id),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPreferencesTab(
    BuildContext context,
    String uid,
    CommunicationPreferencesModel prefs,
    Color muted,
  ) {
    final comm = controller.communicationController;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        OurSpaceGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Categorias de notificações internas',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              const SizedBox(height: 8),
              _prefSwitch(
                label: 'Novas mensagens no chat',
                value: prefs.notifyNewMessage,
                onChanged: (v) => comm.updatePreferences(
                  uid: uid,
                  preferences: prefs.copyWith(notifyNewMessage: v),
                ),
              ),
              _prefSwitch(
                label: 'Respostas às suas mensagens',
                value: prefs.notifyMessageReply,
                onChanged: (v) => comm.updatePreferences(
                  uid: uid,
                  preferences: prefs.copyWith(notifyMessageReply: v),
                ),
              ),
              _prefSwitch(
                label: 'Reações com emojis',
                value: prefs.notifyMessageReaction,
                onChanged: (v) => comm.updatePreferences(
                  uid: uid,
                  preferences: prefs.copyWith(notifyMessageReaction: v),
                ),
              ),
              _prefSwitch(
                label: 'Atividades compartilhadas',
                value: prefs.notifySharedActivity,
                onChanged: (v) => comm.updatePreferences(
                  uid: uid,
                  preferences: prefs.copyWith(notifySharedActivity: v),
                ),
              ),
              _prefSwitch(
                label: 'Novas memórias do casal',
                value: prefs.notifyNewMemory,
                onChanged: (v) => comm.updatePreferences(
                  uid: uid,
                  preferences: prefs.copyWith(notifyNewMemory: v),
                ),
              ),
              _prefSwitch(
                label: 'Datas especiais',
                value: prefs.notifyNewSpecialDate,
                onChanged: (v) => comm.updatePreferences(
                  uid: uid,
                  preferences: prefs.copyWith(notifyNewSpecialDate: v),
                ),
              ),
              _prefSwitch(
                label: 'Atualizações gerais do casal',
                value: prefs.notifyCoupleUpdate,
                onChanged: (v) => comm.updatePreferences(
                  uid: uid,
                  preferences: prefs.copyWith(notifyCoupleUpdate: v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OurSpaceGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Privacidade e lembretes do dispositivo',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              const SizedBox(height: 8),
              _prefSwitch(
                label: 'Exibir minha última atividade no chat',
                value: prefs.showLastActivity,
                onChanged: (v) => comm.updatePreferences(
                  uid: uid,
                  preferences: prefs.copyWith(showLastActivity: v),
                ),
              ),
              _prefSwitch(
                label: 'Lembretes locais no Android (agendamentos)',
                value: prefs.deviceLocalRemindersEnabled,
                onChanged: (v) => comm.updatePreferences(
                  uid: uid,
                  preferences: prefs.copyWith(deviceLocalRemindersEnabled: v),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Aviso transparente: lembretes locais funcionam no dispositivo para agendamentos válidos. Notificações push em segundo plano entre aparelhos dependem de servidor/Cloud Functions (não ativado no plano gratuito Firebase Spark).',
                style: TextStyle(fontSize: 11.5, color: muted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _prefSwitch({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }

  IconData _iconForType(InAppNotificationType type) {
    switch (type) {
      case InAppNotificationType.newMessage:
        return Icons.chat_bubble_outline_rounded;
      case InAppNotificationType.messageReply:
        return Icons.reply_rounded;
      case InAppNotificationType.messageReaction:
        return Icons.favorite_outline_rounded;
      case InAppNotificationType.sharedActivity:
        return Icons.explore_rounded;
      case InAppNotificationType.newMemory:
        return Icons.photo_library_outlined;
      case InAppNotificationType.newSpecialDate:
        return Icons.cake_outlined;
      case InAppNotificationType.coupleUpdate:
        return Icons.auto_awesome_outlined;
      case InAppNotificationType.newGoal:
        return Icons.flag_outlined;
      case InAppNotificationType.dailyQuestionAnswered:
        return Icons.quiz_outlined;
    }
  }

  void _navigateToTarget(BuildContext context, NotificationTargetRoute route) {
    switch (route) {
      case NotificationTargetRoute.coupleChat:
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CoupleChatScreen(controller: controller),
          ),
        );
        break;
      case NotificationTargetRoute.memories:
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => MemoriesAndTimelineScreen(controller: controller),
          ),
        );
        break;
      case NotificationTargetRoute.experiences:
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                ExperiencesAndActivitiesScreen(controller: controller),
          ),
        );
        break;
      case NotificationTargetRoute.specialDates:
        showSpecialDatesSheet(
          context: context,
          controller: controller,
        );
        break;
      case NotificationTargetRoute.planning:
        Navigator.of(context).pop();
        controller.setTabIndex(3);
        break;
      case NotificationTargetRoute.ourAi:
        Navigator.of(context).pop();
        controller.setTabIndex(4);
        break;
      case NotificationTargetRoute.goals:
        Navigator.of(context).pop();
        controller.setTabIndex(3);
        break;
      case NotificationTargetRoute.dailyQuestion:
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                ExperiencesAndActivitiesScreen(controller: controller),
          ),
        );
        break;
    }
  }
}
