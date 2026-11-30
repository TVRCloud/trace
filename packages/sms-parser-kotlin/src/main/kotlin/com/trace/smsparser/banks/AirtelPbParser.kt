package com.trace.smsparser.banks

import com.trace.smsparser.*

// Airtel Payments Bank. Its alerts name no account digits ("Airtel Payments Bank a/c is credited with Rs. ...",
// "Rs. ... debited from Airtel Payments Bank a/c Txn ID ..."), so a read never earns the account's share of the score and
// goes to Review, where the person picks the account; nothing is guessed. Digits of another party's account are never
// taken as the person's: only a masked "Airtel Payments Bank a/c XX1234" is.

private val OWN = ri("""\bAirtel\sPayments\sBank\sa/c\s(?:no\.?\s)?[x*]{1,8}(\d{4})\b""")

class AirtelPbParser : SmallFinanceParser() {
    override val id = "airtel_pb"
    override val bankName: String? = "Airtel Payments Bank"
    override val senderIds = listOf("AIRBNK")

    override val shapes: List<Rx> = listOf(
        ri("""^Airtel\sPayments\sBank\sa/c\sis\scredited\swith\sRs\.?\s?[\d,.]{1,15}\b"""),
        ri("""^Rs\.?\s?[\d,.]{1,15}\sdebited\sfrom\sAirtel\sPayments\sBank\sa/c\b"""),
    )

    override fun account(text: String, type: String): FoundAccount? {
        // Only masked digits printed as its own account. Anything else, another party's "A/c XX9911" or a year after
        // "a/c", is never the person's: the read goes to Review.
        val m = OWN.find(text)
        return if (m != null) FoundAccount(m.g(1)!!, "account") else null
    }
}
