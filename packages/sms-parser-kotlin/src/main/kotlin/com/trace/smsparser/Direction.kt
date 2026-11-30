package com.trace.smsparser

// Which way money moved: debit or credit words, a card bill payment, an ATM withdrawal (mirrors extract/direction.ts).
// JavaScript's unbounded lookbehinds (`\s+`) are bounded here (`\s{1,10}`): Java and Android need a known length.

// "debit" as a noun only in SBI's "has a debit by transfer"; Dr / Cr only right before an amount.
// "will be debited", "scheduled to be debited": a notice, never a debit.
val DEBIT_WORDS = ri("""(?<!\b(?:will|to|shall)\s{1,10}be\s{1,10})\b(debited|debit(?=\s+by\s+transfer)|spent|paid|sent|withdrawn|withdrawal|wdl|purchase|transferred|deducted|payment of|txn of|used|dr(?=\.?\s*(?:Rs|INR|₹|\d)))\b""")
val CREDIT_WORDS = ri("""(?<!\b(?:will|to|shall)\s{1,10}be\s{1,10})\b(credited|(?<!\b(?:request|mandate)\s{1,10}(?:has\s{1,10}been\s{1,10}|is\s{1,10}|was\s{1,10})?)received|deposited|refund(?:ed)?|reversed|cashback of|cr(?=\.?\s*(?:Rs|INR|₹|\d)))\b""")

private val CARD_USE_SHAPE = ri("""\b(?:thank\s*you\s+for\s+using|(?:have|has)\s+used|used)\s+(?:your\s+)?(?:[A-Za-z&]{1,15}\s+){0,4}?(?:(?:credit|debit)\s+)?card\b([^.\n]{0,40}?)\bfor\s+(?:INR|Rs\.?|₹)\s?[\d,]+(?:\.\d{1,2})?([^.\n]{0,60})""")
private val CARD_MASK = ri("""(?:[x*]{2,}\s?\d{3,4}|\b\d{2}[x*]{2}\b|\bending\s+(?:with\s+)?[x*]*\d{4}|\b\d{4}\b)""")
private val WORTH_OF_SPENDS = ri("""\bworth\s+of\s+spends?\b|\bthis\s+(?:year|month)\b""")
private val AT_SHOP = ri("""\bat\s+\S""")

/** A card spend written with no money verb: "Thank you for using HSBC Credit Card XXXX6603 for INR 845.00 … at SHOP". */
fun isCardUse(text: String): Boolean {
    val m = CARD_USE_SHAPE.find(text) ?: return false
    if (WORTH_OF_SPENDS.test(m.g(2) ?: "")) return false
    return CARD_MASK.test(m.g(1) ?: "") || AT_SHOP.test(m.g(2) ?: "")
}

val MONEY_UNDONE = ri("""\b(?:revers\w*|revert(?:ed)?|refund\w*|reimburs\w*|charge-?back\w*|charged\s+back|cancel(?:l?ed|lation)|void(?:ed)?|bounced|returned|rolled\s+back|adjusted\s+back|re-?credited|credited\s+back)\b""")

private val HELP_LINE = ri("""\b(?:call|contact|sms|visit|quer(?:y|ies)|disputes?|helpline|customer\s+care)\b|\b(?:1800|1860)[\d\s-]{4,}|https?:\/\/|\bwww\.|\b[\w-]+\.(?:in|com|co\.in)\/\S*""")
private val AMOUNT_IN = ri("""(?:Rs\.?|Re\.?|INR|₹|USD|EUR|GBP|AED)\s?\d|\b\d[\d,]*\.\d{2}\b""")
// Sentence ends, but not after a short form ("Rs. 418.00", "A/c no. 12", "Avl Bal. Rs 5").
private val SENTENCE_END = rx("""(?<!\b(?:Rs|Re|no|No|Avl|Bal|Txn|Trxn|Ref|Dr|Cr))[.!?;](?=\s|\z)|\n""")
private val SENTENCE_KEEP = rx("""(?<=(?<!\b(?:Rs|Re|no|No|Avl|Bal|Txn|Trxn|Ref|Dr|Cr))[.!?;])(?=\s|\z)|(?<=\n)""")
private fun isHelpLine(sentence: String) = HELP_LINE.test(sentence) && !AMOUNT_IN.test(sentence)
private val UNDONE_STATED = ri("""\b(?:has\s+been|have\s+been|was|were|is|got|been)\s+(?:revers\w*|reverted|refunded|reimbursed|cancell?ed|voided|returned|re-?credited|credited\s+back|rolled\s+back|adjusted\s+back|charged\s+back)\b|\b(?:txn|transaction|amount|payment|debit)\s+(?:has\s+been\s+|was\s+|is\s+)?(?:reversed|refunded|reverted|voided|cancell?ed|returned|rolled\s+back)\b""")

private val HELP_ABOUT_UNDO = ri("""\b(?:for|about|to|status\s+of|track|know|raise|request|check)\s+(?:your\s+|a\s+|the\s+|any\s+)?(?:refunds?|reversals?|chargebacks?|disputes?)\b""")
private val HELP_OPENER = ri("""^\s*(?:for|to|not\s+you|if|know|track|raise)\b""")
private val SAYS_DONE = ri("""\b(?:reversed|reverted|refunded|reimbursed|cancell?ed|voided|bounced|returned|re-?credited|credited\s+back|rolled\s+back|adjusted\s+back|charged\s+back|done|processed|successful|approved|completed|resolved)\b""")
private val QUESTION = rx("""\?""")

private fun onlyHelp(sentence: String): Boolean {
    if (!isHelpLine(sentence) || UNDONE_STATED.test(sentence)) return false
    if (QUESTION.test(sentence) || HELP_ABOUT_UNDO.test(sentence)) return true
    return HELP_OPENER.test(sentence) && !SAYS_DONE.test(sentence)
}

/** Money that moved and then came back, said anywhere outside a help line, or stated as done inside one. */
fun moneyUndone(text: String): Boolean = jsSplit(text, SENTENCE_END).any { MONEY_UNDONE.test(it) && !onlyHelp(it) }

private val NOT_GONE_SPLIT = rx("""(?<!\b(?:Rs|no|Avl|Bal|Txn|Trxn))[.!]\s+|[\n]""")
private val DID_NOT_GO_1 = ri("""\b(?:txn|transaction|payment|attempt)\b[^.?!]{0,60}?\b(?:(?:was|has\s+been|is|got)\s+)?(?:declined|failed|unsuccessful|not\s+successful)\b""")
private val RS_DIGIT = ri("""(?:Rs\.?|INR|₹)\s?\d""")
private val WAS_DECLINED = ri("""\b(?:was|has\s+been|is|got)\s+declined\b""")

/** The attempt itself did not go through, said in the sentence holding the amount or as a sentence about the transaction. */
fun txnDidNotGoThrough(text: String): Boolean = jsSplit(text, NOT_GONE_SPLIT).any {
    !QUESTION.test(it) && (DID_NOT_GO_1.test(it) || (RS_DIGIT.test(it) && WAS_DECLINED.test(it)))
}

data class FoundDirection(/** "income" or "expense". */ val type: String, val ambiguous: Boolean)

private val LOAN_CREDITED = ri("""\bloan\s+(?:a\/c|acct|account)(?:\s*no\.?)?\s*[x*]{0,12}\d{0,16}\s+(?:is\s+|has\s+been\s+|was\s+)?credited\b|\bcredited\s+(?:to|in|into|towards)\s+(?:your\s+)?loan\s+(?:a\/c|acct|account)\b""")
private val DEBIT_FROM_ACCOUNT = ri("""\b(?:by\s+(?:NACH\s+|ECS\s+|auto\s?-?)?debit\s+(?:to|from|of)|debited\s+(?:from|to))\s+(?:your\s+)?(?:[A-Za-z]{2,15}\s+){0,3}?(?:a\/c|acct|account)\b""")
private val PAID_OUT = ri("""\bdisburs|\bloan\s+amount\b|\b(?:transferred|credited|paid)\s+(?:to|in|into)\s+your\s+(?:savings\s+)?(?:a\/c|acct|account)\b""")
private val TOP_UP_SUBJECT = ri("""(?:^|[.;!]\s{1,3})(?:an?\s|your\s)?(?:[A-Za-z]{2,15}\s)?(?:interest|cashback|subvention|subsidy)\s(?:of\s|amount\s(?:of\s)?)?(?:Rs\.?|INR|₹)[^.;!]{0,60}?\bcredited\b""")
private val TOP_UP_WORD = ri("""\b(?:cashback|subvention|interest|subsidy)\b""")
private val REPAYMENT_WORD = ri("""\b(?:EMI|repayment|re-?payment|prepayment|part-?prepayment|instal(?:l)?ments?|foreclosure)\b""")

private fun notARepayment(text: String): Boolean {
    if (PAID_OUT.test(text) || TOP_UP_SUBJECT.test(text)) return true
    if (REPAYMENT_WORD.test(text) || DEBIT_FROM_ACCOUNT.test(text)) return false
    return TOP_UP_WORD.test(text)
}

fun findDirection(text: String): FoundDirection? {
    // Unsure which account paid unless the message says it was debited: then it is checked in Review.
    if (LOAN_CREDITED.test(text) && !notARepayment(text)) return FoundDirection(EXPENSE, !DEBIT_FROM_ACCOUNT.test(text))
    // A card used for an amount is a spend; a refund named in the same message makes it one to check (ambiguous).
    if (isCardUse(text)) return FoundDirection(EXPENSE, moneyUndone(text))
    val debit = DEBIT_WORDS.search(text)
    val credit = CREDIT_WORDS.search(text)
    if (debit == -1 && credit == -1) return null
    if (debit == -1) return FoundDirection(INCOME, false)
    if (credit == -1) return FoundDirection(EXPENSE, false)
    // Both appear: the first verb is about the account holder's own account.
    val rest = withoutHelpLines(text)
    val unsure = DEBIT_WORDS.test(rest) && CREDIT_WORDS.test(rest)
    return FoundDirection(if (debit < credit) EXPENSE else INCOME, unsure)
}

/** The text minus help-line sentences that state nothing done (see [moneyUndone]). */
private fun withoutHelpLines(text: String): String = jsSplit(text, SENTENCE_KEEP).filter { !onlyHelp(it) }.joinToString("")

private const val ANY = """(?:[^.]|\.(?=\d))""" // a "." inside an amount does not end the sentence
private const val CARD = """(?:credit\s*card|\bcard\s+(?:ending|no\.?|xx|[x*]{2,}|\d{4}))"""
private const val NOT_USING = """(?:(?!using\b|via\b|with\b|by\b)[A-Za-z]+\s+){0,3}?"""
private val REFUND_WORDS = ri("""\b(refund(?:ed)?|cashback|reversal|reversed)\b""")
private val USING_CARD = ri("""\busing\s+(?:your\s+)?(?:\w+\s+)?(?:credit\s*)?card\b""")
private val PAYMENT_TO_OTHER = ri("""\bpayment\s+of\s+[^.]{0,40}?\bto\s+(?!your\b)\w""")
private val CARD_PAYMENT_PATTERNS = listOf(
    ri("""\bpayment\b$ANY{0,100}?\b(?:received|credited)\b$ANY{0,40}?\b(?:towards|to|on|in)\b$ANY{0,30}?$CARD"""),
    ri("""\breceived\s+(?:a\s+|your\s+|the\s+)?payment\b$ANY{0,60}?\btowards\b$ANY{0,30}?$CARD"""),
    ri("""\bcredited\s+to\s+your\s+credit\s*card\b"""),
    ri("""\bpayment\b$ANY{0,60}?\b(?:to|towards)\s+(?:your\s+)?${NOT_USING}credit\s*card\s+(?:no\.?\s*)?(?:[x*]{2,8}\s?\d{4}|ending)"""),
    ri("""\b(?:to|towards)\s+(?:your\s+)?${NOT_USING}credit\s*card\s+(?:no\.?\s*)?(?:[x*]{2,8}\s?\d{4}|ending)$ANY{0,40}?\bpayment\b"""),
    ri("""\b(?:debited|paid|transferred|sent|debit)\b$ANY{0,100}?\b(?:to|towards)\s+(?:your\s+)?${NOT_USING}credit\s*card\s+(?:no\.?\s*)?(?:[x*]{2,8}\s?\d{4}|ending|bill)"""),
    ri("""\bcredit\s*card\s+(?:bill\s+)?payment\s+(?:[x*]{2,8}\s?\d{4})"""),
    ri("""(?:^|[.;]\s)(?:(?:paid|payment)\s+(?:to|towards)|towards)\s+(?:your\s+)?${NOT_USING}credit\s*card\s+(?:no\.?\s*)?(?:[x*]{2,8}\s?\d{4}|ending|bill)"""),
    ri("""\bcredit\s*card\s+(?:no\.?\s*)?[x*]{2,8}\s?\d{4}\s+(?:is\s+|has\s+been\s+)?credited\b"""),
)
private val THANK_YOU_PAYMENT = ri("""\bthank\s*you\s+for\s+(?:the\s+|your\s+)?payment\b$ANY{0,80}?$CARD""")

/** "Payment of Rs 25,000 received towards your ICICI Bank Credit Card": money into a card to settle its bill. */
fun isCardPayment(text: String): Boolean {
    // Money back on a card (a refund, cashback, a reversal) is a credit, not a bill payment.
    if (REFUND_WORDS.test(text)) return false
    // "Thank you for your payment of Rs 799 to Airtel using credit card": a spend with the card, not a payment to it.
    val spendWithCard = USING_CARD.test(text) || PAYMENT_TO_OTHER.test(text)
    return CARD_PAYMENT_PATTERNS.any { it.test(text) } || (!spendWithCard && THANK_YOU_PAYMENT.test(text))
}

private val ATM_1 = ri("""\bcash\s+(?:withdrawal|withdrawn|wdl)\b""")
private val ATM_2 = ri("""\b(?:withdrawn|withdrawal|wdl)\b[^.]{0,40}?\b(?:ATM|NFS)\b""")
private val ATM_3 = ri("""\b(?:ATM|NFS)[\s*/-]{0,3}(?:cash|wdl|withdrawal|withdrawn)\b""")

/** "Rs.5,000.00 withdrawn from A/c XX1234 at ATM ...", "Cash withdrawal of Rs 2000 ...", "ATM WDL". */
fun isAtmWithdrawal(text: String): Boolean = ATM_1.test(text) || ATM_2.test(text) || ATM_3.test(text)
