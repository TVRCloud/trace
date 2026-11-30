package com.trace.smsparser.banks

import com.trace.smsparser.*

// Axis Bank. A card alert often has no "at": the shop sits between the time and "Avl Limit"; a debit names the account
// with more than four digits ("A/c no. XX550917"); a UPI alert carries "UPI/P2M/<ref>/<payee>". The "SMS BLOCKCARD
// XX2208" line names a debit card, never the account.

private val UPI_PATH = ri("""\bUPI/P2[AM]/(\d{6,22})/([^/]{1,60}?)(?:/|\sNot\syou|\.(?:\s|\z)|\z)""")
private val ACCT = ri("""(?<!\b(?:loan|card)\s)\bA/c\sno\.?\s?[X*]{0,8}(\d{4,12})\b""")
private val ACCT_MASKED = ri("""(?<!\b(?:loan|card)\s)\bA/c\sno\.?\s?[X*x]{1,12}[a-z]{0,6}\b""")
private val CARD_NO = ri("""\bCard\sno\.?\s?[X*]{0,8}(\d{4})\b""")
private val AFTER_TIME = ri("""\d{2}:\d{2}:\d{2}(?:\sIST)?\s${NAME}\sAvl\s(?:Limit|Lmt)\b""")
private val ON_BEFORE_DATE = ri("""\bA/c\sno\.?\s?\S{1,14}\son\s${NAME}\s\d{2}-\d{2}-\d{2,4}\b""")
private val INFO = rx("""\bInfo[\s:-]{0,3}([^.]{1,80}?)(?:\.(?=\s|\z)|\z)""")

class AxisParser : KnownBankParser() {
    override val id = "axis"
    override val bankName: String? = "Axis Bank"
    override val senderIds = listOf("AXISBK")
    override val packageNames = listOf("com.axis.mobile")

    override val shapes = listOf(
        ri("""^Spent\s(?:INR\s[\d,.]{1,15}\s(?:using\s)?Axis\sBank\s(?:Credit\s)?Card\sno\.\s?XX\d{4}|Card\sno\.\s?XX\d{4}\sINR\s[\d,.]{1,15})"""),
        ri("""\b(?:debited\sfrom|credited\sto)\sA/c\sno\.\s?XX\d{4,8}\b[\s\S]{0,200}\bAxis\sBank\b"""),
        ri("""\bA/c\sno\.\s?XX\d{4,8}\b[\s\S]{0,80}\bUPI/P2[AM]/\d{6,22}/"""),
    )

    override fun account(text: String, type: String): FoundAccount? {
        ACCT.find(text)?.let { return FoundAccount(it.g(1)!!.takeLast(4), "account") }
        // The account is masked out entirely ("A/c no. XXxxxx"): no digits, rather than the BLOCKCARD card's.
        if (ACCT_MASKED.test(text)) return null
        CARD_NO.find(text)?.let { return FoundAccount(it.g(1)!!, "card") }
        return super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        val upi = UPI_PATH.find(text)
        val afterTime = AFTER_TIME.find(text)
        val onBeforeDate = ON_BEFORE_DATE.find(text)
        val info = INFO.find(text)
        return cleanParty(upi?.g(2))
            ?: cleanParty(afterTime?.g(1))
            ?: cleanParty(onBeforeDate?.g(1))
            ?: railParty(info?.g(1))
            ?: sharedParty(super.merchant(text, type))
    }

    override fun ref(text: String): String? = UPI_PATH.find(text)?.g(1) ?: super.ref(text)
}
