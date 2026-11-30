package com.trace.smsparser.banks

import com.trace.smsparser.BankParser

// Parsers for the other private banks (ticket 172), in the order the registry tries them (mirrors banks/groups/private.ts).
val PRIVATE_BANKS: List<BankParser> = listOf(
    FederalParser(),
    IdbiParser(),
    YesParser(),
    IndusIndParser(),
    SouthIndianParser(),
    KarnatakaParser(),
    CityUnionParser(),
    TamilnadMercantileParser(),
    DhanlaxmiParser(),
    JkParser(),
    KeralaParser(),
    KeralaGraminParser(),
    SaraswatParser(),
)
