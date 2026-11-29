package app.trace.money.capture

import java.math.BigDecimal
import java.math.RoundingMode

/**
 * Cheap on-device parse, only good enough to (a) show an amount preview in
 * the status log and (b) decide whether an SMS and a held notification are
 * the same payment. The server does the real parsing.
 */
object DeviceMatcher {

    data class Parsed(val amountPaise: Long?, val last4: String?, val direction: String?)

    private val CURRENCY_AMOUNT = Regex(
        """(?:\bRs\.?|\bINR\b|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)""",
        RegexOption.IGNORE_CASE,
    )
    private val VERB_AMOUNT = Regex(
        """\b(?:debited|credited)\s+(?:by|with|for)\s+(?:Rs\.?|INR|₹)?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)""",
        RegexOption.IGNORE_CASE,
    )
    private val LAST4 = Regex(
        """(?:a/c|a/c\s*no\.?|acct|account|card)(?:\s*(?:no|number)\.?)?\s*(?:ending\s*(?:with|in)?\s*)?[x*.\s]*([0-9]{4})\b""",
        RegexOption.IGNORE_CASE,
    )
    // "debit card" / "credit card" name the instrument, not the direction.
    private val DEBIT = Regex(
        """\b(debited|spent|paid|sent|withdrawn|purchase|purchased|used\s+for|debit(?!\s*card))\b""",
        RegexOption.IGNORE_CASE,
    )
    private val CREDIT = Regex(
        """\b(credited|received|deposited|refunded|refund|credit(?!\s*card))\b""",
        RegexOption.IGNORE_CASE,
    )

    fun parse(text: String): Parsed {
        val amountRaw = (VERB_AMOUNT.find(text) ?: CURRENCY_AMOUNT.find(text))?.groupValues?.get(1)
        val amount = amountRaw?.let { toPaise(it) }
        val last4 = LAST4.find(text)?.groupValues?.get(1)
        val d = DEBIT.find(text)?.range?.first
        val c = CREDIT.find(text)?.range?.first
        // The first verb wins: "debited ... SWIGGY credited" is a debit.
        val direction = when {
            d != null && (c == null || d < c) -> "debit"
            c != null -> "credit"
            else -> null
        }
        return Parsed(amount, last4, direction)
    }

    fun toPaise(raw: String): Long? = try {
        BigDecimal(raw.replace(",", "")).setScale(2, RoundingMode.HALF_UP).movePointRight(2).longValueExact()
    } catch (_: Exception) {
        null
    }

    /**
     * Same payment when amount and direction agree and the last-four digits
     * agree (a missing last4 on either side, common for UPI app
     * notifications, is not a disagreement). Unparseable amounts never match.
     */
    fun sameEvent(a: Parsed, b: Parsed): Boolean {
        if (a.amountPaise == null || b.amountPaise == null) return false
        if (a.amountPaise != b.amountPaise) return false
        if (a.direction == null || b.direction == null || a.direction != b.direction) return false
        if (a.last4 != null && b.last4 != null && a.last4 != b.last4) return false
        return true
    }
}
