package app.trace.money.alerts

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import app.trace.money.MainActivity
import app.trace.money.R

/**
 * Posts the system notifications. Alert text can hold amounts, so each notification is private on the lock screen:
 * the public version says only "New alert". Nothing is logged.
 */
class SystemAlertsNotifier(private val context: Context) : AlertsNotifier {
    companion object {
        const val CHANNEL_ID = "alerts"
        private const val GROUP = "app.trace.money.ALERTS"
        private const val SUMMARY_ID = 1
        private const val EXTRA_ID = 2

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(NotificationManager::class.java) ?: return
            nm.createNotificationChannel(NotificationChannel(CHANNEL_ID, "Alerts", NotificationManager.IMPORTANCE_DEFAULT))
        }

        fun cancelAll(context: Context) {
            NotificationManagerCompat.from(context).apply {
                cancel(SUMMARY_ID)
                cancel(EXTRA_ID)
            }
        }
    }

    private fun tapIntent(): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = AlertsLaunch.ACTION_OPEN_ALERTS
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private fun builder(title: String, text: String): NotificationCompat.Builder {
        val public = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_alert)
            .setContentTitle("New alert")
            .build()
        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_alert)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(public)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setGroup(GROUP)
            .setContentIntent(tapIntent())
    }

    override fun post(plan: AlertPlan): Boolean {
        val nm = NotificationManagerCompat.from(context)
        if (!nm.areNotificationsEnabled()) return false
        ensureChannel(context)
        try {
            for (a in plan.individual) {
                nm.notify(3 + (a.id.hashCode() and 0x3fffffff), builder(a.title, a.body).setWhen(a.createdAtMillis).build())
            }
            if (plan.extra > 0) {
                val n = plan.extra
                nm.notify(EXTRA_ID, builder(if (n == 1) "1 more alert" else "$n more alerts", "Open the app to read them.").build())
            }
            nm.notify(
                SUMMARY_ID,
                builder("Alerts", "New alerts")
                    .setGroupSummary(true)
                    .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
                    .build(),
            )
            return true
        } catch (_: SecurityException) {
            // The permission was taken away between the check and the post: nothing is marked seen.
            return false
        }
    }
}
