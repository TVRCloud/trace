package com.trace.smsparser.banks

import com.trace.smsparser.*

// HSBC India. An account is written "A/c 118-402***-731": only its last three digits show (like ICICI). A NEFT alert
// also names the other party's account at their bank ("as NEFT from UTIB A/c ***2271 of NAME"), which is never the
// person's. An outgoing NEFT reads "your NEFT transaction ... has been credited to the <bank> A/c XX7710 of NAME":
// money that left, never income, and the beneficiary's account is never last4. A debit card is often masked to two
// digits ("XXXXX58xx"), too few to match an account, so such a spend carries no digits.

// Characters that may sit inside an amount ("42,500.00") without ending a sentence.
private const val SAME_SENTENCE = """(?:[^.]|\.(?=\d))"""
// The person's own account. One followed by "of NAME" is someone else's.
private val OWN_ACCOUNT = ri("""\bA/c\s\d{2,4}-\d{2,4}\*{2,6}-(\d{3,4})\b(?!\sof\s)""")
// Words that say money came back or a transfer did not go through. When one of them appears anywhere in the message
// (a shop or payee name included), the read is held in Review rather than trusted either way.
// "a credit of", "credit posted", "Cr to card" are money back; a card's own name ("Credit Card", "Credit-Card") and a
// limit or balance ("available credit limit", "Avl Cr Lmt", "Total credit", "Cr. limit", "credit balance") are not.
private const val CREDIT = """(?<!\b(?:available|avl|avbl|total)\s)credit(?!\s?-?card)(?!\s(?:limit|lmt|bal(?:ance)?)\b)"""
private const val CR = """(?<!\b(?:available|avl|avbl|total)\s)cr(?!\.?\s?(?:lmt|limit|bal(?:ance)?)\b)"""
// Shared by both lists: reversals, refunds, reimbursements, chargebacks, cancellations, voids, bounces, roll-backs and
// any credit (never "Credit Card" or "creditcard", which every card alert names).
private const val BACK_WORDS = """revers\w*|refund\w*|reimburs\w*|charge-?back|cancel(?:l?ed|lation)|void(?:ed)?|bounced|rolled\sback|adjusted\sback|re-?credited|credited\sback|$CREDIT|$CR"""
private val MONEY_BACK = ri("""\b(?:$BACK_WORDS|failed|unsuccessful|returned|rejected|declined|could\snot\sbe\s(?:processed|completed)|not\sprocessed)\b""")
// The same for a card alert, plus "credited": on a card alert any credit is money back or a promo.
private val CARD_BACK = ri("""\b(?:$BACK_WORDS|credited|returned|failed|declined)\b""")
// "has been credited to the A/c 118-402***-731": credited back to the person's own account, never money out. Not when
// "of NAME" follows: that is someone else's account in the same format.
private val BACK_TO_OWN = ri("""\bhas\s(?:now\s)?been\scredited\sto\s(?:the|your)\sA/c\s\d{2,4}-\d{2,4}\*{2,6}-\d{3,4}\b(?!\sof\s)""")
// The shop a card alert names: "at ORCHID MART ." / "at ORCHID MART has been reversed" / "at X on 07-Nov-26".
private val SHOP = ri("""\b(?:used\s)?at\s(?!\d{1,2}[.:]\d{2})(\S(?:[^.;]|\.(?=\S)){0,58}?)(?=\s(?:(?:has|have|was|is)\b|for\sINR\b|on\s\d)|\s?\.(?:\s|\z)|\z)""")
// The payee of an outgoing transfer: "A/c XXXXXXXX4407 of SUNIL BHAT".
private val PAYEE = ri("""\bA/c\s[\dX*-]{4,20}\sof\s(\S[^.;]{0,58}?)(?=\son\s\d|\s?\.(?:\s|\z)|\z)""")
private val OUTWARD = ri("""\byour\s(?:NEFT|IMPS|RTGS)\stransaction\b$SAME_SENTENCE{0,120}?\bhas\s(?:now\s)?been\scredited\sto\sthe\s""")
private val CARD_THANKS = ri("""\bThank\syou\sfor\susing\s(?:your\s)?HSBC\s(?:Debit|Credit)[\s-]Card\b""")
// "Credit Card XXXX6603", "creditcard xxxxx5832": a card with its last four digits.
private val CARD_FOUR = ri("""\bHSBC\s(?:debit|credit)[\s-]?card\s[x*]{2,12}(\d{4})\b""")
// "Debit Card XXXXX58xx": fewer than four digits show.
private val CARD_PARTIAL = ri("""\bHSBC\s(?:debit|credit)[\s-]?card\s[x*]{2,12}\d{1,3}[x*]{1,4}(?![\w])""")
// A time of day a bank writes where a name could sit ("at 10.02.11", "at 18:42").
private val TIME_FIRST = rx("""^\d{1,2}[.:]\d{2}(?:[.:]\d{2})?\b""")
// "ORCHID MART reversed", "ORCHID MART - REVERSED", "SUNIL BHAT, returned": the status, never part of the name.
private val STATUS_TAIL = ri("""[\s,;-]{1,4}(?:(?:stands|got|was|has\sbeen|is)\s)?(?:revers\w*|refund\w*|returned|failed|cancel\w*|voided|bounced)\b.{0,80}\z""")
private val MANDATE_STEP = ri("""^(?:verification|registration|set\s?-?up|creation)\z""")
private val MANDATE_WORDS = ri("""^(?:(?:UPI|NACH|ECS)\s)?(?:e-?mandate|mandate|auto\s?pay)\s(?:(?:set\s?-?up|registration|verification|creation)\s?)?(?:for\s)?""")
private val CASH_START = ri("""^cash\s""")
private val LINE_BREAKS = rx("""\.?[ \t]*(?:\r?\n)+[ \t]*""")
private val HSBC_SPACES = rx("""\s+""")

/** "UPI mandate set up for TUNEWAVE" -> "TUNEWAVE", "NACH mandate verification" -> "". */
private fun dropMandateWords(name: String?): String? = name?.let { MANDATE_WORDS.replaceFirst(it, "") }

// "Your HSBC creditcard xxxxx6603 payment of INR ... has been received": a bill payment, written with "creditcard".
private val CARD_BILL = ri("""\bHSBC\scredit\s?card\s[x*]{2,12}\d{4}\spayment\sof\sINR\s?[\d,.]{1,15}\s[^.]{0,40}?\breceived\b""")

private val CREDITED_OF = ri("""\bhas\sbeen\scredited\sto\sthe\s[A-Za-z ]{2,20}\sA/c\s[X*]{2,14}\d{4}\sof\s$NAME\s(?:on\s\d|\.|\z)""")
// "as NEFT from UTIB A/c ***2271 of NAME" (a credit) or "as NEFT to SBIN A/c ***9018 of NAME" (a debit).
private val AS_NEFT = ri("""\bas\s(?:NEFT|IMPS|RTGS|UPI)\s(?:from|to)\s[A-Za-z]{2,12}\sA/c\s\*{2,8}\d{3,4}\sof\s$NAME\s?(?:\.|\z)""")
private val USED_AT = ri("""\bused\sat\s$NAME\sfor\sINR\b""")
private val PAID_FROM = ri("""\bpaid\sfrom\s(?:your\s)?(?:A/c|account)\s[\dX*-]{4,20}\sto\s$NAME\son\s\d""")
private val TOWARDS = ri("""\btowards\s$NAME\s?(?:\.\s|\.\z|\z)""")

class HsbcParser : KnownBankParser() {
    override val id = "hsbc"
    override val bankName: String? = "HSBC"
    override val senderIds = listOf("HSBCIN")

    override val shapes: List<Rx> = listOf(
        ri("""^HSBC:\sA/c\s\d{2,4}-\d{2,4}\*{2,6}-\d{3,4}\sis\s(?:credited|debited)\swith\sINR\s[\d,.]{1,15}\s"""),
        ri("""^HSBC:\sINR\s[\d,.]{1,15}\sis\s(?:credited\sto|paid\sfrom)\syour\sA/c\s\d{2,4}-\d{2,4}\*{2,6}-\d{3,4}\b"""),
        ri("""^HSBC:\sINR\s[\d,.]{1,15}\sis\spaid\sfrom\saccount\s[X*]{2,12}\d{4}\sto\s"""),
        ri("""^(?:HSBC:\s)?Thank\syou\sfor\susing\sHSBC\s(?:Debit|Credit)[\s-]Card\s[X*x\d]{4,16}\s"""),
        ri("""^Your\sHSBC\screditcard\s[x*]{2,12}\d{4}\sused\sat\s"""),
    )

    /**
     * Money sent to someone else's account. Only an HSBC-format account of the person's own after "credited to" makes
     * it money back; anything else that also talks of a failure or a return stays money out, held in Review (`parse`).
     */
    private fun outward(text: String): Boolean = OUTWARD.test(text) && !BACK_TO_OWN.test(text)

    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        // A line break ends a sentence ("...\nat ORCHID MART\nTransaction reversed") before whitespace is collapsed.
        val lined = LINE_BREAKS.replace(text, ". ")
        val parse = super.parse(lined, receivedAt) ?: return null
        val flat = HSBC_SPACES.replace(lined, " ").trim()
        // A card alert or an outgoing transfer that says anything of money coming back, anywhere, shop and payee names
        // included, is never trusted either way: Review. A shop called "REFUND KITCHEN" goes to Review too (accepted).
        val held = (CARD_THANKS.test(flat) && CARD_BACK.test(flat)) || (outward(flat) && MONEY_BACK.test(flat))
        return if (held && parse.confidence > REVIEW_CEILING) parse.copy(confidence = REVIEW_CEILING) else parse
    }

    override fun direction(text: String): FoundDirection? {
        // Money that left, whatever "credited" says: it was credited to someone else's account.
        if (outward(text)) return FoundDirection(EXPENSE, false)
        // A card used, unless any money-back word appears: then the shared reading, held in Review by `parse`.
        if (CARD_THANKS.test(text)) {
            if (!CARD_BACK.test(text)) return FoundDirection(EXPENSE, false)
            // A money-back word the shared reader cannot place ("will be reversed in 7 days"): the card was used; Review.
            return super.direction(text) ?: FoundDirection(EXPENSE, true)
        }
        return super.direction(text)
    }

    override fun account(text: String, type: String): FoundAccount? {
        val own = OWN_ACCOUNT.find(text)
        if (own != null) return FoundAccount(own.g(1)!!, "account")
        // An outgoing NEFT with no account of the person's printed names only the beneficiary's.
        if (outward(text)) return null
        val card = CARD_FOUR.find(text)
        if (card != null) return FoundAccount(card.g(1)!!, "card")
        // A card masked to fewer than four digits, or a card alert naming no card: never digits from a ref or elsewhere.
        if (CARD_PARTIAL.test(text) || CARD_THANKS.test(text)) return null
        return super.account(text, type)
    }

    override fun cardPayment(text: String): Boolean = CARD_BILL.test(text) || super.cardPayment(text)

    override fun paidCard(text: String): FoundAccount? {
        val card = CARD_FOUR.find(text)
        return if (card != null) FoundAccount(card.g(1)!!, "card") else super.paidCard(text)
    }

    override fun merchant(text: String, type: String): String? {
        val patterns = listOf(CREDITED_OF, AS_NEFT, USED_AT, PAID_FROM, TOWARDS, if (CARD_THANKS.test(text)) SHOP else null, PAYEE)
        for (re in patterns) {
            val m = re?.find(text)
            // "towards UPI mandate set up for STREAMFLIX": the payee after the mandate words; "towards NACH mandate
            // verification" names none.
            val raw = dropMandateWords(m?.g(1))
            val name = if (!raw.isNullOrEmpty() && MANDATE_STEP.test(raw)) null else cleanParty(raw)
            // A time of day or a cash deposit is never a payee; a status word after the name is not part of it.
            val trimmed = if (name != null) cleanParty(STATUS_TAIL.replaceFirst(name, "")) else null
            if (trimmed != null && !TIME_FIRST.test(trimmed) && !CASH_START.test(trimmed)) return trimmed
        }
        val vpa = vpaAfter(if (type == EXPENSE) "to" else "from", text)
        if (vpa != null && vpa.isNotEmpty()) return vpa
        val shared = super.merchant(text, type)
        // The shared rule can stop on a time of day ("at 10.02.11 with UTR ...") or leave a mandate step
        // ("verification"): never a name.
        val rest = dropMandateWords(shared)
        return if (!shared.isNullOrEmpty() && !rest.isNullOrEmpty() && !TIME_FIRST.test(shared) && !MANDATE_STEP.test(rest)) shared else null
    }
}
