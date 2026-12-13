package com.trace.app.widget

import android.content.Context
import com.trace.app.capture.KeystoreTextCipher

/** [SETUP]: Hide balance was never told to the widget (after an update, before the app opened): nothing is drawn. */
enum class WidgetMode { NO_DATA, DISCONNECTED, REFRESH, SETUP, MASKED, READY }

/** The colour of a limit bar: green, amber from the person's alert level, red when the limit is used up. */
enum class BarLevel { NONE, OK, WARN, OVER }

object WidgetFreshness {
    /** Numbers older than this (or from a clock set back by this much) say "Open the app to refresh". */
    const val STALE_MILLIS = 24L * 60 * 60 * 1000
}

/** The stores that are not a section store. */
object WidgetStores {
    /**
     * The old Left today numbers (no widget shows them any more; kept until the owner decides): only wiped, so nothing
     * of an earlier install outlives Disconnect or a different account.
     */
    fun leftToday(context: Context) = WidgetStore(PrefsBlobStore(context), KeystoreTextCipher("widget_snapshot_key"))
}
