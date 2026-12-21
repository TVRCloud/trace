package com.trace.app.widget

import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale

/**
 * The privacy and freshness rules every widget shares, in one place. The order the presenters apply them in is the
 * rule: no data and disconnected first, then flags never told (fail closed), then Hide balance (no amount at all),
 * then old numbers. Only Hide balance hides amounts: the app lock does not (a widget exists to be read without opening
 * the app).
 */
object WidgetPrivacy {
    const val MASK = "••••"
    const val HIDDEN_NOTE = "Hidden by Hide balance"
    const val HIDDEN_SPOKEN = "hidden by Hide balance. Open the app to view."
    const val SETUP_NOTE = "Open the app once to set up"

    /** Numbers older than a day, or stamped in the future (a clock set back), are not drawn. */
    fun stale(updatedAtMillis: Long, nowMillis: Long): Boolean {
        val age = nowMillis - updatedAtMillis
        return age > WidgetFreshness.STALE_MILLIS || age < -WidgetFreshness.STALE_MILLIS
    }
}

/** How an amount row is coloured: expense in the ink colour, income green, transfers quiet. */
enum class AmountTone { EXPENSE, INCOME, TRANSFER, MASKED }

data class RecentItem(
    val title: String,
    val subtitle: String,
    val amount: String,
    val tone: AmountTone,
    /** `expense`, `income` or `transfer`: picks the row's icon. Kept when masked (the merchant is shown too); it carries no figure. */
    val kind: String,
    /** Read by TalkBack for the whole row. */
    val description: String,
)

data class RecentView(
    val mode: WidgetMode,
    val items: List<RecentItem>,
    /** What the list area says when there are no rows (no data, disconnected, stale, nothing yet). */
    val message: String,
    val description: String,
)

object RecentPresenter {
    const val TITLE = "Recent activity"

    fun present(state: SectionState<RecentSnapshot>, nowMillis: Long, today: LocalDate): RecentView = when (state) {
        SectionState.NoData -> message(WidgetMode.NO_DATA, "Open the app to set up the widget")
        SectionState.Disconnected -> message(WidgetMode.DISCONNECTED, "Not connected. Open the app to connect")
        is SectionState.Data -> fromSnapshot(state.value, nowMillis, today)
    }

    private fun fromSnapshot(s: RecentSnapshot, now: Long, today: LocalDate): RecentView {
        // Never told Hide balance: nothing at all, not even the merchants.
        if (s.flagsUnknown) return message(WidgetMode.SETUP, WidgetPrivacy.SETUP_NOTE)
        val masked = s.hidden
        // Old rows are not drawn, masked or not (a day-old list says nothing about "recent"). Fresh masked rows keep
        // the merchant and the day (the person chose to hide amounts, not purchases) but no figure.
        if (WidgetPrivacy.stale(s.updatedAtMillis, now)) {
            return message(WidgetMode.REFRESH, "Open the app to refresh")
        }
        if (s.rows.isEmpty()) return message(if (masked) WidgetMode.MASKED else WidgetMode.READY, "No transactions yet")
        val items = s.rows.take(RecentSnapshot.MAX_ROWS).map { item(it, s, masked, today) }
        return RecentView(if (masked) WidgetMode.MASKED else WidgetMode.READY, items, "", if (masked) "$TITLE. Amounts ${WidgetPrivacy.HIDDEN_SPOKEN}" else TITLE)
    }

    private fun item(r: RecentRow, s: RecentSnapshot, masked: Boolean, today: LocalDate): RecentItem {
        val day = WidgetDays.label(r.dayKey, today)
        val subtitle = listOf(categoryName(r), day).filter { it.isNotEmpty() }.joinToString(" · ")
        val sign = when (r.kind) {
            "income" -> "+"
            "expense" -> "-"
            else -> ""
        }
        val figure = sign + WidgetMoney.format(r.amountMinor, s.currency, s.exponent)
        val tone = when {
            masked -> AmountTone.MASKED
            r.kind == "income" -> AmountTone.INCOME
            r.kind == "transfer" -> AmountTone.TRANSFER
            else -> AmountTone.EXPENSE
        }
        val shown = if (masked) WidgetPrivacy.MASK else figure
        val spokenAmount = if (masked) "amount hidden" else figure
        return RecentItem(r.title, subtitle, shown, tone, r.kind, "${r.title}, $subtitle, $spokenAmount")
    }

    // A title that already is the category ("Moved", "Food") does not repeat it in the subtitle.
    private fun categoryName(r: RecentRow): String = if (r.category.equals(r.title, ignoreCase = true)) "" else r.category

    private fun message(mode: WidgetMode, text: String) = RecentView(mode, emptyList(), text, "$TITLE. $text")
}

/** "Today", "Yesterday", a weekday within the last week, else "12 Oct". Pure: today comes in. */
object WidgetDays {
    private val SHORT = DateTimeFormatter.ofPattern("d MMM", Locale.ENGLISH)

    fun label(dayKey: String, today: LocalDate): String {
        val day = try {
            LocalDate.parse(dayKey)
        } catch (_: Exception) {
            return ""
        }
        val ago = java.time.temporal.ChronoUnit.DAYS.between(day, today)
        return when {
            ago == 0L -> "Today"
            ago == 1L -> "Yesterday"
            ago in 2..6 -> day.dayOfWeek.getDisplayName(TextStyle.SHORT, Locale.ENGLISH)
            else -> day.format(SHORT)
        }
    }
}

/** The share of a daily amount used, for the Today widget's bar. */
object LimitBar {
    /** The share of [limit] used, rounded, 0..100. */
    fun used(limit: Long, left: Long): Int = Math.round((limit - left) * 100.0 / limit).toInt().coerceIn(0, 100)
}

/** What the Quick add widget shows: three buttons, or a Connect prompt after Disconnect. No numbers, so no masking. */
data class QuickAddView(val connected: Boolean, val description: String)

object QuickAddPresenter {
    fun present(disconnected: Boolean): QuickAddView = if (disconnected) {
        QuickAddView(false, "Not connected. Open the app to connect")
    } else {
        QuickAddView(true, "Quick add: expense, income or transfer")
    }
}

/**
 * Layout choices from the room the launcher gave (dp, as `AppWidgetManager` reports it; n cells are about
 * 70n - 30). Quick add is three round icon buttons (each a 48dp target) until there is room for labelled chips: from
 * 320dp wide (about four columns) and 80dp tall. Recent activity drops each
 * row's icon and puts the amount under the merchant below 200dp wide (about two columns).
 */
object WidgetSizing {
    const val QUICK_LABELS_FROM_DP = 320
    const val QUICK_LABELS_FROM_HEIGHT_DP = 80
    const val RECENT_ROOMY_FROM_DP = 200

    /**
     * The height the widget has on screen. A portrait phone gets it as OPTION_APPWIDGET_MAX_HEIGHT; MIN_HEIGHT is the
     * landscape figure (about 43dp for one row where the row really is about 95dp), too small to judge room by.
     */
    fun heightDp(options: android.os.Bundle): Int {
        val max = options.getInt(android.appwidget.AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
        return if (max > 0) max else options.getInt(android.appwidget.AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
    }

    const val TODAY_WIDE_FROM_DP = 220
    const val TODAY_TALL_FROM_DP = 170
    const val TODAY_BAR_MIN_HEIGHT_DP = 92
    const val TODAY_NARROW_DP = 90

    /**
     * The room the widget has right now, for launchers before Android 12 (which have no per-size layouts): the portrait
     * pair is MIN_WIDTH and MAX_HEIGHT, the landscape pair MAX_WIDTH and MIN_HEIGHT. 0 when unknown.
     */
    fun currentDp(options: android.os.Bundle, landscape: Boolean): Pair<Int, Int> {
        val w = if (landscape) android.appwidget.AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH else android.appwidget.AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH
        val h = if (landscape) android.appwidget.AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT else android.appwidget.AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT
        return options.getInt(w, 0) to options.getInt(h, 0)
    }

    /** Today: 2x1 by default, 4x1 from about four columns, taller from about two rows (n cells are about 70n - 30 dp). */
    fun todaySize(minWidthDp: Int, heightDp: Int): TodaySize {
        val wide = minWidthDp >= TODAY_WIDE_FROM_DP
        val tall = heightDp >= TODAY_TALL_FROM_DP
        return when {
            wide && tall -> TodaySize.WIDE_TALL
            wide -> TodaySize.WIDE
            tall -> TodaySize.SQUARE
            else -> TodaySize.SMALL
        }
    }

    /** The 2x1's 4dp bar drops out when there is too little height for it (large text, a short cell, an unknown height). */
    fun todayShowsBar(heightDp: Int): Boolean = heightDp >= TODAY_BAR_MIN_HEIGHT_DP

    fun quickAddShowsLabels(minWidthDp: Int, minHeightDp: Int): Boolean =
        minWidthDp >= QUICK_LABELS_FROM_DP && minHeightDp >= QUICK_LABELS_FROM_HEIGHT_DP

    /** Recent activity rows with the kind icon and the amount on the right need about three columns. */
    fun recentIsRoomy(minWidthDp: Int): Boolean = minWidthDp >= RECENT_ROOMY_FROM_DP
}

enum class TodaySize { SMALL, SQUARE, WIDE, WIDE_TALL }
