package com.trace.smsparser

// Sender ids as the registry compares them (mirrors sender.ts).

/** What the registry compares: the DLT header in upper case, or the app package in lower case. */
data class NormalisedSource(val header: String? = null, val packageName: String? = null)

private val OPERATOR_PREFIX = rx("""^[A-Z]{2}-(?=[A-Z0-9]{3,})""")
private val TYPE_SUFFIX = rx("""-[SPTG]\z""")

/**
 * "VM-HDFCBK", "AX-HDFCBK-S", "hdfcbk" -> "HDFCBK". A phone number or an app label comes back upper cased, which
 * matches no bank header.
 */
fun normaliseSender(sender: String?): String? {
    val s = sender?.trim()?.uppercase()
    if (s.isNullOrEmpty()) return null
    return s.replaceFirst(OPERATOR_PREFIX, "").replaceFirst(TYPE_SUFFIX, "")
}

/**
 * A notification is matched by its app package only: its "sender" is the app's own label, which any app can set. An
 * SMS (no package) is matched by its header.
 */
fun normaliseSource(source: MessageSource?): NormalisedSource {
    val packageName = source?.packageName?.trim()?.lowercase()?.takeIf { it.isNotEmpty() }
    return if (packageName != null) NormalisedSource(packageName = packageName) else NormalisedSource(header = normaliseSender(source?.sender))
}
