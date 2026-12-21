package com.trace.app.widget

import android.content.Context

/** [SETUP]: Hide balance was never told to the widget (after an update, before the app opened): nothing is drawn. */
enum class WidgetMode { NO_DATA, DISCONNECTED, REFRESH, SETUP, MASKED, READY }

object WidgetFreshness {
    /** Numbers older than this (or from a clock set back by this much) say "Open the app to refresh". */
    const val STALE_MILLIS = 24L * 60 * 60 * 1000
}

/** The store of the removed Left today widget (`widget_snapshot`): an earlier install may still hold it, so it is deleted. */
object WidgetLegacy {
    fun wipe(context: Context) {
        context.applicationContext.getSharedPreferences("widget_snapshot", Context.MODE_PRIVATE).edit().clear().apply()
    }
}
