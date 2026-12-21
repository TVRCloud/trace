package com.trace.app.widget

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

enum class TodayMode { LOADING, NO_DATA, DISCONNECTED, SETUP, SIGNED_OUT, REFRESH, MASKED, READY }

/** What is known besides the stored figures: set by the refresh (plain flags, no amounts). */
data class TodayStatus(
    /** The server said 401: the saved session is dead. */
    val signedOut: Boolean = false,
    /** A refresh is running (the "Updated" line says "Updating…"). */
    val updating: Boolean = false,
    /** A first refresh was asked for after placement and has not finished: the empty widget says "Loading". */
    val loading: Boolean = false,
)

/**
 * What the Today widget says. [note] is the line under the figure on every size; [compactNote] is what the small
 * sizes (2x1, 4x1) show instead once the figures are more than an hour old ("Updated 2:40 pm"). [updatedLine] is the
 * foot row of 2x2 and 4x2 (null where there is none). [strip] and [bar] are null where nothing is drawn.
 */
data class TodayView(
    val mode: TodayMode,
    val caption: String,
    val figure: String,
    val note: String,
    val compactNote: String,
    /** The figure is how much past today's amount: drawn in the expense colour. */
    val over: Boolean,
    val bar: TodayBar?,
    val strip: WeekStrip?,
    val weekNote: String,
    val updatedLine: String?,
    val description: String,
)

/**
 * Decides what the Today widget says. Pure: the clock and the zone come in as arguments, so every row of the hero
 * table and every privacy rule is covered by a unit test.
 *
 * Order matters and is the privacy rule: no data, disconnected, flags never told (fail closed), signed out, old
 * numbers (a stale week must not look live, masked or not), Hide balance (every amount "••••", the bars stay: they
 * show shape, not rupees), and only then the figures.
 */
object TodayPresenter {
    const val MASK = WidgetPrivacy.MASK
    const val HIDDEN_NOTE = "Amounts hidden"
    const val REFRESH_NOTE = "Open the app to refresh"
    const val SIGNED_OUT_NOTE = "Open Trace to sign in again"
    const val NOTHING_NOTE = "Nothing spent yet today"
    const val UPDATING = "Updating…"
    const val FRESH_MILLIS = 60L * 60 * 1000
    private val CLOCK = DateTimeFormatter.ofPattern("h:mm a", Locale.ENGLISH)

    fun present(
        state: SectionState<TodaySnapshot>,
        status: TodayStatus,
        nowMillis: Long,
        zone: ZoneId = ZoneId.systemDefault(),
    ): TodayView = when (state) {
        SectionState.NoData -> when {
            status.signedOut -> plain(TodayMode.SIGNED_OUT, "Today", "—", SIGNED_OUT_NOTE)
            status.loading -> plain(TodayMode.LOADING, "Today", "", "Loading")
            else -> plain(TodayMode.NO_DATA, "Today", "—", REFRESH_NOTE)
        }
        SectionState.Disconnected -> plain(TodayMode.DISCONNECTED, "Today", "Not connected", "Open the app to connect")
        is SectionState.Data -> fromSnapshot(state.value, status, nowMillis, zone)
    }

    /** "Updated 2:40 pm": the phone's local time, lowercase am/pm. */
    fun updatedText(updatedAtMillis: Long, zone: ZoneId): String =
        "Updated " + CLOCK.format(Instant.ofEpochMilli(updatedAtMillis).atZone(zone)).lowercase(Locale.ENGLISH)

    private fun fromSnapshot(s: TodaySnapshot, status: TodayStatus, now: Long, zone: ZoneId): TodayView {
        val left = s.leftTodayMinor
        val perDay = s.perDayMinor
        val plan = left != null && perDay != null
        val idleCaption = if (plan) "Left today" else "Spent today"
        if (s.flagsUnknown) return plain(TodayMode.SETUP, idleCaption, MASK, WidgetPrivacy.SETUP_NOTE)
        if (status.signedOut) return plain(TodayMode.SIGNED_OUT, idleCaption, "—", SIGNED_OUT_NOTE)
        if (WidgetPrivacy.stale(s.updatedAtMillis, now) || !isToday(s, now, zone)) {
            return plain(TodayMode.REFRESH, idleCaption, "—", REFRESH_NOTE)
        }

        val over = plan && left!! < 0
        val caption = when {
            over -> "Past today's amount"
            plan -> "Left today"
            else -> "Spent today"
        }
        val hidden = s.hidden
        fun money(v: Long) = if (hidden) MASK else WidgetMoney.format(v, s.currency, s.exponent)
        val figure = if (plan) money(Math.abs(left!!)) else money(s.spentTodayMinor)
        val note = when {
            hidden -> HIDDEN_NOTE
            s.spentTodayMinor == 0L -> NOTHING_NOTE
            plan -> "${money(s.spentTodayMinor)} spent of ${money(perDay!!)}"
            else -> "${money(s.spentMonthMinor)} this month"
        }
        val updated = updatedText(s.updatedAtMillis, zone)
        val old = now - s.updatedAtMillis > FRESH_MILLIS
        val under = TodayBars.underDays(s.week, perDay)
        val weekNote = under?.let { "Under on ${it.first} of ${it.second} days" }.orEmpty()
        val spoken = listOf(
            caption,
            if (hidden) "amounts hidden" else figure,
            if (hidden) "" else note,
            if (weekNote.isEmpty()) "" else "This week: " + weekNote.replaceFirstChar { it.lowercase() },
            updated,
        ).filter { it.isNotEmpty() }.joinToString(". ")
        return TodayView(
            mode = if (hidden) TodayMode.MASKED else TodayMode.READY,
            caption = caption,
            figure = figure,
            note = note,
            compactNote = if (old) updated else note,
            over = over && !hidden,
            bar = if (plan) TodayBars.today(perDay, left) else null,
            strip = TodayBars.strip(s.week, perDay, s.todayKey),
            weekNote = weekNote,
            updatedLine = if (status.updating) UPDATING else updated,
            description = spoken,
        )
    }

    /**
     * Whether the figures are for today. The server's "today" is in the account's time zone, the phone's may differ by
     * a day for some hours, so a key one day behind the phone's day still counts when the figures were fetched after
     * the phone's last local midnight. Two or more days behind, or fetched before that midnight, is yesterday's.
     */
    internal fun isToday(s: TodaySnapshot, now: Long, zone: ZoneId): Boolean {
        val local = LocalDate.ofInstant(Instant.ofEpochMilli(now), zone)
        val key = try {
            LocalDate.parse(s.todayKey)
        } catch (_: Exception) {
            return false
        }
        val behind = java.time.temporal.ChronoUnit.DAYS.between(key, local)
        if (behind <= 0) return true
        return behind == 1L && s.updatedAtMillis >= local.atStartOfDay(zone).toInstant().toEpochMilli()
    }

    private fun plain(mode: TodayMode, caption: String, figure: String, note: String) = TodayView(
        mode, caption, figure, note, note, false, null, null, "", null,
        listOf(caption, figure, note).filter { it.isNotEmpty() && it != "—" }.joinToString(". "),
    )
}
