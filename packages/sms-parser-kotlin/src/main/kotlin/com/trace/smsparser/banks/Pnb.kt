package com.trace.smsparser.banks

import com.trace.smsparser.*

// Punjab National Bank and PNB credit cards (mirrors banks/pnb.ts). An account alert starts "Ac XX6731 Debited with
// Rs." or "A/c X6731 debited INR ... Dt ... to NAME thru UPI:<ref>"; a card alert names the card with plain digits;
// a card used at an ATM reads "debited ... thru card XX5108 ... PNB ATM". A transfer names two accounts: the person's
// is the one next to the verb.

private val PNB_THRU = ri("""\bto\s$NAME\sthru\sUPI\b""")
private val PNB_CARD = ri("""\bPNB\sCredit\sCard\s(\d{4})\b""")
private val PNB_ACCT = ri("""(?<!\b(?:loan|card)\s)\bA/?c\s(?:no\s)?X{1,12}(\d{4})\b""")
private val PNB_NOT_PARTY = ri("""^(?:the\s)?bank\b|\bATM\b""")
private val PNB_REF = ri("""\bUPI(?:\sRef\sID)?:\s?(\d{12})\b""")
private val PNB_FEE_ATM = ri("""\b(?:charges?|fees?|enquiry)\b[^.]{0,30}?\bat\s(?:non-)?[A-Za-z-]{0,12}\s?ATM\b""")
private val PNB_UNDONE = ri("""\b(?:reversed|refunded|not\sdispensed(?!\s?\?))\b""")
private val PNB_CARD_FEE = ri("""\bthru\scard\s[X*]{0,8}\d{4}\b[^.]{0,40}?\b(?:towards|for)\s(?:[A-Za-z]+\s){0,3}charges?\b""")
private val PNB_THRU_CARD = ri("""\bdebited\b[\s\S]{0,80}?\bthru\scard\s[X*]{0,8}\d{4}\b""")
private val PNB_AT_ATM = ri("""\bat\s(?!non-)(?:[A-Za-z]{2,12}\s)?ATM(?!\s[A-Za-z])""")
private val PNB_FREE_TXN = ri("""\bfree\stxns?\son\s[A-Za-z]{2,12}\sATM\b""")

class PnbParser : PublicSectorParser() {
    override val id = "pnb"
    override val bankName: String? = "Punjab National Bank"
    override val senderIds = listOf("PNBSMS", "PNBBNK", "PNBCCD")

    override val shapes: List<Rx> = listOf(
        ri("""^A/?c\sX{1,8}\d{4}\s(?:Debited|Credited)\swith\sRs\."""),
        ri("""^A/c\sX{1,8}\d{4}\sdebited\sINR\s[\d,.]{1,15}\sDt\s"""),
        ri("""^PNB\sCredit\sCard\s\d{4}\sdebited\swith\sRs\."""),
        ri("""^Your\sa/c\sno\sX{1,8}\d{3,4}\sis\sdebited\sfor\sRs\s[\d,.]{1,15}\son\s"""),
    )

    override fun account(text: String, type: String): FoundAccount? {
        verbAccount(text, type)?.let { return it }
        PNB_CARD.find(text)?.let { return FoundAccount(it.g(1)!!, "card") }
        PNB_ACCT.find(text)?.let { return FoundAccount(it.g(1)!!, "account") }
        return super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        val thru = PNB_THRU.find(text)
        val shared = sharedParty(super.merchant(text, type))
        // A help line ("Report it to the bank", "forward this SMS to report") is never the payee.
        if (thru != null) return nameOnly(thru.g(1))
        return if (shared != null && !PNB_NOT_PARTY.test(shared)) nameOnly(shared) else null
    }

    override fun ref(text: String): String? = PNB_REF.find(text)?.g(1) ?: super.ref(text)

    override fun atm(text: String): Boolean {
        if (super.atm(text)) return true
        // A fee charged at an ATM or a debit that was reversed is not cash.
        if (PNB_FEE_ATM.test(text)) return false
        if (PNB_UNDONE.test(text)) return false
        // The card line itself says what was charged ("thru card XX5108 towards ATM charges"): a fee, whatever ATM follows.
        if (PNB_CARD_FEE.test(text)) return false
        val card = PNB_THRU_CARD.test(text)
        // "at PNB ATM", "at SBI ATM", never "at ATM STORES ..." (a shop) or "near ... ATM"; or the bank's free-use count line.
        val atAtm = PNB_AT_ATM.test(text)
        val freeTxn = PNB_FREE_TXN.test(text)
        return card && (atAtm || freeTxn)
    }
}
