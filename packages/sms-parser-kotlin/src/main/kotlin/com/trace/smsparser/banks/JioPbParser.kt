package com.trace.smsparser.banks

import com.trace.smsparser.*

// Jio Payments Bank. "Your JPB A/c x1234 is debited with Rs. ... UPI/DR/<ref>/<payee>." (credits "credited with",
// "UPI/CR/..."), and a send "Rs. ... Sent from x1234 to <UPI id>". The account is masked with a single "x", which the
// shared reader does not take after "from".

private val OWN = ri("""(?<!\b(?:loan|card)\s)\b(?:JPB\sA/c\s|Sent\sfrom\s)x(\d{4})\b""")

class JioPbParser : SmallFinanceParser() {
    override val id = "jio_pb"
    override val bankName: String? = "Jio Payments Bank"
    override val senderIds = listOf("JIOPBS")

    override val shapes: List<Rx> = listOf(
        ri("""\bJPB\sA/c\sx\d{4}\sis\s(?:debited|credited)\swith\sRs\.?\s?[\d,.]{1,15}\b"""),
        ri("""^Rs\.?\s?[\d,.]{1,15}\sSent\sfrom\sx\d{4}\sto\s"""),
    )

    override fun account(text: String, type: String): FoundAccount? {
        val m = OWN.find(text)
        return if (m != null) FoundAccount(m.g(1)!!, "account") else super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        val path = upiPath(text)
        if (path != null) return if (path.party != null && !maskOrNumber(path.party)) path.party else null
        // A payee written as a single-x mask, a phone number or an account is never a merchant ("to x4471").
        val v = cleanVpa(sharedParty(super.merchant(text, type)))
        return if (v != null && !maskOrNumber(v)) v else null
    }

    override fun ref(text: String): String? = upiPath(text)?.ref ?: super.ref(text)
}
