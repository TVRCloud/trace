package com.trace.smsparser.banks

import com.trace.smsparser.*

// slice (a small finance bank account, UPI and a credit card). Shapes it sends: "Sent Rs.85 to NAME (UPI transaction
// success). Sent from slice.", "Rs. 67 spent on your credit card xx4417 at SHOP on <date>", "Your slice credit card
// transaction of RS. 899 on shop.in is successful.", "You've got ₹740 from NAME in your slice bank a/c xx4417.", and a
// card bill payment "Repayment of Rs.2,315 received for the slice credit card" (Review, never income). Messages with
// no account digits go to Review. A "Sent ... to" names the payee's account, never the person's, so it gives no digits
// unless it says "from slice a/c".

private val CARD_TXN = ri("""\bslice\scredit\scard\stransaction\sof\s$AMT\son\s(\S{1,60}?)\sis\ssuccessful\b""")
// "You've got ₹740 from NAME in your slice bank a/c xx4417": money received into the account.
private val GOT = ri("""^$YOUVE\sgot\s$AMT\sfrom\s$NAME\sin(?:to)?\syour\sslice\s(?:bank\s)?a/c\sxx(\d{4})\b""")
private val INTO_ACCOUNT = ri("""\bin(?:to)?\syour\sslice\s(?:bank\s)?a/c\sxx(\d{4})\b""")
private val REPAYMENT = ri("""\b(?:re)?payment\sof\s$AMT\sreceived\sfor\s(?:the\s|your\s)?slice\scredit\scard\b""")
private val SENT_START = ri("""^Sent\s""")
private val FROM_SLICE = ri("""\bfrom\sslice\s(?:bank\s)?a/c\s?xx\d{4}\b""")
private val SENT_TO = ri("""^Sent\s$AMT\sto\s(\S[^.(;]{0,58}?)\s\(""")

class SliceParser : AppParser() {
    override val id = "slice"
    override val bankName: String? = "slice"
    override val senderIds = listOf("SLCEIT", "SLCBNK")

    override val shapes: List<Rx> = listOf(
        ri("""^Sent\s$AMT\sto\s\S[^.(]{0,58}?\s\(UPI\b"""),
        ri("""\b$AMT\sspent\son\syour\s(?:slice\s)?credit\scard\sxx\d{4}\sat\s\S"""),
        CARD_TXN,
        GOT,
        ri("""\bfrom\sslice\sa/c\sxx\d{4}\sto\s\S"""),
    )

    override fun direction(text: String): FoundDirection? {
        // "Your slice credit card transaction of RS. 899 on shop.in is successful" carries no debit word.
        if (CARD_TXN.test(text)) return FoundDirection(EXPENSE, false)
        if (GOT.test(text)) return FoundDirection(INCOME, false)
        return super.direction(text)
    }

    override fun cardPayment(text: String): Boolean {
        if (REPAYMENT.test(text)) return true
        return super.cardPayment(text)
    }

    override fun account(text: String, type: String): FoundAccount? {
        // Money into the account: the slice a/c it went into, not a card it came from.
        val into = if (type == INCOME) INTO_ACCOUNT.find(text) else null
        if (into != null) return FoundAccount(into.g(1)!!, "account")
        // "Sent Rs.500 to a/c XXXX5521": that is the payee's account.
        if (SENT_START.test(text) && !FROM_SLICE.test(text)) return null
        return super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        if (type == EXPENSE) {
            // "Sent Rs.85 to NAME (UPI ...). Sent from slice.": only the payee position names the payee.
            if (SENT_START.test(text)) return cleanParty(SENT_TO.find(text)?.g(1))
            return cleanParty(CARD_TXN.find(text)?.g(1)) ?: super.merchant(text, type)
        }
        return cleanParty(GOT.find(text)?.g(1)) ?: sharedParty(super.merchant(text, type))
    }
}
