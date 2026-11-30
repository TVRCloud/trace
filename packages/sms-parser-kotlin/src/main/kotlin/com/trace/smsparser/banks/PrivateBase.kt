package com.trace.smsparser.banks

import com.trace.smsparser.*

// What the private bank parsers (ticket 172) share on top of KnownBankParser: a debit with a word that says it was
// undone anywhere in the message ("reversed", "refunded", "returned unpaid", "bounced") is never booked as spending;
// it is checked in Review.

// Anywhere in the message, the payee's name included: a payee called "REVERSAL CAFE" also goes to Review (accepted
// noise; never booking an undone debit matters more).
private val UNDONE_DEBIT = ri("""\b(?:revers(?:ed|al)|refunded|returned\sunpaid|bounced|charged\sback|chargeback)\b""")

abstract class PrivateBankParser : KnownBankParser() {
    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        val parse = super.parse(text, receivedAt)
        if (parse != null && parse.type == EXPENSE && UNDONE_DEBIT.test(text) && parse.confidence > REVIEW_CEILING) {
            return parse.copy(confidence = REVIEW_CEILING)
        }
        return parse
    }
}
