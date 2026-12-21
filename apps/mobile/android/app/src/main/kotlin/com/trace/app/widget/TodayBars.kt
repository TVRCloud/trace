package com.trace.app.widget

import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale

/** How a day of the week strip is drawn: which drawable (colour) and how tall. */
enum class DayLook { PAST, TODAY, OVER, CLIPPED, FUTURE }

/** [level] is 0..[TodayBars.LEVELS] (the level-list drawables' step). */
data class DayBar(val level: Int, val look: DayLook, val letter: String, val today: Boolean = false)

/** The week strip. [showLine] is the allowance hairline, fixed at [TodayBars.LINE_LEVEL] of [TodayBars.LEVELS]. */
data class WeekStrip(val bars: List<DayBar>, val showLine: Boolean)

/** Today's thin bar: [percent] of today's amount used (100 when over), [over] picks the expense colour. */
data class TodayBar(val percent: Int, val over: Boolean)

/**
 * The bar rules of the Today widget. Pure. The allowance line sits at two thirds of the strip, so a day at today's
 * amount reaches the line, and a day at 1.5 times it or more fills the bar (and is flagged clipped). With no amount
 * there is no line and the bars scale to the week's largest day.
 */
object TodayBars {
    const val LEVELS = 12
    const val LINE_LEVEL = 8
    private const val CLIP_TIMES_PERCENT = 150

    fun strip(week: List<TodayDay>, perDayMinor: Long?, todayKey: String): WeekStrip {
        val limit = perDayMinor?.takeIf { it > 0 }
        val max = week.filter { !it.future }.maxOfOrNull { it.spentMinor } ?: 0L
        val bars = week.map { d ->
            val letter = letter(d.date)
            val spent = d.spentMinor.coerceAtLeast(0)
            val isToday = d.date == todayKey
            when {
                d.future -> DayBar(0, DayLook.FUTURE, letter)
                limit != null -> {
                    val level = if (spent == 0L) 0 else Math.round(spent.toDouble() / limit * LINE_LEVEL).toInt().coerceIn(1, LEVELS)
                    val look = when {
                        spent * 100 > limit * CLIP_TIMES_PERCENT -> DayLook.CLIPPED
                        spent > limit -> DayLook.OVER
                        isToday -> DayLook.TODAY
                        else -> DayLook.PAST
                    }
                    DayBar(if (look == DayLook.CLIPPED) LEVELS else level, look, letter, isToday)
                }
                else -> {
                    val level = if (spent == 0L || max == 0L) 0 else Math.round(spent.toDouble() / max * LEVELS).toInt().coerceIn(1, LEVELS)
                    DayBar(level, if (isToday) DayLook.TODAY else DayLook.PAST, letter, isToday)
                }
            }
        }
        return WeekStrip(bars, limit != null)
    }

    fun today(perDayMinor: Long?, leftMinor: Long?): TodayBar? {
        val limit = perDayMinor?.takeIf { it > 0 } ?: return null
        val left = leftMinor ?: return null
        return TodayBar(LimitBar.used(limit, left), left < 0)
    }

    /** "Under on N of M days": past days and today whose spend stayed at or under the daily amount. Null with no amount. */
    fun underDays(week: List<TodayDay>, perDayMinor: Long?): Pair<Int, Int>? {
        val limit = perDayMinor?.takeIf { it > 0 } ?: return null
        val counted = week.filter { !it.future }
        return counted.count { it.spentMinor <= limit } to counted.size
    }

    fun letter(date: String): String = try {
        LocalDate.parse(date).dayOfWeek.getDisplayName(TextStyle.NARROW, Locale.ENGLISH)
    } catch (_: Exception) {
        ""
    }
}
