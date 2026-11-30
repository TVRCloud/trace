package com.trace.smsparser.banks

import com.trace.smsparser.*

// Punjab & Sind Bank (mirrors banks/psb.ts). "A/C No **7326 Credited with Rs 1297--<rail>/<ref>/NAME (CLR BAL ...)":
// the other party sits after the reference in the rail path ("--NEFT/<ref>/NAME (", "--UPI/CR/<ref>/NAME/<bank>/...").

private val REVERSAL_CODE = ri("""^(?:REV|REVERSAL|RET|RETURN)\z""")

/** A name never keeps a phone or account number; a reversal code ("REV") is no name. */
private fun withoutPhone(raw: String?): String? {
    val name = nameOnly(raw)
    return if (name != null && !REVERSAL_CODE.test(name)) name else null
}

private val PSB_ACCT = ri("""(?<!\bloan\s)\bA/c\sNo\s\*{2}(\d{4})\b""")
private val RAIL = ri("""--(?:NEFT|RTGS|IMPS)/[A-Za-z0-9]{4,30}/([^/(]{1,60}?)\s?[/(]""")
private val UPI = ri("""--UPI/(?:CR|DR)/\d{6,22}/([^/]{1,60}?)/""")
private val NOTE = rx("""--[^(]{0,60}\(""")
private val PSB_REF = ri("""--(?:UPI/(?:CR|DR)|NEFT|RTGS|IMPS)/([A-Za-z0-9]{6,22})/""")

class PsbParser : PublicSectorParser() {
    override val id = "psb"
    override val bankName: String? = "Punjab & Sind Bank"
    override val senderIds = listOf("PSBANK")

    override val shapes: List<Rx> = listOf(ri("""\bA/c\sNo\s\*{2}\d{4}\s(?:Credited|Debited)\swith\sRs\s[\d,.]{1,15}--"""))

    override fun account(text: String, type: String): FoundAccount? {
        verbAccount(text, type)?.let { return it }
        // A loan account ("Loan A/c No **9910") is never the person's own account.
        val acct = PSB_ACCT.find(text)
        return if (acct != null) FoundAccount(acct.g(1)!!, "account") else super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        val rail = RAIL.find(text)
        val upi = UPI.find(text)
        if (rail != null || upi != null) return withoutPhone(rail?.g(1) ?: upi?.g(1))
        // "--Vendor Amount (", "--EMI (": a note, never a name.
        return if (NOTE.test(text)) null else sharedParty(super.merchant(text, type))
    }

    override fun ref(text: String): String? = PSB_REF.find(text)?.g(1) ?: super.ref(text)
}
