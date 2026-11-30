package com.trace.smsparser

import java.time.LocalDate

// Date handling for bank messages (mirrors dates.ts). Indian banks write dates in local time (IST, UTC+05:30) with
// no zone, in many shapes: "26-09-26", "26/09/2026", "26 Sep 2026", "26-Sep-26", "26Sep26", "2026-09-26". Most include
// no time of day, so the time is taken from when the phone received the message.

private const val IST_OFFSET_MS = 19_800_000L // 5.5 hours
private val MONTHS = listOf("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec")
const val MONTH_PATTERN = "Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec"

data class ParsedDate(val date: Long, val hasTime: Boolean)

private fun fullYear(y: Int) = if (y < 100) 2000 + y else y

private fun daysFromCivil(year: Int, month: Int, day: Int): Long = LocalDate.of(year, month, day).toEpochDay()

/** JavaScript's Date.UTC: a month or day out of range rolls over into the next. */
private fun utcMs(year: Int, monthIndex: Int, day: Int, hours: Int, minutes: Int): Long {
    val y = year + Math.floorDiv(monthIndex, 12)
    val m = Math.floorMod(monthIndex, 12)
    val days = daysFromCivil(y, m + 1, 1) + (day - 1)
    return days * 86_400_000L + hours * 3_600_000L + minutes * 60_000L
}

/** Wall-clock IST components to a real instant (epoch ms). */
fun istToDate(year: Int, monthIndex: Int, day: Int, hours: Int = 12, minutes: Int = 0): Long =
    utcMs(year, monthIndex, day, hours, minutes) - IST_OFFSET_MS

/** The IST calendar day of an instant, as "yyyy-mm-dd". */
fun istDayKey(ms: Long): String = LocalDate.ofEpochDay(Math.floorDiv(ms + IST_OFFSET_MS, 86_400_000L)).toString()

private fun istClock(ms: Long): Pair<Int, Int> {
    val dayMs = Math.floorMod(ms + IST_OFFSET_MS, 86_400_000L)
    return Pair((dayMs / 3_600_000L).toInt(), ((dayMs % 3_600_000L) / 60_000L).toInt())
}

private fun validDay(y: Int, m: Int, d: Int): Boolean {
    if (m < 0 || m > 11 || d < 1 || d > 31) return false
    return d <= LocalDate.of(y, m + 1, 1).lengthOfMonth()
}

private val TIME = ri("""\b(\d{1,2}):(\d{2})(?::\d{2})?\s*(AM|PM|am|pm)?\b""")

private fun findTime(text: String): Pair<Int, Int>? {
    val match = TIME.find(text) ?: return null
    var hours = match.g(1)!!.toInt()
    val minutes = match.g(2)!!.toInt()
    val meridiem = match.g(3)?.lowercase()
    if (meridiem == "pm" && hours < 12) hours += 12
    if (meridiem == "am" && hours == 12) hours = 0
    if (hours > 23 || minutes > 59) return null
    return Pair(hours, minutes)
}

private data class Cal(val y: Int, val m: Int, val d: Int)

private val ISO_DATE = rx("""\b(20\d{2})-(\d{1,2})-(\d{1,2})\b""")
private val NAMED_MONTH_DATE = ri("""\b(\d{1,2})[\s-]?($MONTH_PATTERN)[a-z]*[\s,-]?(\d{2,4})\b""")
private val DAY_FIRST_DATE = rx("""\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})\b""")

private fun findCalendarDate(text: String): Cal? {
    // 2026-09-26
    ISO_DATE.find(text)?.let { return Cal(it.g(1)!!.toInt(), it.g(2)!!.toInt() - 1, it.g(3)!!.toInt()) }
    // 26 Sep 2026 / 26-Sep-26 / 26Sep26 / 26-SEP-2026
    NAMED_MONTH_DATE.find(text)?.let {
        val m = MONTHS.indexOf(it.g(2)!!.slice(0, 3).lowercase())
        return Cal(fullYear(it.g(3)!!.toInt()), m, it.g(1)!!.toInt())
    }
    // 26-09-26 / 26/09/2026 / 26.09.26 (Indian day-first order)
    DAY_FIRST_DATE.find(text)?.let { return Cal(fullYear(it.g(3)!!.toInt()), it.g(2)!!.toInt() - 1, it.g(1)!!.toInt()) }
    return null
}

/**
 * The payment's date from the message, in IST. Without a time in the text, the time comes from receivedAt when it
 * falls on the same IST day, otherwise noon IST. hasTime is true only when the message itself states the time.
 * Returns null when no valid date is found.
 */
fun parseMessageDate(text: String, receivedAt: Long): ParsedDate? {
    val cal = findCalendarDate(text)
    if (cal == null || !validDay(cal.y, cal.m, cal.d)) return null

    val time = findTime(text)
    if (time != null) return ParsedDate(istToDate(cal.y, cal.m, cal.d, time.first, time.second), true)

    val dayKey = String.format(java.util.Locale.ROOT, "%04d-%02d-%02d", cal.y, cal.m + 1, cal.d)
    if (istDayKey(receivedAt) == dayKey) {
        val (hours, minutes) = istClock(receivedAt)
        return ParsedDate(istToDate(cal.y, cal.m, cal.d, hours, minutes), false)
    }
    return ParsedDate(istToDate(cal.y, cal.m, cal.d), false)
}
