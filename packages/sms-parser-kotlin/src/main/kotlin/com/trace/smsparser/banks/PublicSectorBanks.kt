package com.trace.smsparser.banks

import com.trace.smsparser.BankParser

// Parsers for the public sector banks, in the order the registry tries them (mirrors banks/groups/public-sector.ts).
val PUBLIC_SECTOR_BANKS: List<BankParser> = listOf(
    CanaraParser(),
    PnbParser(),
    BobParser(),
    UnionParser(),
    BoiParser(),
    CentralParser(),
    IndianBankParser(),
    IobParser(),
    UcoParser(),
    PsbParser(),
)
