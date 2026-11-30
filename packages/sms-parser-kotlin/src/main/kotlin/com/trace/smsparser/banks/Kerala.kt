package com.trace.smsparser.banks

import com.trace.smsparser.*

// Kerala Bank (Kerala State Co-operative Bank). "Dear Customer Your A/c no XXXX1234 is credited with 3200.00 on <date>
// by NEFT From : NAME. Balance is Y": the amount has no currency and the other party follows "From :" or "To :". A
// loan recovery credited to a loan account (or a negative balance) is not the person's own money moving, so it stays
// in Review.

private val LOAN = ri("""\bLoan\sRecovery\b|\bBalance\sis\s-\s?\d""")

class KeralaParser : PrivateBankParser() {
    override val id = "kerala"
    override val bankName: String? = "Kerala Bank"
    override val senderIds = listOf("KELBNK")

    override val shapes: List<Rx> = listOf(
        ri("""^Dear\sCustomer\sYour\sA/c\sno\sX{2,10}\d{4}\sis\s(?:credited|debited)\swith\s[\d,.]{1,15}\son\s"""),
    )

    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        val parse = super.parse(text, receivedAt)
        if (parse != null && parse.type == INCOME && LOAN.test(text) && parse.confidence > REVIEW_CEILING) {
            return parse.copy(confidence = REVIEW_CEILING)
        }
        return parse
    }

    override fun merchant(text: String, type: String): String? {
        val word = if (type == INCOME) "From" else "To"
        val party = ri("""\b${word}\s?:\s?(\S[^.;:]{0,58}?)(?:\.\s|\.\z|\z)""").find(text)
        return scrubParty(cleanParty(party?.g(1))) ?: scrubParty(sharedParty(super.merchant(text, type)))
    }
}
