package com.trace.smsparser.banks

import com.trace.smsparser.*

// Utkarsh Small Finance Bank SuperCard (a credit card). A spend reads "Rs. ... spent on your Utkarsh SuperCard XX1234
// for UPI - <UPI id> on <date>" or "... for <shop> on <date>": the card's last four are taken in that spend shape only.
// Money paid to the card is a card bill payment, kept in Review with the card's own digits.

private val SPEND_CARD = ri("""\bspent\son\syour\sUtkarsh\sSuperCard\s[x*]{0,8}(\d{4})\b""")
// Money taken on the card itself ("EMI of Rs ... debited on your Utkarsh SuperCard XX1234").
private val ON_CARD = ri("""\b(?:debited|charged)\son\syour\s(?:Utkarsh\s)?SuperCard\s[x*]{0,8}(\d{4})\b""")
private val ANY_CARD = ri("""\bSuperCard\s[x*]{0,8}(\d{4})\b""")
private const val CARD_NAME = """(?:Utkarsh\sSuperCard\b|\bSuperCard\s[x*]{0,8}\d{4}\b)"""
private val PAID_TO_CARD = ri("""\b(?:paid|payment|repayment|repaid|credited|received|towards)\b[^.]{0,60}?$CARD_NAME|\bSuperCard\s[x*]{0,8}\d{4}\s(?:bill\s)?(?:repayment|payment)\b""")
private val UPI_FOR = ri("""\bfor\sUPI\s?[-–]\s?([\w.-]{1,60}@[A-Za-z][\w-]{0,30}(?:\.[\w-]{1,30}){0,2})(?![\w@])""")
private val SHOP_FOR = ri("""\bSuperCard\s[x*]{0,8}\d{4}\sfor\s$NAME\son\s""")

class UtkarshParser : SmallFinanceParser() {
    override val id = "utkarsh"
    override val bankName: String? = "Utkarsh Small Finance Bank"
    override val senderIds = listOf("UTKSPR", "UTKSFB")

    override val shapes: List<Rx> = listOf(ri("""\bspent\son\syour\sUtkarsh\sSuperCard\s[x*]{0,8}\d{4}\sfor\s"""))

    override fun cardPayment(text: String): Boolean = (!SPEND_CARD.test(text) && PAID_TO_CARD.test(text)) || super.cardPayment(text)

    override fun paidCard(text: String): FoundAccount? {
        val card = ANY_CARD.find(text)
        return if (card != null) FoundAccount(card.g(1)!!, "card") else super.paidCard(text)
    }

    override fun account(text: String, type: String): FoundAccount? {
        val card = SPEND_CARD.find(text) ?: ON_CARD.find(text)
        if (card != null) return FoundAccount(card.g(1)!!, "card")
        return if (ANY_CARD.test(text)) null else super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        if (!SPEND_CARD.test(text)) return if (ANY_CARD.test(text)) null else sharedParty(super.merchant(text, type))
        val upi = UPI_FOR.find(text)
        if (upi != null) return cleanVpa(upi.g(1))
        return cleanParty(SHOP_FOR.find(text)?.g(1))
    }
}
