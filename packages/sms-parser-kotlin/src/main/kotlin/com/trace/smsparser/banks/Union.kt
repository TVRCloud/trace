package com.trace.smsparser.banks

import com.trace.smsparser.*

// Union Bank of India (mirrors banks/union.ts). The account is "A/c*5093" or "A/c *5093"; the amount may follow a
// colon ("Rs:740.00"); a mobile banking alert names the payee after the transfer number ("by MB 6601234567 NAME,").

private val RS_COLON = ri("""\bRs:""")

/** "Rs:740.00" reads as "Rs 740.00" (same length, so positions do not move). */
private fun plainRupees(text: String): String = RS_COLON.replace(text, "Rs ")

private val UNION_ACCT = ri("""(?<!\b(?:loan|card)\s)\bA/c\s?\*(\d{4})\b""")
private val BY_MB = ri("""\bby\sMB\s\d{6,12}\s(\S[^,.;]{0,58}?),""")
private val BY_MOB_BK = ri("""\bby\sMob\sBk\b""")
private val BY_MB_DIGITS = ri("""\bby\sMB\s\d""")
private val REF_NO = ri("""\bref\sno\s(\d{6,16})\b""")

class UnionParser : PublicSectorParser() {
    override val id = "union"
    override val bankName: String? = "Union Bank of India"
    override val senderIds = listOf("UNIONB")

    override val shapes: List<Rx> = listOf(
        ri("""^Union\sBank\sof\sIndia\sA/c\s?\*\d{4}\s(?:Dr|Cr)\sRs\s?[\d,.]{1,15}\son\s"""),
        ri("""^A/c\s?\*\d{4}\s(?:Debited|Credited)\sfor\sRs:[\d,.]{1,15}\son\s"""),
    )

    override fun amount(text: String): FoundAmount? = super.amount(plainRupees(text))

    override fun balance(text: String): FoundFigure? = super.balance(plainRupees(text))

    override fun account(text: String, type: String): FoundAccount? {
        verbAccount(text, type)?.let { return it }
        val acct = UNION_ACCT.find(text)
        return if (acct != null) FoundAccount(acct.g(1)!!, "account") else super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        val mb = BY_MB.find(text)
        // A phone or account number after the name is never part of it ("RAVI 9812345678").
        if (mb != null) return nameOnly(mb.g(1))
        if (BY_MOB_BK.test(text)) return null
        return sharedParty(super.merchant(plainRupees(text), type))
    }

    override fun ref(text: String): String? {
        // The number after "by MB" may be a phone number: never kept as a reference.
        if (BY_MB_DIGITS.test(text)) return null
        return REF_NO.find(text)?.g(1) ?: super.ref(text)
    }
}
