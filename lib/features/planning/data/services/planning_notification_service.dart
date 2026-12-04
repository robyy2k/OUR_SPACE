import 'dart:io';

import 'package:flutter/services.dart';

import '../../../../core/utils/platform_runtime.dart';

import '../models/planning_event_model.dart';
import '../models/planning_task_model.dart';
import 'schedule_comparison_service.dart';

/// Preferências configuráveis de lembretes e notificações da Etapa 4 (Seção 6).
class PlanningNotificationPreferences {
  const PlanningNotificationPreferences({
    this.notificationsEnabled = true,
    this.defaultReminderMinutesBefore = 60,
    this.notifyOnSharedEventChanges = true,
    this.notifyOnTaskAssigned = true,
    this.notifyOnTaskDueSoon = true,
    this.notifyOnScheduleChanges = true,
    this.notifyOnSpecialDates = true,
  });

  final bool notificationsEnabled;
  final int defaultReminderMinutesBefore;
  final bool notifyOnSharedEventChanges;
  final bool notifyOnTaskAssigned;
  final bool notifyOnTaskDueSoon;
  final bool notifyOnScheduleChanges;
  final bool notifyOnSpecialDates;

  PlanningNotificationPreferences copyWith({
    bool? notificationsEnabled,
    int? defaultReminderMinutesBefore,
    bool? notifyOnSharedEventChanges,
    bool? notifyOnTaskAssigned,
    bool? notifyOnTaskDueSoon,
    bool? notifyOnScheduleChanges,
    bool? notifyOnSpecialDates,
  }) {
    return PlanningNotificationPreferences(
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      defaultReminderMinutesBefore:
          defaultReminderMinutesBefore ?? this.defaultReminderMinutesBefore,
      notifyOnSharedEventChanges:
          notifyOnSharedEventChanges ?? this.notifyOnSharedEventChanges,
      notifyOnTaskAssigned: notifyOnTaskAssigned ?? this.notifyOnTaskAssigned,
      notifyOnTaskDueSoon: notifyOnTaskDueSoon ?? this.notifyOnTaskDueSoon,
      notifyOnScheduleChanges:
          notifyOnScheduleChanges ?? this.notifyOnScheduleChanges,
      notifyOnSpecialDates: notifyOnSpecialDates ?? this.notifyOnSpecialDates,
    );
  }
}

/// Alerta/lembrete ativo do módulo de Planejamento (Seção 6).
class PlanningReminderAlert {
  const PlanningReminderAlert({
    required this.id,
    required this.title,
    required this.message,
    required this.typeLabel,
    required this.targetDate,
  });

  final String id;
  final String title;
  final String message;
  final String typeLabel;
  final DateTime targetDate;
}

/// Serviço de Lembretes e Notificações locais + sincronizadas do Casal (Seção 6).
class PlanningNotificationService {
  static const String chatChannelId = 'our_space_messages';
  static const String goalsChannelId = 'our_space_goals_channel';
  static const String dailyQuestionChannelId =
      'our_space_daily_question_channel';
  static const String planningChannelId = 'our_space_planning';

  static const MethodChannel _channel = MethodChannel(
    'br.com.ourspace.our_space/planning_native',
  );

  final Set<String> _dispatchedNotificationKeys = <String>{};

  /// Garante que os canais nativos de notificação existam no Android.
  Future<bool> createNotificationChannels() async {
    if (isRunningInFlutterTest || isLinuxDesktopRuntime) return true;
    try {
      final ok = await _channel
          .invokeMethod<bool>('createNotificationChannels')
          .timeout(const Duration(seconds: 3));
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Verifica o status atual da permissão de notificações sem abrir popup.
  Future<bool> checkNotificationPermission() async {
    if (isRunningInFlutterTest || isLinuxDesktopRuntime) return true;
    try {
      final granted = await _channel
          .invokeMethod<bool>('checkNotificationPermission')
          .timeout(const Duration(seconds: 3));
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Abre a tela nativa de configurações de notificação do aplicativo no Android.
  Future<bool> openNotificationSettings() async {
    if (isRunningInFlutterTest || isLinuxDesktopRuntime) return false;
    try {
      final opened = await _channel
          .invokeMethod<bool>('openNotificationSettings')
          .timeout(const Duration(seconds: 3));
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Dispara padrão de vibração no Android conforme o tipo do Toque Fantasma.
  Future<void> triggerPulseVibration([String type = 'heartbeat']) async {
    if (isRunningInFlutterTest || isLinuxDesktopRuntime) return;
    try {
      await _channel
          .invokeMethod<bool>('triggerPulseVibration', {'type': type})
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  /// Dispara padrão duplo de vibração (batida de coração) no Android.
  Future<void> triggerHeartbeatVibration() => triggerPulseVibration('heartbeat');

  /// Solicita permissão de notificações no Android 13+ (POST_NOTIFICATIONS).
  Future<bool> requestNotificationPermission() async {
    if (isRunningInFlutterTest || isLinuxDesktopRuntime) return true;
    try {
      final granted = await _channel
          .invokeMethod<bool>('requestNotificationPermission')
          .timeout(const Duration(seconds: 15));
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Ativa ou desativa o Foreground Service leve ("Espaço do casal conectado")
  /// que mantém o listener Firestore ativo no plano gratuito Spark.
  Future<bool> setBackgroundSyncServiceEnabled(bool enabled) async {
    try {
      final ok = await _channel
          .invokeMethod<bool>('setBackgroundSyncServiceEnabled', {
            'enabled': enabled,
          })
          .timeout(const Duration(seconds: 3));
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Dispara uma notificação nativa estilo WhatsApp no Android
  /// respeitando a preferência de ativação/desativação do usuário e deduplicação.
  Future<bool> showLocalNotification({
    required PlanningNotificationPreferences preferences,
    required String uniqueKey,
    required String title,
    required String body,
    String channelId = planningChannelId,
    String? targetRoute,
    String? targetRecordId,
  }) async {
    if (!preferences.notificationsEnabled) {
      return false;
    }
    if (_dispatchedNotificationKeys.contains(uniqueKey)) {
      return false;
    }
    _dispatchedNotificationKeys.add(uniqueKey);

    if (isLinuxDesktopRuntime) {
      try {
        await Process.run('notify-send', ['-a', 'OUR SPACE', title, body]);
      } catch (_) {
        // Fallback silencioso caso notify-send não esteja instalado
      }
      return true;
    }

    try {
      await _channel
          .invokeMethod<bool>('showLocalNotification', {
            'id': uniqueKey.hashCode & 0x7fffffff,
            'uniqueKey': uniqueKey,
            'title': title,
            'body': body,
            'channelId': channelId,
            'targetRoute': ?targetRoute,
            'targetRecordId': ?targetRecordId,
          })
          .timeout(const Duration(seconds: 3));
      return true;
    } catch (_) {
      // Em ambiente de teste unitário/widget sem plugin nativo, mantém registro lógico.
      return true;
    }
  }

  /// Constrói a lista de lembretes ativos para o casal (compromissos próximos,
  /// tarefas próximas do vencimento, aniversários/datas especiais e próxima folga conjunta).
  List<PlanningReminderAlert> buildActiveReminders({
    required DateTime now,
    required PlanningNotificationPreferences preferences,
    required List<DetailedPlanningEventModel> events,
    required List<DetailedTaskModel> tasks,
    required CoupleAvailabilityReport availabilityReport,
  }) {
    if (!preferences.notificationsEnabled) {
      return const [];
    }

    final List<PlanningReminderAlert> alerts = [];
    final today = DateTime(now.year, now.month, now.day);
    final horizon = today.add(const Duration(days: 7));

    // 1. Compromissos e Aniversários nos próximos 7 dias
    for (final ev in events) {
      if (ev.isCancelled) continue;
      final occurrences = ev.expandOccurrencesInRange(today, horizon);
      for (final occ in occurrences) {
        final startDt = occ.startDateTime;
        if (startDt.isBefore(now.subtract(const Duration(hours: 2)))) continue;

        final isBirthdayOrSpecial =
            occ.category.toLowerCase() == 'aniversário' ||
                occ.category.toLowerCase() == 'encontro';

        if (isBirthdayOrSpecial && !preferences.notifyOnSpecialDates) {
          continue;
        }

        alerts.add(
          PlanningReminderAlert(
            id: 'rem_ev_${occ.id}_${occ.dateKey}',
            title: occ.title,
            message:
                '${occ.category} • ${occ.timeRangeLabel} (Lembrete: ${occ.reminderMinutesBefore} min antes)',
            typeLabel: isBirthdayOrSpecial ? 'Data Especial' : 'Compromisso',
            targetDate: startDt,
          ),
        );
      }
    }

    // 2. Tarefas atrasadas ou próximas do vencimento
    if (preferences.notifyOnTaskDueSoon) {
      for (final task in tasks) {
        if (task.isCompleted || task.dueDate == null) continue;
        if (task.isOverdue(now)) {
          alerts.add(
            PlanningReminderAlert(
              id: 'rem_task_overdue_${task.id}',
              title: 'Tarefa atrasada: ${task.title}',
              message: 'Responsável: ${task.assignedToName} • Prioridade ${task.priority.label}',
              typeLabel: 'Tarefa Atrasada',
              targetDate: task.dueDate!,
            ),
          );
        } else if (task.isDueSoon(now, days: 2)) {
          alerts.add(
            PlanningReminderAlert(
              id: 'rem_task_soon_${task.id}',
              title: 'Prazo próximo: ${task.title}',
              message: 'Responsável: ${task.assignedToName} • Vence em breve',
              typeLabel: 'Prazo de Tarefa',
              targetDate: task.dueDate!,
            ),
          );
        }
      }
    }

    // 3. Próxima folga em comum identificada pelas escalas
    if (availabilityReport.hasSufficientData &&
        availabilityReport.nextCommonDayOff != null) {
      final nextOff = availabilityReport.nextCommonDayOff!;
      final days = availabilityReport.daysUntilNextCommonDayOff ?? 0;
      alerts.add(
        PlanningReminderAlert(
          id: 'rem_common_off_${ nextOff.toIso8601String()}',
          title: 'Folga em comum do casal',
          message: days == 0
              ? 'Hoje ambos estão de folga! Aproveitem para planejar um momento juntos.'
              : 'Faltam $days dia(s) para a próxima folga conjunta.',
          typeLabel: 'Escalas & Folga',
          targetDate: nextOff,
        ),
      );
    }

    alerts.sort((a, b) => a.targetDate.compareTo(b.targetDate));
    return alerts;
  }
}
