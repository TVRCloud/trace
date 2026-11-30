package com.trace.smsparser.banks

import com.trace.smsparser.*

// Amazon Pay balance, whose messages come through Juspay: "Payment of Rs 366.85 using Apay Balance successful at
// SHOP. Updated Balance is Rs 1,137.15 - SMS by Juspay" or "Your Apay Wallet balance is debited for INR 91.35
// Transaction Reference Number is <ref> - Powered by Juspay". Only messages that name the Amazon Pay balance are read;
// the balance has no account number, so every read goes to Review.

private val BALANCE = ri("""\bApay\s(?:Wallet\s)?balance\b|\bAmazon\sPay\s(?:balance|wallet)\b""")
private val SUCCESS_AT = ri("""\bsuccessful\sat\s$NAME(?:\.\s|\.\z|\s-\s|\z)""")
private val REF_NUMBER = ri("""\bReference\sNumber\s(?:is\s)?:?\s?(\d{6,22})\b""")

class JuspayParser : AppParser() {
    override val id = "juspay"
    override val bankName: String? = "Amazon Pay balance"
    override val senderIds = listOf("JUSPAY")

    override val shapes: List<Rx> = listOf(
        ri("""^Your\sApay\sWallet\sbalance\sis\sdebited\sfor\s$AMT\b"""),
        ri("""^Payment\sof\s$AMT\susing\sApay\sBalance\ssuccessful\sat\s\S"""),
    )

    override fun parse(text: String, receivedAt: Long): MoneyParse? = if (BALANCE.test(text)) super.parse(text, receivedAt) else null

    override fun account(text: String, type: String): FoundAccount? = null

    override fun merchant(text: String, type: String): String? {
        val at = SUCCESS_AT.find(text)
        return cleanParty(at?.g(1)) ?: (if (type == INCOME) super.merchant(text, type) else null)
    }

    override fun ref(text: String): String? = REF_NUMBER.find(text)?.g(1) ?: super.ref(text)
}
