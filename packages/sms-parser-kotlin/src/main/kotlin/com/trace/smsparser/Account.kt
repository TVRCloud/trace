package com.trace.smsparser

// The person's own account or card: its last four digits, and which bank wrote the message (mirrors extract/account.ts).

data class FoundAccount(val last4: String, /** "card" or "account". */ val instrument: String)

private val CARD_WORD = ri("""card""")
private val LOAN_BEFORE = ri("""\bloan\s*\z""")
private val ACCOUNT_MASK = ri("""\b(a\/c|acct|account|card|a\/c no\.?|ac)\b[^\d]{0,24}?(?:[x*]+|(?:ending(?:\s+with)?|no\.?)(?:\s*[x*]+)?)\s*(\d{4})\b""")
private val BARE_MASK = rx("""\b[xX*]{2,}(\d{4})\b""")
private val LOAN_ACCOUNT_BEFORE = ri("""\bloan\s+(?:a\/c|acct|account)(?:\s*no\.?)?\s*\z""")
private val REF_BEFORE = ri("""\b(?:ref(?:erence)?(?:\s*no\.?)?|rrn|utr|txn\s*id)[\s:.#-]*\z""")

fun findLast4(text: String, type: String? = null): FoundAccount? {
    // The account the money left (an expense) or reached (income), when the message says so.
    val verb = if (type == INCOME) """credited\s+to""" else """(?:debited|deducted)\s+from"""
    val moved = if (type != null) {
        ri("""\b$verb\s+(?:your\s+)?(a\/c|acct|account|card)(?:\s*no\.?)?\s*(?:[x*]+|ending(?:\s+with)?\s*[x*]*)?\s*(\d{4})\b""").find(text)
    } else {
        null
    }
    if (moved != null) return FoundAccount(moved.g(2)!!, if (CARD_WORD.test(moved.g(1)!!)) "card" else "account")
    val match = ACCOUNT_MASK.find(text)
    if (match != null && !LOAN_BEFORE.test(text.slice(maxOf(0, match.index - 6), match.index))) {
        return FoundAccount(match.g(2)!!, if (CARD_WORD.test(match.g(1)!!)) "card" else "account")
    }
    // The first bare mask that is not a loan's number: a loan is never the person's own account.
    for (bare in BARE_MASK.findAll(text)) {
        val before = text.slice(maxOf(0, bare.index - 24), bare.index)
        if (LOAN_ACCOUNT_BEFORE.test(before)) continue
        // A reference number written as a mask ("ref XX5163", "RRN XX1234") is never an account.
        if (REF_BEFORE.test(before)) continue
        return FoundAccount(bare.g(1)!!, if (CARD_WORD.test(text)) "card" else "account")
    }
    return null
}

private val PAID_CARD_TO = ri("""\b(?:to|towards)\s(?:your\s)?(?:[A-Za-z]+\s){0,4}?credit\s*card\b[^\d]{0,24}?(?:[x*]+|(?:ending(?:\s+with)?|no\.?)(?:\s*[x*]+)?)\s*(\d{4})\b""")
private val PAID_CARD = ri("""\bcard\b[^\d]{0,24}?(?:[x*]+|(?:ending(?:\s+with)?|no\.?)(?:\s*[x*]+)?)\s*(\d{4})\b""")

/** The card a bill payment went to ("towards your credit card XX1234"). */
fun findPaidCard(text: String): FoundAccount? {
    PAID_CARD_TO.find(text)?.let { return FoundAccount(it.g(1)!!, "card") }
    return PAID_CARD.find(text)?.let { FoundAccount(it.g(1)!!, "card") }
}

private val BANK_NAME = ri("""\b(HDFC|ICICI|SBI|Axis|Kotak|IDFC(?: FIRST)?|Yes|IndusInd|PNB|Bank of Baroda|BOB|Canara|Union|Federal|AU|RBL)\b\s*(Bank)?""")

fun findBankName(text: String): String? {
    val match = BANK_NAME.find(text) ?: return null
    return "${match.g(1)}${if (match.g(2) != null) " Bank" else ""}"
}
