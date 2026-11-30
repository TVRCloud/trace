package com.trace.smsparser.banks

import com.trace.smsparser.*

// Bank of Baroda and BOBCARD (mirrors banks/bob.ts). An account alert puts "Dr."/"Cr." right after the amount; a
// transfer names the account with dots; an account number may show six digits (last four 9628); a card spend reads
// "spent on your BOBCARD ending 3381 at SHOP". A "Cr"/"Dr" after a balance is the balance's sign, never the money's
// direction; BOBCARD is a credit card, so paying it is a card bill payment.

/** "Dr."/"Cr." right after the message's first amount, which must not be a balance or an available amount. */
private val FIRST_AMOUNT_DR_CR = ri("""^(?:ALERT:\s)?(?:Rs\.?|INR|₹)\s?[\d,]{1,12}(?:\.\d{1,2})?\s(Dr|Cr)\.?\s""")
/** A loan account in the message: money into a loan is its repayment, read by the shared loan rule. */
private val LOAN = ri("""\bloan\s(?:a/c|acct|account)\b""")
/** Money into or for a BOBCARD (a credit card): its bill, never spending or income. */
private val BOBCARD_PAID = ri("""\b(?:payment\sof\s(?:Rs\.?|INR|₹)\s?[\d,.]{1,15}\s(?:on|towards|to|for)\s(?:your\s)?BOBCARD|credited\sto\s(?:your\s)?BOBCARD|BOBCARD\s(?:bill\s)?payment|to:\s?BOBCARD(?:\s(?:ending\s)?[x*]{0,4}\d{4})?(?=\.|,|\z|\s(?:Total|on|Ref)\b)|towards\s(?:your\s)?BOBCARD\b|payment\s(?:of\s(?:Rs\.?|INR|₹)\s?[\d,.]{1,15}\s)?received\stowards\s(?:your\s)?BOBCARD|BOBCARD\s(?:ending\s)?\d{4}\spayment\sof\s(?:Rs\.?|INR|₹)\s?[\d,.]{1,15}\s(?:has\sbeen\s)?(?:received|credited))""")
private val SPENT_OR_REFUND = ri("""\b(?:spent|refund(?:ed)?)\b""")
private val PAID_CARD = ri("""\bBOBCARD\s(?:ending\s)?(?:[x*]{0,8})(\d{4})\b""")
private val CARD_ENDING = ri("""\bBOBCARD\sending\s(\d{4})\b""")
private val ACCT = ri("""(?<!\b(?:loan|card|BOBCARD)\s)\bA/c\s(?:\.{2,4}|[X*]{1,8})\d{0,8}?(\d{4})\b""")
private val CASH_DEPOSIT = ri("""\bdeposited\sin\scash\b""")
private val TO_COLON = ri("""\bto:\s?$NAME\.(?:\s|\z)""")
private val CR_TO = ri("""\bCr\.\sto\s([\w.-]{1,60}@[A-Za-z][\w-]{0,30})(?![\w@])""")
private val OWN_CARD_NAME = ri("""^BOBCARD(?:\s(?:ending\s)?[x*]{0,4}\d{4})?\z""")
private val REF1 = ri("""\bRef:\s?(\d{6,16})\b""")
private val REF2 = rx("""\bIMPS/(\d{12})\b""")

class BobParser : PublicSectorParser() {
    override val id = "bob"
    override val bankName: String? = "Bank of Baroda"
    override val senderIds = listOf("BOBSMS", "BOBTXN", "BOBCRD")
    override val packageNames = listOf("com.bankofbaroda.mconnect")

    override val shapes: List<Rx> = listOf(
        ri("""^Rs\.[\d,.]{1,15}\s(?:Dr|Cr)\.\s(?:from|to)\s"""),
        ri("""^Rs\.[\d,.]{1,15}\stransferred\sfrom\sA/c\s\.{2,4}\d{4}\sto:"""),
        ri("""^Rs\.[\d,.]{1,15}\scredited\sto\sA/c\sX{1,8}\d{4,8}\svia\s"""),
        ri("""\bspent\son\syour\sBOBCARD\sending\s\d{4}\b"""),
    )

    override fun cardPayment(text: String): Boolean {
        // A spend or a refund on the card is never its bill payment, whatever a promo line after it says: only the
        // sentence holding the amount is read.
        val sentence = moneySentence(text)
        if (SPENT_OR_REFUND.test(sentence)) return super.cardPayment(text)
        return BOBCARD_PAID.test(sentence) || super.cardPayment(text)
    }

    override fun paidCard(text: String): FoundAccount? {
        val card = PAID_CARD.find(text)
        return if (card != null) FoundAccount(card.g(1)!!, "card") else super.paidCard(text)
    }

    override fun direction(text: String): FoundDirection? {
        if (LOAN.test(text)) return super.direction(text)
        val drCr = FIRST_AMOUNT_DR_CR.find(text)
        if (drCr != null) return FoundDirection(if (drCr.g(1)!!.lowercase() == "dr") EXPENSE else INCOME, false)
        return super.direction(text)
    }

    override fun account(text: String, type: String): FoundAccount? {
        // Two accounts in one message: the one next to the verb that matches the direction (ticket 156).
        verbAccount(text, type)?.let { return it }
        CARD_ENDING.find(text)?.let { return FoundAccount(it.g(1)!!, "card") }
        ACCT.find(text)?.let { return FoundAccount(it.g(1)!!, "account") }
        return super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        // A cash deposit names no payer; a card bill payment has no other party (the card is the person's own).
        if (CASH_DEPOSIT.test(text) || cardPayment(text)) return null
        val toColon = TO_COLON.find(text)
        val crTo = CR_TO.find(text)
        val name = cleanParty(toColon?.g(1)) ?: crTo?.g(1) ?: sharedParty(super.merchant(text, type))
        // A card's own name and digits are never the other party ("to:BOBCARD 3381"); a shop called "BOBCARD STATIONERS" is.
        return if (name != null && !OWN_CARD_NAME.test(name)) nameOnly(name) else null
    }

    override fun ref(text: String): String? = REF1.find(text)?.g(1) ?: REF2.find(text)?.g(1) ?: super.ref(text)
}
