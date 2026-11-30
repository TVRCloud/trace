package com.trace.smsparser.banks

import com.trace.smsparser.*

// UCO Bank (mirrors banks/uco.ts). "A/c XX8840 Debited with Rs.475.00 on 04-11-2026 by UCO-UPI.Avl Bal ...": the
// channel ("UCO-UPI") is never the other party, and these alerts name no payee.

private val CHANNEL = ri("""^UCO-(?:UPI|IMPS|NEFT)\b[\s/-]*""")

class UcoParser : PublicSectorParser() {
    override val id = "uco"
    override val bankName: String? = "UCO Bank"
    override val senderIds = listOf("UCOBNK")

    override val shapes: List<Rx> = listOf(ri("""^A/c\sXX\d{4}\s(?:Debited|Credited)\swith\sRs\.[\d,.]{1,15}\son\s"""))

    override fun merchant(text: String, type: String): String? {
        // The channel is never the payee; a name after it is kept ("UCO-IMPS SHOPKART" is "SHOPKART").
        val m = sharedParty(super.merchant(text, type))
        return nameOnly(m?.let { CHANNEL.replaceFirst(it, "") })
    }
}
