package com.trace.app.widget

/** One transaction as the Recent activity widget keeps it. [amountMinor] is positive; [kind] is expense, income or transfer. */
data class RecentRow(
    val title: String,
    val category: String,
    /** The phone's local day of the transaction (yyyy-MM-dd). */
    val dayKey: String,
    val amountMinor: Long,
    val kind: String,
)

/**
 * The newest transactions, written by the app whenever Home data comes from the server. Amounts are minor units of
 * [currency] with [exponent] digits after the point. [hidden] is the person's Hide balance choice (the app lock does not hide amounts), [flagsUnknown] is set by the background refresh when it was never told the flag.
 * One text blob (version `r2`): a header line, then one line per row, free text percent-escaped. No JSON: unit
 * tests run on a plain JVM.
 */
data class RecentSnapshot(
    val rows: List<RecentRow>,
    val currency: String,
    val exponent: Int,
    val updatedAtMillis: Long,
    val hidden: Boolean,
    val flagsUnknown: Boolean = false,
) {
    fun encode(): String {
        val head = listOf(
            VERSION, currency, exponent.toString(), updatedAtMillis.toString(),
            if (hidden) "1" else "0", if (flagsUnknown) "1" else "0",
        ).joinToString(SEP)
        val lines = rows.map { listOf(escapeField(it.title), escapeField(it.category), it.dayKey, it.amountMinor.toString(), it.kind).joinToString(SEP) }
        return (listOf(head) + lines).joinToString("\n")
    }

    fun withFlags(hidden: Boolean): RecentSnapshot = copy(hidden = hidden, flagsUnknown = false)

    companion object {
        const val VERSION = "r2"
        const val MAX_ROWS = 8
        private const val SEP = "|"
        private val DAY = Regex("^\\d{4}-\\d{2}-\\d{2}$")
        private val CURRENCY = Regex("^[A-Z]{3}$")
        private val KINDS = setOf("expense", "income", "transfer")

        /** Null for anything this build did not write: the widget then says "Open the app". */
        fun decode(text: String?): RecentSnapshot? {
            if (text == null) return null
            val lines = text.split("\n")
            val h = lines.first().split(SEP)
            if (h.size != 6 || h[0] != VERSION || lines.size - 1 > MAX_ROWS) return null
            return try {
                val exponent = h[2].toInt()
                if (!CURRENCY.matches(h[1]) || exponent !in 0..3) return null
                if (h[4] !in setOf("0", "1") || h[5] !in setOf("0", "1")) return null
                val rows = lines.drop(1).map { line ->
                    val p = line.split(SEP)
                    if (p.size != 5 || !DAY.matches(p[2]) || p[4] !in KINDS) return null
                    RecentRow(unescapeField(p[0]), unescapeField(p[1]), p[2], p[3].toLong(), p[4])
                }
                RecentSnapshot(rows, h[1], exponent, h[3].toLong(), h[4] == "1", h[5] == "1")
            } catch (_: IllegalArgumentException) {
                null // NumberFormatException and a bad percent escape
            }
        }
    }
}
