package com.trace.app.widget

import android.content.Context

/**
 * The Today widget's plain status flags (no amounts, nothing secret): signed out after a 401, a refresh running, the
 * first refresh after placement not finished, and when the Updated row was last tapped. Behind an interface so the
 * refresh runs in plain JVM tests. [updating] and [loading] expire after [EXPIRES_MILLIS] (a job that died must not
 * leave "Updating…" on the widget for good).
 */
interface TodayFlags {
    var signedOut: Boolean
    var updating: Boolean
    var loading: Boolean

    /** When the Updated row was last tapped (millis), 0 for never. */
    var lastTapAt: Long

    fun status() = TodayStatus(signedOut, updating, loading)
    fun reset() {
        signedOut = false
        updating = false
        loading = false
    }

    /** True (and remembers [now]) unless a tap came less than [TAP_GAP_MILLIS] ago: the refresh broadcast is exported. */
    fun allowTap(now: Long): Boolean {
        if (now - lastTapAt in 0 until TAP_GAP_MILLIS) return false
        lastTapAt = now
        return true
    }

    companion object {
        const val EXPIRES_MILLIS = 2L * 60 * 1000
        const val TAP_GAP_MILLIS = 30L * 1000
    }
}

class PrefsTodayFlags(context: Context, private val clock: () -> Long = System::currentTimeMillis) : TodayFlags {
    private val prefs = context.applicationContext.getSharedPreferences("widget_today_flags", Context.MODE_PRIVATE)

    override var signedOut: Boolean
        get() = prefs.getBoolean("signedOut", false)
        set(v) = prefs.edit().putBoolean("signedOut", v).apply()
    override var updating: Boolean
        get() = since("updatingAt")
        set(v) = stamp("updatingAt", v)
    override var loading: Boolean
        get() = since("loadingAt")
        set(v) = stamp("loadingAt", v)
    override var lastTapAt: Long
        get() = prefs.getLong("tapAt", 0L)
        set(v) = prefs.edit().putLong("tapAt", v).apply()

    private fun since(key: String): Boolean {
        val at = prefs.getLong(key, 0L)
        return at > 0 && clock() - at in 0 until TodayFlags.EXPIRES_MILLIS
    }

    private fun stamp(key: String, on: Boolean) {
        prefs.edit().apply { if (on) putLong(key, clock()) else remove(key) }.apply()
    }
}
