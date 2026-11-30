package com.trace.smsparser.banks

import com.trace.smsparser.*

// Readers shared by the small finance and payments bank parsers (ticket 173). Every pattern is bounded; the text has
// its whitespace collapsed by KnownBankParser first (mirrors banks/small-finance-helpers.ts).

// Money coming back, said in the sentence that holds the amount (a help line "For refund queries call ..." never counts).
private val BACK = ri("""\b(?:refund(?:ed)?|reversed|reversal)\b""")
private val SF_WHITESPACE = rx("""\s+""")

/**
 * The base of this group's parsers: a debit or credit whose own sentence also says refund or reversal is never
 * auto-booked either way; it waits in Review.
 */
abstract class SmallFinanceParser : KnownBankParser() {
    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        val parse = super.parse(text, receivedAt)
        if (parse == null || parse.confidence <= REVIEW_CEILING) return parse
        return if (BACK.test(moneySentence(SF_WHITESPACE.replace(text, " ").trim()))) parse.copy(confidence = REVIEW_CEILING) else parse
    }
}

data class UpiPath(val direction: String, val ref: String, val party: String?)

/**
 * "UPI/DR/604411223344/SOME SHOP/HDFC/..." or "UPI/CR/C604411223344/A NAME/u": the reference (digits only, a leading
 * D or C dropped) and the other party. The name ends at the next "/", at " Value <date>", " on", a balance label or a
 * sentence end.
 */
private val UPI_PATH = ri("""\bUPI/(DR|CR)/[A-Z]?(\d{6,22})/([^/.;]{1,40}?)(?=/|\sValue\b|\s(?:on|Bal|Avl|Clear)\b|\.(?:\s|\z)|\z)""")

fun upiPath(text: String): UpiPath? {
    val m = UPI_PATH.find(text) ?: return null
    return UpiPath(m.g(1)!!.uppercase(), m.g(2)!!, cleanParty(m.g(3)!!))
}

private val VPA_LABEL = ri("""\.(?:Avl|Avbl|Bal|Ref|UPI|Not|Info|Txn)\b.{0,80}\z""")

/** A UPI id with the label a bank glues after it dropped ("swiggy@ybl.Avl Bal" gives "swiggy@ybl"). */
fun cleanVpa(vpa: String?): String? {
    if (vpa == null) return null
    val v = VPA_LABEL.replaceFirst(vpa, "")
    return v.ifEmpty { null }
}

private val MASK_A = ri("""^[x*]{1,12}\d{3,}\z""")
private val MASK_B = ri("""(?:^|\s)[x*]{1,12}\d{3,}\b""")
private val PHONE = rx("""^\+?[\d\s-]{4,}\z""")
private val MASK_C = ri("""\d{2,}[x*]{2,}\d*""")
private val BANK_DASH = rx("""^[A-Za-z]{2,12}-\d{3,}\z""")
private val ACCT_WORD = ri("""\b(?:a/c|acct|account)\b""")

/**
 * A payee that is really an account or a number: a single-x or longer mask ("x8820", "XX4471"), digits only, a
 * bank's own account written "Equitas-4419", or a masked phone number ("70xxxxx991").
 */
fun maskOrNumber(value: String?): Boolean {
    if (value.isNullOrEmpty()) return false
    val v = value.trim()
    return MASK_A.test(v) || MASK_B.test(v) || PHONE.test(v) || MASK_C.test(v) || BANK_DASH.test(v) || ACCT_WORD.test(v)
}
