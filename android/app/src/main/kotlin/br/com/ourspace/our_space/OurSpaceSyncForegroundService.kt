package br.com.ourspace.our_space

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import androidx.core.app.NotificationCompat

/**
 * Foreground Service leve opcional/configurável para manter a conexão em tempo real
 * do Firestore ativa no plano gratuito Spark (sem Cloud Functions pagas) com
 * notificação discreta de baixo perfil (IMPORTANCE_MIN).
 */
class OurSpaceSyncForegroundService : Service() {
    companion object {
        const val SYNC_CHANNEL_ID = "our_space_sync_channel"
        private const val SYNC_NOTIFICATION_ID = 9001
        private const val ACTION_KEEP_ALIVE = "br.com.ourspace.our_space.ACTION_SYNC_KEEP_ALIVE"

        fun ensureSyncChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    SYNC_CHANNEL_ID,
                    "Conexão do Casal",
                    NotificationManager.IMPORTANCE_MIN
                ).apply {
                    description = "Mantém o espaço do casal conectado em segundo plano"
                    setShowBadge(false)
                    setSound(null, null)
                    enableVibration(false)
                }
                val manager =
                    context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                manager.createNotificationChannel(channel)
            }
        }

        fun start(context: Context) {
            ensureSyncChannel(context)
            val intent = Intent(context, OurSpaceSyncForegroundService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
            scheduleKeepAliveAlarm(context)
        }

        fun stop(context: Context) {
            cancelKeepAliveAlarm(context)
            context.stopService(Intent(context, OurSpaceSyncForegroundService::class.java))
        }

        private fun scheduleKeepAliveAlarm(context: Context) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                ?: return
            val intent = Intent(context, OurSpaceSyncForegroundService::class.java).apply {
                action = ACTION_KEEP_ALIVE
            }
            val pending = PendingIntent.getService(
                context,
                9002,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val intervalMs = 15L * 60L * 1000L
            alarmManager.setInexactRepeating(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                SystemClock.elapsedRealtime() + intervalMs,
                intervalMs,
                pending
            )
        }

        private fun cancelKeepAliveAlarm(context: Context) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                ?: return
            val intent = Intent(context, OurSpaceSyncForegroundService::class.java).apply {
                action = ACTION_KEEP_ALIVE
            }
            val pending = PendingIntent.getService(
                context,
                9002,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )
            if (pending != null) {
                alarmManager.cancel(pending)
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureSyncChannel(this)
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            this.flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingOpen = PendingIntent.getActivity(
            this,
            9003,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notification = NotificationCompat.Builder(this, SYNC_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Espaço do casal conectado")
            .setContentText("Recebendo mensagens, metas e perguntas em tempo real")
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setOngoing(true)
            .setSilent(true)
            .setContentIntent(pendingOpen)
            .build()

        startForeground(SYNC_NOTIFICATION_ID, notification)
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
