package com.trace.smsparser

// Messages that must never become transactions (OTPs, offers, due reminders, failed payments). Runs before any parser
// (mirrors ignore.ts). JavaScript's unbounded lookbehinds (`\s+`) are bounded to `\s{1,10}`.

private val OTP_WARNING = ri("""(?:\bdo\s*n[o'’]?t|\bdon[’']t|\bnever|\bnot|\bbeware|\bbanks?\s+never)\s+(?:to\s+)?(?:share|ask|disclose|reveal|give|tell)[^.\n\d]*""")
private val OTP_CODE = ri("""\b(?:OTP|(?:verification|security|secret|one[\s-]?time)\s+code)\b\D{0,20}\b\d{4,8}\b|\b\d{4,8}\s+is\s+(?:your|the)\s+(?:OTP|verification\s+code)\b""")
private val OTP_WORD = ri("""\bOTP\b|one[\s-]?time\s+pass(word|code)|verification code|\bcode is\b""")
private val MOVED_VERB = ri("""(?<!\bif\s{1,10}(?:the\s{1,10})?(?:amount\s{1,10})?(?:is\s{1,10}|gets\s{1,10})?|\b(?:will|to|shall)\s{1,10}be\s{1,10}|\b(?:request|mandate)\s{1,10}(?:has\s{1,10}been\s{1,10}|is\s{1,10}|was\s{1,10})?)\b(debited|spent|deducted|withdrawn|wdl|sent|paid|transferred|received|deposited|credited|reversed|debit by transfer|has been refunded|is refunded|refunded to)\b""")
private val PRE_DEBIT = ri("""\bpre-?debit\b""")
private val SCHEDULED = ri("""\b(scheduled|upcoming|insufficient (?:balance|funds))\b""")
private val WILL_BE = ri("""\b(?:will|to) be (?:debited|credited|processed|deducted|charged|presented)\b""")
private val FAILED = ri("""\b(failed|declined|unsuccessful|could not be (?:processed|completed)|has been rejected)\b""")
private val UNDONE_WORDS = ri("""\b(?:reversed|refund(?:ed)?|credited\s+back|reversal)\b""")
private val REQUESTED = ri("""\b(requested|collect request|request of)\b""")
private val DEBITED_OR_CREDITED = ri("""\b(debited|credited)\b""")
private val DUE = ri("""\b(is due|due on|due date|due by|minimum amount due|min\.? amt due|total amount due|bill (is )?generated|statement (is )?generated)\b""")
private val MONEY_DONE = ri("""\b(debited|spent|credited|received)\b""")
private val PROMO = ri("""\b(pre-?approved|offer|apply now|click here|limited time|win|voucher|upgrade)\b""")

/** Why a message must not become a transaction ("otp", "reminder", "not_financial", "promo"), or null. */
fun ignoreReason(text: String): String? {
    if (OTP_CODE.test(text)) return "otp"
    if (OTP_WORD.test(OTP_WARNING.replace(text, " "))) return "otp"
    val movedVerb = MOVED_VERB.test(text)
    val moved = movedVerb || (isCardUse(text) && !txnDidNotGoThrough(text))
    if (PRE_DEBIT.test(text)) return "reminder"
    if (SCHEDULED.test(text) && !movedVerb) return "reminder"
    if (WILL_BE.test(text) && !moved) return "reminder"
    if (FAILED.test(text) && !moved) return "not_financial"
    if (!movedVerb && txnDidNotGoThrough(text) && !UNDONE_WORDS.test(text)) return "not_financial"
    val hasMovement = DEBIT_WORDS.test(text) || CREDIT_WORDS.test(text)
    if (REQUESTED.test(text) && !DEBITED_OR_CREDITED.test(text)) return "not_financial"
    if (DUE.test(text) && !MONEY_DONE.test(text)) return "reminder"
    if (PROMO.test(text) && !hasMovement) return "promo"
    return null
}
