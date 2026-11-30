package com.trace.smsparser.banks

import com.trace.smsparser.*

// Jana Small Finance Bank. "Your acct XX318 is debited with INR ... to <UPI id>" / "is credited with INR ... from <name>":
// the account is masked to three digits, which the shared reader (it needs four) does not see. Three digits never
// match a saved four-digit account, so account matching falls back to the bank guess (the same as ICICI).

private val ACCT = ri("""(?<!\b(?:loan|card)\s)\bacct\sXX(\d{3,4})\sis\s(debited|credited)\b""")

class JanaParser : SmallFinanceParser() {
    override val id = "jana"
    override val bankName: String? = "Jana Small Finance Bank"
    override val senderIds = listOf("JANABK")

    override val shapes: List<Rx> = listOf(ri("""\bYour\sacct\sXX\d{3,4}\sis\s(?:debited|credited)\swith\sINR\s[\d,.]{1,15}\b"""))

    override fun account(text: String, type: String): FoundAccount? {
        val m = ACCT.find(text)
        // Only the account named with the verb that matches the money's direction.
        if (m != null && (m.g(2)!!.lowercase() == "debited") == (type == EXPENSE)) return FoundAccount(m.g(1)!!, "account")
        return super.account(text, type)
    }
}
