package com.trace.smsparser.banks

import com.trace.smsparser.*

// NSDL Payments Bank. A UPI debit reads "A/c XX1234 debited Rs ... for linked <UPI id>" or, through a linked wallet,
// "for linked <bank> PPI A/c XX9999 to <UPI id>": the payee is the UPI id after "linked" or after "to".

private val LINKED_VPA = ri("""\bfor\slinked\s([\w.-]{1,60}@[A-Za-z][\w-]{0,30})(?![\w@])""")

class NsdlPbParser : SmallFinanceParser() {
    override val id = "nsdl_pb"
    override val bankName: String? = "NSDL Payments Bank"
    override val senderIds = listOf("NSDLPB")

    override val shapes: List<Rx> = listOf(ri("""^A/c\s(?:no\s)?XX\d{4}\s(?:debited\sRs\.?|is\scredited\sfor\sRs\.?)\s?[\d,.]{1,15}\b"""))

    override fun merchant(text: String, type: String): String? {
        if (type == EXPENSE) {
            val linked = cleanVpa(LINKED_VPA.find(text)?.g(1))
            if (linked != null) return linked
            // "for linked <bank> PPI A/c XX9999 to <UPI id>": the payee is after "to", never the wallet account.
            val to = cleanVpa(vpaAfter("to", text))
            if (to != null) return to
        }
        return sharedParty(super.merchant(text, type))
    }
}
