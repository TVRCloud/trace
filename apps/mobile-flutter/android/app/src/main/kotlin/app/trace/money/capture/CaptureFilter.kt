package app.trace.money.capture

/**
 * First-pass privacy gate. Runs on every incoming SMS / notification before
 * anything is stored. A message that fails any check is dropped on the spot:
 * it is never written to the outbox and never leaves the device.
 *
 * Rules (in order):
 *  1. OTP / verification messages are always dropped, even from a bank.
 *  2. SMS sender must be a known bank or payment-app header ("VM-HDFCBK",
 *     "AD-SBIUPI-S") or be on the user's allowlist. Any other DLT-shaped
 *     header ("XX-NAME") passes only when the person turned on "Accept any
 *     bank-style sender": a header is trivial to spoof, so it is off by
 *     default. Personal numbers never pass.
 *     Notification package must be on the user-picked bank-app list.
 *  3. Text must look like money moved: a currency token or an amount right
 *     after a debit/credit verb, plus a transaction verb.
 */
object CaptureFilter {

    enum class Decision { ACCEPT, DROP_OTP, DROP_SENDER, DROP_PACKAGE, DROP_NO_MONEY, DROP_EMPTY }

    val DLT_SENDER = Regex("^[A-Z]{2}-[A-Z0-9]{3,9}(-[A-Z])?$")

    /**
     * Bank and payment-app headers that also arrive without the DLT prefix
     * ("HDFCBK", "ICICIT") or with a longer tail. Only names of banks and
     * payment apps, so a personal number or contact name never matches.
     */
    private val BANK_HEADER = Regex(
        """^(?:[A-Z]{2}-)?(?:HDFC|ICICI|SBI|AXIS|KOTAK|IDFC|YESB|INDUS|PNB|BOI|BOB|BARODA|CANBNK|UNION|UBI|FEDBNK|FEDERAL|AUBANK|AUSFB|RBL|PAYTM|PHONEPE|AMEX|SCBANK|CITI|HSBC|DBS|IDBI|BANDHAN|JKB|SIB|KVB|CUB|TMB|KARB|UCOBNK|IOB|CBOI|BANKBA|INDBNK|JUPITR|SLICE|ONECRD|CREDIN)[A-Z0-9]{0,8}(?:-[A-Z]{1,2})?$""",
    )

    private val OTP = Regex(
        """\bOTP\b|one[\s-]?time[\s-]?pass(word|code)|verification\s+code|\bpasscode\b|security\s+code""",
        RegexOption.IGNORE_CASE,
    )

    /**
     * Fraud-warning boilerplate that real debit/credit alerts carry
     * ("Never share OTP, PIN or CVV with anyone"). Removed before the OTP
     * check so the warning alone does not make a payment alert look like an
     * OTP message. A message that still names an OTP after this is dropped.
     */
    private val OTP_WARNING = Regex(
        """(?:\bdo\s*n[o'\u2019]?t|\bdon[\u2019']t|\bnever|\bnot|\bnever\s+ever|\bbeware|\bbanks?\s+never)\s+(?:to\s+)?(?:share|ask|disclose|reveal|give|tell)[^.\n]*""",
        RegexOption.IGNORE_CASE,
    )

    private const val AMOUNT = """[0-9][0-9,]*(?:\.[0-9]{1,2})?"""

    // Rupee and common card-spend currencies, symbol or code, directly
    // before a digit. "Amt"/"Amount" labels carry amounts too.
    private val CURRENCY = Regex(
        """(?:\bRs\.?-?|\bINR\b|\bRupees\b|₹|\b(?:USD|EUR|GBP|AED|SGD|AUD|CAD|JPY|CHF|THB|MYR|SAR|QAR)\b|[$€£])\s*$AMOUNT|\b(?:amt|amount)\b[:.\s-]*(?:rs\.?|inr|₹)?\s*$AMOUNT""",
        RegexOption.IGNORE_CASE,
    )

    // SBI-style "debited by 250.0", "A/c X1234 debited 250.00": a money verb
    // followed by a bare amount (two digits or a decimal, so "paid 5 days"
    // does not count).
    private val VERB_AMOUNT = Regex(
        """\b(?:debited|credited|debit|credit|withdrawn|deducted|received|paid|spent|sent)\s+(?:by|with|for|of)?\s*(?:[0-9][0-9,]*\.[0-9]{1,2}|[0-9][0-9,]{1,})\b""",
        RegexOption.IGNORE_CASE,
    )

    private val TXN_VERB = Regex(
        """\b(debited|credited|debit|credit|spent|paid|payment|received|sent|withdrawn|withdrawal|transferred|deposited|refunded|refund|reversed|reversal|cashback|deducted|deduction|charged|purchase|purchased|used|swiped|autopay|auto-pay|mandate|emi|salary|upi|neft|imps|rtgs|atm|recharge|txn|transaction|dr|cr)\b""",
        RegexOption.IGNORE_CASE,
    )

    fun isOtp(text: String): Boolean {
        if (!OTP.containsMatchIn(text)) return false
        return OTP.containsMatchIn(OTP_WARNING.replace(text, " "))
    }

    fun hasMoneyKeyword(text: String): Boolean =
        TXN_VERB.containsMatchIn(text) && (CURRENCY.containsMatchIn(text) || VERB_AMOUNT.containsMatchIn(text))

    /**
     * Allowlist entries match the whole sender or its header part, case
     * insensitive: "HDFCBK" matches "VM-HDFCBK" and "JD-HDFCBK-S". A header
     * that merely has the DLT shape is accepted only with [allowGenericDlt].
     */
    fun senderAllowed(sender: String, allowlist: Collection<String>, allowGenericDlt: Boolean = false): Boolean {
        val s = sender.trim().uppercase()
        if (BANK_HEADER.matches(s) || (allowGenericDlt && DLT_SENDER.matches(s))) return true
        val header = s.split('-').getOrNull(1)
        return allowlist.any { raw ->
            val a = raw.trim().uppercase()
            a.isNotEmpty() && (a == s || a == header)
        }
    }

    fun checkSms(sender: String?, body: String?, allowlist: Collection<String>, allowGenericDlt: Boolean = false): Decision {
        if (body.isNullOrBlank() || sender.isNullOrBlank()) return Decision.DROP_EMPTY
        if (isOtp(body)) return Decision.DROP_OTP
        if (!senderAllowed(sender, allowlist, allowGenericDlt)) return Decision.DROP_SENDER
        if (!hasMoneyKeyword(body)) return Decision.DROP_NO_MONEY
        return Decision.ACCEPT
    }

    fun checkNotification(packageName: String?, text: String?, bankApps: Collection<String>): Decision {
        if (text.isNullOrBlank() || packageName.isNullOrBlank()) return Decision.DROP_EMPTY
        if (isOtp(text)) return Decision.DROP_OTP
        if (packageName !in bankApps) return Decision.DROP_PACKAGE
        if (!hasMoneyKeyword(text)) return Decision.DROP_NO_MONEY
        return Decision.ACCEPT
    }
}

/**
 * Builds the text of a bank-app notification from every field apps use.
 * Apps put the amount in the title, the text, the expanded text, a list of
 * lines (inbox style) or messaging-style entries; reading only title+text
 * missed payments. Parts that repeat another part are dropped.
 */
object NotificationText {
    fun join(parts: List<CharSequence?>): String {
        val out = ArrayList<String>()
        for (raw in parts) {
            val p = raw?.toString()?.trim().orEmpty()
            if (p.isEmpty()) continue
            if (out.any { it.contains(p, ignoreCase = true) }) continue
            out.removeAll { p.contains(it, ignoreCase = true) }
            out.add(p)
        }
        return out.joinToString(" - ")
    }
}
