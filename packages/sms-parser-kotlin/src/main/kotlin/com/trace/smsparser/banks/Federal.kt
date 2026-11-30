package com.trace.smsparser.banks

import com.trace.smsparser.*

// Federal Bank. A UPI debit reads "Debited Rs X from a/c X1234 ... via UPI to <UPI id>" or "Rs X debited via UPI ...
// to VPA <UPI id>"; a credit can be written to the person by name ("..., you've received INR X in your Account
// XXXX1234 ... It was sent by NAME on <month> <day>, <year>"); a card payment under an e-mandate names the payee
// after "for" and the card as "Federal Bank Debit Card 1234".

private val ACCOUNT_MOVED = ri("""\b(?:debited\sfrom|credited\sto)\s(?:your\s)?(?:a/c|acct|account)(?:\sno\.?)?\s?\*?[x*\d]""")
private val OWN_CARD_TEXT = ri("""\bFederal\sBank\s(?:Debit|Credit)\sCard\s[x*]{0,4}(\d{4})\b""")
private val MANDATE_PAYEE = ri("""\bpayment\sof\sINR\s[\d,.]{1,15}\sfor\s${NAME}\svia\se-mandate\b""")
private val SENT_BY = ri("""\bIt\swas\ssent\sby\s${NAME}\son\s[A-Za-z]{3,9}\s\d{1,2}\b""")
private val OWN_CARD_WORDS = ri("""\bFederal\sBank\s(?:Debit|Credit)\sCard\b""")

class FederalParser : PrivateBankParser() {
    override val id = "federal"
    override val bankName: String? = "Federal Bank"
    override val senderIds = listOf("FEDBNK", "FEDFIB")

    override val shapes: List<Rx> = listOf(
        ri("""^Debited\sRs\.?\s?[\d,.]{1,15}\sfrom\sa/c\sX{1,8}\d{4}\son\s\S{1,12}\s[\d:]{4,8}\svia\sUPI\sto\s"""),
        ri("""^Rs\.?\s?[\d,.]{1,15}\s(?:debited|credited)\svia\s(?:UPI|IMPS|NEFT)\son\s"""),
        ri("""^Rs\.?\s?[\d,.]{1,15}\scredited\sto\syour\sA/c\sX{1,8}\d{4}\svia\s(?:IMPS|NEFT|UPI)\b"""),
        ri("""\byou'?ve\sreceived\sINR\s[\d,.]{1,15}\sin\syour\sAccount\sX{2,12}\d{4}\b"""),
        ri("""\bpayment\sof\sINR\s[\d,.]{1,15}\sfor\s[^.]{1,60}?\svia\se-mandate\b[^.]{0,60}?\son\sFederal\sBank\s(?:Debit|Credit)\sCard\s\d{4}\sis\sprocessed\b"""),
    )

    override fun account(text: String, type: String): FoundAccount? {
        // A card named in a message that also says which account the money left or reached is what it was for
        // ("towards Federal Bank Debit Card 6612 annual fee"): the account wins.
        val accountMoved = ACCOUNT_MOVED.test(text)
        val card = if (accountMoved) null else OWN_CARD_TEXT.find(text)
        if (card != null) return FoundAccount(card.g(1)!!, "card")
        return super.account(text, type)
    }

    override fun merchant(text: String, type: String): String? {
        val mandate = MANDATE_PAYEE.find(text)
        val sentBy = SENT_BY.find(text)
        val shared = sharedParty(super.merchant(text, type))
        // "towards Federal Bank Debit Card 6612 annual fee" names the person's own card, not a payee.
        val ownCard = shared != null && OWN_CARD_WORDS.test(shared)
        return cleanParty(mandate?.g(1)) ?: cleanParty(sentBy?.g(1)) ?: (if (ownCard) null else scrubParty(shared))
    }
}
