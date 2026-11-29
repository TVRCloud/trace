package app.trace.money.widget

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
        return age > WidgetPresenter.STALE_MILLIS || age < -WidgetPresenter.STALE_MILLIS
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

    // A title that already is the category ("Transfer", "Food") does not repeat it in the subtitle.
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

/** One of today's expenses as the Spent widget draws it. [amount] is the mask with Hide balance on. */
data class MonthRowView(val title: String, val subtitle: String, val amount: String, val description: String)

/** "Left today" on the Spent widget: [line] ("₹600 left today", "Over by ₹40"), [of] ("of ₹1,000 a day"), the bar. */
data class MonthLeftView(val line: String, val of: String, val percent: Int, val level: BarLevel, val description: String)

/** One day of the last-days strip: [level] 0..10 (the bar's height), [label] its weekday letter, [today] highlighted. */
data class MonthWeekBar(val level: Int, val label: String, val today: Boolean)

/**
 * What the Spent widget says. [note] is the quiet line under the figure ("₹45,678.00 this month"), empty where there
 * is none. The rest is for the taller sizes: [left] (null with no daily limit, or in a state without figures),
 * [rowsLabel] and [rows] (today's expenses), [rowsMessage] (words in place of the rows: "Nothing spent today"), [week].
 * [more] is what TalkBack adds for the taller sizes.
 */
data class MonthView(
    val mode: WidgetMode,
    val caption: String,
    val figure: String,
    val note: String,
    val description: String,
    val left: MonthLeftView? = null,
    val rowsLabel: String = "",
    val rows: List<MonthRowView> = emptyList(),
    val rowsMessage: String = "",
    val week: List<MonthWeekBar> = emptyList(),
    val more: String = "",
)

/** The bar rules of Left today, shared by the widgets that draw one. */
object LimitBar {
    /** The share of [limit] used, rounded, 0..100. */
    fun used(limit: Long, left: Long): Int = Math.round((limit - left) * 100.0 / limit).toInt().coerceIn(0, 100)

    /** Green, amber from the alert level, red when used up: compared exactly, no rounding up into amber. */
    fun level(limit: Long, left: Long, alertAtPercent: Int): BarLevel = when {
        left <= 0 -> BarLevel.OVER
        (limit - left) * 100 >= alertAtPercent.toLong() * limit -> BarLevel.WARN
        else -> BarLevel.OK
    }
}

/**
 * The Spent widget: today's spending big, this month's under it. Same order of checks as every widget: no data and
 * disconnected, then flags never told, then Hide balance (no amount), then old numbers, and only then the figures. On a new local
 * day the figure for today reads as zero (not yesterday's), and in a new month so does the month; the app writes the
 * real figures the next time Home refreshes. With no `spentTodayMinor` (an older server) the month is the figure.
 *
 * The taller sizes add what [MonthSnapshot] holds, under the same checks: with figures never told or stale nothing of
 * it is drawn; with Hide balance on the merchants stay and every amount is the mask (the bar and the strip show shape
 * only). The list says "Biggest today" only when the snapshot knows it holds all of today's expenses, else "Latest
 * today"; spent and left today are the server's figures, never a sum of the rows. A list that may be incomplete and is
 * empty says nothing (an empty list there could be wrong).
 */
object MonthPresenter {
    private const val TODAY = "Spent today"
    private const val MONTH = "Spent this month"
    const val NOTHING_TODAY = "Nothing spent today"
    const val BIGGEST = "Biggest today"
    const val LATEST = "Latest today"

    fun present(state: SectionState<MonthSnapshot>, nowMillis: Long, today: LocalDate): MonthView = when (state) {
        SectionState.NoData -> plain(WidgetMode.NO_DATA, TODAY, "Not set up", "Open the app to set up")
        SectionState.Disconnected -> plain(WidgetMode.DISCONNECTED, TODAY, "Not connected", "Open the app to connect")
        is SectionState.Data -> fromSnapshot(state.value, nowMillis, today)
    }

    private fun fromSnapshot(s: MonthSnapshot, now: Long, today: LocalDate): MonthView {
        val caption = if (s.spentTodayMinor != null) TODAY else MONTH
        if (s.flagsUnknown) {
            return MonthView(WidgetMode.SETUP, caption, WidgetPrivacy.MASK, WidgetPrivacy.SETUP_NOTE, "$caption, ${WidgetPrivacy.SETUP_NOTE}")
        }
        val sameDay = s.dayKey == today.toString()
        if (s.hidden) {
            // Old numbers draw nothing but the mask and the words, with Hide balance on or off.
            if (WidgetPrivacy.stale(s.updatedAtMillis, now)) {
                return MonthView(WidgetMode.MASKED, caption, WidgetPrivacy.MASK, WidgetPrivacy.HIDDEN_NOTE, "$caption, ${WidgetPrivacy.HIDDEN_SPOKEN}")
            }
            val left = if (sameDay) left(s, true) else null
            val rows = rows(s, sameDay, true)
            return MonthView(
                WidgetMode.MASKED, caption, WidgetPrivacy.MASK, WidgetPrivacy.HIDDEN_NOTE, "$caption, ${WidgetPrivacy.HIDDEN_SPOKEN}",
                left, rows.first, rows.second, rows.third, week(s, sameDay, today), more(left, rows.first, rows.second),
            )
        }
        if (WidgetPrivacy.stale(s.updatedAtMillis, now)) {
            return plain(WidgetMode.REFRESH, caption, "—", "Open the app to refresh")
        }
        val sameMonth = s.monthKey == today.format(DateTimeFormatter.ofPattern("yyyy-MM"))
        val month = if (sameMonth) s.spentMonthMinor else 0L
        val monthText = WidgetMoney.format(month, s.currency, s.exponent)
        val left = left(s, sameDay)
        val rows = rows(s, sameDay, false)
        val week = week(s, sameDay, today)
        val more = more(left, rows.first, rows.second)
        if (s.spentTodayMinor == null) {
            return MonthView(WidgetMode.READY, MONTH, monthText, "", "$MONTH, $monthText", left, rows.first, rows.second, rows.third, week, more)
        }
        val todayText = WidgetMoney.format(if (sameDay) s.spentTodayMinor else 0L, s.currency, s.exponent)
        val note = "$monthText this month"
        return MonthView(WidgetMode.READY, TODAY, todayText, note, "$TODAY, $todayText, $note", left, rows.first, rows.second, rows.third, week, more)
    }

    /** Left today under the limit, from the day it was written; on a later day nothing is spent yet, so all of the limit is left. */
    private fun left(s: MonthSnapshot, sameDay: Boolean): MonthLeftView? {
        val limit = s.dailyLimitMinor?.takeIf { it > 0 } ?: return null
        val written = s.leftTodayMinor ?: return null
        val left = if (sameDay) written else limit
        val level = LimitBar.level(limit, left, s.alertAtPercent)
        val used = LimitBar.used(limit, left)
        val masked = s.hidden
        val figure = if (masked) WidgetPrivacy.MASK else WidgetMoney.format(Math.abs(left), s.currency, s.exponent)
        val line = if (left < 0) "Over by $figure" else if (masked) "Left today $figure" else "$figure left today"
        val of = if (masked) "" else "of ${WidgetMoney.format(limit, s.currency, s.exponent)} a day"
        val spoken = if (masked) "Left today, amount hidden" else listOf(line, of).filter { it.isNotEmpty() }.joinToString(", ")
        return MonthLeftView(line, of, used, level, spoken)
    }

    /** (label, rows, message). Today's rows belong to the day they were written on, so a later day has none. */
    private fun rows(s: MonthSnapshot, sameDay: Boolean, masked: Boolean): Triple<String, List<MonthRowView>, String> {
        val label = if (s.rowsComplete) BIGGEST else LATEST
        val rows = if (sameDay) s.rows else emptyList()
        if (rows.isEmpty()) {
            // Only a list known to be complete, with nothing spent, can say so. Home's own figure agrees (or is absent).
            val nothing = sameDay.not() || (s.rowsComplete && (s.spentTodayMinor ?: 0L) == 0L)
            return Triple(label, emptyList(), if (nothing) NOTHING_TODAY else "")
        }
        val views = rows.map { r ->
            val amount = if (masked) WidgetPrivacy.MASK else WidgetMoney.format(r.amountMinor, s.currency, s.exponent)
            val spoken = if (masked) "amount hidden" else amount
            val sub = if (r.category.equals(r.title, ignoreCase = true)) "" else r.category
            MonthRowView(r.title, sub, amount, "${r.title}, $spoken")
        }
        return Triple(label, views, "")
    }

    private fun week(s: MonthSnapshot, sameDay: Boolean, today: LocalDate): List<MonthWeekBar> {
        if (!sameDay || s.week.size < 2) return emptyList()
        val top = s.week.maxOrNull() ?: 0L
        val n = s.week.size
        return s.week.mapIndexed { i, v ->
            val level = if (v <= 0 || top <= 0) 0 else Math.ceil(v * 10.0 / top).toInt().coerceIn(1, 10)
            val day = today.minusDays((n - 1 - i).toLong())
            MonthWeekBar(level, day.dayOfWeek.getDisplayName(TextStyle.NARROW, Locale.ENGLISH), i == n - 1)
        }
    }

    private fun more(left: MonthLeftView?, label: String, rows: List<MonthRowView>): String {
        val parts = mutableListOf<String>()
        if (left != null) parts.add(left.description)
        if (rows.isNotEmpty()) parts.add("$label: " + rows.take(3).joinToString("; ") { it.description })
        return parts.joinToString(". ")
    }

    private fun plain(mode: WidgetMode, caption: String, figure: String, note: String) = MonthView(
        mode, caption, figure, note,
        listOf(caption, figure, note).filter { it.isNotEmpty() }.joinToString(", "),
    )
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
 * 320dp wide (about four columns) and 80dp tall. Spent shows this month under the figure from 80dp tall. Recent activity drops each
 * row's icon and puts the amount under the merchant below 200dp wide (about two columns).
 */
object WidgetSizing {
    const val QUICK_LABELS_FROM_DP = 320
    const val QUICK_LABELS_FROM_HEIGHT_DP = 80
    const val SPENT_NOTE_FROM_DP = 80
    const val RECENT_ROOMY_FROM_DP = 200

    /** Spent tiers (see [SpentTier]): the height, as [heightDp] gives it and as the text scale allows (see [spentTier]). */
    const val SPENT_TIER2_FROM_DP = 150
    const val SPENT_TIER4_FROM_DP = 360
    const val SPENT_WIDE_FROM_DP = 250

    /**
     * The height the widget has on screen. A portrait phone gets it as OPTION_APPWIDGET_MAX_HEIGHT; MIN_HEIGHT is the
     * landscape figure (about 43dp for one row where the row really is about 95dp), too small to judge room by.
     */
    fun heightDp(options: android.os.Bundle): Int {
        val max = options.getInt(android.appwidget.AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
        return if (max > 0) max else options.getInt(android.appwidget.AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
    }

    fun quickAddShowsLabels(minWidthDp: Int, minHeightDp: Int): Boolean =
        minWidthDp >= QUICK_LABELS_FROM_DP && minHeightDp >= QUICK_LABELS_FROM_HEIGHT_DP

    /** The Spent widget has a line for this month under the figure from about 80dp tall; a slimmer row shows the figure alone. */
    fun spentShowsMonth(minHeightDp: Int): Boolean = minHeightDp >= SPENT_NOTE_FROM_DP

    /** Recent activity rows with the kind icon and the amount on the right need about three columns. */
    fun recentIsRoomy(minWidthDp: Int): Boolean = minWidthDp >= RECENT_ROOMY_FROM_DP

    /**
     * Which Spent layout fits. The room is judged with the text scale taken out: at 200% text the same dp holds half
     * the lines, so a widget that has room for the second tier at 100% has only the first at 200%.
     */
    fun spentTier(widthDp: Int, heightDp: Int, fontScale: Float = 1f): SpentTier {
        val room = heightDp / maxOf(1f, fontScale)
        return when {
            room >= SPENT_TIER4_FROM_DP -> SpentTier.FOUR
            room >= SPENT_TIER2_FROM_DP -> if (widthDp >= SPENT_WIDE_FROM_DP) SpentTier.THREE else SpentTier.TWO
            else -> SpentTier.ONE
        }
    }

    /** How many of today's expenses a stacked tier shows, from the room it has (the wide tier lists beside the figure). */
    fun spentRows(tier: SpentTier, heightDp: Int, fontScale: Float = 1f): Int {
        val room = heightDp / maxOf(1f, fontScale)
        return when (tier) {
            SpentTier.TWO -> if (room >= 270) 4 else if (room >= 200) 3 else 2
            SpentTier.THREE -> if (room >= 250) 5 else if (room >= 200) 4 else 3
            else -> 0
        }
    }
}

/** The Spent widget's layouts, from the smallest: the figure alone (or with this month), the story against the limit, a trend beside the biggest expenses, and everything with a list that scrolls. */
enum class SpentTier(val number: Int) { ONE(1), TWO(2), THREE(3), FOUR(4) }
