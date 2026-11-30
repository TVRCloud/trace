package com.trace.smsparser.banks

import com.trace.smsparser.*

// Bandhan Bank. A UPI alert reads "INR ... debited from A/c XXXXXXXXXX1234 towards UPI/DR/D<ref>/<payee> Value <date> .
// Clear Bal is INR ..." (credits: "deposited to A/c ... towards UPI/CR/C<ref>/<payer>/u on <date>"); interest reads
// "your account XXXX1234 is credited with INR ... towards interest".
class BandhanParser : SmallFinanceParser() {
    override val id = "bandhan"
    override val bankName: String? = "Bandhan Bank"
    override val senderIds = listOf("BDNSMS", "BANDHN")

    override val shapes: List<Rx> = listOf(
        ri("""^INR\s[\d,.]{1,15}\s(?:debited\sfrom|deposited\sto)\sA/c\sX{4,12}\d{4}\stowards\sUPI/(?:DR|CR)/"""),
        ri("""\byour\saccount\sX{4,12}\d{4}\sis\scredited\swith\sINR\s[\d,.]{1,15}\b"""),
    )

    override fun merchant(text: String, type: String): String? {
        val path = upiPath(text)
        if (path != null) return if (path.party != null && !maskOrNumber(path.party)) path.party else null
        return sharedParty(super.merchant(text, type))
    }

    override fun ref(text: String): String? = upiPath(text)?.ref ?: super.ref(text)
}
