package com.trace.smsparser.banks

import com.trace.smsparser.*

// What every bank parser shares: the bonus it earns only for its own message shapes, the guards that keep an unsure
// read in Review, and small readers for the parties banks write in their own way (mirrors banks/known.ts).

/** Added when a message has one of the bank's known shapes (see [KnownBankParser.shapes]). */
const val SHAPE_BONUS = 0.05

/** The highest score a read can keep when it must be checked in Review. */
const val REVIEW_CEILING = 0.75

// Money not moved yet: a refund or reversal still on its way, a credit that "will reflect".
private val NOT_YET = ri("""\b(?:refund(?:ed)?\b[^.]{0,40}?\binitiated|initiated\b[^.]{0,40}?\brefund|will\s+(?:be\s+)?(?:credited|reflect(?:ed)?|refunded|reversed|processed)|will\s+reflect|in\s+\d{1,2}(?:\s*-\s*\d{1,2})?\s+(?:working\s+)?days)\b""")
private val MANDATE = ri("""\b(?:e-?mandate|mandate)\b""")
private val MANDATE_SETUP = ri("""\b(?:registration|register(?:ed)?|set\s?-?up|setup|creat(?:ed|ion)|verification|penny\s+drop|activation)\b""")

// Characters that may sit inside an amount ("9,125.00") without ending a sentence.
private const val SAME_SENTENCE = """(?:[^.]|\.(?=\d))"""

// "Credit Card Services", "Credit Card Solutions Pvt": a business name, not a card.
private const val CARD = """credit\s*card(?!\s(?:services?|svcs?|solutions?|ltd|limited|pvt|private|co|company|corp)\b)"""

// Money paid to a credit card: its bill, not a spend or income. Tested only on the sentence holding the amount.
private val PAID_TO_CARD = listOf(
    ri("""\bto\s+(?:[A-Za-z]+\s+){0,3}$CARD"""),
    ri("""\bcredit\s*card\s+(?:no\.?\s*)?[x*]{0,8}\d{0,4}\s+credited\b"""),
    ri("""\bcredit\s*card\s+(?:bill\s+)?payment\b(?!\s+(?:charges?|fees?)\b)"""),
    ri("""\btowards\s(?:your\s)?(?:[A-Za-z]+\s){0,4}$CARD"""),
    ri("""\bInfo\s?BIL\*[^.*]{0,30}?\bcard\b"""),
    ri("""\bcard\b$SAME_SENTENCE{0,40}?\bpayment\s+of\b$SAME_SENTENCE{0,40}?\b(?:received|credited)\b"""),
)
private val AMOUNT_TOKEN = ri("""(?:Rs\.?|INR|₹)\s?\d""")
private val SPEND_WITH_CARD = ri("""\busing\s+(?:your\s+)?(?:[A-Za-z]+\s+){0,3}?credit\s*card\b""")
private val TO_A_CREDIT_CARD = ri("""\b(?:to|towards)\s+(?:your\s+)?(?:(?!using\b|via\b|with\b|by\b)[A-Za-z]+\s+){0,3}?credit\s*card\b""")
private val PROMO_START = ri("""^(?:Pay|Earn|Convert|Use|Get|Click|Download)\b""")
private val MASKED_CARD = ri("""\bcard\b[^.]{0,20}?(?:[x*]{2,}\s?\d{4}|ending\s+(?:with\s+)?[x*]*\d{4})\b""")
private val SENTENCE_SPLIT = rx("""(?<!\b(?:Rs|no|Avl|Bal|Txn|Trxn))\.\s+(?=[A-Z])""")
private val SPENT_OR_BACK = ri("""\b(?:spent|refund(?:ed)?|cashback|reversal|reversed)\b""")
private val WHITESPACE = rx("""\s+""")
private val MANDATE_PREFIX = ri("""^(?:UPI\s|NACH\s)?(?:e-?mandate|mandate|auto\s?-?pay)\s(?!registration|set\s?-?up|creation)(?=\S)""")
private val NACH_PREFIX = ri("""^NACH[\s-](?=[A-Za-z])""")

/**
 * The sentence that holds the amount and the money verb, plus the sentence right after it when that one names where
 * the money went ("... debited on 03-10-26. Towards HDFC Bank Credit Card XX6047."). Promo or help text is never read
 * as what happened. A "." inside an amount, "Rs." or "no." does not end a sentence.
 */
fun moneySentence(text: String): String {
    val sentences = jsSplit(text, SENTENCE_SPLIT)
    var i = sentences.indexOfFirst { AMOUNT_TOKEN.test(it) && (DEBIT_WORDS.test(it) || CREDIT_WORDS.test(it)) }
    if (i < 0) i = sentences.indexOfFirst { AMOUNT_TOKEN.test(it) }
    if (i < 0) return text
    val next = sentences.getOrNull(i + 1)
    val namesCard = next != null && MASKED_CARD.test(next) && !AMOUNT_TOKEN.test(next) && !PROMO_START.test(next.trim())
    return if (namesCard) "${sentences[i]}. $next" else sentences[i]
}

abstract class KnownBankParser : BankParser() {
    /** Whole-message shapes this bank sends. Only a match earns the bonus, never the sender alone. */
    protected abstract val shapes: List<Rx>

    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        val flat = WHITESPACE.replace(text, " ").trim()
        var parse = super.parse(flat, receivedAt) ?: return null
        // Cash from an ATM has no shop, whatever word sits after "on".
        if (parse.atm && parse.merchant != null) parse = parse.copy(merchant = null)
        // A debit under a mandate names the payee after the mandate word: keep the payee.
        parse.merchant?.let { m ->
            parse = parse.copy(merchant = NACH_PREFIX.replaceFirst(MANDATE_PREFIX.replaceFirst(m, ""), ""))
        }
        // A card bill paid from the person's bank account: the digits are only ever the card's own.
        if (parse.cardPayment && !isCardPayment(flat) && direction(flat)?.type == EXPENSE) {
            val card = paidCard(flat)
            val debited = account(flat, EXPENSE)
            val own = if (debited?.instrument == "card") debited else if (card != null && card.last4 != debited?.last4) card else null
            parse = parse.copy(
                last4 = own?.last4,
                instrument = if (own != null) "card" else null,
                availableLimitMinor = if (own == null) null else parse.availableLimitMinor,
            )
        }
        val shaped = hasShape(flat)
        val mandateUnsure = MANDATE.test(flat) && (parse.type != EXPENSE || !DEBIT_WORDS.test(flat) || MANDATE_SETUP.test(flat))
        val unsure = NOT_YET.test(flat) || mandateUnsure || (!shaped && direction(flat)?.ambiguous == true)
        if (unsure && parse.confidence > REVIEW_CEILING) return parse.copy(confidence = REVIEW_CEILING)
        return parse
    }

    protected fun hasShape(text: String): Boolean = shapes.any { it.test(text) }

    override fun confidenceBonusFor(text: String): Double = if (hasShape(text)) SHAPE_BONUS else 0.0

    /** The bank's own readers run first (in the subclass); a UPI id written with digits is the last resort. */
    override fun merchant(text: String, type: String): String? =
        sharedParty(super.merchant(text, type)) ?: vpaAfter(if (type == EXPENSE) "to" else "from", text)

    override fun cardPayment(text: String): Boolean {
        if (super.cardPayment(text)) return true
        if (SPENT_OR_BACK.test(text)) return false
        if (SPEND_WITH_CARD.test(text) && !TO_A_CREDIT_CARD.test(moneySentence(text))) return false
        val sentence = moneySentence(text)
        return PAID_TO_CARD.any { it.test(sentence) }
    }
}

private val NOT_A_PARTY = ri("""^(?:dispute|call|report|block|receive|clearing|reissue|mobile\s+x?\d+|an\s+a/c|the\s+beneficiary|transfer\s+of|IST)(?=[\s.,;:]|\z)|^merchant\z|^EMI(?:\s+incl\.?)?\z""")
private val ACCOUNT_LIKE = ri("""(?:^|\s)[x*]{2,}\d+\b|^x\d{3,4}\z|\d[x*]{2,}\d|\bac\s?x+\d|\b(?:a/c|acct|account)\b|\b$CARD\b|\b(?:rs|inr)\.?\s?\d|^[\d\s.,-]+\z""")
private val LEADING_AT = ri("""^at\s+""")
private val LEADING_PAD = rx("""^[.*:\- ]{1,10}""")
private val TRAILING_PAD = rx("""[ .*-]{1,10}\z""")
private val TERMINAL_CODE = rx("""\s0\d{2,}\z""")
private val HAS_LETTER = rx("""[A-Za-z]""")

/** Trims dots, stars and dashes a bank pads a name with, and a terminal code at the end ("AMAZON 000"). */
fun cleanParty(raw: String?): String? {
    if (raw == null || raw.isEmpty()) return null
    var v = raw.slice(0, 80)
    v = WHITESPACE.replace(v, " ").trim()
    v = LEADING_AT.replaceFirst(v, "")
    v = LEADING_PAD.replaceFirst(v, "")
    v = TRAILING_PAD.replaceFirst(v, "")
    v = TERMINAL_CODE.replaceFirst(v, "").trim()
    if (v.length < 2 || !HAS_LETTER.test(v) || NOT_A_PARTY.test(v) || ACCOUNT_LIKE.test(v)) return null
    return v.slice(0, 60)
}

private val CREDITED_PARTY = ri(""";\s?([^;.\s][^;.]{1,58}?)\s(?:is\s)?credited\b""")

/** "debited by Rs 260.00 on 03-11-26; LAKESIDE BAKERY credited.": the payee named before "credited". */
fun creditedParty(text: String): String? = cleanParty(CREDITED_PARTY.find(text)?.g(1))

private val RAIL = ri("""^(?:N?ACH|ECS|BIL|INF|UPI|IMPS|NEFT|RTGS|MMT|POS|CMS|BBPS|SI|ATM)\z""")
private val RAIL_DASHED = ri("""^\s*(?:NEFT|IMPS|RTGS|UPI)-""")
private val STAR_SLASH = rx("""[*/]""")
private val THREE_DIGITS = rx("""\d{3,}""")
private val TWO_LETTERS = rx("""[A-Za-z]{2}""")

/** "ACH*SOME POWER LTD*437", "NEFT-ABCD0123456789-ASHA RAO", "BIL*Car Loan": the first part that is a name. */
fun railParty(info: String?): String? {
    if (info == null) return null
    val parts = jsSplit(info.slice(0, 120), STAR_SLASH)
        .flatMap { if (RAIL_DASHED.test(it)) it.split("-") else listOf(it) }
        .map { it.trim() }
        .filter { it.isNotEmpty() && !RAIL.test(it) && !THREE_DIGITS.test(it) && TWO_LETTERS.test(it) }
    return cleanParty(parts.firstOrNull())
}

private val VPA_TAIL = ri("""\.(?:ref|refno|avl|avbl|bal|info|txn|upi|not)\z""")

/** A UPI id the money went to or came from, digits and all ("to 98xxxxxx01@paytm"). */
fun vpaAfter(word: String, text: String): String? {
    val m = ri("""\b$word\s(?:VPA\s)?([\w.\-]{1,60}@[A-Za-z][\w\-]{0,30}(?:\.[\w\-]{1,30}){0,3})(?![\w@])""").find(text)
    return m?.g(1)?.let { VPA_TAIL.replaceFirst(it, "") }
}

/** The shared merchant guess, minus help-line text and account numbers it sometimes picks up. */
fun sharedParty(value: String?): String? {
    val v = value?.trim()
    return if (v != null && v.isNotEmpty() && HAS_LETTER.test(v) && !NOT_A_PARTY.test(v) && !ACCOUNT_LIKE.test(v)) value else null
}

private val VERB_ACCOUNT = ri("""(?<!\b(?:loan|card)\s)\b(?:a/c|acct|account)(?:\s?no\.?)?\s?[x*]{1,12}(\d{4})\s(?:is\s|has\sbeen\s|was\s)?(debited|credited)\b""")

/**
 * The account named right before the verb that matches the money's direction: "a/c no. XXXX5408 is debited ... and
 * a/c XXXX9921 credited" gives 5408 for an expense and would give 9921 only for income.
 */
fun verbAccount(text: String, type: String): FoundAccount? {
    val want = if (type == EXPENSE) "debited" else "credited"
    for (m in VERB_ACCOUNT.findAll(text)) if (m.g(2)!!.lowercase() == want) return FoundAccount(m.g(1)!!, "account")
    return null
}

/** A payee name: starts with a non-space, at most 60 characters, never across a sentence end. */
const val NAME = """(\S[^.;]{0,58}?)"""
