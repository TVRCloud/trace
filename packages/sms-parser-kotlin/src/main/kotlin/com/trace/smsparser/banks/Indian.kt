package com.trace.smsparser.banks

import com.trace.smsparser.*

// Indian Bank (mirrors banks/indian.ts). The account is "a/c *6614"; a UPI debit reads "Sent Rs.612.00 from A/c *6614
// on ... to NAME.RRN <ref>"; a NEFT credit names the sender between slashes ("UTR:<code>/NEFT/NAME /").

private val INDIAN_ACCT = ri("""(?<!\b(?:loan|card)\s)\ba/c\s\*(\d{4})\b""")
private val SENT = ri("""\bto\s$NAME\.RRN\b""")
private val NEFT = ri("""/NEFT/([^/]{1,60}?)\s?/""")
private val RRN = rx("""\bRRN\s(\d{12})\b""")

class IndianBankParser : PublicSectorParser() {
    override val id = "indian"
    override val bankName: String? = "Indian Bank"
    override val senderIds = listOf("INDBNK")
    override val packageNames = listOf("com.infrasofttech.indianbank")

    override val shapes: List<Rx> = listOf(
        ri("""^Rs\.\s?[\d,.]{1,15}\scredited\sto\sa/c\s\*\d{4}\son\s"""),
        ri("""^Sent\sRs\.[\d,.]{1,15}\sfrom\sA/c\s\*\d{4}\son\s"""),
        ri("""\bUTR:[A-Za-z0-9]{4,30}/NEFT/"""),
    )

    override fun account(text: String, type: String): FoundAccount? {
        verbAccount(text, type)?.let { return it }
        val acct = INDIAN_ACCT.find(text)
        return if (acct != null) FoundAccount(acct.g(1)!!, "account") else super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        val sent = SENT.find(text)
        val neft = NEFT.find(text)
        if (sent != null || neft != null) return nameOnly(sent?.g(1) ?: neft?.g(1))
        return nameOnly(sharedParty(super.merchant(text, type)))
    }

    override fun ref(text: String): String? = RRN.find(text)?.g(1) ?: super.ref(text)
}
