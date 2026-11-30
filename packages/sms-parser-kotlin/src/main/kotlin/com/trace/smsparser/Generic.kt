package com.trace.smsparser

/**
 * The fallback for any sender without its own parser (mirrors generic.ts): the shared steps of [BankParser] with no
 * sender of its own.
 */
class GenericParser : BankParser() {
    override val id = "generic"
    override val bankName: String? = null

    /** Never picked by sender: it is what runs when no bank parser claims the message. */
    override fun canHandle(source: NormalisedSource): Boolean = false
}

val genericParser = GenericParser()
