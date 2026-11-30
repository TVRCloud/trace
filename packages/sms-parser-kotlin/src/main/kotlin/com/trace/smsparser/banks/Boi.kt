package com.trace.smsparser.banks

import com.trace.smsparser.*

// Bank of India (mirrors banks/boi.ts). A UPI debit names both sides in one sentence ("Rs.418.00 debited A/cXX2846 and
// credited to NAME via UPI Ref No ..."): money out of the person's account, the payee after "credited to". A credit or
// a cash deposit starts "BOI - Rs ..."; a NEFT credit names the sender after the IFSC; a cash deposit machine is never
// the payer.

private val DEBIT_AND_CREDIT_TO = ri("""\bdebited\sA/c\s?XX\d{4}\sand\scredited\sto\s""")
private val UNDONE = ri("""\b(?:revers(?:al|ed)|refund(?:ed)?)\b""")
private val BOI_ACCT = ri("""(?<!\b(?:loan|card)\s)\b(?:A/c|Ac|account)\s?XX(\d{4})\b""")
private val CASH_ACCEPTOR = ri("""\bCash\sAcceptor\b""")
private val PAYEE = ri("""\band\scredited\sto\s$NAME\svia\b""")
private val NEFT_IN = ri("""\bBy\sNEFTINWARD\s[A-Za-z0-9]{1,30}/([^./]{1,60}?)\s?\.""")

class BoiParser : PublicSectorParser() {
    override val id = "boi"
    override val bankName: String? = "Bank of India"
    override val senderIds = listOf("BOIIND", "BOIBNK")

    override val shapes: List<Rx> = listOf(
        ri("""^Rs\.[\d,.]{1,15}\sdebited\sA/c\s?XX\d{4}\sand\scredited\sto\s"""),
        ri("""^BOI\s-\s(?:Cash\s)?Rs\.?\s?[\d,.]{1,15}\s(?:Credited|Debited|deposited)\s"""),
    )

    override fun direction(text: String): FoundDirection? {
        // The payee is credited, the person's account debited: money out, and not an unsure read. Not when it has been
        // reversed or refunded: then the shared rules (and Review) decide.
        if (DEBIT_AND_CREDIT_TO.test(text) && !UNDONE.test(text)) return FoundDirection(EXPENSE, false)
        return super.direction(text)
    }

    override fun account(text: String, type: String): FoundAccount? {
        verbAccount(text, type)?.let { return it }
        val acct = BOI_ACCT.find(text)
        return if (acct != null) FoundAccount(acct.g(1)!!, "account") else super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        if (CASH_ACCEPTOR.test(text)) return null
        val payee = PAYEE.find(text)
        val neft = NEFT_IN.find(text)
        if (payee != null || neft != null) return nameOnly(payee?.g(1) ?: neft?.g(1))
        return nameOnly(sharedParty(super.merchant(text, type)))
    }
}
