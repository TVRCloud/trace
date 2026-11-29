package app.trace.money.widget

/** One of today's expenses on the Spent widget. [amountMinor] is positive. */
data class MonthRow(val title: String, val category: String, val amountMinor: Long)

/**
 * What the "Spent" widget draws (the class names `Month*` were kept when it replaced "This month"), written by the app
 * from Home data. [spentTodayMinor] is `spendLimit.today.spent` of `GET /home`, the same figure "Left today" counts
 * (this local day's expenses; recurring payments, the limit's excluded categories and transfers are not in it); null
 * when the server sends no `spendLimit`, then only [spentMonthMinor] shows. [dayKey] is the phone's local day
 * (yyyy-MM-dd) and [monthKey] the local month (yyyy-MM) the numbers were written on, so yesterday's figure is never
 * shown as today's.
 *
 * The taller sizes read more: [leftTodayMinor], [dailyLimitMinor] and [alertAtPercent] are what Left today holds (null
 * with no daily limit, or while it is paused); [rows] are today's expenses (at most [MAX_ROWS], from Home's newest
 * transactions, so not always all of them): [rowsComplete] says they are all of today's, which lets the widget call
 * them "Biggest today" (then they are biggest first) instead of "Latest today" (newest first). [week] is the expense of
 * each of the last days of this month up to [dayKey] (oldest first, at most 7, empty when not fetched: it costs one
 * extra request that is made only while a large Spent widget is placed).
 *
 * Text codec version `m4` (`m3` had none of these and reads as no data until the app or the job writes again); the
 * header is one line, then one line per row with the free text percent-escaped. [flagsUnknown] as in [WidgetSnapshot].
 */
data class MonthSnapshot(
    val spentTodayMinor: Long?,
    val spentMonthMinor: Long,
    val currency: String,
    val exponent: Int,
    val updatedAtMillis: Long,
    val dayKey: String,
    val monthKey: String,
    val hidden: Boolean,
    val flagsUnknown: Boolean = false,
    val leftTodayMinor: Long? = null,
    val dailyLimitMinor: Long? = null,
    val alertAtPercent: Int = 80,
    val rows: List<MonthRow> = emptyList(),
    val rowsComplete: Boolean = false,
    val week: List<Long> = emptyList(),
) {
    fun encode(): String {
        val head = listOf(
            VERSION,
            spentTodayMinor?.toString().orEmpty(),
            spentMonthMinor.toString(),
            currency,
            exponent.toString(),
            updatedAtMillis.toString(),
            dayKey,
            monthKey,
            if (hidden) "1" else "0",
            if (flagsUnknown) "1" else "0",
            leftTodayMinor?.toString().orEmpty(),
            dailyLimitMinor?.toString().orEmpty(),
            alertAtPercent.toString(),
            if (rowsComplete) "1" else "0",
            week.joinToString(","),
        ).joinToString(SEP)
        val lines = rows.map { listOf(escapeField(it.title), escapeField(it.category), it.amountMinor.toString()).joinToString(SEP) }
        return (listOf(head) + lines).joinToString("\n")
    }

    fun withFlags(hidden: Boolean): MonthSnapshot = copy(hidden = hidden, flagsUnknown = false)

    companion object {
        const val VERSION = "m4"
        const val MAX_ROWS = 20
        const val MAX_WEEK = 7
        private const val SEP = "|"
        private val DAY = Regex("^\\d{4}-\\d{2}-\\d{2}$")
        private val MONTH = Regex("^\\d{4}-\\d{2}$")
        private val CURRENCY = Regex("^[A-Z]{3}$")

        fun decode(text: String?): MonthSnapshot? {
            if (text == null) return null
            val lines = text.split("\n")
            val p = lines.first().split(SEP)
            if (p.size != 15 || p[0] != VERSION || lines.size - 1 > MAX_ROWS) return null
            return try {
                val today = p[1].takeIf { it.isNotEmpty() }?.toLong()
                val exponent = p[4].toInt()
                if (!CURRENCY.matches(p[3]) || !DAY.matches(p[6]) || !MONTH.matches(p[7]) || exponent !in 0..3) return null
                if (p[8] !in setOf("0", "1") || p[9] !in setOf("0", "1") || p[13] !in setOf("0", "1")) return null
                val week = if (p[14].isEmpty()) emptyList() else p[14].split(",").map { it.toLong() }
                if (week.size > MAX_WEEK || week.any { it < 0 }) return null
                val rows = lines.drop(1).map { line ->
                    val r = line.split(SEP)
                    if (r.size != 3) return null
                    MonthRow(unescapeField(r[0]), unescapeField(r[1]), r[2].toLong())
                }
                MonthSnapshot(
                    today, p[2].toLong(), p[3], exponent, p[5].toLong(), p[6], p[7], p[8] == "1", p[9] == "1",
                    p[10].takeIf { it.isNotEmpty() }?.toLong(), p[11].takeIf { it.isNotEmpty() }?.toLong(),
                    p[12].toInt(), rows, p[13] == "1", week,
                )
            } catch (_: IllegalArgumentException) {
                null // NumberFormatException and a bad percent escape
            }
        }
    }
}
