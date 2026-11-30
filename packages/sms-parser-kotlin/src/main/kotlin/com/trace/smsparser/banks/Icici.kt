package com.trace.smsparser.banks

import com.trace.smsparser.*

// ICICI Bank. An account is masked to three digits ("Acct XX274"); a UPI payee comes before "credited"; a NACH, NEFT
// or bill payee follows "Info" ("InfoACH*SOME POWER*437"); a card spend gives the shop after the date; a UPI or IMPS
// reference follows a colon ("UPI:604400118822").

private val CREDITED_TO_BENEFICIARY = ri("""\bcredited\sto\sthe\sbeneficiary\saccount\b""")
private val ACCT = ri("""(?<!\b(?:loan|card)\s)\bAcc(?:t|ount)?\sXX(\d{3,4})\b""")
private val CARD = ri("""\bCard\s(?:XX)?(\d{4})\b""")
private val INFO_ATM = ri("""\bInfo\s?ATM\*""")
private val CARD_SPEND = ri("""\bspent\susing\sICICI\sBank\b[^.]{0,60}?\bon\s\S{1,12}\son\s${NAME}\s?\.(?:\s|\z)""")
private val INFO = rx("""\bInfo[\s:-]{0,3}([^.]{1,80}?)(?:\.(?=\s|[A-Z]|\z)|\z)""")
private val TOWARDS = ri("""\btowards\s${NAME}\sfor\sAutoPay\b""")
private val REF = ri("""\b(?:UPI|IMPS):\s?([A-Z0-9]{6,22})\b""")

class IciciParser : KnownBankParser() {
    override val id = "icici"
    override val bankName: String? = "ICICI Bank"
    override val senderIds = listOf("ICICIB", "ICICIT")
    override val packageNames = listOf("com.csam.icici.bank.imobile")

    override val shapes = listOf(
        ri("""^ICICI\sBank\sAcc(?:t|ount)?\sXX\d{3,4}\s(?:is\s)?(?:debited|credited)\b"""),
        ri("""\bspent\susing\sICICI\sBank\s(?:\w{1,12}\s)?Card\sXX\d{4}\b"""),
        ri("""\bdebited\sfrom\sICICI\sBank\s(?:\w{1,12}\s)?Card\s\d{4}\b"""),
    )

    override fun direction(text: String): FoundDirection? {
        // "NEFT Transaction ... has been credited to the beneficiary account": money the person sent.
        if (CREDITED_TO_BENEFICIARY.test(text)) return FoundDirection(EXPENSE, false)
        return super.direction(text)
    }

    override fun account(text: String, type: String): FoundAccount? {
        // The first account named is the person's own ("Acct XX274 debited ... & Acct XX653 credited"). Three digits do
        // not match a saved four-digit account: account matching treats them as a suffix.
        ACCT.find(text)?.let { return FoundAccount(it.g(1)!!, "account") }
        CARD.find(text)?.let { return FoundAccount(it.g(1)!!, "card") }
        return super.account(text, type)
    }

    override fun atm(text: String): Boolean = super.atm(text) || INFO_ATM.test(text)

    override fun merchant(text: String, type: String): String? {
        if (atm(text)) return null
        val card = CARD_SPEND.find(text)
        val info = INFO.find(text)
        val towards = TOWARDS.find(text)
        return cleanParty(card?.g(1))
            ?: creditedParty(text)
            ?: railParty(info?.g(1))
            ?: cleanParty(towards?.g(1))
            ?: sharedParty(super.merchant(text, type))
    }

    override fun ref(text: String): String? = REF.find(text)?.g(1) ?: super.ref(text)
}
