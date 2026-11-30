package com.trace.smsparser.banks

import com.trace.smsparser.*

// Indian Overseas Bank (mirrors banks/iob.ts). Its alerts read like the common Indian wording the generic rules
// already cover, so this parser only names the bank for messages from its header and earns no bonus.

class IobParser : PublicSectorParser() {
    override val id = "iob"
    override val bankName: String? = "Indian Overseas Bank"
    override val senderIds = listOf("IOBCHN")

    override val shapes: List<Rx> = emptyList()
}
