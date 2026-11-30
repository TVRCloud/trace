package com.trace.smsparser.banks

import com.trace.smsparser.*

// J&K Bank. "Your A/c XXXX1234 is Debited by INR X at <time> by RTGS-<ref>. A/C Bal is INR Y Cr." and the same with
// "Credited with"; the reference follows the rail and a dash.

private val RAIL_REF = rx("""\b(?:RTGS|NEFT|IMPS)-([A-Z0-9]{8,22})\b""")

class JkParser : PrivateBankParser() {
    override val id = "jk"
    override val bankName: String? = "J&K Bank"
    override val senderIds = listOf("JKBANK")

    override val shapes: List<Rx> = listOf(
        ri("""^Your\sA/c\sX{2,12}\d{4}\sis\s(?:Debited\sby|Credited\swith)\sINR\s[\d,.]{1,15}\s"""),
    )

    override fun ref(text: String): String? = RAIL_REF.find(text)?.g(1) ?: super.ref(text)
}
