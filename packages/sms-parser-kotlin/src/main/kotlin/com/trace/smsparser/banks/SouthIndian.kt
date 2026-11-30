package com.trace.smsparser.banks

import com.trace.smsparser.*

// South Indian Bank. The direction comes before a colon with no verb ("UPI debit:Rs.X A/c X1234, <date> RRN: <ref>",
// "A/c X1234 DEBIT:Rs.X SHOP MCT Bal:Rs.Y", "UPI Credit:INR Rs.X in A/c X1234"); the other party sits in an
// "Info: <rail>/<bank code>/<ref>/ NAME" field.

private val DEBIT_COLON = ri("""\b(?:UPI\s)?debit:\s?(?:INR\s)?Rs\.?\s?\d""")
private val CREDIT_COLON = ri("""\b(?:UPI\s)?credit:\s?(?:INR\s)?Rs\.?\s?\d""")
// The token leads the message ("UPI debit:Rs.X", "A/c X1234 DEBIT:Rs.X"): only then is it what happened. "Last
// debit:Rs.X" in a balance message, "for debit:Rs.X ... returned" or "Hold debit:Rs.X" are not a transaction.
private val LEADING_TOKEN = ri("""^(?:UPI\s(?:debit|credit):|A/c\sX\d{4}\s(?:DEBIT|CREDIT):)""")
// A card bill paid from the account ("DEBIT:Rs.X CC PAYMENT SIB CARD MCT").
// "CC PAYMENT" (or "SIB CC PAYMENT") is the transaction type only right after the amount, never inside a shop name
// ("ABC CC PAYMENT SOLUTIONS").
private val CC_PAYMENT = ri("""\b(?:DEBIT:\s?Rs\.?\s?[\d,]{1,15}(?:\.\d{1,2})?\s(?:[A-Z]{2,6}\s)?|RRN:?\s?\d{6,22}\s)CC\sPAYMENT\b(?!\s(?:SOLUTIONS?|SERVICES?|LTD|LIMITED|PVT|CO)\b)""")
private val OWN_PART_SPLIT = ri("""\b(?:Info|Remarks|Note)\s?[:-]""")
private val DEBIT_WORD = ri("""debit""")
// "UPI debit:Rs.X A/c X1234 reversed": the token no longer says what happened; kept in Review.
private val UNDONE = ri("""\b(?:revers(?:ed|al)|returned|refunded|cancelled|failed)\b""")
private val SHOP = ri("""\bDEBIT:\s?Rs\.?\s?[\d,]{1,15}(?:\.\d{1,2})?\s(\S[^.;:]{0,58}?)\s(?:MCT\s)?Bal:""")
private val INFO_NAME = ri("""\bInfo:\s?(?:UPI|IMPS|NEFT)/[A-Za-z]{3,5}/\d{6,22}/\s?(\S[^/;]{0,58}?)(?:\son\s\d|\.\s|\.\z|\z)""")
private val INFO_REF = ri("""\bInfo:\s?(?:UPI|IMPS|NEFT)/[A-Za-z]{3,5}/(\d{6,22})/""")
private val ONE_X_TAIL = rx("""\s[xX]\d{4}\z""")

// The bank's token counts only in its own part of the message, never inside the free Info text.
private fun ownPart(text: String): String = jsSplit(text, OWN_PART_SPLIT)[0]

class SouthIndianParser : PrivateBankParser() {
    override val id = "south_indian"
    override val bankName: String? = "South Indian Bank"
    override val senderIds = listOf("SIBSMS")

    override val shapes: List<Rx> = listOf(
        ri("""^UPI\s(?:debit|Credit):\s?(?:INR\s)?Rs\.?\s?[\d,.]{1,15},?\s(?:in\s)?A/c\sX\d{4}\b"""),
        ri("""^A/c\sX\d{4}\sDEBIT:\s?Rs\.?\s?[\d,.]{1,15}\s"""),
        ri("""\bYour\sA/c\sX\d{4}\sis\scredited\swith\sRs\.?\s?[\d,.]{1,15}\sInfo:\s?(?:IMPS|NEFT|UPI)/"""),
    )

    override fun direction(text: String): FoundDirection? {
        // The bank's own token decides when it leads the message or the message is one of its shapes, whatever the Info
        // text says ("UPI Credit:... Info: ... Paid via PhonePe" is money in; "UPI debit:... Received with thanks" is out).
        val own = ownPart(text)
        if (!UNDONE.test(own)) {
            // The token that leads the message decides, even when another one follows it.
            val lead = LEADING_TOKEN.find(text)?.g(0)
            if (lead != null) return FoundDirection(if (DEBIT_WORD.test(lead)) EXPENSE else INCOME, false)
            val debit = DEBIT_COLON.test(own)
            val credit = CREDIT_COLON.test(own)
            if (debit != credit && hasShape(text)) return FoundDirection(if (debit) EXPENSE else INCOME, false)
        }
        return super.direction(text)
    }

    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        val parse = super.parse(text, receivedAt)
        // The bank's token next to a word that undoes it: whatever the shared rules read, it is checked in Review.
        val own = ownPart(text)
        if (parse != null && (DEBIT_COLON.test(own) || CREDIT_COLON.test(own)) && UNDONE.test(own) && parse.confidence > REVIEW_CEILING) {
            return parse.copy(confidence = REVIEW_CEILING)
        }
        return parse
    }

    override fun cardPayment(text: String): Boolean = CC_PAYMENT.test(text) || super.cardPayment(text)

    override fun merchant(text: String, type: String): String? {
        val shop = SHOP.find(text)
        val info = INFO_NAME.find(text)
        if (CC_PAYMENT.test(text)) return null
        // South Indian masks accounts with one X ("A/c X5521"), so a one-X code after a name is a mask ("RAVI X7781").
        fun sib(v: String?): String? = scrubParty(v?.let { ONE_X_TAIL.replaceFirst(it, "") })
        return sib(cleanParty(shop?.g(1))) ?: sib(cleanParty(info?.g(1))) ?: sib(sharedParty(super.merchant(text, type)))
    }

    override fun ref(text: String): String? = INFO_REF.find(text)?.g(1) ?: super.ref(text)
}
