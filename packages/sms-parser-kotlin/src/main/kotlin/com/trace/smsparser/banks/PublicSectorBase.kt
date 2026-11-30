package com.trace.smsparser.banks

import com.trace.smsparser.*

// What the public sector bank parsers share on top of KnownBankParser: two reads that stay in Review whatever shape
// matched, and a name cleaner for the payee fields these banks print (mirrors banks/public-sector-base.ts).

/** A debit that was taken back: the verb, never a payee's name ("REFUND CORNER") or a help line ("Cash not dispensed? Call ..."). */
private val DEBIT_UNDONE = ri("""\b(?:reversed|refunded|reversal\scredit|not\sdispensed(?!\s?\?))\b""")

/** Money into a loan or towards an EMI as what was credited: a repayment, never income of the person's own account. */
private val INTO_LOAN = ri("""\b(?:(?:credited|cr)\b[^.]{0,40}?\b(?:to|in)\s(?:your\s)?(?:home\s|personal\s|car\s)?(?:loan|EMI)\b|towards\s(?:your\s)?(?:loan|EMI)\b|repayment\sof\s(?:your\s)?loan\b|loan\s(?:a/c|acct|account)\b[^.]{0,60}?\bcredited\b|--(?:EMI|LOAN\s(?:RECOVERY|REPAYMENT))\b|\b(?:for|as|against)\s(?:your\s)?(?:home\s|personal\s|car\s)?(?:loan|EMI)\b|\b(?:loan|EMI)\s(?:recovery|instal(?:l)?ments?|dues)\b)""")

/** Who paid: left out before INTO_LOAN. It stops before "towards", so "by MB ... EMI HUB towards EMI" still says what the money was for. */
private val PAYER_FIELD = ri("""\b(?:from|by\sMB\s\d{6,12}|By\.|by\s(?:NEFT|IMPS|RTGS|UPI)\sfrom)\s?[^,;.(]{0,60}?(?=\stowards\s|[,;.(]|\z)""")

/** A sentence right after the money sentence that is about the same amount, never a promo. */
private val SAME_AMOUNT = ri("""^(?:This\samount|The\samount|Amount|Being|Adjusted|Towards)\b""")

/** The person's own account the repayment left, when the money sentence names it with an account word; never a loan's. */
private val PAID_FROM = ri("""(?<!\bloan\s)\b(?:from|by\sdebit\sto|debited\sfrom)\s(?:your\s)?(?:SB\s(?:a/c\s|acct\s|account\s)?|(?:a/c|acct|account)\s?(?:no\.?\s?)?)[x*]{0,12}(\d{4})\b""")

private val WS = rx("""\s+""")
private val LEAD_DOTS_SPACE = rx("""^[.\s]+""")
private val NEXT_SENTENCE = rx("""\.\s?(?=[A-Z])""")
private val LOAN_OR_EMI = ri("""^(?:loan|EMI)\b""")

/** The money sentence, plus the next sentence when it is about the same amount. */
private fun amountScope(flat: String): String {
    val money = moneySentence(flat)
    val at = flat.indexOf(money)
    if (at < 0) return money
    val rest = LEAD_DOTS_SPACE.replaceFirst(flat.slice(at + money.length), "")
    val next = jsSplit(rest, NEXT_SENTENCE).firstOrNull() ?: ""
    return if (SAME_AMOUNT.test(next)) "$money. $next" else money
}

abstract class PublicSectorParser : KnownBankParser() {
    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        val parse = super.parse(text, receivedAt) ?: return null
        val flat = WS.replace(text, " ")
        val undone = parse.type == EXPENSE && DEBIT_UNDONE.test(flat)
        val scope = amountScope(flat)
        val intoLoan = parse.type == INCOME && INTO_LOAN.test(PAYER_FIELD.replace(scope, " "))
        if (!undone && !intoLoan) return parse
        val capped = parse.copy(confidence = minOf(parse.confidence, REVIEW_CEILING))
        if (!intoLoan) return capped
        // The account credited "towards Loan EMI" is most likely the loan itself: its digits, balance and a "Loan EMI"
        // merchant are dropped, so a confirm in Review can never teach a savings account the loan's number.
        val rest = capped.copy(last4 = null, instrument = null, balanceMinor = null)
        val merchant = if (parse.merchant != null && LOAN_OR_EMI.test(parse.merchant)) null else parse.merchant
        // A repayment that names the account it left ("for EMI from A/c *5093") is that account's expense, still in Review.
        val from = PAID_FROM.find(scope)
        if (from != null) return rest.copy(merchant = merchant, type = EXPENSE, last4 = from.g(1), instrument = "account")
        return rest.copy(merchant = merchant)
    }
}

/** A reason a bank prints where a name would be ("towards refund of ...", "reversal of UPI txn", a bare "REV"). */
private val REASON = ri("""^(?:towards\s(?:refund|reversal|loan|EMI|your)\b|reversal\sof\b|refund\s(?:of|for|from)\b|(?:rev|reversal|refund|transfer|cash|clearing)\z|(?:\w+\s){0,2}loan\sdisburs(?:al|ement)\z)""")
private val LABEL = ri("""^(?:Sender|Beneficiary|Remitter)\s?:\s?""")
private val PHONE = ri("""\s?\+?\d{8,}(?=\b|@)""")
private val REASON_TAIL = ri("""\s(?:refund|reversal)\z""")

/**
 * A payee as these banks print it, minus a "Sender:"/"Beneficiary:" label and any run of eight or more digits (a phone
 * or account number): "RAVI 9812345678" is "RAVI". A UPI id made of a phone number gives no merchant.
 */
fun nameOnly(raw: String?): String? {
    if (raw.isNullOrEmpty()) return null
    var v = raw.slice(0, 80)
    v = LABEL.replaceFirst(v, "")
    v = PHONE.replace(v, "")
    // "SHOPKART refund": the name, without the reason after it.
    v = REASON_TAIL.replaceFirst(v, "").trim()
    if (v.startsWith("@") || REASON.test(v)) return null
    return cleanParty(v)
}
