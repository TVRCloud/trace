package com.trace.smsparser.banks

import com.trace.smsparser.*

// Standard Chartered India. A transfer credit is written as a noun ("there is an NEFT credit of INR ... in your account
// 412xxxx5832"), which the shared direction rule does not read, and the account shows its first digits before the
// mask. A UPI debit names the payee's account only by its mask ("credited to a/c XX9046"), never the person's.

private val NOUN_MOVE = ri("""\bthere\sis\san?\s(?:NEFT|RTGS|IMPS|UPI)\s(credit|debit)\sof\b""")
private val OWN_ACCOUNT = ri("""\b(?:in|from)\syour\saccount\s\d{0,6}[x*]{2,8}(\d{4})\b""")

class StandardCharteredParser : KnownBankParser() {
    override val id = "standard_chartered"
    override val bankName: String? = "Standard Chartered"
    override val senderIds = listOf("SCBANK")

    override val shapes: List<Rx> = listOf(
        ri("""^Your\sa/c\sXX\d{4}\sis\sdebited\sfor\sRs\.\s?[\d,.]{1,15}\son\s[\d/-]{6,10}\s\d{2}:\d{2}\sand\scredited\sto\sa/c\sXX\d{4}\b"""),
        ri("""^Dear\sCustomer,\sthere\sis\san?\s(?:NEFT|RTGS|IMPS|UPI)\s(?:credit|debit)\sof\sINR\s[\d,.]{1,15}\s(?:in|from)\syour\saccount\s\d{0,6}[x*]{2,8}\d{4}\b"""),
    )

    override fun direction(text: String): FoundDirection? {
        val noun = NOUN_MOVE.find(text)
        if (noun != null) return FoundDirection(if (noun.g(1)!!.lowercase() == "credit") INCOME else EXPENSE, false)
        return super.direction(text)
    }

    override fun account(text: String, type: String): FoundAccount? {
        val own = OWN_ACCOUNT.find(text)
        if (own != null) return FoundAccount(own.g(1)!!, "account")
        // "Your a/c XX5832 is debited ... and credited to a/c XX9046": the account next to the verb of the money's direction.
        return verbAccount(text, type) ?: super.account(text, type)
    }
}
