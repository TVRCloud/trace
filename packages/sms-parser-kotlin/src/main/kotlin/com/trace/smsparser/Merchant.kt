package com.trace.smsparser

// The other party of a payment, and its reference number (mirrors extract/merchant.ts).

// A "." ends a merchant when a space, the end or a known tail word follows it ("AMAZON.Avl Lmt"), so a VPA like
// rahul.k@okaxis or a domain like NETFLIX.COM stays whole.
private val MERCHANT_RE = ri("""\b(at|to|from|towards|by|VPA|Info:?|trf to|paid to)\s+([A-Za-z0-9@._&*'/ -]{2,40}?)(?=\s+(?:on|ref|refno|ref\.?\s*no|via|at|from|to|by|a\/c|acct|avl|avbl|upi|dt|date|has|have|is|was|been|sms|\d{1,2}[-/])\b|\.(?=\s|\z|(?:avl|avbl|bal|ref|info|not|txn|upi|call|sms|rs|inr|ur|your|thanks?|thank\s*you|dear|for)\b)|[,;(]|\n|\z)""")

private val PREFERRED_EXPENSE = ri("""^(at|to|vpa|info|trf to|paid to|towards)""")
private val PREFERRED_INCOME = ri("""^(from|by)""")
private val VPA_PREFIX = ri("""^VPA\s+""")
private val AFTER_OWN = ri("""^(a\/c|acct|account|card)\b""")
private val NOT_PARTY_WORD = ri("""^(your|you|a\/c|acct|account|neft|imps|rtgs|upi)\b""")
private val HELP_LINE_START = ri("""^(?:get\s+(?:any|it|your)\b|call\s+(?:us\b|\+?\d)|dispute\s+(?:call|sms|at)\b|block\s+(?:upi|card|\d)|report\s+(?:fraud|it|unauthori[sz]ed)\b|raise\s+a\b|know\s+more\b|check\s+(?:it|now|your)\b)""")
private val CREDIT_CARD_NAME = ri("""\bcredit\s*card\b(?!\s+(?:services?|svcs?|solutions?|ltd|limited|pvt|private|co|company|corp)\b)|[x*]{2,}\s?\d{3,}""")
private val BANK_WITH_DIGITS = rx("""^[A-Za-z]{2,15}-\d{3,}\z""")
private val DEBIT_CREDIT_WORD = ri("""^(?:(?:NACH|ECS|auto)\s?-?)?(?:debit|credit)\z""")
private val PHONE_LIKE = rx("""^\+?\d[\d\s-]{5,}""")
private val CURRENCY_START = ri("""^(?:rs\.?|inr|₹)""")
private val BANK_AT_END = ri("""bank\z""")
private val SPACE = rx("""\s""")

private data class Candidate(val value: String, val preferred: Boolean)

/**
 * The other party. For a debit that's who was paid ("to", "at", "VPA"); for a credit, who paid ("from", "by").
 * Candidates that are the account holder's own account ("from HDFC Bank A/C *1234") are skipped.
 */
fun findMerchant(text: String, type: String): String? {
    val preferred = if (type == EXPENSE) PREFERRED_EXPENSE else PREFERRED_INCOME
    val candidates = ArrayList<Candidate>()
    for (m in MERCHANT_RE.findAll(text)) {
        var value = m.g(2)!!.trim().replaceFirst(VPA_PREFIX, "")
        val after = text.slice(m.index + m.whole.length).trimStart()
        if (AFTER_OWN.test(after)) continue
        if (NOT_PARTY_WORD.test(value)) continue
        // A help line is never the other party, but a shop that starts with the same word is.
        if (HELP_LINE_START.test(value)) continue
        // A card or a masked number is never the other party ("towards Credit Card XX5678").
        if (CREDIT_CARD_NAME.test(value)) continue
        // "Equitas-4419": a bank's name with an account's digits, never the other party.
        if (BANK_WITH_DIGITS.test(value)) continue
        // "by debit to A/c XX7305": the word itself, never a payee.
        if (DEBIT_CREDIT_WORD.test(value)) continue
        // A phone or account number is never the other party.
        if (PHONE_LIKE.test(value)) continue
        if (CURRENCY_START.test(value)) continue
        // Whitespace before a closing "bank" becomes one space.
        val bankAt = BANK_AT_END.search(value)
        if (bankAt > 0 && SPACE.test(value[bankAt - 1].toString())) {
            value = "${value.slice(0, bankAt).trimEnd()} ${value.slice(bankAt)}"
        }
        candidates.add(Candidate(value, preferred.test(m.g(1)!!)))
    }
    return (candidates.firstOrNull { it.preferred } ?: candidates.firstOrNull())?.value
}

private val REF = ri("""\b(?:UPI\s*Ref(?:\.|erence)?(?:\s*No)?|Ref(?:erence)?\.?(?:\s*(?:No|Number|ID))?|RRN|UTR|Txn\s*(?:ID|No)|IMPS\s*Ref)[\s:.#-]*([A-Za-z0-9]{6,22})\b""")

fun findRef(text: String): String? = REF.find(text)?.g(1)
