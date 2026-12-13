package com.trace.app.push

import android.content.Context
import android.content.Intent
import com.trace.app.MainActivity
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/**
 * A tap on a push notification opens the app with [ACTION_OPEN]. Android hands that intent to `MainActivity` before
 * Flutter is ready, so it waits here until Dart asks for it (on start, on each resume and when told by
 * `PushEventsApi.onOpened`). Dart opens the screen only after the app is unlocked and signed in, so the app lock always
 * comes first. Only the notification's id and its app route travel in the intent, never a title, body or amount.
 */
object PushLaunch {
    const val ACTION_OPEN = "com.trace.app.action.OPEN_NOTIFICATION"
    const val EXTRA_ID = "push_id"
    const val EXTRA_LINK = "push_link"

    @Volatile
    private var pending: PushOpened? = null

    /** What an intent says, or null when it is not a notification tap of ours (or is malformed). */
    fun parse(action: String?, id: String?, link: String?): PushOpened? {
        if (action != ACTION_OPEN) return null
        val cleanId = id?.trim().orEmpty()
        if (cleanId.isEmpty() || cleanId.length > 100) return null
        return PushOpened(id = cleanId, link = PushPayload.safeLink(link))
    }

    /** Remembers the tap an intent carries. True when it was one. */
    fun offer(intent: Intent?): Boolean {
        val opened = parse(intent?.action, intent?.getStringExtra(EXTRA_ID), intent?.getStringExtra(EXTRA_LINK)) ?: return false
        pending = opened
        return true
    }

    fun take(): PushOpened? {
        val p = pending
        pending = null
        return p
    }

    /** The intent a notification's tap carries. */
    fun intentFor(context: Context, message: PushMessage): Intent =
        Intent(context, MainActivity::class.java)
            .setAction(ACTION_OPEN)
            .putExtra(EXTRA_ID, message.id)
            .putExtra(EXTRA_LINK, message.link)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
}

/** Tells Dart a tap arrived while the app was running. */
object PushEvents {
    @Volatile var api: PushEventsApi? = null
    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    fun notifyOpened() {
        main.post {
            val a = api ?: return@post
            CoroutineScope(Dispatchers.Main).launch { runCatching { a.onOpened() } }
        }
    }
}
