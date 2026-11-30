package com.trace.smsparser.banks

import com.trace.smsparser.*

// CRED. Its own SMS confirm a credit card bill paid through the app: "Payment of Rs.8,465 has been successfully
// credited towards your ICICI Bank Credit Card." That is money between the person's own accounts, so it is a card
// payment (Review, never income or spending). The bank named is the card's, which helps the person pick the card.
// Other CRED messages (a UPI payment, rent) only repeat the paying bank's message: the generic parser reads them as
// before. Only the CREDIN SMS header is claimed, not the CRED app's package, so its notifications read as before.

private val CRED_SPACES = rx("""\s+""")

class CredParser : AppParser() {
    override val id = "cred"
    // The card's bank from the text ("ICICI Bank"), not CRED: it is the card that was paid.
    override val bankName: String? = null
    override val senderIds = listOf("CREDIN")

    override val shapes: List<Rx> = listOf(
        ri("""^Payment\sof\s$AMT\shas\sbeen\s(?:successfully\s)?credited\stowards\syour\s[A-Za-z ]{2,40}?Credit\sCard\b"""),
    )

    /**
     * CRED's own bill shape is a card payment even when a cashback line follows it ("You earned cashback of Rs.20"); or
     * a message the shared rule already calls a card payment. A spend made with a card ("payment of Rs 799 to Airtel
     * using credit card") is never one, so it goes to the generic parser.
     */
    override fun cardPayment(text: String): Boolean = hasShape(CRED_SPACES.replace(text, " ").trim()) || super.cardPayment(text)

    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        val flat = CRED_SPACES.replace(text, " ").trim()
        if (!hasShape(flat) && !isCardPayment(flat)) return null
        val parse = super.parse(text, receivedAt)
        return if (parse?.cardPayment == true) parse else null
    }
}
