package com.trace.smsparser.banks

import com.trace.smsparser.*

// OneCard, a credit card app. Its spends start with "You've" and carry no debit word: "You've made a transaction of
// Rs. 413.60 on SHOP on card ending 4417", "You've fueled up for Rs. 1,265.30 at PUMP on card ending 4417". Only those
// spend verbs are read as a spend on the card. A cashback, a refund or an EMI conversion of an earlier purchase (no new
// money spent) goes through the shared rules; a bill payment received on the card is a card payment.

private const val SPEND_VERB = """(?:made\sa\s(?:transaction|booking|purchase|payment)|fueled\sup|shopped|spent|paid|hand-picked\s[a-z]{3,20})"""
// "on OneCard" is a payment to the card itself (its bill), never a shop.
private val SPEND = ri("""^$YOUVE\s$SPEND_VERB\s(?:of|for)\s$AMT\s(?:at|on)\s(?!OneCard\b)$NAME\son\s(?:your\s)?card\sending\s\d{4}\b""")
// "You've converted a transaction of ... into EMI": the purchase was already spent. Only that opening counts, so a
// spend followed by "Convert it to EMI in the app", or a shop called "EMI MART", is still a spend.
private val NOT_A_SPEND = ri("""^$YOUVE\sconverted\b""")
// The card's bill paid: "You've made a payment of Rs. 6,110.00 on OneCard ...", "Payment of Rs. ... received on card".
private val BILL_PAID = ri("""^$YOUVE\smade\sa\spayment\sof\s$AMT\s(?:on|to|towards)\s(?:your\s)?OneCard\b|\b(?:re)?payment\sof\s$AMT\s(?:has\sbeen\s)?received\s(?:on|towards|for)\s(?:your\s)?(?:OneCard\s)?card\sending\s\d{4}\b""")

class OneCardParser : AppParser() {
    override val id = "onecard"
    override val bankName: String? = "OneCard"
    override val senderIds = listOf("ONECRD")

    override val shapes: List<Rx> = listOf(SPEND)

    override fun direction(text: String): FoundDirection? {
        if (SPEND.test(text) && !NOT_A_SPEND.test(text)) return FoundDirection(EXPENSE, false)
        return super.direction(text)
    }

    /** The bill paid (the shared rule stops at the "." of "Rs."). */
    override fun cardPayment(text: String): Boolean {
        if (BILL_PAID.test(text)) return true
        return super.cardPayment(text)
    }

    override fun merchant(text: String, type: String): String? = cleanParty(SPEND.find(text)?.g(1)) ?: super.merchant(text, type)
}
