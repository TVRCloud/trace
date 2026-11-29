package app.trace.money.alerts

import android.content.Intent

/**
 * A tapped alert notification opens the app with [ACTION_OPEN_ALERTS]. Android hands that intent to `MainActivity`
 * before Flutter is ready, so it waits here until Dart asks for it (once, on start and on each resume). Nothing
 * about the alert travels in the intent; the app opens its own Alerts screen after it is unlocked and signed in.
 */
object AlertsLaunch {
    const val ACTION_OPEN_ALERTS = "app.trace.money.action.OPEN_ALERTS"
    const val ACTION_ALERTS = "alerts"

    @Volatile
    private var pending: String? = null

    fun offer(intent: Intent?) {
        if (intent?.action == ACTION_OPEN_ALERTS) pending = ACTION_ALERTS
    }

    fun take(): String? {
        val a = pending
        pending = null
        return a
    }
}
