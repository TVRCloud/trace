package com.trace.smsparser.banks

import com.trace.smsparser.*

// IDBI Bank. A UPI debit names the payee after the balance and before "credited" ("Acct XX1234 debited for Rs X on
// <date>; Bal Rs Y NAME credited. UPI:<ref>"); the reference is written "UPI:<12 digits>". An AutoPay debit names the
// payee after "towards" and before "for AutoPay".

private val AFTER_BALANCE = ri(""";\s?Bal\sRs\.?\s?[\d,]{1,15}(?:\.\d{1,2})?\s${NAME}\scredited\b""")
private val AUTO_PAY = ri("""\btowards\s${NAME}\sfor\sAuto\s?Pay\b""")
private val BAL_MARK = ri(""";\s?Bal\b""")
private val UPI_REF = rx("""\bUPI:(\d{12})\b""")

class IdbiParser : PrivateBankParser() {
    override val id = "idbi"
    override val bankName: String? = "IDBI Bank"
    override val senderIds = listOf("IDBIBK")

    override val shapes: List<Rx> = listOf(
        ri("""^IDBI\sBank\sAcct\sXX\d{4}\sdebited\sfor\sRs\.?\s?[\d,.]{1,15}\son\s\S{1,12};"""),
        ri("""\bAcct\sXX\d{4}\sis\scredited\swith\sRs\.?\s?[\d,.]{1,15}\son\s\S{1,12}\sfrom\s"""),
    )

    override fun merchant(text: String, type: String): String? {
        // "; Bal Rs 6,180.55 SHOP NAME credited." : the name sits between the balance figure and "credited".
        val afterBalance = AFTER_BALANCE.find(text)
        val autoPay = AUTO_PAY.find(text)
        return cleanParty(afterBalance?.g(1))
            ?: cleanParty(autoPay?.g(1))
            ?: (if (BAL_MARK.test(text)) null else creditedParty(text))
            ?: sharedParty(super.merchant(text, type))
    }

    override fun ref(text: String): String? = UPI_REF.find(text)?.g(1) ?: super.ref(text)
}
