package com.trace.smsparser.banks

import com.trace.smsparser.*

// What the payment app, wallet and card app parsers share (ticket 175). Apps rarely print the person's account: a
// wallet or a pay-later line has no account number, and an app's copy of a UPI payment would only repeat the bank's
// own message. So these parsers never invent digits, and a figure such as a wallet balance with no account to belong
// to is dropped rather than kept on a parse a later step might attach to a guessed account.

/** An amount as printed: "Rs.1,265.30", "₹ 97", "INR 43". */
const val AMT = """(?:Rs\.?|INR|₹)\s?\d[\d,]{0,11}(?:\.\d{1,2})?"""

/** "You've", with a straight or a curly apostrophe, or none. */
const val YOUVE = """You['’]?ve"""

private val PHONE_VPA = rx("""^\+?\d{6,}@""")
private val TRAILING_DATE = ri("""\s+on\s+\d{1,4}[-/ .][A-Za-z0-9]{1,9}[-/ .]\d{2,4}(?:,?\s+(?:at\s+)?\d{1,2}[:.]\d{2}(?::\d{2})?(?:\s?[AP]M)?)?\s*\z""")
private val LONG_NUMBER = ri("""(?:\s+(?:of|on|to|for|no\.?))?\s+\+?\d{7,}\b""")
private val APP_SPACES = rx("""\s+""")
private val APP_LETTER = rx("""[A-Za-z]""")

/**
 * A party name as an app prints it, minus what never belongs to it: a trailing " on <date> (at <time>)", a phone or
 * account number (a run of seven or more digits) and a UPI id made only of digits (a phone number).
 */
fun cleanAppParty(value: String?): String? {
    if (value.isNullOrEmpty()) return null
    if (PHONE_VPA.test(value.trim())) return null
    var v = TRAILING_DATE.replaceFirst(value, "")
    v = LONG_NUMBER.replace(v, "")
    v = APP_SPACES.replace(v, " ").trim()
    return if (v.length >= 2 && APP_LETTER.test(v)) v else null
}

abstract class AppParser : KnownBankParser() {
    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        var parse = super.parse(text, receivedAt) ?: return null
        if (parse.merchant != null) parse = parse.copy(merchant = cleanAppParty(parse.merchant))
        if (parse.last4.isNullOrEmpty()) {
            // No account to book it on: it is always checked in Review, so its score never claims otherwise.
            parse = parse.copy(
                balanceMinor = null,
                availableLimitMinor = null,
                confidence = if (parse.confidence > REVIEW_CEILING) REVIEW_CEILING else parse.confidence,
            )
        }
        return parse
    }
}
