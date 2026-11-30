package com.trace.smsparser.banks

import com.trace.smsparser.BankParser

/**
 * Every bank parser, in the order the registry tries them (mirrors banks/all-banks.ts): the six majors first, then one
 * list per group.
 */
val BANKS: List<BankParser> = listOf(
    HdfcParser(),
    IciciParser(),
    SbiParser(),
    AxisParser(),
    KotakParser(),
    IdfcParser(),
) + PUBLIC_SECTOR_BANKS + PRIVATE_BANKS + SMALL_FINANCE_BANKS + FOREIGN_BANKS + APP_PARSERS
