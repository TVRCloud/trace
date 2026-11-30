package com.trace.smsparser.banks

import com.trace.smsparser.*

// American Express India. Every alert is about a card, printed with its last five digits ("AMEX card ** 45832"); the
// last four are kept, the length every other card uses for matching. A payment towards the card is a card bill
// payment (the shared rule, capped and kept in Review).

private val CARD = ri("""\b(?:AMEX|American\sExpress)\scard\s(?:ending\s(?:in\s)?|\*{1,4}\s?)\d{0,2}(\d{4})\b""")
// "Your payment of INR ... towards your American Express Card ... has been received": a bill payment.
private val BILL_PAID = ri("""\bpayment\sof\sINR\s?[\d,.]{1,15}\stowards\syour\s(?:AMEX|American\sExpress)\scard\b[^.]{0,60}?\b(?:has\sbeen|was|is)\sreceived\b(?!\sby\b)""")
private val SHOP = ri("""\bAMEX\scard\s\*{1,4}\s?\d{4,5}\sat\s$NAME\son\s\d{1,2}\s[A-Za-z]{3,9}\b""")

class AmexParser : KnownBankParser() {
    override val id = "amex"
    override val bankName: String? = "American Express"
    override val senderIds = listOf("AMEXIN")

    override val shapes: List<Rx> = listOf(
        ri("""\bspent\sINR\s[\d,.]{1,15}\son\syour\sAMEX\scard\s\*{1,4}\s?\d{4,5}\sat\s"""),
        ri("""\breceived\s(?:a\s)?payment\sof\sINR\s[\d,.]{1,15}\stowards\syour\sAMEX\scard\s\*{1,4}\s?\d{4,5}\b"""),
        BILL_PAID,
    )

    override fun cardPayment(text: String): Boolean = BILL_PAID.test(text) || super.cardPayment(text)

    override fun account(text: String, type: String): FoundAccount? {
        val card = CARD.find(text)
        return if (card != null) FoundAccount(card.g(1)!!, "card") else super.account(text, type)
    }

    override fun paidCard(text: String): FoundAccount? {
        val card = CARD.find(text)
        return if (card != null) FoundAccount(card.g(1)!!, "card") else super.paidCard(text)
    }

    override fun merchant(text: String, type: String): String? = cleanParty(SHOP.find(text)?.g(1)) ?: super.merchant(text, type)
}
