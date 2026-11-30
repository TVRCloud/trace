package com.trace.smsparser.banks

import com.trace.smsparser.*

// Saraswat Bank. "Your A/c no. 1234 is credited with INR X on <date> towards ACH Credit:NAME. Current Bal is INR Y CR"
// and "Your account no. ending with 1234 is debited with INR X on <date> for IMPS": the payer of an ACH credit follows
// "ACH Credit:".

private val ACH_NAME = ri("""\bACH\s(?:Credit|Debit):\s?(\S[^.;]{0,58}?)(?:\.\s|\.\z|\z)""")

class SaraswatParser : PrivateBankParser() {
    override val id = "saraswat"
    override val bankName: String? = "Saraswat Bank"
    override val senderIds = listOf("SARBNK")

    override val shapes: List<Rx> = listOf(
        ri("""^(?:Dear\sCustomer,\s)?Your\s(?:A/c\sno\.\s\d{4}|account\sno\.\sending\swith\s\d{4})\sis\s(?:credited|debited)\swith\sINR\s"""),
    )

    override fun merchant(text: String, type: String): String? {
        val ach = ACH_NAME.find(text)
        return scrubParty(cleanParty(ach?.g(1))) ?: scrubParty(sharedParty(super.merchant(text, type)))
    }
}
