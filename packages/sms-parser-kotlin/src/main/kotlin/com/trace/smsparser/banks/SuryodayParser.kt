package com.trace.smsparser.banks

import com.trace.smsparser.*

// Suryoday Small Finance Bank credit card. A spend reads "Rs ... spent on [<card name>] Suryoday SFB CC 1234 on <date>
// at <time>. Avlb Rs ...": the card's last four follow "CC" in that spend shape only, the available limit follows "Avlb",
// and no shop is printed (the "to 9000..." in its help line is a phone number, never a payee). Money paid to the card
// is a card bill payment, kept in Review. The "Avlb Rs ..." figure is removed before the amount is read, so a spend
// abroad never books the limit.

private val SY_WHITESPACE = rx("""\s+""")
private val SPEND_CARD = ri("""\bspent\s(?:on\s(?:[A-Za-z]{1,20}\s){0,3}|at\s[^.]{1,60}?\susing\s(?:your\s)?)Suryoday\sSFB\sCC\s(\d{4})\b""")
private val ANY_CARD = ri("""\bSuryoday\sSFB\sCC\s(\d{4})\b""")
private val PAID_TO_CARD = ri("""\b(?:paid|payment|repayment|credited|received|towards)\b[^.]{0,60}?\bSuryoday\sSFB\sCC\s\d{4}\b""")
private val AVLB = ri("""\bAvlb\.?\s(?:Rs\.?|INR)\s?(\d{1,3}(?:,\d{2,3}){0,5}(?:\.\d{1,2})?|\d{1,13}(?:\.\d{1,2})?)(?![\d,])""")
private val SPENT_AT = ri("""\bspent\sat\s([^.]{1,60}?)\susing\s(?:your\s)?Suryoday\sSFB\sCC\s\d{4}\b""")

/** The sentence holding the amount: a promo or help line naming the card never decides anything. */
private fun money(text: String): String = moneySentence(AVLB.replaceFirst(SY_WHITESPACE.replace(text, " ").trim(), " "))

class SuryodayParser : SmallFinanceParser() {
    override val id = "suryoday"
    override val bankName: String? = "Suryoday Small Finance Bank"
    override val senderIds = listOf("SSFBNK")

    override val shapes: List<Rx> = listOf(
        ri("""^(?:Rs\.?|INR)\s?[\d,.]{1,15}\sspent\son\s(?:[A-Za-z]{1,20}\s){0,3}Suryoday\sSFB\sCC\s\d{4}\b"""),
    )

    override fun amount(text: String): FoundAmount? = super.amount(AVLB.replaceFirst(text, " "))

    override fun cardPayment(text: String): Boolean {
        val sentence = money(text)
        return (!SPEND_CARD.test(sentence) && PAID_TO_CARD.test(sentence)) || super.cardPayment(text)
    }

    override fun paidCard(text: String): FoundAccount? {
        val card = ANY_CARD.find(text)
        return if (card != null) FoundAccount(card.g(1)!!, "card") else super.paidCard(text)
    }

    override fun account(text: String, type: String): FoundAccount? {
        val sentence = money(text)
        val card = SPEND_CARD.find(sentence)
        if (card != null) return FoundAccount(card.g(1)!!, "card")
        // A money sentence naming the card outside its spend shape never lends the card's digits to a bank account read.
        return if (ANY_CARD.test(sentence)) null else super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        // Its card messages name no shop; anything the shared reader finds is the help line.
        val sentence = money(text)
        val at = SPENT_AT.find(sentence)
        if (at != null) return cleanParty(at.g(1))
        return if (ANY_CARD.test(sentence)) null else super.merchant(text, type)
    }

    override fun availableLimit(text: String): FoundFigure? {
        val m = AVLB.find(text) ?: return super.availableLimit(text)
        val minor = toMinorUnits(m.g(1)!!)
        return if (minor > 0 && minor < 10_000_000_000_000L) FoundFigure(minor) else null
    }
}
