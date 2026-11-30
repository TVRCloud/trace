package com.trace.smsparser

import java.math.BigDecimal
import java.math.RoundingMode

// The shared steps every bank parser runs (mirrors base.ts): find the amount, the direction, the account, the date, the
// other party and the reference, then score how sure the read is. A bank parser subclasses this, names the senders it
// owns and overrides only the steps where its wording differs. The generic parser is this class with no senders.

/** On a card spend message, money back written as a posted credit ("A credit of INR 913.00 has been posted to your card"). */
private val CREDIT_POSTED = ri("""\bcredit\b(?:[^.]|\.(?=\d)){0,40}?\bposted\b|\bCr\.?\s+(?:to|on)\s+(?:your\s+)?card\b""")

abstract class BankParser {
    /** Stored as the parse's `parserId` ("hdfc", "generic"). */
    abstract val id: String

    /** The bank's name on the parse; null lets the message text decide (the generic parser). */
    abstract val bankName: String?

    /** DLT headers this bank sends from, upper case, without the "VM-" prefix or the "-S" suffix ("HDFCBK"). */
    open val senderIds: List<String> = emptyList()

    /** Android packages of the bank's apps, for notification captures. */
    open val packageNames: List<String> = emptyList()

    /** Added to the score when this parser reads a message. A bank parser earns it from its own wording (override [confidenceBonusFor]). */
    protected open val confidenceBonus: Double = 0.0

    /** Whether this bank sent the message. The lists are normalised here, so "VM-HDFCBK" still matches. */
    open fun canHandle(source: NormalisedSource): Boolean {
        val header = source.header
        if (header != null && senderIds.any { normaliseSender(it) == header }) return true
        val pkg = source.packageName
        return pkg != null && packageNames.any { it.trim().lowercase() == pkg }
    }

    /**
     * The money in a message, or null when this parser cannot read it. Null means "not mine": the next parser (the
     * generic one) still tries, so a bank parser cannot veto a message.
     */
    open fun parse(text: String, receivedAt: Long): MoneyParse? {
        val amount = amount(text)
        val cardPayment = cardPayment(text)
        val direction = if (cardPayment) FoundDirection(INCOME, false) else direction(text)
        if (amount == null || direction == null) return null

        // A card bill payment carries only a card's own digits: the card it paid, or a card read as the account.
        val read = account(text, direction.type)
        val account = if (cardPayment) (paidCard(text) ?: read?.takeIf { it.instrument == "card" }) else read
        val parsedDate = date(text, receivedAt)
        val ref = ref(text)
        val merchant = merchant(text, direction.type)
        // Kept on the parse only. A figure is kept only when it belongs to the account in last4. A card bill payment's
        // balance could be either of two accounts: left out. A limit is the card's own, so only a card read keeps it.
        fun ownFigure(f: FoundFigure?): Long? = if (f != null && (f.owner == null || sameDigits(f.owner, account?.last4))) f.minor else null
        val balanceMinor = if (cardPayment) null else ownFigure(balance(text))
        val availableLimitMinor = if (account?.instrument == "card" || cardPayment) ownFigure(availableLimit(text)) else null

        var confidence = 0.35 + 0.25 // amount + direction
        if (account != null) confidence += 0.25
        if (parsedDate != null) confidence += 0.1
        if (ref != null || merchant != null) confidence += 0.05
        if (direction.ambiguous) confidence -= 0.15
        // The bank's shape bonus only with an account: a no-account read must never reach the auto-book line.
        if (account != null) confidence += confidenceBonusFor(text)
        // Charged abroad: today's rate is not what the bank billed, so the person confirms the rupee amount.
        if (amount.currency != "INR") confidence = minOf(confidence, 0.6)
        // Paying a card bill is a move between the person's own accounts: always reviewed, never booked as income.
        if (cardPayment) confidence = minOf(confidence, 0.5)
        // A debit the same message says came back, or a card spend whose credit was posted: the person confirms.
        if (direction.type == EXPENSE && (moneyUndone(text) || (isCardUse(text) && CREDIT_POSTED.test(text)))) {
            confidence = minOf(confidence, 0.75)
        }
        // The message also says the attempt was declined or failed but names a money verb: reviewed, at 0.5.
        if (txnDidNotGoThrough(text)) confidence = minOf(confidence, 0.5)

        return MoneyParse(
            parserId = id,
            confidence = round2(maxOf(0.0, minOf(1.0, confidence))),
            type = direction.type,
            amountMinor = amount.minor,
            currency = amount.currency,
            last4 = account?.last4,
            instrument = if (cardPayment) (if (account != null) "card" else null) else account?.instrument,
            merchant = merchant,
            ref = ref,
            bankName = bankName ?: findBankName(text),
            date = parsedDate?.date,
            hasTime = parsedDate?.hasTime ?: false,
            atm = direction.type == EXPENSE && atm(text),
            cardPayment = cardPayment,
            balanceMinor = balanceMinor,
            availableLimitMinor = availableLimitMinor,
        )
    }

    // The steps below are what a bank parser overrides. Each falls back to the shared rule.

    protected open fun amount(text: String): FoundAmount? = findAmount(text)

    protected open fun direction(text: String): FoundDirection? = findDirection(text)

    protected open fun cardPayment(text: String): Boolean = isCardPayment(text)

    protected open fun account(text: String, type: String): FoundAccount? = findLast4(text, type)

    /** The card a bill payment went to. */
    protected open fun paidCard(text: String): FoundAccount? = findPaidCard(text)

    protected open fun date(text: String, receivedAt: Long): ParsedDate? = parseMessageDate(text, receivedAt)

    protected open fun merchant(text: String, type: String): String? = findMerchant(text, type)

    protected open fun ref(text: String): String? = findRef(text)

    /** The balance the message prints (rupees only), with the digits printed next to it. */
    protected open fun balance(text: String): FoundFigure? = readBalance(text)

    /** A card's available credit limit (rupees only), with the digits printed next to it. */
    protected open fun availableLimit(text: String): FoundFigure? = readAvailableLimit(text)

    /** The bonus for this message. A bank parser returns its bonus only when the message has one of its own known shapes. */
    protected open fun confidenceBonusFor(text: String): Double = confidenceBonus

    protected open fun atm(text: String): Boolean = isAtmWithdrawal(text)
}

/** JavaScript's `Number(x.toFixed(2))`: the exact value rounded half up to two decimals. */
internal fun round2(x: Double): Double = BigDecimal(x).setScale(2, RoundingMode.HALF_UP).toDouble()

/** Masked digits name the same account: equal, or one the end of the other (ICICI masks to three digits). */
private fun sameDigits(a: String, b: String?): Boolean = b != null && (a.endsWith(b) || b.endsWith(a))
