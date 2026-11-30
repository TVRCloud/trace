package com.trace.smsparser

// The money figure of a message: its amount and currency, skipping balance and limit figures (mirrors extract/amount.ts).

// Rupees, plus the currencies a card is most often charged in abroad. All of these have two decimals, so the figure
// times 100 is its minor units.
private const val FOREIGN = "USD|EUR|GBP|AED|SGD|AUD|CAD|CHF|HKD|NZD|SAR|QAR|THB|MYR"
private val AMOUNT = ri("""(?:(Rs\.?|INR|₹|$FOREIGN|US\${'$'}|\${'$'}|€|£)\s*([\d,]+(?:\.\d{1,2})?))""")

data class FoundAmount(val minor: Long, val index: Int, val currency: String)

/** Currency symbol or code as written -> ISO code. */
private fun currencyOf(token: String): String {
    val t = token.uppercase().replace(Regex("""\.\z"""), "")
    return when (t) {
        "RS", "INR", "₹" -> "INR"
        "US$", "$" -> "USD"
        "€" -> "EUR"
        "£" -> "GBP"
        else -> t
    }
}

/** "3,980" / "896.15" -> 398000 / 89615 (paise). JavaScript's Math.round rounds halves up. */
fun toMinorUnits(amountText: String): Long {
    val value = amountText.replace(",", "").toDoubleOrNull() ?: return 0
    return Math.floor(value * 100 + 0.5).toLong()
}

private val BALANCE_BEFORE = ri("""(bal(ance)?|limit|lmt|avl|avbl|available|outstanding|due)[\s:.-]*(is|of)?[\s:.-]*\z""")
private val BARE_AMOUNT = ri("""\b(?:debited|credited)\s+(?:by|for|with)\s+([\d,]+(?:\.\d{1,2})?)\b""")

/** First amount in the text that isn't a balance or limit figure. */
fun findAmount(text: String): FoundAmount? {
    findCurrencyAmount(text)?.let { return it }
    // SBI-style, no currency token: "A/c X1234 debited by 250.0 on date 26Sep26"
    val bare = BARE_AMOUNT.find(text)
    if (bare != null) {
        val minor = toMinorUnits(bare.g(1)!!)
        if (minor > 0) return FoundAmount(minor, bare.index, "INR")
    }
    return null
}

private fun findCurrencyAmount(text: String): FoundAmount? {
    var foreign: FoundAmount? = null
    for (m in AMOUNT.findAll(text)) {
        val before = text.slice(maxOf(0, m.index - 22), m.index)
        if (BALANCE_BEFORE.test(before)) continue
        val minor = toMinorUnits(m.g(2)!!)
        if (minor <= 0) continue
        val currency = currencyOf(m.g(1)!!)
        // A spend abroad that also states what was billed in rupees: the rupees win.
        if (currency == "INR") return FoundAmount(minor, m.index, currency)
        if (foreign == null) foreign = FoundAmount(minor, m.index, currency)
    }
    return foreign
}
