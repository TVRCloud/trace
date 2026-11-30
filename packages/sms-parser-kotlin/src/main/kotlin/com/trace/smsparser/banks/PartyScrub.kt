package com.trace.smsparser.banks

import com.trace.smsparser.*

// A payee name as some banks write it, with numbers that are never part of a name: references, masked accounts and
// card numbers ("631088123456/FRESHMART", "HDFC CC 6612", "FD closure 410***551203", "X7781"). Ticket 172 review.

private val MASKED_NUMBER = ri("""\d[x*]{2,}\d|(?:^|\s)[x*]{2,}\d""")
private val LEADING_REF = rx("""^\d{6,22}\s?/\s?""")
private val MASK_ANYWHERE = ri("""(?<![\w.@-])\d{0,6}[x*]{2,12}\d{2,12}(?![\w@.-])""")
private val ONE_X_MASK = ri("""\b(a/c|acct|account|card)\s[xX]\d{4}\b""")
private val CARD_NUMBER = ri("""\b(CC|card)\s\d{4}\b""")
private val BARE_REFERENCE = rx("""(?<![\w.@-])\d{6,22}(?![\w@.-])""")
private val SPACES = rx("""\s+""")
private val TRAILING = rx("""[\s\-/.]+\z""")
private val ONE_X_ONLY = rx("""^[xX]\d{4}\z""")
private val TWO_LETTERS = rx("""[A-Za-z]{2}""")

/** True when the text holds a partly shown or masked number ("410***551203", "15XXXXX7731"). */
fun hasMaskedNumber(text: String?): Boolean = !text.isNullOrEmpty() && MASKED_NUMBER.test(text)

/** The name with references, masks and card numbers removed; null when nothing that reads like a name is left. */
fun scrubParty(name: String?): String? {
    if (name.isNullOrEmpty()) return null
    var v = name.slice(0, 80)
    // A reference glued in front: "631088123456/freshmart@okaxis" keeps what follows the slash.
    v = LEADING_REF.replaceFirst(v, "")
    // A partly shown or masked number anywhere: never inside a UPI id, never a name like "X100 MOBILES".
    v = MASK_ANYWHERE.replace(v, " ")
    // One X and four digits only after a/c, account or card ("A/c X7781"): "X1000 FITNESS" is a name.
    v = ONE_X_MASK.replace(v, "$1")
    // A card number after "CC" or "card": "HDFC CC 6612".
    v = CARD_NUMBER.replace(v, "$1")
    // A reference of six or more digits, never the digits of a UPI id ("9847012345@ybl").
    v = BARE_REFERENCE.replace(v, " ")
    v = SPACES.replace(v, " ")
    v = TRAILING.replaceFirst(v, "")
    v = v.trim()
    // A name that is nothing but a one-X mask ("X7781").
    if (ONE_X_ONLY.test(v)) return null
    return if (v.length >= 2 && TWO_LETTERS.test(v)) v else null
}
