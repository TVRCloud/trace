package com.trace.smsparser.banks

import com.trace.smsparser.*

// India Post Payments Bank. A debit is written "A/C X1234 Debit Rs. ... for UPI to <UPI id>" ("Debit" before the
// amount, which the shared direction rule does not read), a credit "You have received a payment of Rs. ... in a/c
// X1234 ... from <name> thru IPPB" (the shared rule sees "payment of" as a debit word too), and "A/C X1234 Credit Rs. ...
// for UPI from <UPI id>". A "Debit" whose own sentence also says refund or reversal is an unsure read; like every
// parser in this group such a read waits in Review either way. A help line ("For refund queries call ...") is not that
// sentence and does not count.

private val DEBIT = ri("""^A/C\sX\d{4}\sDebit\s(?:Rs\.?|INR)\s?\d""")
private val CREDIT = ri("""^A/C\sX\d{4}\sCredit\s(?:Rs\.?|INR)\s?\d""")
// Money coming back, in the sentence that holds the amount (never a help line).
private val BACK = ri("""\b(?:refund(?:ed)?|reversed|reversal)\b""")
private val IP_WHITESPACE = rx("""\s+""")
private fun backInMoneySentence(text: String): Boolean = BACK.test(moneySentence(IP_WHITESPACE.replace(text, " ").trim()))
private val RECEIVED = ri("""\breceived\sa\spayment\sof\s(?:Rs\.?|INR)\s?\d""")
private val THRU = ri("""\bfrom\s$NAME\sthru\sIPPB\b""")
private val INFO_REF = ri("""\bInfo:\s?UPI/(?:CREDIT|DEBIT)/(\d{6,22})\b""")

class IppbParser : SmallFinanceParser() {
    override val id = "ippb"
    override val bankName: String? = "India Post Payments Bank"
    override val senderIds = listOf("IPBMSG")

    override val shapes: List<Rx> = listOf(
        DEBIT, CREDIT,
        ri("""\breceived\sa\spayment\sof\sRs\.?\s?[\d,.]{1,15}\sin\sa/c\sX\d{4}\b"""),
    )

    override fun direction(text: String): FoundDirection? {
        if (DEBIT.test(text)) return FoundDirection(EXPENSE, backInMoneySentence(text))
        if (CREDIT.test(text)) return FoundDirection(INCOME, false)
        if (RECEIVED.test(text)) return FoundDirection(INCOME, false)
        return super.direction(text)
    }

    override fun merchant(text: String, type: String): String? {
        if (type == INCOME) {
            val thru = THRU.find(text)
            if (thru != null) return cleanParty(thru.g(1))
        }
        return cleanVpa(vpaAfter(if (type == EXPENSE) "to" else "from", text)) ?: sharedParty(super.merchant(text, type))
    }

    override fun ref(text: String): String? = INFO_REF.find(text)?.g(1) ?: super.ref(text)
}
