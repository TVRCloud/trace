package com.trace.smsparser

// Messages about money that did not move in this message: a mandate set up, changed, paused, resumed or revoked, and a
// fund house's note about a mutual fund SIP, purchase, allotment, redemption or switch (mirrors notices.ts; the long
// comments there explain each rule). Every pattern is bounded and runs on whitespace-collapsed text.

/** A mandate word: UPI AutoPay, e-mandate, NACH, a card's standing instruction, a mandate reference. */
val MANDATE_WORD = ri("""\b(?:e-?mandate|mandates?|auto\s?-?pay|NACH|standing\s+instructions?|UMRN|UMN)\b""")
private const val MANDATE_SRC = """(?:e-?mandate|mandates?|auto\s?-?pay|NACH|standing\s+instructions?|SI)"""

private val EVENT_WORDS: List<Pair<String, String>> = listOf(
    "revoked" to """revoked|cancell?ed|deactivated|discontinued|deleted|terminated|stopped""",
    "paused" to """paused|suspended|put\s+on\s+hold""",
    "resumed" to """resumed|reactivated|unpaused""",
    "modified" to """modified|updated|changed|amended|revised""",
    "created" to """created|registered|set\s?-?up|activated|accepted|approved|confirmed|successfully\s+(?:added|linked)|(?:is\s+)?now\s+(?:live|active)|(?<=\bregistration\b[^.;!?]{0,60})completed|registration\s+success(?:ful)?""",
)
private const val CLAUSE = """(?:[^.;!?\n]|\.(?=\d))"""
private val EVENTS: List<Triple<String, Rx, Rx>> = EVENT_WORDS.map { (event, words) ->
    Triple(
        event,
        ri("""\b$MANDATE_SRC\b${CLAUSE}{0,100}?\b(?:$words)\b"""),
        ri("""\b(?:$words)\s(?:a\s|an\s|the\s|your\s)?(?:new\s)?(?:UPI\s)?$MANDATE_SRC\b"""),
    )
}

private val MOVED_MORE = ri("""\b(?:debit|dr|cr|executed|processed|done|paid|used|wdl|txn|deposited|withdrawn|charged|received|sent|transferred|payment\s+successful)\b|(?<!\b(?:created|registered|set\s?-?up|setup|activated|added|linked|modified|updated|revoked|cancell?ed|paused|resumed|confirmed|completed)\s)\bsuccessful(?:ly)?\b(?!\s+(?:created|registered|set\s?-?up|setup|activated|added|linked|modified|updated|revoked|cancell?ed|paused|resumed)\b)""")

private const val CURRENCY = """(?:(?:Rs|Re)\.?|INR|₹|US\$|\$|€|£|USD|EUR|GBP|AED|SGD|AUD|CAD|CHF|HKD|NZD|SAR|QAR|THB|MYR|JPY)"""
private val AMOUNT_ANY = ri("""$CURRENCY\s?\d[\d,]{0,14}(?:\.\d{1,2})?|\b(?:Amt|Amount)\.?\s{0,2}:?\s{0,2}\d[\d,]{0,14}(?:\.\d{1,2})?|\b\d[\d,]{0,14}\.\d{2}\b""")
private val LIMIT_WORD_BEFORE = ri("""\b(?:max(?:imum)?\.?(?:\s(?:amount|amt|limit|debit))?(?:\sof)?|up\s?to|upto|limit(?:\sof)?|not\sexceeding|ceiling(?:\sof)?|(?:modified|changed|revised|amended|increased|reduced|updated)\sto)\s{0,2}:?\s{0,2}\z""")
private val MASK_NEAR = ri("""(?:\b(?:a/c|acct|account|card)\b[^.;\d]{0,12}?[x*]{1,12}\s?\d{3,4}|\b[x*]{2,}\d{3,4}\b|\bending\s(?:with\s)?\d{4}\b)""")
private val TRANSACTION_OF = ri("""\b(?:transaction|txn|trxn)s?\s+(?:of|for|worth|amount)\b""")
private val CLAUSE_END = rx("""[.;!?](?!\d)|\n""")

// A plain set-up, change, pause or revoke notice (v8; mirrors plainSetup in notices.ts).
private const val SETUP_EVENT = """created|registered|modified|paused|revoked|cancell?ed|resumed|set\s?-?up"""
private val SETUP_AFTER = ri("""\b$MANDATE_SRC\b${CLAUSE}{0,100}?\b(?:successfully|(?:is|was|has\s+been|have\s+been|been)(?:\s+successfully)?)\s+(?:$SETUP_EVENT)\b""")
private val SETUP_DIRECT = ri("""\b$MANDATE_SRC\s+(?:$SETUP_EVENT)\b""")
private val SETUP_BEFORE = ri("""\b(?:you\s+(?:have\s+)?)?(?:$SETUP_EVENT)\s+(?:a\s|an\s|the\s|your\s)?(?:new\s)?(?:UPI\s)?$MANDATE_SRC\b""")

/** Index of the last sentence end (. ; ! ? not followed by a digit) in the text, or -1. */
private fun lastSentenceEnd(text: String): Int {
    for (i in text.indices.reversed()) {
        val c = text[i]
        if ((c == '.' || c == ';' || c == '!' || c == '?') && !(i + 1 < text.length && text[i + 1] in '0'..'9')) return i
    }
    return -1
}

private fun amountsFollowMandate(text: String): Boolean {
    for (m in AMOUNT_ANY.findAll(text)) {
        val before = text.slice(maxOf(0, m.index - 120), m.index)
        if (!MANDATE_WORD.test(before.slice(lastSentenceEnd(before) + 1))) return false
    }
    return true
}

private val MONEY_WORD = ri("""\b(?:debit\w*|withdr[ae]w\w*|spen[dt]\w*|paid|pay(?:ment|ing|s)?|charg\w*|deduct\w*|kaat\w*|transferr?\w*|sent)\b""")
private val AUTOPAY_NAME = ri("""\b(?:auto\s?-?|google\s|amazon\s|samsung\s|apple\s)pay\b""")

private fun amountNearMask(text: String): Boolean {
    for (m in AMOUNT_ANY.findAll(text)) {
        if (MASK_NEAR.test(text.slice(maxOf(0, m.index - 30), m.index + m.whole.length + 30))) return true
    }
    return false
}

private fun plainSetup(text: String): Boolean {
    if (TRANSACTION_OF.test(text) || !amountsFollowMandate(text)) return false
    if (MONEY_WORD.test(AUTOPAY_NAME.replace(text, " ")) || amountNearMask(text)) return false
    if (SETUP_AFTER.test(text)) return true
    return (SETUP_DIRECT.test(text) || SETUP_BEFORE.test(text)) && !MASK_NEAR.test(text)
}

/** Every amount the message prints is the mandate's limit, and none sits next to an account or card. */
private fun onlyLimitAmounts(text: String): Boolean {
    if (TRANSACTION_OF.test(text)) return false
    for (m in AMOUNT_ANY.findAll(text)) {
        val index = m.index
        val end = index + m.whole.length
        val before = text.slice(maxOf(0, index - 90), index)
        val cut = maxOf(before.lastIndexOf(". "), before.lastIndexOf(";"), before.lastIndexOf("!"), before.lastIndexOf(":")) + 1
        val clause = before.slice(cut)
        if (!LIMIT_WORD_BEFORE.test(before)) return false
        val after = text.slice(end, end + 160)
        val clauseEnd = CLAUSE_END.find(after)?.index ?: -1
        val wholeClause = clause + m.whole + (if (clauseEnd == -1) after else after.slice(0, clauseEnd))
        if (MASK_NEAR.test(wholeClause) || MASK_NEAR.test(text.slice(maxOf(0, index - 30), end + 30))) return false
    }
    return true
}

private val NEUTRAL_PAST = setOf(
    "revoked", "cancelled", "canceled", "deactivated", "discontinued", "deleted", "terminated", "stopped", "paused",
    "suspended", "resumed", "reactivated", "unpaused", "modified", "updated", "changed", "amended", "revised", "created",
    "registered", "activated", "accepted", "approved", "added", "linked", "requested", "limited", "unlimited",
    "required", "allowed", "needed", "based", "scheduled", "expected", "selected", "provided", "mentioned", "listed",
    "hundred", "enabled", "disabled", "authorised", "authorized", "verified", "associated", "detailed", "issued",
    "confirmed", "expired", "signed", "submitted", "ended", "increased", "reduced", "decreased", "extended",
)
private val PAST_WORD = ri("""\b(?:[a-z]{2,}ed|complete[ds]?|went\s+through|went\s+out|cleared|taken|vasool|nikal\s+gaya|nikla|chale\s+gaye|ho\s+gaya|jama|kata|kat\s+gay[ae]|bhugtan)\b""")
private val REGISTRATION_BEFORE = ri("""\bregistration\b[^.;!?]{0,60}\z""")
private val WILL_BE_BEFORE = ri("""\b(?:will|shall)\s+be\s+\z""")

private fun unknownPast(text: String): Boolean {
    for (m in PAST_WORD.findAll(text)) {
        val word = m.whole.lowercase()
        if (word in NEUTRAL_PAST) continue
        if (word == "completed" && REGISTRATION_BEFORE.test(text.slice(maxOf(0, m.index - 70), m.index))) continue
        if (WILL_BE_BEFORE.test(text.slice(maxOf(0, m.index - 12), m.index))) continue
        return true
    }
    return false
}

private val FUTURE_DEBIT = ri("""\b(?:can\s+(?:now\s+)?auto-?debit|auto-?debit(?=\s+up\s?to\b)|next\s+debit|debits?\s+as\s+per\s+schedule|(?:first|next)\s+(?:instal(?:l)?ment|EMI|debit|payment)\s+(?:on|from|due)\b|no\s+further\s+payments?|payments?\s+will\b)""")
private val MONEY_NOUN = ri("""\b(?:(?<!\bregistration\s)success|recovery|deduction|collection|instal(?:l)?ments?|EMIs?|kisht|ran|gone|hit|payment(?!s?\s+will\b)(?!\s+on\b))\b""")

fun moneyMoved(text: String): Boolean = DEBIT_WORDS.test(text) || CREDIT_WORDS.test(text) || MOVED_MORE.test(text)

private val NOT_A_NOTICE = ri("""\b(?:has|have)\s+requested\b|\bcollect\s+request\b|\b(?:approve|authori[sz]e)\s+(?:the|this|your)\b|\bpending\s+(?:for\s+)?(?:approval|authori[sz]ation)\b|\b(?:failed|declined|unsuccessful|rejected|could\s+not\s+be)\b|\bpre-?debit\b""")

private const val STOP = """(?=\s(?:has|have|is|was|for|on|with|from|of|via|by|till|until|starting|from|UMN|UMRN|ID|mandate|e-mandate|AutoPay|created|registered|modified|updated|revoked|cancell?ed|paused|resumed|suspended|stopped|deactivated|successfully|setup|set|through|as\s+per|recovered|reali[sz]ed|hono(?:u)?red|under|today|signed|ended|expired|confirmed|submitted|and)\b|[.,;:(]|\z)"""
private const val PARTY = """(\S[^.;:,()]{0,58}?)"""
private val MERCHANT_PATTERNS = listOf(
    ri("""\bin\s+favou?r\s+of\s+$PARTY$STOP"""),
    ri("""\b(?:e-?mandate|mandate|auto\s?-?pay|standing\s+instruction|SI)\s+(?:on|for|to|towards|with)\s+$PARTY$STOP"""),
    ri("""\b(?:towards|for)\s+$PARTY\s+(?:e-?mandate|mandate|auto\s?-?pay|subscription)\b"""),
    ri("""\b(?:towards|for|to)\s+$PARTY$STOP"""),
)
private val NOT_A_MERCHANT = ri("""^(?:rs\.?|inr|₹|\d|a|an|the|your|you|my|this|max(?:imum)?|amount|amt|up\s?to|daily|weekly|fortnightly|monthly|quarterly|half[\s-]?yearly|yearly|annual(?:ly)?|every|as\s+and\s+when|as\s+presented|one[\s-]?time|a/c|acct|account|card|upi|nach|e-?mandate|mandate|auto\s?-?pay|details|more|any|queries|help|support|cancellation|modification|registration)\b""")

private val MAX_AMOUNT = ri("""\b(?:max(?:imum)?\.?(?:\s+(?:amount|amt|limit|debit))?(?:\s+of)?|up\s?to|upto|limit(?:\s+of)?|not\s+exceeding|ceiling(?:\s+of)?|(?:modified|changed|revised|amended|increased|reduced|updated)\s+to)(?:\s*:)?\s*(?:Rs\.?|INR|₹)\s?([\d,]{1,15}(?:\.\d{1,2})?)""")
private val FREQUENCY = ri("""\b(daily|weekly|fortnightly|monthly|quarterly|half[\s-]?yearly|yearly|annually|as\s+and\s+when\s+presented|as\s+presented|one[\s-]?time)\b""")
private val START = ri("""\b(?:starting|start\s+date|commencing|effective|first\s+debit)\s*(?:from|on|date)?\s*:?\s*""")
private val UNTIL = ri("""\b(?:valid\s+(?:till|until|upto|up\s+to)|end\s+date|ending\s+on|expir(?:es|y)\s+(?:on|date)?|till|until)\s*:?\s*""")
private val DATE_START = rx("""^\d{1,2}[\s/.-]|^\d{4}-""")
private val WHITESPACE = rx("""\s+""")
private val TRAILING_JUNK = rx("""[ .*-]{1,5}\z""")
private val TRAILING_VERB = ri("""\s(?:processed|done|executed|successful(?:ly)?|completed|suspended|stopped|revoked|cancell?ed|paused|resumed|modified|updated|created|registered|recovered|reali[sz]ed|hono(?:u)?red)(?:\stoday)?\z""")
private val TRAILING_VIA = ri("""\s(?:through|via|using)\s(?:UPI|NACH|AutoPay|e-?mandate)\z""")
private val TWO_LETTERS = rx("""[A-Za-z]{2}""")
private val MASKED_OR_AMOUNT = ri("""[x*]{2,}\d|\b(?:rs|inr)\.?\s?\d|\d{6,}""")
private val PAN_LIKE = ri("""[A-Z]{5}\d{4}[A-Z]""")
private val VPA_LIKE = ri("""(?:^|\s)[a-z0-9]{8,}@""")
private val VPA_TAIL = ri("""^\.[\w.-]{0,40}@[a-z][\w-]{1,20}""")

private fun minorOf(text: String): Long? {
    val minor = toMinorUnits(text)
    return if (minor > 0 && minor < 10_000_000_000_000L) minor else null
}

/** A date printed right after a keyword ("starting from 05-12-2026"), at noon IST. */
private fun dateAfter(text: String, keyword: Rx): Long? {
    val m = keyword.find(text) ?: return null
    val from = m.index + m.whole.length
    val after = text.slice(from, from + 24)
    if (!DATE_START.test(after)) return null
    return parseMessageDate(after, 0L)?.date
}

private fun cleanMerchant(raw: String?): String? {
    if (raw == null) return null
    var v = WHITESPACE.replace(raw, " ").trim()
    v = TRAILING_JUNK.replaceFirst(v, "")
    v = TRAILING_VERB.replaceFirst(v, "")
    v = TRAILING_VIA.replaceFirst(v, "")
    if (v.isEmpty() || v.length < 2 || !TWO_LETTERS.test(v) || NOT_A_MERCHANT.test(v)) return null
    if (MASKED_OR_AMOUNT.test(v) || PAN_LIKE.test(v)) return null
    if (VPA_LIKE.test(v) && v.split("@")[0].any { it in '0'..'9' }) return null
    return v.slice(0, 60)
}

/** A mandate set up, changed, paused, resumed or revoked, when no money moved in the message. */
fun parseMandateNotice(raw: String): MandateParse? {
    val text = WHITESPACE.replace(raw, " ").trim()
    val plain = FUTURE_DEBIT.replace(text, " ")
    if (!MANDATE_WORD.test(text) || NOT_A_NOTICE.test(text)) return null
    if (moneyMoved(plain) || MONEY_NOUN.test(plain) || unknownPast(plain) || !(onlyLimitAmounts(plain) || plainSetup(plain))) return null
    val event = EVENTS.firstOrNull { (_, after, before) -> after.test(text) || before.test(text) }?.first ?: return null

    var merchant: String? = null
    search@ for (re in MERCHANT_PATTERNS) {
        for (m in re.findAll(text)) {
            val tail = text.slice(m.index + m.whole.length)
            val vpaTail = VPA_TAIL.find(tail)?.whole ?: ""
            merchant = cleanMerchant(m.g(1) + vpaTail)
            if (merchant != null) break@search
        }
    }
    val max = MAX_AMOUNT.find(text)
    val anyAmount = if (max != null) null else findAmount(text)
    val maxAmountMinor = if (max != null) minorOf(max.g(1)!!) else if (anyAmount?.currency == "INR") anyAmount.minor else null
    val account = findLast4(text)

    return MandateParse(
        confidence = 0.9,
        event = event,
        merchant = merchant,
        maxAmountMinor = maxAmountMinor,
        frequency = FREQUENCY.find(text)?.g(1)?.lowercase()?.let { WHITESPACE.replace(it, " ") },
        bankName = findBankName(text),
        last4 = account?.last4,
        startDate = dateAfter(text, START),
        validUntil = dateAfter(text, UNTIL),
    )
}

private val FUND_SIGNAL = ri("""\b(?:folio|NAV|mutual\s+funds?|AMC|units?\s+(?:allott?ed|redeemed|switched|purchased)|(?:allott?ed|redeemed)\s+[\d,.]{1,14}\s*units)\b""")
private val FUND_FIGURES = ri("""\b(?:folio|NAV)\b|\bunits?\s+(?:allott?ed|redeemed|switched|purchased)\b|\b[\d,]{1,12}\.\d{1,4}\s*units\b""")
private val FUND_EVENT = ri("""\b(?:SIP|purchases?|purchased|allot(?:ted|ment)?|alloted|redeem(?:ed)?|redemption|switch(?:ed)?|lump\s?sum)\b""")
private val FUND_DONE = ri("""\b(?:processed|allott?ed|confirmed|registered|redeemed|switched|executed|accepted|completed|(?:has|have)\s+been)\b""")
private val NOT_FUND_EVENT = ri("""\b(?:failed|declined|unsuccessful|rejected|could\s+not\s+be|insufficient|bounced|due\s+(?:on|date|by)|upcoming|scheduled|reminder|will\s+be\s+(?:debited|deducted|presented|auto-?debited)|start\s+(?:a|your)\s+SIP|invest\s+now|click|apply|download|offer|why\s+wait|IPO|refund(?:ed)?)\b""")
private val MONEY_HERE = ri("""(?<!\b(?:will|to|shall|would)\s{1,10}be\s{1,10})\b(?:debited|credited|debit|dr|cr|spent|paid|sent|received|deposited|withdrawn|transferred|deducted|charged|used|wdl|txn|refund(?:ed)?|reversed|collected|remitted|paid\s+out|jama|credited\s+back|payment\s+(?:of|successful))\b""")
private val FOLIO_FIGURE = ri("""\bfolio(?:\s*(?:no\.?|number|#))?(?:\s*[:-])?\s*[x*]{0,12}\d{4,20}(?:/\d{1,4})?""")
private const val NAME_WORD = """(?!(?:folio|pan|rs|inr|a/c|acct|account|units?|sip|nav)\b)(?:[A-Za-z][\w&'-]{0,30}|\d{1,3})"""
private val FUND_NAME = ri("""\b(?:in|of|for|from|into|to|under)\s+((?:$NAME_WORD\s){0,8}?(?:Fund|FoF|ETF)\b(?:\s(?:-\s)?(?:Direct|Regular|Growth|IDCW|DG|RG|Dir|Gr|Plan|Option)\b){0,4})""")
private val UNSAFE_NAME = ri("""\d{5,}|[A-Z]{5}\d{4}[A-Z]|\b(?:folio|pan|rs|inr|a/c)\b|[x*]{2,}\d""")
private val UNITS = ri("""\b(?:units?(?:\s*(?:allott?ed|redeemed|purchased|switched))?(?:\s*(?:is|are|:|-|of))?\s*([\d,]{1,12}\.\d{1,4})\b|([\d,]{1,12}\.\d{1,4})\s*units\b)""")
private val NAV = ri("""\bNAV(?:\s*(?:of|:|is|@|at))?(?:\s*(?:Rs\.?|INR|₹))?\s*([\d,]{1,8}\.\d{1,4})\b""")
private val FOLIO = ri("""\bfolio(?:\s*(?:no\.?|number|#))?(?:\s*[:-])?\s*[x*]{0,12}(\d{4,20})""")
private val REDEEM = ri("""\bredeem(?:ed)?\b|\bredemption\b""")
private val SWITCH = ri("""\bswitch(?:ed)?\b""")
private val SIP = ri("""\bSIP\b""")
private val PURCHASE_WORD = ri("""\bpurchases?\b|\bpurchased\b|\blump\s?sum\b""")
private val PURCHASE_ONLY = ri("""\bpurchases?\b""")

private fun fundEvent(text: String): String = when {
    REDEEM.test(text) -> "redemption"
    SWITCH.test(text) -> "switch"
    SIP.test(text) -> "sip"
    PURCHASE_WORD.test(text) -> "purchase"
    else -> "allotment"
}

private fun fundName(text: String): String? {
    for (m in FUND_NAME.findAll(text)) {
        val name = m.g(1)!!.trim()
        if (!UNSAFE_NAME.test(name)) return name.slice(0, 80)
    }
    return null
}

/**
 * A fund house's or registrar's note about a SIP, purchase, allotment, redemption or switch. Only when it has the
 * fund's own shape and nothing says money moved on the person's account or card; otherwise it stays money.
 */
fun parseInvestment(raw: String, receivedAt: Long): InvestmentParse? {
    val text = WHITESPACE.replace(raw, " ").trim()
    if (!FUND_SIGNAL.test(text) || !FUND_EVENT.test(text) || !FUND_DONE.test(text) || NOT_FUND_EVENT.test(text)) return null
    if (MONEY_HERE.test(text) || CREDIT_WORDS.test(text)) return null
    if (DEBIT_WORDS.test(PURCHASE_ONLY.replace(text, " ")) || (PURCHASE_ONLY.test(text) && !FUND_FIGURES.test(text))) return null
    if (findLast4(FOLIO_FIGURE.replace(text, " ")) != null) return null

    val amount = findAmount(text)
    val units = UNITS.find(text)
    val folio = FOLIO.find(text)?.g(1)
    return InvestmentParse(
        confidence = 0.9,
        event = fundEvent(text),
        fundName = fundName(text),
        amountMinor = if (amount?.currency == "INR") amount.minor else null,
        units = (units?.g(1) ?: units?.g(2))?.replace(",", ""),
        nav = NAV.find(text)?.g(1)?.replace(",", ""),
        folioLast4 = folio?.takeLast(4),
        date = parseMessageDate(text, receivedAt)?.date,
    )
}
