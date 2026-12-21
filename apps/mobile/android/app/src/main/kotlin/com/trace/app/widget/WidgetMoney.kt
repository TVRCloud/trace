package com.trace.app.widget

/**
 * Money text for the widget, the same as `formatMinor` in `lib/core/money.dart` for a currency, any number of decimals (0 to 3):
 * rupees group in lakhs (₹1,25,050.50), every other currency by thousands ($1,250.50). Keep the sign table in step
 * with `_symbols` there.
 */
object WidgetMoney {
    private val SYMBOLS = mapOf(
        "INR" to "₹", "USD" to "$", "EUR" to "€", "GBP" to "£", "JPY" to "¥", "CNY" to "CN¥", "KRW" to "₩",
        "AUD" to "A$", "CAD" to "C$", "NZD" to "NZ$", "SGD" to "S$", "HKD" to "HK$", "CHF" to "CHF ",
        "AED" to "AED ", "SAR" to "SAR ", "KWD" to "KWD ", "BHD" to "BHD ", "OMR" to "OMR ", "JOD" to "JOD ",
        "QAR" to "QAR ", "THB" to "฿", "VND" to "₫", "IDR" to "Rp ", "MYR" to "RM ", "PHP" to "₱",
        "LKR" to "Rs ", "NPR" to "NRs ", "BDT" to "৳", "PKR" to "PKR ", "ZAR" to "R ", "TRY" to "₺",
        "RUB" to "₽", "BRL" to "R$", "MXN" to "MX$", "SEK" to "SEK ", "NOK" to "NOK ", "DKK" to "DKK ",
        "PLN" to "zł ", "CZK" to "Kč ", "ILS" to "₪",
    )

    fun symbol(code: String): String = SYMBOLS[code.uppercase()] ?: "${code.uppercase()} "

    /**
     * 125050 INR/2 -> "₹1,250.50"; -2500 USD/2 -> "-$25.00"; 1500 JPY/0 -> "¥1,500"; 500 KWD/3 -> "KWD 0.500".
     * [exponent] is the currency's digits after the point, as the app sends it.
     */
    fun format(minor: Long, currency: String, exponent: Int = 2): String {
        val code = currency.uppercase()
        val exp = exponent.coerceIn(0, 3)
        val unit = POW10[exp]
        val abs = if (minor == Long.MIN_VALUE) Long.MAX_VALUE else Math.abs(minor)
        val whole = abs / unit
        val grouped = if (code == "INR" && exp == 2) lakhs(whole) else thousands(whole)
        val body = if (exp == 0) grouped else grouped + "." + (abs % unit).toString().padStart(exp, '0')
        return (if (minor < 0) "-" else "") + symbol(code) + body
    }

    /** Digits after the point of a currency when only its code is known (the app sends the exact figure otherwise). */
    fun defaultExponent(code: String): Int = when (code.uppercase()) {
        "JPY", "KRW", "VND" -> 0
        "KWD", "BHD", "OMR", "JOD" -> 3
        else -> 2
    }

    private val POW10 = longArrayOf(1, 10, 100, 1000)

    internal fun thousands(n: Long): String = n.toString().reversed().chunked(3).joinToString(",").reversed()

    internal fun lakhs(n: Long): String {
        val s = n.toString()
        if (s.length <= 3) return s
        val tail = s.takeLast(3)
        val head = s.dropLast(3).reversed().chunked(2).joinToString(",").reversed()
        return "$head,$tail"
    }
}
