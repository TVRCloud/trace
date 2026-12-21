package com.trace.app

import android.app.NotificationManager
import android.content.Context
import androidx.work.WorkManager
import java.security.KeyStore

/** What the one-time clean-up can do; a fake in the unit test. */
interface CleanupOps {
    fun cancelWork(name: String)
    fun deletePrefs(name: String)
    fun deleteKeyAlias(alias: String)
    fun deleteChannel(id: String)
}

/**
 * Once after the Today widget upgrade (flag `cleanup.v44`; it also repeats the v0.21 steps, which are harmless to rerun): removes what the
 * deleted Spent and Left today widgets, the old background widget refresh and Alerts left on the phone. Every step is independent; the flag is set only when all of them ran.
 */
object UpgradeCleanup {
    internal val WORK = listOf("widget_refresh", "widget_refresh_now", "widget_refresh_midnight", "alerts_poll")
    internal val PREFS = listOf("widget_month", "alerts_state", "widget_snapshot")
    internal val KEY_ALIASES = listOf("widget_month_key", "widget_snapshot_key")
    internal val CHANNELS = listOf("alerts")

    private const val FLAG_FILE = "cleanup"
    private const val FLAG_KEY = "v44"

    /** Runs the clean-up on a background thread. Never throws. */
    fun start(context: Context) {
        val app = context.applicationContext
        Thread { run(app) }.start()
    }

    private fun run(app: Context) {
        val flag = app.getSharedPreferences(FLAG_FILE, Context.MODE_PRIVATE)
        if (flag.getBoolean(FLAG_KEY, false)) return
        if (clean(AndroidOps(app))) flag.edit().putBoolean(FLAG_KEY, true).apply()
    }

    /** True when every step worked. */
    internal fun clean(ops: CleanupOps): Boolean {
        var ok = true
        fun step(block: () -> Unit) {
            try {
                block()
            } catch (_: Exception) {
                ok = false
            }
        }
        WORK.forEach { step { ops.cancelWork(it) } }
        PREFS.forEach { step { ops.deletePrefs(it) } }
        KEY_ALIASES.forEach { step { ops.deleteKeyAlias(it) } }
        CHANNELS.forEach { step { ops.deleteChannel(it) } }
        return ok
    }

    private class AndroidOps(private val context: Context) : CleanupOps {
        override fun cancelWork(name: String) {
            WorkManager.getInstance(context).cancelUniqueWork(name)
        }

        override fun deletePrefs(name: String) {
            context.deleteSharedPreferences(name)
        }

        override fun deleteKeyAlias(alias: String) {
            val store = KeyStore.getInstance("AndroidKeyStore")
            store.load(null)
            if (store.containsAlias(alias)) store.deleteEntry(alias)
        }

        override fun deleteChannel(id: String) {
            (context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)?.deleteNotificationChannel(id)
        }
    }
}
