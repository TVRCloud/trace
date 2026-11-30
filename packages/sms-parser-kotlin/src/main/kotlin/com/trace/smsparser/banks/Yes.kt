package com.trace.smsparser.banks

import com.trace.smsparser.*

// YES BANK. A card spend names the shop after "@" (with "UPI_" in front when paid through UPI) and before the date:
// "INR X spent on YES BANK Card X1234 @UPI_SHOP NAME 04-10-2026 09:12:44 am. Avl Lmt INR Y".

private val ACCOUNT_MOVED = ri("""\b(?:debited\sfrom|credited\sto)\s(?:your\s)?(?:a/c|acct|account)(?:\sno\.?)?\s?\*?[x*\d]""")
private val YES_CARD = ri("""\bYES\sBANK\s(?:Credit\s|Debit\s)?Card\sX{1,4}(\d{4})\b""")
private val AT_SHOP = ri("""\bCard\sX{1,4}\d{4}\s@(?:UPI_)?(\S[^@.;]{0,58}?)\s\d{1,2}-\d{1,2}-\d{2,4}\b""")

class YesParser : PrivateBankParser() {
    override val id = "yes"
    override val bankName: String? = "YES BANK"
    override val senderIds = listOf("YESBNK")

    override val shapes: List<Rx> = listOf(ri("""\bspent\son\sYES\sBANK\sCard\sX{1,4}\d{4}\s@"""))

    override fun account(text: String, type: String): FoundAccount? {
        // The account the money left or reached wins over a card the message only mentions ("for YES BANK Debit Card
        // X5577 annual fee").
        val card = if (ACCOUNT_MOVED.test(text)) null else YES_CARD.find(text)
        if (card != null) return FoundAccount(card.g(1)!!, "card")
        return super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        val at = AT_SHOP.find(text)
        return cleanParty(at?.g(1)) ?: sharedParty(super.merchant(text, type))
    }
}
