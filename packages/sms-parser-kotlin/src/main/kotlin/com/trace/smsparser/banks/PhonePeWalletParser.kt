package com.trace.smsparser.banks

import com.trace.smsparser.*

// PhonePe wallet. Only messages about the wallet itself are read ("You've paid Rs.48.70 via PhonePe wallet for
// SHOP."): a PhonePe UPI payment leaves the person's bank account, whose own message already records it, so anything
// that does not name the wallet goes to the generic parser as before. A wallet has no account number, so every read
// goes to Review. Only the PHONPE SMS header is claimed: the PhonePe app's own notifications keep reading through the
// shared rules, so claiming its package would change them.

private val WALLET = ri("""\bPhonePe\swallet\b""")
private val PP_SPACES = rx("""\s+""")
private val WALLET_SPLIT = rx("""(?<!\b(?:Rs|no))\.\s+(?=[A-Z])""")
private val INCOME_HEAD = ri("""\b(?:added|credited|refunded|reversed|received)\b""")
private val EXPENSE_HEAD = ri("""\b(?:paid|spent|debited|sent|used)\b""")
private val WALLET_FOR = ri("""\bvia\sPhonePe\swallet\sfor\s$NAME(?:\.\s|\.\z|\z)""")
private val REFUND_FROM = ri("""\b(?:paid\sto|from)\s$NAME\s(?:was\s|has\sbeen\s)?(?:refunded|reversed|credited)\b""")

/**
 * The sentence that names the wallet ("You've paid Rs.48 to SHOP. Cashback of Rs.5 credited to your PhonePe
 * wallet." gives the second one): its amount, verb and payee are the wallet's; another sentence may be about other
 * money. A "." in "Rs." or inside an amount does not end a sentence.
 */
private fun walletSentence(text: String): String {
    val flat = PP_SPACES.replace(text, " ").trim()
    return jsSplit(flat, WALLET_SPLIT).firstOrNull { WALLET.test(it) } ?: flat
}

class PhonePeWalletParser : AppParser() {
    override val id = "phonepe_wallet"
    override val bankName: String? = "PhonePe wallet"
    override val senderIds = listOf("PHONPE")

    override val shapes: List<Rx> = listOf(
        ri("""^$YOUVE\spaid\s$AMT\svia\sPhonePe\swallet\sfor\s\S"""),
        ri("""^$AMT\s(?:has\sbeen\s)?(?:added|credited|refunded)\sto\syour\sPhonePe\swallet\b"""),
    )

    override fun parse(text: String, receivedAt: Long): MoneyParse? = if (WALLET.test(text)) super.parse(text, receivedAt) else null

    override fun amount(text: String): FoundAmount? = super.amount(walletSentence(text))

    /**
     * Only the words before "PhonePe wallet", in its own sentence, say which way the money went, so a shop with "REFUND"
     * in its name after it never turns a payment into income. Money coming back is tested first: "Rs.62 paid to RIDES
     * was refunded to your PhonePe wallet" is a refund.
     */
    override fun direction(text: String): FoundDirection? {
        val sentence = walletSentence(text)
        val at = WALLET.search(sentence)
        val head = if (at > 0) sentence.slice(0, at) else ""
        if (INCOME_HEAD.test(head)) return FoundDirection(INCOME, false)
        if (EXPENSE_HEAD.test(head)) return FoundDirection(EXPENSE, false)
        return null
    }

    override fun account(text: String, type: String): FoundAccount? = null

    override fun merchant(text: String, type: String): String? {
        val sentence = walletSentence(text)
        if (type == EXPENSE) return cleanParty(WALLET_FOR.find(sentence)?.g(1))
        // A refund names who paid it back ("paid to RIDES was refunded", "refund from RIDES").
        val back = REFUND_FROM.find(sentence)
        return cleanParty(back?.g(1)) ?: sharedParty(super.merchant(sentence, type))
    }
}
