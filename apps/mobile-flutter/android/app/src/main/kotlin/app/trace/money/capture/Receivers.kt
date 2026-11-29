package app.trace.money.capture

import android.app.Notification
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import app.trace.money.widget.WidgetRefreshScheduler
import java.util.concurrent.Executors

private val captureExecutor = Executors.newSingleThreadExecutor()

/**
 * RECEIVE_SMS broadcast. A long bank SMS arrives as several PDUs in one
 * intent; they are grouped by sender and joined in order before filtering.
 * Nothing is logged: sender and text are PII.
 */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        val now = System.currentTimeMillis()
        val grouped = reassemble(messages.map { Pdu(it.originatingAddress, it.messageBody, it.timestampMillis) }, now)
        if (grouped.isEmpty()) return

        val pending = goAsync()
        captureExecutor.execute {
            try {
                val graph = CaptureGraph.get(context)
                if (!graph.settings.smsEnabled) return@execute
                val allow = graph.settings.senderAllowlist
                val generic = graph.settings.allowGenericSenders
                var captured = false
                for (m in grouped) {
                    val decision = CaptureFilter.checkSms(m.sender, m.body, allow, generic)
                    if (decision != CaptureFilter.Decision.ACCEPT) {
                        graph.settings.countSkip(decision)
                        continue
                    }
                    graph.repo.captureSms(m.sender, m.body, m.receivedAt)
                    captured = true
                }
                if (captured) {
                    UploadScheduler.kick(context)
                    CaptureEvents.notifyChanged()
                }
            } finally {
                pending.finish()
            }
        }
    }

    data class Pdu(val sender: String?, val body: String?, val timestamp: Long)
    data class Joined(val sender: String, val body: String, val receivedAt: Long)

    companion object {
        /** Joins multipart PDUs per sender, keeping arrival order. */
        fun reassemble(pdus: List<Pdu>, now: Long): List<Joined> {
            val bySender = LinkedHashMap<String, MutableList<Pdu>>()
            for (p in pdus) {
                val s = p.sender?.trim().orEmpty()
                if (s.isEmpty() || p.body == null) continue
                bySender.getOrPut(s) { mutableListOf() }.add(p)
            }
            return bySender.map { (sender, parts) ->
                val ts = parts.minOf { it.timestamp }
                // SMSC timestamp is the payment time, but never trust a future clock.
                val at = if (ts in 1..now) ts else now
                Joined(sender, parts.joinToString("") { it.body.orEmpty() }, at)
            }
        }
    }
}

/**
 * Bank-app notifications. Only packages the user picked are read; ongoing
 * notifications and group summaries without a payment are skipped. The capture is held for
 * 5 minutes waiting for the matching SMS (see OutboxRepository).
 */
class BankNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val n = sbn ?: return
        val context = applicationContext
        val pkg = n.packageName ?: return
        if (n.isOngoing) return
        val extras = n.notification.extras ?: return
        val text = NotificationText.join(
            buildList {
                add(extras.getCharSequence(Notification.EXTRA_TITLE))
                add(extras.getCharSequence(Notification.EXTRA_BIG_TEXT))
                add(extras.getCharSequence(Notification.EXTRA_TEXT))
                add(extras.getCharSequence(Notification.EXTRA_SUB_TEXT))
                extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.let { addAll(it) }
                // MessagingStyle: one Bundle per message, text under "text".
                extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.forEach { m ->
                    (m as? android.os.Bundle)?.getCharSequence("text")?.let { add(it) }
                }
            },
        )
        // A group summary is usually a duplicate of its children, but some
        // bank apps only post the summary: keep it when it carries a payment
        // (the 5 minute text-hash check drops the duplicate).
        if (n.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0 && !CaptureFilter.hasMoneyKeyword(text)) return
        val postedAt = n.postTime.takeIf { it > 0 && it <= System.currentTimeMillis() } ?: System.currentTimeMillis()

        captureExecutor.execute {
            val graph = CaptureGraph.get(context)
            if (!graph.settings.notificationEnabled) return@execute
            val decision = CaptureFilter.checkNotification(pkg, text, graph.settings.bankApps)
            if (decision != CaptureFilter.Decision.ACCEPT) {
                // Only count what the user chose to watch (picked bank apps).
                if (decision != CaptureFilter.Decision.DROP_PACKAGE) graph.settings.countSkip(decision)
                return@execute
            }
            val label = runCatching {
                packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
            }.getOrDefault(pkg)
            val id = graph.repo.captureNotification(pkg, label, text, postedAt) ?: return@execute
            graph.repo.get(id)?.holdUntil?.let { UploadScheduler.scheduleHeld(context, it) }
            CaptureEvents.notifyChanged()
        }
    }
}

/** Re-arms upload work after a reboot or app update (WorkManager also persists, this covers held rows). */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                val pending = goAsync()
                captureExecutor.execute {
                    try {
                        val graph = CaptureGraph.get(context)
                        UploadScheduler.kick(context)
                        UploadScheduler.scheduleHeld(context, graph.repo.nextHoldExpiry())
                        // WorkManager keeps booked work across a reboot; an app update from before the background
                        // refresh existed has none booked, so this books it and fills the widgets once.
                        if (graph.creds.get() != null) WidgetRefreshScheduler.onWidgetEnabledIfAny(context)
                    } finally {
                        pending.finish()
                    }
                }
            }
        }
    }
}
