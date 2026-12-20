package cn.wumin.clock

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val kind = intent.getStringExtra(EXTRA_KIND) ?: "alarm"
        val id = intent.getStringExtra(EXTRA_ID) ?: "unknown"
        val label = intent.getStringExtra(EXTRA_LABEL) ?: ""
        val soundId = intent.getStringExtra(EXTRA_SOUND) ?: "radar"
        fire(context, kind, id, label, soundId)
    }

    companion object {
        const val EXTRA_KIND = "kind"
        const val EXTRA_ID = "id"
        const val EXTRA_LABEL = "label"
        const val EXTRA_SOUND = "sound"
        private const val NOTIFY_ID = 41001

        fun fire(context: Context, kind: String, id: String, label: String, soundId: String) {
            RingPlayer.start(context, id, soundId)
            if (AppForeground.resumed) {
                Handler(Looper.getMainLooper()).post {
                    AppForeground.alarmChannel?.invokeMethod(
                        "onRing",
                        mapOf(
                            "kind" to kind,
                            "id" to id,
                            "label" to label,
                            "sound" to soundId,
                        ),
                    )
                }
                return
            }
            presentFullScreen(context, kind, id, label, soundId)
        }

        private fun presentFullScreen(
            context: Context,
            kind: String,
            id: String,
            label: String,
            soundId: String,
        ) {
            ensureChannel(context)
            val ringIntent = RingActivity.intent(context, kind, id, label, soundId).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            val fullScreen = PendingIntent.getActivity(
                context,
                42,
                ringIntent,
                pendingFlags(),
            )
            val title = if (kind == "timer") "计时器" else "闹钟"
            val text = if (label.isBlank()) title else label
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                Notification.Builder(context, AlarmScheduler.CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            val notification = builder
                .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle(title)
                .setContentText(text)
                .setCategory(Notification.CATEGORY_ALARM)
                .setPriority(Notification.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setContentIntent(fullScreen)
                .setFullScreenIntent(fullScreen, true)
                .build()
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(NOTIFY_ID, notification)
            try {
                context.startActivity(ringIntent)
            } catch (_: Exception) {
            }
        }

        private fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                AlarmScheduler.CHANNEL_ID,
                "时钟响铃",
                NotificationManager.IMPORTANCE_HIGH,
            )
            channel.setSound(null, null)
            channel.enableVibration(true)
            channel.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            nm.createNotificationChannel(channel)
        }
    }
}
