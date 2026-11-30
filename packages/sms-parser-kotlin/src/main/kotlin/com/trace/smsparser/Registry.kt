package com.trace.smsparser

import com.trace.smsparser.banks.BANKS

/** Every bank parser, first match wins (banks/AllBanks.kt). */
val BANK_PARSERS: List<BankParser> get() = BANKS

fun findBankParser(source: MessageSource?, parsers: List<BankParser> = BANK_PARSERS): BankParser? {
    if (source?.sender.isNullOrEmpty() && source?.packageName.isNullOrEmpty()) return null
    val normalised = normaliseSource(source)
    return parsers.firstOrNull { it.canHandle(normalised) }
}
