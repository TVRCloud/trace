package app.trace.money.widget

/**
 * The few numbers the home screen widget draws, written by the app whenever Home data comes from the server.
 * Amounts are minor units (paise, cents, yen) of [currency], which has [exponent] digits after the point. [hidden] is the
 * person's Hide balance choice: while it is on the widget shows no amounts. The app lock does not hide them. [flagsUnknown] is set by the background refresh when it was never told Hide balance (an update, the app not opened yet): the widget then fails closed and asks for one app launch. [dayKey] is the phone's local day
 * (yyyy-MM-dd) the numbers were written on, so a "left today" figure is not shown on the next day.
 */
data class WidgetSnapshot(
    val leftTodayMinor: Long?,
    val dailyLimitMinor: Long?,
    val spentMonthMinor: Long,
    val currency: String,
    val exponent: Int,
    val alertAtPercent: Int,
    val updatedAtMillis: Long,
    val dayKey: String,
    val hidden: Boolean,
    val flagsUnknown: Boolean = false,
) {
    /** One line of text. No JSON: the unit tests run on a plain JVM where `org.json` is only a stub. */
    fun encode(): String = listOf(
        VERSION,
        leftTodayMinor?.toString().orEmpty(),
        dailyLimitMinor?.toString().orEmpty(),
        spentMonthMinor.toString(),
        currency,
        exponent.toString(),
        alertAtPercent.toString(),
        updatedAtMillis.toString(),
        dayKey,
        if (hidden) "1" else "0",
        if (flagsUnknown) "1" else "0",
    ).joinToString(SEP)

    /** The app told the flag: it is known from now on. */
    fun withFlags(hidden: Boolean): WidgetSnapshot = copy(hidden = hidden, flagsUnknown = false)

    companion object {
        private const val VERSION = "w3"
        private const val SEP = "|"
        private val DAY = Regex("^\\d{4}-\\d{2}-\\d{2}$")
        private val CURRENCY = Regex("^[A-Z]{3}$")

        /** Null for anything that is not a snapshot this build wrote: the widget then shows "Open the app". */
        fun decode(text: String?): WidgetSnapshot? {
            if (text == null) return null
            val p = text.split(SEP)
            if (p.size != 11 || p[0] != VERSION) return null
            return try {
                val left = p[1].takeIf { it.isNotEmpty() }?.toLong()
                val limit = p[2].takeIf { it.isNotEmpty() }?.toLong()
                val spent = p[3].toLong()
                val currency = p[4]
                val exponent = p[5].toInt()
                val alert = p[6].toInt()
                val updated = p[7].toLong()
                val day = p[8]
                if (!CURRENCY.matches(currency) || !DAY.matches(day) || alert !in 1..100 || exponent !in 0..3) return null
                if (p[9] !in setOf("0", "1") || p[10] !in setOf("0", "1")) return null
                WidgetSnapshot(left, limit, spent, currency, exponent, alert, updated, day, p[9] == "1", p[10] == "1")
            } catch (_: NumberFormatException) {
                null
            }
        }
    }
}
