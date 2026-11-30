package com.trace.smsparser.banks

import com.trace.smsparser.*

// IDFC FIRST Bank. A UPI debit names the payee before "credited". Its "Happy Shopping!" card spend is read by
// Formats.kt before this parser runs.

class IdfcParser : KnownBankParser() {
    override val id = "idfc"
    override val bankName: String? = "IDFC FIRST Bank"
    override val senderIds = listOf("IDFCFB", "IDFCBK")
    override val packageNames = listOf("com.idfcfirstbank.optimus")

    override val shapes = listOf(
        ri("""^Your\sA/C\sX{1,10}\d{4}\sis\s(?:debited|credited)\sby\sINR\b"""),
        ri("""^Your\sA/c\sXX\d{4}\sdebited\sby\sRs\.?"""),
        ri("""\bspent\son\syour\sIDFC\sFIRST\sBank\sCredit\sCard\sending\sXX\d{4}\b"""),
    )

    override fun merchant(text: String, type: String): String? = creditedParty(text) ?: sharedParty(super.merchant(text, type))
}
