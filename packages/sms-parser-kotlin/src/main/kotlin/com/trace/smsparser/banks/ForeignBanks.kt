package com.trace.smsparser.banks

import com.trace.smsparser.BankParser

/** The foreign banks in India, in the order the registry tries them (mirrors banks/groups/foreign.ts). */
val FOREIGN_BANKS: List<BankParser> = listOf(HsbcParser(), StandardCharteredParser(), DbsParser(), AmexParser())
