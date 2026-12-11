package com.trace.smsparser

// Shapes every capture parser returns. Mirrors packages/sms-parser/src/types.ts. Dates are epoch milliseconds, money
// is in minor units (paise).

const val PARSER_VERSION = 7
const val CONFIDENCE_AUTO_CREATE = 0.8

const val INCOME = "income"
const val EXPENSE = "expense"

/** Where a message came from: the SMS sender id ("VM-HDFCBK") or, for a notification, the app package. */
data class MessageSource(val sender: String? = null, val packageName: String? = null)

sealed interface CaptureParse {
    val parserId: String
    val confidence: Double
}

data class MoneyParse(
    override val parserId: String,
    override val confidence: Double,
    /** "income" or "expense". */
    val type: String,
    val amountMinor: Long,
    val currency: String,
    val last4: String? = null,
    /** "card" or "account". */
    val instrument: String? = null,
    val merchant: String? = null,
    val ref: String? = null,
    val bankName: String? = null,
    val date: Long? = null,
    val hasTime: Boolean = false,
    val atm: Boolean = false,
    val cardPayment: Boolean = false,
    val balanceMinor: Long? = null,
    val availableLimitMinor: Long? = null,
) : CaptureParse

data class LoanEmiParse(
    override val parserId: String,
    override val confidence: Double,
    val amountMinor: Long,
    val currency: String,
    val lenderName: String,
    val externalLoanId: String,
    val period: String? = null,
) : CaptureParse

data class MandateParse(
    override val confidence: Double,
    /** "created", "modified", "revoked", "paused" or "resumed". */
    val event: String,
    val merchant: String? = null,
    val maxAmountMinor: Long? = null,
    val frequency: String? = null,
    val bankName: String? = null,
    val last4: String? = null,
    val startDate: Long? = null,
    val validUntil: Long? = null,
) : CaptureParse {
    override val parserId: String get() = "mandate"
}

data class InvestmentParse(
    override val confidence: Double,
    /** "sip", "purchase", "allotment", "redemption" or "switch". */
    val event: String,
    val fundName: String? = null,
    val amountMinor: Long? = null,
    val units: String? = null,
    val nav: String? = null,
    val folioLast4: String? = null,
    val date: Long? = null,
) : CaptureParse {
    override val parserId: String get() = "investment"
}

data class IgnoredParse(
    /** "otp", "promo", "reminder" or "not_financial". */
    val reason: String,
) : CaptureParse {
    override val parserId: String get() = "ignore"
    override val confidence: Double get() = 1.0
}

data object UnknownParse : CaptureParse {
    override val parserId: String get() = "none"
    override val confidence: Double get() = 0.0
}
