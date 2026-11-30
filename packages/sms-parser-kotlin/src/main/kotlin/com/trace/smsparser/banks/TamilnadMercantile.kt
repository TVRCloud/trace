package com.trace.smsparser.banks

import com.trace.smsparser.*

// Tamilnad Mercantile Bank. "Your A/c No.XXXX1234 is debited with Rs.X on <date> <time> and <bank> A/c linked to
// <UPI id> is credited (UPI Ref No.<ref>).Current AVBL bal is Rs.Y - TMB": the person's account is the one next to the
// verb that matches the direction, the other party the UPI id after "linked to".

private val LINKED_TO = ri("""\blinked\sto\s\**([\w.-]{1,60}@[A-Za-z][\w-]{0,30})(?![\w@])""")
private val UPI_REF_NO = ri("""\bUPI\sRef\sNo\.?\s?(\d{6,22})\b""")

class TamilnadMercantileParser : PrivateBankParser() {
    override val id = "tmb"
    override val bankName: String? = "Tamilnad Mercantile Bank"
    override val senderIds = listOf("TMBANK")

    override val shapes: List<Rx> = listOf(
        ri("""^Your\sA/c\sNo\.\s?X{2,12}\d{4}\sis\s(?:debited|credited)\swith\sRs\.?\s?[\d,.]{1,15}\son\s"""),
    )

    override fun account(text: String, type: String): FoundAccount? = verbAccount(text, type) ?: super.account(text, type)

    override fun merchant(text: String, type: String): String? =
        LINKED_TO.find(text)?.g(1) ?: sharedParty(super.merchant(text, type))

    override fun ref(text: String): String? = UPI_REF_NO.find(text)?.g(1) ?: super.ref(text)
}
