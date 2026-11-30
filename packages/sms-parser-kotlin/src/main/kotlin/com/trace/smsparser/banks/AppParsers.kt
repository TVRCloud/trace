package com.trace.smsparser.banks

import com.trace.smsparser.BankParser

/** The payment apps, wallets and card apps, in the order the registry tries them (mirrors banks/groups/apps.ts). */
val APP_PARSERS: List<BankParser> = listOf(
    PhonePeWalletParser(),
    JupiterParser(),
    SliceParser(),
    OneCardParser(),
    CredParser(),
    LazyPayParser(),
    JuspayParser(),
)
