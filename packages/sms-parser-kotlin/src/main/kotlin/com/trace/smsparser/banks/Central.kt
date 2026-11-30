package com.trace.smsparser.banks

import com.trace.smsparser.*

// Central Bank of India (mirrors banks/central.ts). One sentence with the account in lower-case x's and the other
// party after "By." or "To." right before the sign-off ("... By.NAME-CBoI").

private val PARTY = ri("""\b(?:By|To)\.\s?([^.;]{1,60}?)\s?-\s?CBoI\b""")
private val TO_COME = ri("""\s(?:will\b|in\s\d)""")
private val REFUND_LEAD = ri("""^(?:REFUND|REV(?:ERSAL)?)\s(?:FROM\s)?""")
private val PROMISE_TAIL = ri("""\s(?:will\b|in\s\d)[\s\S]{0,60}\z""")
private val REF_NO = ri("""\bRef\sNo\.\s?/?\s?([A-Za-z0-9]{6,22})\b""")

class CentralParser : PublicSectorParser() {
    override val id = "central"
    override val bankName: String? = "Central Bank of India"
    override val senderIds = listOf("CENTBK")

    override val shapes: List<Rx> = listOf(
        ri("""^Rs\.\s?[\d,.]{1,15}\s(?:credited|debited)\s(?:to|from)\syour\sA/c\sx{2,8}\d{4}\son\s\S{8,10}\sthrough\s"""),
    )

    override fun merchant(text: String, type: String): String? {
        val party = PARTY.find(text)
        // "By.REFUND SHOPKART will be credited in 5 days": the name only, without the refund word or the promise.
        val toCome = party != null && TO_COME.test(party.g(1)!!)
        val name = if (toCome) PROMISE_TAIL.replaceFirst(REFUND_LEAD.replaceFirst(party.g(1)!!, ""), "") else party?.g(1)
        if (party != null) return nameOnly(name)
        return nameOnly(sharedParty(super.merchant(text, type)))
    }

    override fun ref(text: String): String? = REF_NO.find(text)?.g(1) ?: super.ref(text)
}
