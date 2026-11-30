package com.trace.smsparser.banks

import com.trace.smsparser.*

// Karnataka Bank. A UPI debit reads "Your a/c XX1234 debited for Rs.X on <date> trf to NAME. UPI:<masked ref>"; the
// shared rules read it, this parser only adds the bank's name and shape.

class KarnatakaParser : PrivateBankParser() {
    override val id = "karnataka"
    override val bankName: String? = "Karnataka Bank"
    override val senderIds = listOf("KBLBNK")

    override val shapes: List<Rx> = listOf(
        ri("""^Your\sa/c\sXX\d{4}\s(?:debited|credited)\sfor\sRs\.?\s?[\d,.]{1,15}\son\s\S{1,12}\s(?:trf\sto|from)\s"""),
    )
}
