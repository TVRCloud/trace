package com.trace.smsparser.banks

import com.trace.smsparser.*

// Equitas Small Finance Bank. The account is written with its plain last four digits after the bank's name
// ("debited via UPI from Equitas A/c 7302", "debited from Equitas-7302", "credited via UPI to Equitas A/c 7302"),
// which the shared reader (it needs a mask) does not see. The digits are taken only beside the verb that matches the
// money's direction, never after "by debit to". The payee is read only from "-Ref:<ref> [on <date>] to <payee>"
// (a payer: "from <payer>"), because the shared reader takes "Equitas-7302" or the help line's number. A deposit, RD
// or loan credited by a debit from the account moves money between the person's own accounts: Review.

private val PLAIN = ri("""\bEquitas(?:-|\s(?:Loan\s)?A/c\s)\d{4}(?![.,]?\d)""")
private val PLAIN_ALL = ri("""\bEquitas(?:-|\s(?:Loan\s|FD\s|RD\s)?A/c\s)(\d{4})(?![.,]?\d)""")
private val DEBITED = ri("""\bdebited\s(?:via\s(?:UPI|IMPS|NEFT|RTGS)\s)?from\sEquitas(?:-|\sA/c\s)(\d{4})(?![.,]?\d)""")
private val CREDITED = ri("""\bcredited\s(?:via\s(?:UPI|IMPS|NEFT|RTGS)\s)?to\sEquitas\sA/c\s(\d{4})(?![.,]?\d)|\bEquitas\sA/c\s(\d{4})\s(?:is\s|has\sbeen\s)?credited\b""")
private val PAYEE = ri("""-Ref:\s?\w{6,22}\s(?:on\s\S{1,12}\s)?to\s$NAME(?=\son\b|\.(?:\s|\z|[A-Z])|\z)""")
private val PAYER = ri("""-Ref:\s?\w{6,22}\s(?:on\s\S{1,12}\s)?from\s$NAME(?=\son\b|\.(?:\s|\z|[A-Z])|\z)""")
private val OWN_TRANSFER = ri("""\bby\sdebit\s(?:to|from)\b|\bcredited\sto\s(?:your\s)?(?:Equitas\s)?(?:RD|FD|recurring\sdeposit|fixed\sdeposit|deposit|loan|PPF)\b""")
private val EQ_WHITESPACE = rx("""\s+""")
private val REF_ANY = ri("""-Ref:\s?\w{6,22}\b""")
private val REVERSED_TAIL = ri("""\s(?:is|has\sbeen|has|was)\s(?:reversed|failed|declined|refunded)\b.{0,80}\z""")
private val EQ_LETTER = rx("""[A-Za-z]""")

class EquitasParser : SmallFinanceParser() {
    override val id = "equitas"
    override val bankName: String? = "Equitas Small Finance Bank"
    override val senderIds = listOf("EQUTAS", "EQUITA")

    override val shapes: List<Rx> = listOf(
        ri("""^INR\s[\d,.]{1,15}\s(?:debited\svia\sUPI\sfrom|credited\svia\sUPI\sto)\sEquitas\sA/c\s\d{4}\b"""),
        ri("""^INR\s[\d,.]{1,15}\sdebited\sfrom\sEquitas-\d{4}\svia\sUPI\b"""),
    )

    override fun parse(text: String, receivedAt: Long): MoneyParse? {
        val parse = super.parse(text, receivedAt)
        // Only in the bank's own wording: a shared-shape loan EMI ("loan a/c ... credited ... by debit to A/c XX7305") is read
        // by the shared loan rule as an expense and keeps its score.
        val flat = EQ_WHITESPACE.replace(text, " ")
        // Two different Equitas accounts in one message is a move between the person's own accounts too.
        val own = PLAIN_ALL.findAll(flat).map { it.g(1) }.toSet()
        if (parse != null && PLAIN.test(flat) && (OWN_TRANSFER.test(flat) || own.size > 1) && parse.confidence > REVIEW_CEILING) {
            return parse.copy(confidence = REVIEW_CEILING)
        }
        return parse
    }

    override fun account(text: String, type: String): FoundAccount? {
        // The bank's own way of writing the account: digits only beside the matching verb, nothing otherwise. A message
        // without it (a masked "A/c XX1234") is read by the shared rule, which already follows the direction.
        if (!PLAIN.test(text)) return super.account(text, type)
        val m = if (type == EXPENSE) DEBITED.find(text) else CREDITED.find(text)
        val digits = m?.g(1) ?: m?.g(2)
        return if (digits != null && digits.isNotEmpty()) FoundAccount(digits, "account") else null
    }

    override fun merchant(text: String, type: String): String? {
        // In the bank's own wording the payee sits only after the reference; the shared reader would take "Equitas-4419"
        // or the help line's number. Elsewhere the shared reader runs, minus masks and numbers.
        val own = PLAIN.test(text) || REF_ANY.test(text)
        val raw = if (own) (if (type == EXPENSE) PAYEE else PAYER).find(text)?.g(1) else sharedParty(super.merchant(text, type))
        val v = raw?.let { REVERSED_TAIL.replaceFirst(it, "") }?.trim()
        return if (v != null && EQ_LETTER.test(v) && !maskOrNumber(v)) v.slice(0, 60) else null
    }
}
