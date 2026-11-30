package com.trace.smsparser

// The account's balance and a card's available limit, where a message prints them (mirrors extract/balance.ts; the
// long comment there explains each rule). Kept on the parse only: never the amount of the transaction and never a
// reason for more confidence.

data class FoundFigure(/** Paise. */ val minor: Long, /** Masked digits printed right before the label: whose figure it is, when the message says. */ val owner: String? = null)

private const val AVAILABLE = """(?:avl|avbl|avlbl|avb|avail|available)\.?\s{0,2}"""
private const val NOT_THIS_BALANCE = """(?<!\b(?:(?:min|avg|mab|mthly)\.?\s{0,2}|(?:minimum|average|monthly|maintain(?:ed)?|low|insufficient|required|outstanding|total|current|loan|principal|emi|cashback|wallet|fastag|ncmc|card|points?|rewards?|loyalty|gift|prepaid|lite)\s{1,2})(?:$AVAILABLE)?)"""
private const val BALANCE_LABEL = """$NOT_THIS_BALANCE\b((?:$AVAILABLE|(?:clr|clear|closing|new|ledger|a\/c|acct)\.?\s{0,2}))?bal(?:ance)?\b"""
private const val NOT_CREDIT_LIMIT = """(?<!\b(?:txn\.?\s{0,2}|(?:daily|day|cash|withdrawal|atm|upi|transaction|pos|online|contactless|ecom|international)\s{1,2}))"""
private const val LIMIT_LABEL = """$NOT_CREDIT_LIMIT\b($AVAILABLE)(?:(?:credit|cr)\.?\s{0,2})?(?:limit|lmt)\b"""
private const val SEP = """(?:[\s:.]|-(?!\s?\d)){0,4}"""
private const val BETWEEN = """$SEP(?:(?:is\s{1,2})?(?:now\s{1,2})?|of\s{1,2})$SEP"""
private const val CURRENCY = """(Rs\.?|INR|₹|USD|EUR|GBP|AED|SGD|AUD|CAD|CHF|HKD|NZD|SAR|QAR|THB|MYR|US\${'$'}|\${'$'}|€|£)?\s{0,2}"""
private const val SIGN = """(\(-\)|-)?\s{0,2}"""
private const val FIGURE = """([\d,]{1,15}(?:\.\d{1,2})?)(?!\d|,\d|\.\d|[/-]\d)"""
private const val OVERDRAWN = """(\s{0,2}(?:\(\s?(?:dr|-)\s?\)|dr\b)|-(?=\s{0,2}(?:\z|[.,;)])))?"""

private val BALANCE_RE = ri(BALANCE_LABEL + BETWEEN + CURRENCY + SIGN + FIGURE + OVERDRAWN)
private val LIMIT_RE = ri(LIMIT_LABEL + BETWEEN + CURRENCY + SIGN + FIGURE + OVERDRAWN)
private val STILL_TO_MOVE = ri("""^\s{0,3}(?:will\s{1,2}be|to\s{1,2}be|is\s{1,2}due|due\b(?!\s{1,2}to\b)|payable)\b""")
private val OWNER = ri("""(?:(?<![\dA-Za-z])[x*]{2,}\s?|\bending\s{1,2}(?:with\s{1,2})?[x*]{0,8})(\d{3,4})[\s:;-]{0,3}\z""")
private val PAISE = rx("""\.\d{2}\z""")
private val INTEGER_GROUPING = rx("""^(?:\d+|\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3})\z""")
private val TRAILING_COMMA = rx(""",\z""")
private val TRAILING_DOT = rx("""\.\z""")

/** Highest figure kept: one lakh crore rupees. */
private const val MAX_MINOR = 10_000_000_000_000L

private fun figureAfterLabel(re: Rx, text: String): FoundFigure? {
    // Only the first labelled figure: a message names its balance once, and a later one could be another account's.
    val m = re.find(text) ?: return null
    val prefix = m.g(1)
    val currency = m.g(2)
    val sign = m.g(3)
    val figure = m.g(4) ?: return null
    val overdrawn = m.g(5)
    if (sign != null || overdrawn != null) return null
    val tailStart = m.index + m.whole.length
    if (STILL_TO_MOVE.test(text.slice(tailStart, tailStart + 20))) return null
    val code = currency?.uppercase()?.replace(TRAILING_DOT, "")
    if (code != null && code != "RS" && code != "INR" && code != "₹") return null
    // A bare "Bal" needs a currency ("GLOBAL BAL 12.50" is a shop); with a word like "Avl" a figure with paise will do.
    if (code == null && (prefix == null || !PAISE.test(figure))) return null
    // A comma right after the figure ends the sentence; inside, the digits must be grouped the Indian way or in thousands.
    val plain = figure.replace(TRAILING_COMMA, "")
    val integer = plain.substringBefore('.')
    if (!INTEGER_GROUPING.test(integer)) return null
    val minor = toMinorUnits(plain)
    if (minor < 0 || minor >= MAX_MINOR) return null
    val owner = OWNER.find(text.slice(maxOf(0, m.index - 24), m.index))?.g(1)
    return FoundFigure(minor, owner)
}

/** The balance a message prints, with whose digits it is printed next to, or null. */
fun readBalance(text: String): FoundFigure? = figureAfterLabel(BALANCE_RE, text)

/** A card's available credit limit, with whose digits it is printed next to, or null. */
fun readAvailableLimit(text: String): FoundFigure? = figureAfterLabel(LIMIT_RE, text)

fun findBalance(text: String): Long? = readBalance(text)?.minor

fun findAvailableLimit(text: String): Long? = readAvailableLimit(text)?.minor
