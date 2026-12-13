package com.trace.app.push

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationChannelGroup
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import com.trace.app.R
import com.trace.app.widget.PrefsWidgetMeta

/** The notification channels (Android 8+, the app's minimum), one group "Trace". Importance cannot change later. */
object PushChannels {
    const val GROUP = "trace"

    /** id, name, description. */
    val all = listOf(
        Triple(PushPayload.CHANNEL_BILLS, "Bills due", "Reminders for bills you add yourself"),
        Triple(PushPayload.CHANNEL_BUDGETS, "Budgets", "When a budget is near its limit or used up"),
        Triple(PushPayload.CHANNEL_REVIEW, "Payments to review", "Once an evening, when captured payments are waiting"),
        Triple(PushPayload.CHANNEL_RECAP, "Weekly recap", "About the week just ended"),
        Triple(PushPayload.CHANNEL_MESSAGES, "Messages from Trace", "Notes from the Trace team"),
        Triple(PushPayload.CHANNEL_GENERAL, "Other alerts", "Test messages and summaries"),
    )

    fun ensure(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        nm.createNotificationChannelGroup(NotificationChannelGroup(GROUP, "Trace"))
        for ((id, name, description) in all) {
            val channel = NotificationChannel(id, name, NotificationManager.IMPORTANCE_DEFAULT).apply {
                this.description = description
                group = GROUP
                // On Android 8+ the channel decides what the lock screen shows.
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            }
            nm.createNotificationChannel(channel)
        }
    }
}

/** Builds and posts the notification for one message. Never logs a title, a body or a token. */
object PushNotifier {
    fun show(context: Context, message: PushMessage): Boolean {
        val nm = context.getSystemService(NotificationManager::class.java) ?: return false
        if (!nm.areNotificationsEnabled()) return false
        PushChannels.ensure(context)
        val channel = PushPayload.channelFor(message.kind)
        // The same flag the widgets use; unknown counts as on.
        val hidden = try {
            PrefsWidgetMeta(context).hidden
        } catch (_: Exception) {
            null
        }
        val (title, body) = PushPayload.shown(message, hidden)
        val notificationId = PushPayload.notificationId(message.id)
        val tap = PendingIntent.getActivity(
            context,
            notificationId,
            PushLaunch.intentFor(context, message),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val publicVersion = Notification.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_trace)
            .setContentTitle("Trace")
            .setContentText("New alert")
            .build()
        val notification = Notification.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_trace)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(tap)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion)
            .build()
        nm.notify(notificationId, notification)
        return true
    }
}
