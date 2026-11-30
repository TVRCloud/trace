package com.trace.smsparser.banks

import com.trace.smsparser.*

// Canara Bank (mirrors banks/canara.ts). A UPI alert writes the account with three or four masked digits and
// "Dr."/"credited with". A NEFT or RTGS credit names the account it reached and then the sender's own account, which
// is never the person's.

private val CANARA_ACCT = ri("""(?<!\b(?:loan|card)\s)\bAcct\sX{2,4}(\d{3,4})\b""")
private val LOAN_WORDS = ri("""\bLoan\sA/c\b|\btowards\s(?:your\s)?Loan\b|\brepayment\sof\s(?:your\s)?Loan\b""")
private val FROM_SB = ri("""\bfrom\s(?:SB\s)?A/c\sX{2,8}(\d{4})\b""")
private val REACHED = ri("""\bhas\sbeen\s(?:credited|debited)\s(?:to|from)\sX{2,8}(\d{4})\b""")
private val PARTY = ri("""\b(?:by\sSender|to\sBeneficiary)\s([^,;.]{1,60}),""")
private val UPI_REF = rx("""\bUPI:\s?(\d{12})\b""")

class CanaraParser : PublicSectorParser() {
    override val id = "canara"
    override val bankName: String? = "Canara Bank"
    override val senderIds = listOf("CANBNK", "CANARA")

    override val shapes: List<Rx> = listOf(
        ri("""^Dear\sCustomer,\sAcct\sX{2,4}\d{3,4}\s(?:Dr\.|credited\swith)\s(?:INR|Rs\.?|₹)"""),
        ri("""^An\samount\sof\sINR\s[\d,.]{1,15}\shas\sbeen\s(?:credited|debited)\s(?:to|from)\sX{2,8}\d{4}\b"""),
    )

    override fun account(text: String, type: String): FoundAccount? {
        verbAccount(text, type)?.let { return it }
        CANARA_ACCT.find(text)?.let { return FoundAccount(it.g(1)!!, "account") }
        // Money into a loan from the savings account: the person's account is the savings one; the loan's digits are never taken.
        if (LOAN_WORDS.test(text)) {
            val from = FROM_SB.find(text)
            return if (from != null) FoundAccount(from.g(1)!!, "account") else null
        }
        REACHED.find(text)?.let { return FoundAccount(it.g(1)!!, "account") }
        return super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        val party = PARTY.find(text)
        // A sender or beneficiary field is the only name such a message has: no guess when it holds no name.
        if (party != null) return nameOnly(party.g(1))
        return nameOnly(sharedParty(super.merchant(text, type)))
    }

    override fun ref(text: String): String? = UPI_REF.find(text)?.g(1) ?: super.ref(text)
}
