package com.trace.app.widget

/**
 * The figures the Today widget draws, written by the app (Pigeon `updateToday`) or by the background refresh
 * ([TodayRefresh]). Raw numbers only: [TodayPresenter] picks the words. Amounts are minor units of [currency], which has
 * [exponent] digits after the point. [week] is this week's seven days from the person's week start. [hidden] is Hide
 * balance (the app lock does not hide amounts); [flagsUnknown] is set when the refresh ran before the app ever told the
 * flag (the widget then fails closed). One text blob, version `t1`; no JSON, unit tests run on a plain JVM.
 */
data class TodaySnapshot(
    val leftTodayMinor: Long?,
    val perDayMinor: Long?,
    val spentTodayMinor: Long,
    val spentMonthMinor: Long,
    val week: List<TodayDay>,
    val todayKey: String,
    val currency: String,
    val exponent: Int,
    val updatedAtMillis: Long,
    val hidden: Boolean,
    val flagsUnknown: Boolean = false,
) {
    fun encode(): String = listOf(
        VERSION,
        leftTodayMinor?.toString().orEmpty(),
        perDayMinor?.toString().orEmpty(),
        spentTodayMinor.toString(),
        spentMonthMinor.toString(),
        week.joinToString(",") { it.date },
        week.joinToString(",") { it.spentMinor.toString() },
        week.joinToString(",") { if (it.future) "1" else "0" },
        todayKey,
        currency,
        exponent.toString(),
        updatedAtMillis.toString(),
        if (hidden) "1" else "0",
        if (flagsUnknown) "1" else "0",
    ).joinToString(SEP)

    /** The app told the flag: it is known from now on. */
    fun withFlags(hidden: Boolean): TodaySnapshot = copy(hidden = hidden, flagsUnknown = false)

    companion object {
        const val VERSION = "t1"
        private const val SEP = "|"
        private val DAY = Regex("^\\d{4}-\\d{2}-\\d{2}$")
        private val CURRENCY = Regex("^[A-Z]{3}$")

        /** Null for anything this build did not write: the widget then says "Open the app to refresh". */
        fun decode(text: String?): TodaySnapshot? {
            if (text == null) return null
            val p = text.split(SEP)
            if (p.size != 14 || p[0] != VERSION) return null
            return try {
                val dates = p[5].split(",")
                val spent = p[6].split(",").map { it.toLong() }
                val future = p[7].split(",")
                if (dates.size != 7 || spent.size != 7 || future.size != 7) return null
                if (dates.any { !DAY.matches(it) } || future.any { it != "0" && it != "1" }) return null
                val exponent = p[10].toInt()
                if (!DAY.matches(p[8]) || !CURRENCY.matches(p[9]) || exponent !in 0..3) return null
                if (p[12] !in setOf("0", "1") || p[13] !in setOf("0", "1")) return null
                TodaySnapshot(
                    leftTodayMinor = p[1].takeIf { it.isNotEmpty() }?.toLong(),
                    perDayMinor = p[2].takeIf { it.isNotEmpty() }?.toLong(),
                    spentTodayMinor = p[3].toLong(),
                    spentMonthMinor = p[4].toLong(),
                    week = dates.indices.map { TodayDay(dates[it], spent[it], future[it] == "1") },
                    todayKey = p[8],
                    currency = p[9],
                    exponent = exponent,
                    updatedAtMillis = p[11].toLong(),
                    hidden = p[12] == "1",
                    flagsUnknown = p[13] == "1",
                )
            } catch (_: NumberFormatException) {
                null
            }
        }
    }
}

data class TodayDay(val date: String, val spentMinor: Long, val future: Boolean)
