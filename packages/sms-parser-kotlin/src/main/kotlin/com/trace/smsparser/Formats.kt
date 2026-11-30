package com.trace.smsparser

// Exact message shapes recognised by their wording, whatever the sender (mirrors formats.ts). They run before the
// sender's bank parser, so a bank parser never reads a loan EMI as plain income.

private val LOAN_EMI = ri("""Rs\.?\s*([\d,]+(?:\.\d+)?)(?:\s*(?:/-?|-)\s+|\s+)received towards\s(.{1,80}?)\sloan account\s+(\w+)(?:\s+for\s+([A-Za-z]+ \d{4}))?""")

/** "Payment Successful: Advance EMI of Rs.3,980/- received towards Navi Finserv loan account 010021753351 for October 2026." */
fun parseLoanEmi(text: String): LoanEmiParse? {
    val m = LOAN_EMI.find(text) ?: return null
    val amountText = m.g(1)
    val lender = m.g(2)?.trim()
    val loanId = m.g(3)
    if (amountText.isNullOrEmpty() || lender.isNullOrEmpty() || loanId.isNullOrEmpty()) return null
    return LoanEmiParse(
        parserId = "navi_emi",
        confidence = 0.95,
        amountMinor = toMinorUnits(amountText),
        currency = "INR",
        lenderName = lender,
        externalLoanId = loanId,
        period = m.g(4)?.trim(),
    )
}

private val IDFC_CARD = ri("""INR\s*([\d,]+(?:\.\d+)?)\s*spent on your\s+(.+?)\s+Credit Card ending\s*(?:XX)?(\d{4})\s+at\s+(.+?)\s+on\s+(\d{1,2}\s+(?:$MONTH_PATTERN)\s+\d{4})""")

/** "Happy Shopping! INR 896.15 spent on your IDFC FIRST Bank Credit Card ending XX1832 at PAYPAL *XINDAWNCOMP on 24 JUN 2026 ..." */
fun parseIdfcCardSpend(text: String, receivedAt: Long): MoneyParse? {
    val m = IDFC_CARD.find(text) ?: return null
    val amountText = m.g(1)
    val bankName = m.g(2)
    val last4 = m.g(3)
    val merchant = m.g(4)
    if (amountText.isNullOrEmpty() || bankName.isNullOrEmpty() || last4.isNullOrEmpty() || merchant.isNullOrEmpty()) return null
    val parsedDate = parseMessageDate(text, receivedAt)
    return MoneyParse(
        parserId = "idfc_card_spend",
        confidence = if (parsedDate != null) 0.97 else 0.85,
        type = EXPENSE,
        amountMinor = toMinorUnits(amountText),
        currency = "INR",
        last4 = last4,
        instrument = "card",
        merchant = merchant.trim(),
        bankName = bankName.trim(),
        date = parsedDate?.date,
        hasTime = parsedDate?.hasTime ?: false,
        availableLimitMinor = findAvailableLimit(text),
    )
}
