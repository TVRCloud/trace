package com.trace.smsparser

import java.text.Normalizer

// Turns bank / UPI message text (SMS or app notification) into structured data (mirrors parse.ts). Pure: no network,
// no storage, no clock other than the receivedAt it is given.
//
// Order matters: an OTP is dropped first, then a mandate notice or a fund house's note (no money moved here, never
// booked), then the other messages that must never become transactions (offers, due reminders, failures), then the
// exact known formats whatever the sender, then the parser of the bank that sent it (by sender or app package), then
// the generic parser. The app only auto-creates a transaction at CONFIDENCE_AUTO_CREATE or above.

/** Parser ids that are not a bank parser: the ignore checks, the exact formats, the generic parser and "none". */
val SHARED_PARSER_IDS: Set<String> = setOf("ignore", "mandate", "investment", "navi_emi", "idfc_card_spend", "generic", "none")

/** A parse function over a given set of bank parsers. [parseCapture] is this over [BANK_PARSERS]. */
class CaptureParser(private val parsers: List<BankParser>) {
    fun parse(raw: String, receivedAt: Long, source: MessageSource? = null): CaptureParse {
        // Styled Unicode letters (mathematical bold, full width) read as plain text.
        val text = Normalizer.normalize(raw, Normalizer.Form.NFKC)
        val reason = ignoreReason(text)
        if (reason == "otp") return IgnoredParse(reason)
        // A fund house's note never comes from a bank: a bank's message about a SIP or a redemption is the money itself.
        val bank = findBankParser(source, parsers)
        val notice: CaptureParse? = parseMandateNotice(text) ?: (if (bank != null) null else parseInvestment(text, receivedAt))
        if (notice != null) return notice
        if (reason != null) return IgnoredParse(reason)
        return parseLoanEmi(text)
            ?: parseIdfcCardSpend(text, receivedAt)
            ?: bank?.parse(text, receivedAt)
            ?: genericParser.parse(text, receivedAt)
            ?: UnknownParse
    }
}

/** The shared parser over every bank. */
fun parseCapture(raw: String, receivedAt: Long, source: MessageSource? = null): CaptureParse =
    CaptureParser(BANK_PARSERS).parse(raw, receivedAt, source)
