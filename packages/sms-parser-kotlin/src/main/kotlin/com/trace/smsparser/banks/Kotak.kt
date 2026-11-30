package com.trace.smsparser.banks

import com.trace.smsparser.*

// Kotak Mahindra Bank. A UPI payee is often a UPI id made of digits ("to 90xxxxxx12@ybl"), which the shared rule skips
// as a phone number; a card spend through UPI reads "at UPI-<ref>-<payee>"; a refund names the shop before "refunded".

private val UPI_CARD = ri("""\bat\sUPI-\d{6,22}-${NAME}(?:\.\s|\.\z|\sAvl\b|\z)""")
private val REFUNDED = ri("""\bfrom\s${NAME}\srefunded\b""")
private val UPI_REF = rx("""\bUPI-(\d{12})-""")

class KotakParser : KnownBankParser() {
    override val id = "kotak"
    override val bankName: String? = "Kotak Mahindra Bank"
    override val senderIds = listOf("KOTAKB", "KOTAKD")
    override val packageNames = listOf("com.msf.kbank.mobile")

    override val shapes = listOf(
        ri("""^Sent\sRs\.?\s?[\d,.]{1,15}\sfrom\s(?:Kotak\sBank\sA/?C\sX\d{4}|X{1,8}\d{4})\sto\s"""),
        ri("""^Received\sRs\.?\s?[\d,.]{1,15}\s(?:on\s\S{1,12}\s)?in\syour\sKotak\sBank\sA/?C\sx\d{4}\b"""),
        ri("""\bspent\son\sKotak\sCredit\sCard\sx\d{4}\b"""),
    )

    override fun merchant(text: String, type: String): String? {
        val upiCard = UPI_CARD.find(text)
        val refunded = REFUNDED.find(text)
        return vpaAfter(if (type == EXPENSE) "to" else "from", text)
            ?: cleanParty(upiCard?.g(1))
            ?: cleanParty(refunded?.g(1))
            ?: sharedParty(super.merchant(text, type))
    }

    override fun ref(text: String): String? = UPI_REF.find(text)?.g(1) ?: super.ref(text)
}
