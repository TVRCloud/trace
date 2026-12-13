package com.trace.app.capture

/**
 * A masked template of a message the phone could not parse, sent so the parser can learn the wording (field `format`
 * of `POST /api/captures/sync`). Bank-message words stay, every other word becomes `{w}`, every number is hidden. The result never holds a digit other than the
 * placeholder `9`, and never the raw text. Not logged anywhere.
 */
object MessageFormat {
    const val MAX = 400

    private val email = Regex("""[\p{L}\p{N}._%+\-]+@[\p{L}\p{N}.\-]+""")
    private val url = Regex(
        """(?i)\b(?:https?://|www\.)\S+|\b[a-z0-9\-]+(?:\.[a-z0-9\-]+)*\.(?:com|in|co|io|ly|me|net|org|app|link|page|gl)\b(?:/\S*)?""",
    )
    private val amount = Regex(
        """(?i)(?:\brs\.?|\binr\b|₹)\s*-?\d[\d,]*(?:\.\d+)?|\b\d[\d,]*(?:\.\d+)?\s*(?:rs\b\.?|inr\b)""",
    )
    private val otp = Regex("""(?i)\b(otp|code|pin|cvv|password|passcode)\b([^\d\n]{0,40}?)\d{3,8}\b""")
    private val longNumber = Regex("""(?<!\d)(?:\+?\d{1,3}[\s\-]?)?\d{10,}(?!\d)|\+\d[\d\s\-]{8,}\d""")
    private val digits = Regex("""\p{Nd}+(?:[.,]\p{Nd}+)*""")
    private val anyDigit = Regex("""\p{Nd}""")
    private val space = Regex("""\s+""")
    private val upi = Regex("""[A-Za-z0-9._\-]{2,}@[A-Za-z]{2,}""")
    private val word = Regex("""\{[a-z]+\}|[\p{L}\p{M}]+""")
    private val wordRun = Regex("""\{w\}(?:[\s.'&\-]*\{w\})+""")

    /**
     * The words a bank message is built from (the same list as `VOCAB` in `apps/api/src/modules/captures/capture-format.ts`).
     * Any other word, a person's or shop's name or a typed note, becomes `{w}`, so no name leaves the phone.
     * Keep the two lists identical.
     */
    val VOCAB: Set<String> = """
        a ac acct account accounts active added again alert amount amt an and any app apply at atm auto autopay available avbl avl
        bal balance bank be been beneficiary bill blocked by call can cancel card cash cc charge charges check clear cleared closing
        collect contact cr credit credited current customer cvv date day days dear debit debited deducted deposit deposited details
        do dr due e emi end ending eur failed fee fees for fraud from fund funds gbp has have helpline hold if imps in info inr into is
        it its kindly last limit linked mandate max min minimum mmt mobile month mr mrs ms neft net new no not notice now of on online
        only or otp outstanding paid pay payee payment payments pending per please pos posted purchase purchased ref refund refunded
        reg registered remaining reply request requested reversal reversed rs rtgs salary savings sb sbi sent service share sms
        spend spent statement status successful successfully sum team thank thanks the this to total towards transaction
        transactions transfer transferred txn upi usd use used using vpa via wallet was we will with withdrawal withdrawn you your
        about c click email help mail ok visit x xx xxx xxxx
        emandate registration created modified revoked cancelled canceled paused resumed standing instruction
        si nach ecs renewal subscription scheduled executed
        hdfc icici axis kotak idfc indusind yes pnb canara union federal rbl au paytm phonepe gpay amazon payzapp citi hsbc sc
    """.trim().split(Regex("""\s+""")).toSet()

    private fun maskWords(text: String): String =
        text.replace(word) { if (it.value.startsWith("{") || it.value.lowercase() in VOCAB) it.value else "{w}" }
            .replace(wordRun, "{w}")

    /** The template, or null when nothing is left to send. */
    fun mask(text: String): String? {
        var out = text
        out = out.replace(email, "{x}")
        out = out.replace(upi, "{x}")
        out = out.replace(url, "{x}")
        out = out.replace(amount, "{amt}")
        out = out.replace(otp) { "${it.groupValues[1]}${it.groupValues[2]}{x}" }
        out = out.replace(longNumber, "{x}")
        out = out.replace(digits, "9")
        // Belt and braces: whatever a pattern missed (other scripts, odd spacing) still cannot leave a digit.
        out = out.replace(anyDigit, "9")
        out = maskWords(out)
        out = out.replace(space, " ").trim().take(MAX).trim()
        return out.ifEmpty { null }
    }
}
