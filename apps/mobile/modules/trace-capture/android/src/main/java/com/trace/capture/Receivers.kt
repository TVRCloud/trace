package com.trace.capture

import android.app.Notification
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.util.concurrent.Executors

private val captureExecutor = Executors.newSingleThreadExecutor()

/**
 * The SMS broadcast (old SmsReceiver). A long SMS arrives as several parts:
 * they are joined per sender, filtered (CaptureFilter), stored encrypted,
 * then the sync task is started. Nothing is logged: sender and text are personal.
 */
class SmsReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
    val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
    val now = System.currentTimeMillis()
    val bySender = LinkedHashMap<String, MutableList<Pair<String, Long>>>()
    for (m in messages) {
      val sender = m.originatingAddress?.trim().orEmpty()
      val body = m.messageBody ?: continue
      if (sender.isEmpty()) continue
      bySender.getOrPut(sender) { mutableListOf() }.add(body to m.timestampMillis)
    }
    if (bySender.isEmpty()) return
    val pending = goAsync()
    captureExecutor.execute {
      try {
        val settings = CaptureSettings(context)
        if (!settings.smsEnabled) return@execute
        var stored = false
        for ((sender, parts) in bySender) {
          val body = parts.joinToString("") { it.first }
          // The SMS centre's time is when the payment happened, but never trust a future clock.
          val ts = parts.minOf { it.second }.let { if (it in 1..now) it else now }
          if (CaptureFilter.checkSms(sender, body, settings.senderAllowlist) != CaptureFilter.Decision.ACCEPT) continue
          if (Outbox.get(context).add("sms", sender, null, body, ts) != null) stored = true
        }
        if (stored) CaptureSync.start(context)
      } finally {
        pending.finish()
      }
    }
  }
}

/**
 * Bank-app notifications (old BankNotificationListener). Only apps the
 * person picked; ongoing ones are skipped, and a group summary only when it
 * carries a payment. Text comes from every field bank apps use.
 */
class BankNotificationListener : NotificationListenerService() {
  override fun onNotificationPosted(sbn: StatusBarNotification?) {
    val n = sbn ?: return
    val pkg = n.packageName ?: return
    if (n.isOngoing) return
    val extras = n.notification.extras ?: return
    val parts = ArrayList<CharSequence?>()
    parts.add(extras.getCharSequence(Notification.EXTRA_TITLE))
    parts.add(extras.getCharSequence(Notification.EXTRA_BIG_TEXT))
    parts.add(extras.getCharSequence(Notification.EXTRA_TEXT))
    parts.add(extras.getCharSequence(Notification.EXTRA_SUB_TEXT))
    extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.let { parts.addAll(it) }
    @Suppress("DEPRECATION")
    extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.forEach { m -> (m as? Bundle)?.getCharSequence("text")?.let { parts.add(it) } }
    val text = NotificationText.join(parts)
    if (n.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0 && !CaptureFilter.hasMoneyKeyword(text)) return
    val now = System.currentTimeMillis()
    val postedAt = n.postTime.takeIf { it in 1..now } ?: now
    val context = applicationContext
    captureExecutor.execute {
      val settings = CaptureSettings(context)
      if (!settings.notificationEnabled) return@execute
      if (CaptureFilter.checkNotification(pkg, text, settings.bankApps) != CaptureFilter.Decision.ACCEPT) return@execute
      if (Outbox.get(context).add("notification", null, pkg, text, postedAt) != null) CaptureSync.start(context)
    }
  }
}
