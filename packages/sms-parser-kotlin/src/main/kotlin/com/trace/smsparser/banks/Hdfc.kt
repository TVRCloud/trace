package com.trace.smsparser.banks

import com.trace.smsparser.*

// HDFC Bank. A card alert names the card by four plain digits and the shop after "At" ("Spent Rs.93.00 On HDFC Bank
// Card 5150 At ..PINE CORNER On 2026-10-03:..."); a NEFT credit carries the payer inside "NEFT Cr-<IFSC>-<NAME>-...";
// a NetBanking payment starts "Payment Successful!" and has no debit word.

private val NETBANKING_PAYEE = ri("""\bA/c\s[*xX]{0,8}\d{4}\sto\s${NAME}\svia\sHDFC Bank NetBanking\b""")
private val PAYMENT_SUCCESSFUL = ri("""^Payment\sSuccessful!""")
private val FROM_AC = ri("""\bfrom\sA/c\b""")
private val CARD_NAMED = ri("""\bHDFC\sBank\s(?:credit\s|debit\s)?card\s[x*]{0,4}(\d{4})\b""")
private val MERCHANT_PATTERNS = listOf(
    ri("""^Spent\b(?:[^.]|\.(?=\d)){0,80}?\bAt\s\.{0,4}${NAME}\sOn\s\d"""), // card spend
    ri("""\bReversed!(?:[^.]|\.(?=\d)){0,80}?\bBy\s${NAME}\sOn\s\d"""), // card reversal
    ri("""\bNEFT\s?Cr-[A-Z0-9]{1,20}-([^-.]{2,60})"""), // NEFT credit
    NETBANKING_PAYEE,
)

class HdfcParser : KnownBankParser() {
    override val id = "hdfc"
    override val bankName: String? = "HDFC Bank"
    override val senderIds = listOf("HDFCBK")
    override val packageNames = listOf("com.snapwork.hdfc")

    override val shapes = listOf(
        ri("""^Spent\sRs\.?\s?[\d,.]{1,15}\sOn\sHDFC\sBank\sCard\s[x*]{0,4}\d{4}\sAt\s"""),
        ri("""^Sent\sRs\.?\s?[\d,.]{1,15}\sFrom\sHDFC\sBank\sA/C\s[x*]{0,8}\d{4}\sTo\s"""),
        ri("""\bdeposited\sin\sHDFC\sBank\sA/c\s[x*]{1,8}\d{4}\b"""),
        ri("""\bcredited\sto\sHDFC\sBank\sA/c\s[x*]{1,8}\d{4}\b"""),
        ri("""^Transaction\sReversed!\s?On\sHDFC\sBank\s"""),
        ri("""^Payment\sSuccessful!\sRs\.?\s?[\d,.]{1,15}\sfrom\sA/c\s[*xX]{0,8}\d{4}\sto\s"""),
    )

    override fun direction(text: String): FoundDirection? {
        val shared = super.direction(text)
        if (shared != null) return shared
        return if (PAYMENT_SUCCESSFUL.test(text) && FROM_AC.test(text)) FoundDirection(EXPENSE, false) else null
    }

    override fun account(text: String, type: String): FoundAccount? {
        val shared = super.account(text, type)
        if (shared != null) return shared
        val card = CARD_NAMED.find(text)
        return if (card != null) FoundAccount(card.g(1)!!, "card") else null
    }

    override fun merchant(text: String, type: String): String? {
        for (re in MERCHANT_PATTERNS) {
            val party = cleanParty(re.find(text)?.g(1))
            if (party != null) return party
        }
        return sharedParty(super.merchant(text, type))
    }
}
