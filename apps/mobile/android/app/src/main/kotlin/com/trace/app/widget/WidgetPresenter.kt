package com.trace.app.widget

/** What the store holds for the widget. */
sealed interface WidgetState {
    /** Nothing was ever written (just installed, or the app was never opened signed in). */
    data object NoData : WidgetState

    /** The phone was disconnected: the numbers were deleted. */
    data object Disconnected : WidgetState

    data class Data(val snapshot: WidgetSnapshot) : WidgetState
}

data class WidgetView(
    val mode: WidgetMode,
    val caption: String,
    val figure: String,
    val note: String,
    /** 0..100 of today's limit used, or null where there is no bar. */
    val percent: Int?,
    val level: BarLevel,
    /** Read by TalkBack for the whole widget. */
    val description: String,
)

/**
 * Decides what the widget says. Pure: the clock and the local day come in as arguments, so every privacy rule is
 * covered by a unit test.
 *
 * Order matters and is the privacy rule: no data and disconnected first, then flags never told (fail closed:
 * "Open the app once to set up"), then Hide balance (no amount at all, "Hidden by Hide balance"), then old numbers (older than a day, or a "left today" figure from an earlier day), and only then the
 * figure.
 */
object WidgetPresenter {
    const val STALE_MILLIS = WidgetFreshness.STALE_MILLIS

    fun present(state: WidgetState, nowMillis: Long, today: String): WidgetView = when (state) {
        WidgetState.NoData -> plain(WidgetMode.NO_DATA, "Left today", "Not set up", "Open the app to set up")
        WidgetState.Disconnected -> plain(WidgetMode.DISCONNECTED, "Left today", "Not connected", "Open the app to connect")
        is WidgetState.Data -> fromSnapshot(state.snapshot, nowMillis, today)
    }

    private fun fromSnapshot(s: WidgetSnapshot, now: Long, today: String): WidgetView {
        val leftMode = s.leftTodayMinor != null
        val caption = if (leftMode) "Left today" else "Spent this month"
        if (s.flagsUnknown) {
            return WidgetView(
                WidgetMode.SETUP, caption, WidgetPrivacy.MASK, WidgetPrivacy.SETUP_NOTE, null, BarLevel.NONE,
                "$caption, ${WidgetPrivacy.SETUP_NOTE}",
            )
        }
        if (s.hidden) {
            return WidgetView(
                WidgetMode.MASKED, caption, WidgetPrivacy.MASK, WidgetPrivacy.HIDDEN_NOTE, null, BarLevel.NONE,
                "$caption, ${WidgetPrivacy.HIDDEN_SPOKEN}",
            )
        }
        val age = now - s.updatedAtMillis
        if (age > STALE_MILLIS || age < -STALE_MILLIS) {
            return plain(WidgetMode.REFRESH, caption, "—", "Open the app to refresh")
        }
        if (leftMode && s.dayKey != today) {
            return plain(WidgetMode.REFRESH, caption, "—", "New day: open the app to refresh")
        }
        if (!leftMode) {
            val figure = WidgetMoney.format(s.spentMonthMinor, s.currency, s.exponent)
            return WidgetView(WidgetMode.READY, caption, figure, "", null, BarLevel.NONE, "$caption, $figure")
        }
        val left = requireNotNull(s.leftTodayMinor)
        val limit = s.dailyLimitMinor
        val over = left < 0
        val shownCaption = if (over) "Over today by" else caption
        val figure = WidgetMoney.format(Math.abs(left), s.currency, s.exponent)
        // The bar shows the share used, rounded; the colour compares exactly (no rounding up into amber).
        val bar = limit?.takeIf { it > 0 }
        val used = bar?.let { LimitBar.used(it, left) }
        val level = if (bar == null) BarLevel.NONE else LimitBar.level(bar, left, s.alertAtPercent)
        val note = if (limit != null) "of ${WidgetMoney.format(limit, s.currency, s.exponent)} a day" else ""
        val spoken = listOf(shownCaption, figure, note).filter { it.isNotEmpty() }.joinToString(", ")
        return WidgetView(WidgetMode.READY, shownCaption, figure, note, used, level, spoken)
    }

    private fun plain(mode: WidgetMode, caption: String, figure: String, note: String) = WidgetView(
        mode, caption, figure, note, null, BarLevel.NONE,
        listOf(caption, figure, note).filter { it.isNotEmpty() }.joinToString(", "),
    )
}
