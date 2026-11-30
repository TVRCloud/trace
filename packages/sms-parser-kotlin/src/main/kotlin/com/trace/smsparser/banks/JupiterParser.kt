package com.trace.smsparser.banks

import com.trace.smsparser.*
import java.time.YearMonth

// Jupiter Edge, a RuPay credit card issued with CSB Bank. A spend is written "Rs.63.45 debited to your Edge CSB Bank
// RuPay Credit Card ending 4417 on <date> ...": "debited to your ... Credit Card" is a spend on the card, never a
// payment to it. A credit to the card is a bill payment unless the sentence that holds the amount says refund,
// reversal or cashback (a promo line after it does not count). Its dates are month first ("11/5/26" is 5 November),
// which the shared reader would read day first, so this parser reads them itself.

private const val EDGE = """(?:Edge\s)?(?:CSB\sBank\s)?(?:RuPay\s)?Credit\sCard\sending\s\d{4}"""
private val MONTH_FIRST = ri("""\bon\s(\d{1,2})/(\d{1,2})/(\d{2}|\d{4})(?:,?\s(?:at\s)?(\d{1,2}):(\d{2})\s?([AP]M)?)?(?!\d)""")
// A message is sent right after the payment: a date later than a few minutes after it arrived is not trusted.
private const val FUTURE_SLACK_MS = 10L * 60 * 1000
private val DEBITED_TO_CARD = ri("""\bdebited\sto\syour\b[^.]{0,40}?\bcredit\scard\b""")
private val BACK_WORD = ri("""\brefund(?:ed)?\b|\breversal\b|\breversed\b|\bcashback\b""")
private val CREDITED_TO_CARD = ri("""\bcredited\sto\syour\b[^.]{0,40}?\bcredit\scard\b""")

class JupiterParser : AppParser() {
    override val id = "jupiter"
    override val bankName: String? = "CSB Bank (Jupiter Edge)"
    override val senderIds = listOf("JTEDGE")

    override val shapes: List<Rx> = listOf(
        ri("""^$AMT\sdebited\sto\syour\s$EDGE\b"""),
        ri("""^(?:Refund\sof\s)?$AMT\s(?:refund\s)?(?:has\sbeen\s)?credited\sto\syour\s$EDGE\b"""),
    )

    override fun cardPayment(text: String): Boolean {
        val sentence = moneySentence(text)
        if (DEBITED_TO_CARD.test(sentence)) return false
        if (BACK_WORD.test(sentence)) return false
        if (CREDITED_TO_CARD.test(sentence) && CREDIT_WORDS.test(sentence)) return true
        return super.cardPayment(text)
    }

    /** "on M/D/YY[, h:mm AM]". A date more than ten minutes after the message arrived is not trusted: the received time is used instead. */
    override fun date(text: String, receivedAt: Long): ParsedDate? {
        val m = MONTH_FIRST.find(text) ?: return super.date(text, receivedAt)
        val month = m.g(1)!!.toInt()
        val day = m.g(2)!!.toInt()
        val year = if (m.g(3)!!.length == 2) 2000 + m.g(3)!!.toInt() else m.g(3)!!.toInt()
        if (month < 1 || month > 12 || day < 1 || day > 31) return null
        var hours = if (m.g(4) != null) m.g(4)!!.toInt() else 12
        val minutes = if (m.g(5) != null) m.g(5)!!.toInt() else 0
        val meridiem = m.g(6)
        if (meridiem != null) hours = (hours % 12) + (if (meridiem.uppercase() == "PM") 12 else 0)
        if (hours > 23 || minutes > 59) return null
        // "2/30/26" is no date.
        if (day > YearMonth.of(year, month).lengthOfMonth()) return null
        val date = istToDate(year, month - 1, day, hours, minutes)
        if (date > receivedAt + FUTURE_SLACK_MS) return null
        return ParsedDate(date, m.g(4) != null)
    }
}
