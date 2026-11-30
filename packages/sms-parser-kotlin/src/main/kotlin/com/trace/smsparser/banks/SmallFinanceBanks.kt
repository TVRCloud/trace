package com.trace.smsparser.banks

import com.trace.smsparser.BankParser

/** The small finance and payments banks, in the order the registry tries them (mirrors banks/groups/small-finance.ts). */
val SMALL_FINANCE_BANKS: List<BankParser> = listOf(
    AuParser(),
    BandhanParser(),
    EquitasParser(),
    UtkarshParser(),
    JanaParser(),
    SuryodayParser(),
    AirtelPbParser(),
    IppbParser(),
    JioPbParser(),
    NsdlPbParser(),
)
