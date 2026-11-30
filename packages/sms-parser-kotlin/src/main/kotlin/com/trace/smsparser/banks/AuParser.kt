package com.trace.smsparser.banks

import com.trace.smsparser.*

// AU Small Finance Bank. A UPI alert puts the payee in a path on its own line ("UPI/DR/<ref>/<payee>/<bank>/..."),
// after "Debited INR ... from A/c X1234", "Dr INR ... - AU A/c X1234" or "Cr INR ... to A/c X1234"; a credit card spend
// reads "INR ... spent at <shop> on AU Bank Credit Card x1234".
class AuParser : SmallFinanceParser() {
    override val id = "au"
    override val bankName: String? = "AU Small Finance Bank"
    override val senderIds = listOf("AUBANK")

    override val shapes: List<Rx> = listOf(
        ri("""^(?:Debited|Dr)\sINR\s[\d,.]{1,15}\s(?:from|-\sAU)\sA/c\sX\d{4}\b"""),
        ri("""^Cr\sINR\s[\d,.]{1,15}\sto\sA/c\sX\d{4}\b"""),
        ri("""^INR\s[\d,.]{1,15}\sspent\sat\s[^.]{1,60}?\son\sAU\sBank\sCredit\sCard\sx\d{4}\b"""),
    )

    override fun merchant(text: String, type: String): String? {
        val path = upiPath(text)
        // A UPI path names the party; when it names none (a bank account), there is no merchant rather than a guess
        // from the help line ("SMS BLOCK UPI to 56...").
        if (path != null) return if (path.party != null && !maskOrNumber(path.party)) path.party else null
        return sharedParty(super.merchant(text, type))
    }

    override fun ref(text: String): String? = upiPath(text)?.ref ?: super.ref(text)
}
