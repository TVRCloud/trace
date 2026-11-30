package com.trace.smsparser.banks

import com.trace.smsparser.*

// LazyPay, a pay-later credit line. A purchase "Your txn TXN5812640 of Rs. 236.40 on SHOP was successful" is a spend
// on that line; it has no account number, so it goes to Review. A repayment to LazyPay settles the line, like a card
// bill: a card payment in Review, never income.

// A purchase names the shop; "on LazyPay" is a payment to LazyPay itself (a repayment).
private val PURCHASE = ri("""\b(?:txn|transaction|payment)\b[^.]{0,40}?\b$AMT\b[^.]{0,40}?\bon\s(?!LazyPay\b)$NAME\swas\ssuccessful\b""")
// A repayment that happened (received, successful, paid, done), never a reminder or an offer to repay.
private val REPAY = ri("""\brepayment\sof\s$AMT\b[^.!]{0,40}?\b(?:received|successful(?:ly)?|paid|done|completed|credited)\b|\b(?:payment|amount)\sof\s$AMT\s(?:has\sbeen\s)?received\stowards\syour\sLazyPay\b|\bpayment\sof\s$AMT\s(?:against|towards|for)\syour\sLazyPay\b|\bpayment\sof\s$AMT\son\sLazyPay\swas\ssuccessful\b""")
private val REFUND_WORD = ri("""\brefund(?:ed)?\b|\breversed\b""")
private val TXN_REF = ri("""\b(TXN\d{6,20})\b""")

class LazyPayParser : AppParser() {
    override val id = "lazypay"
    override val bankName: String? = "LazyPay"
    override val senderIds = listOf("LZYPAY")

    override val shapes: List<Rx> = listOf(PURCHASE, REPAY)

    override fun direction(text: String): FoundDirection? {
        if (PURCHASE.test(text) && !REFUND_WORD.test(text)) return FoundDirection(EXPENSE, false)
        return super.direction(text)
    }

    override fun cardPayment(text: String): Boolean = REPAY.test(text) || super.cardPayment(text)

    override fun account(text: String, type: String): FoundAccount? = null

    override fun merchant(text: String, type: String): String? = cleanParty(PURCHASE.find(text)?.g(1)) ?: super.merchant(text, type)

    override fun ref(text: String): String? = TXN_REF.find(text)?.g(1) ?: super.ref(text)
}
