package com.trace.smsparser.banks

import com.trace.smsparser.*

// Dhanlaxmi Bank. A UPI message carries a quoted "UPI TXN: /<ref>-<note> /..." field: an expense names the payee's UPI
// id between slashes, an income names the payer after "Payment from"; a two-account message ("is credited for Rs.X
// ... and debited from a/c no. XXXX5678") takes the account next to the verb that matches the direction.

// "Payment from PhonePe" names the app the money came through, not a person.
private val APP = ri("""^(?:PhonePe|GPay|Google\sPay|Paytm|BHIM|Amazon\sPay|CRED|Mobikwik)\z""")
private val UPI_TXN = ri("""\bUPI\sTXN:""")
private val PAYEE_VPA = rx("""/([\w.-]{1,60}@[A-Za-z][\w-]{0,30})/""")
private val PAYMENT_FROM = ri("""/Payment\sfrom\s([A-Za-z][A-Za-z .]{1,40}?)\s?(?:/|"|\z)""")
private val TXN_REF = ri("""\bUPI\sTXN:\s?/(\d{12})\b""")

class DhanlaxmiParser : PrivateBankParser() {
    override val id = "dhanlaxmi"
    override val bankName: String? = "Dhanlaxmi Bank"
    override val senderIds = listOf("DHANBK")

    override val shapes: List<Rx> = listOf(
        ri("""^INR\s[\d,.]{1,15}\sis\s(?:debited\sfrom|credited\sto)\sA/c\sX{2,10}\d{4}\son\s\S{1,12}\s-\s"?UPI\sTXN:"""),
        ri("""^Your\sa/c\sno\.\sX{2,12}\d{4}\sis\s(?:credited|debited)\sfor\sRs\.?\s?[\d,.]{1,15}\son\s\S{1,12}\sand\s(?:debited\sfrom|credited\sto)\sa/c\sno\."""),
    )

    override fun account(text: String, type: String): FoundAccount? = verbAccount(text, type) ?: super.account(text, type)

    override fun merchant(text: String, type: String): String? {
        if (UPI_TXN.test(text)) {
            if (type == EXPENSE) return PAYEE_VPA.find(text)?.g(1)
            val from = cleanParty(PAYMENT_FROM.find(text)?.g(1))
            return if (from != null && !APP.test(from)) from else null
        }
        return sharedParty(super.merchant(text, type))
    }

    override fun ref(text: String): String? = TXN_REF.find(text)?.g(1) ?: super.ref(text)
}
