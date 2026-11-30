package com.trace.smsparser.banks

import com.trace.smsparser.*

// State Bank of India and SBI Card. An account is written glued to its mask ("A/cX7731"); a debit card spend says
// "by SBI Debit Card 7731 done at SHOP on 03Oct26" with no debit word.

// Only the card-spend shapes read "done at" as a debit, never a deposit or a credit.
private val CARD_DONE_AT = ri("""\bby\sSBI\s(?:Debit|Credit)\sCard\s[x*]{0,4}\d{4}\sdone\sat\s|\bdone\sat\s[^.]{1,60}?\son\syour\sSBI\s(?:Debit|Credit)\sCard\sending\s""")
private val MONEY_IN = ri("""\b(?:deposit(?:ed)?|credited|refund(?:ed)?|revers(?:al|ed))\b""")
private val GLUED = ri("""(?<!\b(?:loan|card)\s)\bA/c\s?[X*]{1,8}(\d{4})\b""")
private val CARD_DIGITS = ri("""\b(?:Debit|Credit)\sCard\s(?:ending\s(?:with\s)?)?[x*]{0,8}(\d{4})\b""")
private val DONE_AT = ri("""\bdone\sat\s${NAME}\s(?:on|has|is)\b""")
private val FROM_TRANSFER = ri("""\btransfer\sfrom\s${NAME}(?:\sRef|\s?\(|\.(?:\s|\z)|\z)""")

class SbiParser : KnownBankParser() {
    override val id = "sbi"
    override val bankName: String? = "SBI"
    override val senderIds = listOf("SBIINB", "SBIUPI", "ATMSBI", "CBSSBI", "SBICRD")
    override val packageNames = listOf("com.sbi.lotusintouch", "com.sbi.sbifreedomplus")

    override val shapes = listOf(
        CARD_DONE_AT,
        ri("""\bspent\son\syour\sSBI\sCredit\sCard\sending(?:\swith)?\s\d{4}\b"""),
        ri("""\bA/c\s?X{1,8}\d{4}\s(?:debited|credited)\sby\b"""),
    )

    override fun direction(text: String): FoundDirection? {
        val shared = super.direction(text)
        if (shared != null) return shared
        return if (CARD_DONE_AT.test(text) && !MONEY_IN.test(text)) FoundDirection(EXPENSE, false) else null
    }

    override fun account(text: String, type: String): FoundAccount? {
        // Two accounts in one message: the one next to the verb that matches the direction, never simply the first glued mask.
        verbAccount(text, type)?.let { return it }
        GLUED.find(text)?.let { return FoundAccount(it.g(1)!!, "account") }
        CARD_DIGITS.find(text)?.let { return FoundAccount(it.g(1)!!, "card") }
        return super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        val doneAt = if (CARD_DONE_AT.test(text)) DONE_AT.find(text) else null
        val fromTransfer = FROM_TRANSFER.find(text)
        return cleanParty(doneAt?.g(1)) ?: cleanParty(fromTransfer?.g(1)) ?: sharedParty(super.merchant(text, type))
    }
}
