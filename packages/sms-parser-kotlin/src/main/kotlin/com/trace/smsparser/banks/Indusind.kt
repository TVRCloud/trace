package com.trace.smsparser.banks

import com.trace.smsparser.*

// IndusInd Bank. A UPI debit names the payee after "towards" ("debited by Rs X towards <UPI id>"); an account is
// often written with its first digits shown and the middle masked ("A/C 201***046152", "Account 15XXXXX6152"); an
// ACH debit names the payee after the last "/" before ".Bal"; deposit interest is "paid on your ... Deposit": money
// in, not out.

private val DEPOSIT_INTEREST = ri("""\binterest\s(?:INR|Rs\.?)\s?[\d,.]{1,15}\spaid\son\syour\s[^.]{0,30}?\bDeposit\b""")
// Tax taken from deposit interest is money out, never interest paid in.
private val TAX = ri("""\bTDS\b|\bdeducted\b""")
// Money moved into the person's own RD, FD or deposit from their savings account: out of the savings account.
// "RD", "FD" or "Deposit", with one word in front when spelled out ("Recurring Deposit", "Fixed Deposit").
private const val DEPOSIT_WORD = """(?:[A-Za-z]{2,10}\s)?(?:RD|FD|Deposit)"""
private val FUNDS_DEPOSIT = ri("""\b${DEPOSIT_WORD}\s(?:A/C|Account)\s[\dX*]{4,20}\s(?:has\sbeen\s|is\s)?credited\b|\bcredited\sto\s(?:your\s)?${DEPOSIT_WORD}\b""")
private val FROM_SAVINGS = ri("""\bby\sdebit\s(?:to|from)\s(?:your\s)?(?:Savings\s)?A/C\b|\bfrom\s(?:your\s)?(?:Savings\s)?(?:A/C|Account)\s\d{0,4}[X*]{2,10}\d{2,8}\b""")
// A loan account credited with the money ("Your Loan A/C 450***009904 is credited with INR X"): a repayment.
private val LOAN_CREDITED = ri("""\bLoan\s(?:A/C|Account)\s[\dX*]{4,20}\s(?:has\sbeen\s|is\s)?credited\b|\bcredited\sto\s(?:your\s)?(?:[A-Za-z]{2,10}\s)?Loan\s(?:A/C|Account)\b""")
// Every account number the message names, star-masked ("A/c *XX7731") or partly shown ("A/C 159***007731",
// "Account 15XXXXX7731"), with the word before it.
private val ACCOUNT_MASK = ri("""(\b[A-Za-z]{2,14}\s)?(?:A/C|Account)\s(?:no\.?\s)?\*?(\d{0,4}[X*]{2,10}\d{0,4}?(\d{4}))\b""")
// A loan, card, deposit, RD or FD account: never the person's spending account, and not counted.
private val NOT_OWN = ri("""^(?:loan|card|deposit|FD|RD)\s\z""")
private val DEPOSIT_LABEL = ri("""^(?:deposit|FD|RD)\s\z""")
private val LOAN_LABEL = ri("""^loan\s\z""")
private val CARD_LABEL = ri("""^card\s\z""")
private val FROM_LABEL = ri("""^from\s\z""")
// The other party's account: labelled so ("Beneficiary A/C", "Payee Account"), or after a bare "to"/"from" ("sent to
// A/C ...", "received from A/C ...") that is not the person's own account moving ("debited from A/C", "by debit to
// A/C", "credited to your A/C").
private val OTHER_LABEL = ri("""^(?:beneficiary|benef|payee|remitter)\s\z""")
private val BARE_TO_FROM = ri("""^(?:to|from)\s\z""")
// The verb before a bare "from" or "to" says whose account it is: money leaves the person's account "from" it
// ("debited from A/C"), and reaches it "to/in/into" it ("credited to A/C"), except "by debit to A/C" (taken from it).
// "transferred to", "sent to", "paid to", "IMPS to" name the other party.
private val OWN_BEFORE_FROM = ri("""\b(?:debited|debit|withdrawn|deducted|recovered|transferred)\s\z""")
// "by debit to A/C" is the account the money was taken from, so the person's own too.
private val OWN_BEFORE_TO = ri("""\b(?:credited|deposited)\s\z|\bby\sdebit\s\z""")
// Money put into a numbered account "from your (IndusInd) account" with no number: a transfer between accounts whose
// direction for this bank is not certain ("INR X deposited to A/C 50XX4421 from your IndusInd account").
private val INTO_FROM_YOUR_ACCOUNT = ri("""\b(?:credited|deposited)\s(?:to|in|into)\s(?:A/C|Account)\s[\dX*]{4,20}\b[^.]{0,60}?\bfrom\syour\s(?:IndusInd\s)?(?:a/c|account)\b(?!\s(?:no\.?\s)?\*?[x*\d])""")
// A card named in a message that also says which account (with its number) money left or reached is only what it
// was for. "debited from account linked" names no account, so the card stays.
private val ACCOUNT_MOVED = ri("""\b(?:debited\sfrom|credited\sto)\s(?:your\s)?(?:a/c|acct|account)(?:\sno\.?)?\s?\*?[x*\d]""")
// A card bill paid from the account linked to the card ("debited from your account linked for IndusInd Credit Card
// XX8812 payment").
private val LINKED_CARD_BILL = ri("""\bdebited\sfrom\syour\saccount\slinked\b[^.]{0,40}?\bCredit\sCard\sXX\d{4}\spayment\b""")
// A sentence that sells or helps ("Pay bills from your A/C ...", "Now pay from your Account ...", "Get cashback when
// ..."): it never adds an account or a verb.
private val PROMO = ri("""^(?:Now\s(?:you\s(?:can|may)\s)?)?(?:Pay|Earn|Convert|Use|Get|Click|Download|Enjoy|Try|Open|Apply|send)\b""")
private val PROMO_SPLIT = rx("""(?<=\.)\s+(?=[A-Z])""")
private val DEBITED_WORD = ri("""\bdebited\b""")
private val DEBIT_CARD_PURCHASE = ri("""\btowards\sDebit\sCard\sPurchase\b""")
private val INDUS_CARD = ri("""\bIndusInd\s(?:Credit\s|Debit\s)?Card\sXX(\d{4})\b""")
private val TOWARDS_VPA = ri("""\btowards\s([\w.-]{1,60}@[A-Za-z][\w-]{0,30})(?![\w@])""")
private val ACH_PAYEE = ri("""\bACH\sDR\b[^.]{0,80}/([A-Za-z][A-Za-z0-9 &]{1,40})\.\s?Bal\b""")
private val SIGN_OFF = ri("""\s-\s?IndusInd\s?Bank\.?\z""")
private val VERB_IN_NAME = ri("""\b(?:debited|credited)\b""")

/** The message without its promo sentences. */
private fun withoutPromo(text: String): String =
    jsSplit(text, PROMO_SPLIT).filter { !PROMO.test(it.trim()) }.joinToString(" ")

private class AccountsRead(val own: List<String>, val other: Int, val deposit: Boolean, val loan: Boolean)

/**
 * The account numbers the money could have moved on (the person's own kind), whether another party's account or a
 * loan or deposit account was also named.
 */
private fun accounts(text: String): AccountsRead {
    val plain = withoutPromo(text)
    val all = ACCOUNT_MASK.findAll(plain)
    fun word(m: Match): String = m.g(1) ?: ""
    fun otherParty(m: Match): Boolean {
        if (OTHER_LABEL.test(word(m))) return true
        if (!BARE_TO_FROM.test(word(m))) return false
        // "debited from A/C", "credited to A/C": still the person's own account; any other verb names the other party.
        val before = plain.slice(maxOf(0, m.index - 20), m.index)
        return !(if (FROM_LABEL.test(word(m))) OWN_BEFORE_FROM else OWN_BEFORE_TO).test(before)
    }
    // Money moved into the person's own loan or deposit comes "from A/C ..." their savings: not another party.
    val ownProduct = all.any { NOT_OWN.test(word(it)) && !CARD_LABEL.test(word(it)) }
    fun other(m: Match): Boolean = otherParty(m) && !(ownProduct && FROM_LABEL.test(word(m)))
    val own = all.filter { !NOT_OWN.test(word(it)) && !other(it) }
    return AccountsRead(
        own = own.map { it.g(3)!! },
        other = all.count { other(it) },
        deposit = all.any { DEPOSIT_LABEL.test(word(it)) },
        loan = all.any { LOAN_LABEL.test(word(it)) },
    )
}

class IndusIndParser : PrivateBankParser() {
    override val id = "indusind"
    override val bankName: String? = "IndusInd Bank"
    override val senderIds = listOf("INDUSB")

    override val shapes: List<Rx> = listOf(
        ri("""^A/c\s\*?XX\d{4}\s(?:debited|credited)\sby\sRs\.?\s?[\d,.]{1,15}\s(?:towards|from)\s"""),
        ri("""\bspent\son\sIndusInd\sCard\sXX\d{4}\son\s"""),
        ri("""\bdebited\sfrom\syour\sA/C\s\d{2,4}\*{2,}\d{4,8}\stowards\sDebit\sCard\sPurchase\b"""),
    )

    override fun direction(text: String): FoundDirection? {
        val plain = withoutPromo(text)
        if (DEPOSIT_INTEREST.test(plain) && !TAX.test(plain)) return FoundDirection(INCOME, false)
        // Money moved into the person's RD, FD or deposit from the one savings account the message names.
        val read = accounts(plain)
        if (read.deposit && read.own.size == 1 && FUNDS_DEPOSIT.test(plain) && FROM_SAVINGS.test(plain)) return FoundDirection(EXPENSE, false)
        // A loan account credited from the one savings account named: a repayment, money out of savings.
        if (read.loan && read.own.size == 1 && LOAN_CREDITED.test(plain) && (FROM_SAVINGS.test(plain) || DEBITED_WORD.test(plain))) {
            return FoundDirection(EXPENSE, false)
        }
        return super.direction(plain)
    }

    override fun cardPayment(text: String): Boolean = LINKED_CARD_BILL.test(text) || super.cardPayment(text)

    override fun account(text: String, type: String): FoundAccount? {
        // One account named (loan, card and deposit accounts aside): that is the account. Two or more: no guessing,
        // whatever "your", "from" or "to" says; the message goes to Review (see parse).
        val read = accounts(text)
        if (read.own.size == 1) return FoundAccount(read.own[0], "account")
        if (read.own.size > 1) return null
        // Only the other party's account is named ("sent to A/C ...", "Beneficiary Account ..."): never take its digits.
        if (read.other > 0) return null
        if (DEPOSIT_INTEREST.test(text)) return null
        val card = if (ACCOUNT_MOVED.test(text)) null else INDUS_CARD.find(text)
        if (card != null) return FoundAccount(card.g(1)!!, "card")
        return super.account(text, type)
    }

    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        val parse = super.parse(text, receivedAt)
        if (parse == null || (accounts(text).own.size < 2 && !INTO_FROM_YOUR_ACCOUNT.test(text))) return parse
        // Two or more accounts of the person's kind in one message, or money moved into a numbered account from "your
        // account": which one moved is not certain, so no account and no balance or limit (they belong to an account),
        // and Review.
        return parse.copy(
            last4 = null,
            instrument = null,
            confidence = minOf(parse.confidence, REVIEW_CEILING),
            balanceMinor = null,
            availableLimitMinor = null,
        )
    }

    override fun merchant(text: String, type: String): String? {
        if (DEPOSIT_INTEREST.test(text) || DEBIT_CARD_PURCHASE.test(text)) return null
        val towards = TOWARDS_VPA.find(text)
        val ach = ACH_PAYEE.find(text)
        // The bank's own sign-off is never part of a payee ("SHOPKART - IndusInd Bank").
        val shared = sharedParty(super.merchant(text, type))?.let { SIGN_OFF.replaceFirst(it, "") }
        // "towards FD closure 410***551203": a name built around an account number is no payee at all.
        // "at HDFC Bank debited from A/C ...": a guess that runs into the verb is the bank, not a payee.
        val usable = if (!shared.isNullOrEmpty() && !hasMaskedNumber(shared) && !VERB_IN_NAME.test(shared)) shared else null
        return towards?.g(1) ?: scrubParty(cleanParty(ach?.g(1))) ?: scrubParty(usable)
    }
}
