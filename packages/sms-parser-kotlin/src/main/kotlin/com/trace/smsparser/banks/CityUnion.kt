package com.trace.smsparser.banks

import com.trace.smsparser.*

// City Union Bank. A UPI message names two accounts ("Your a/c no. XXXX1234 is debited for Rs.X on <date> and
// credited to a/c no. XXXX5678 (UPI Ref no <ref>)"): the person's account is the one next to the verb that matches the
// direction.

class CityUnionParser : PrivateBankParser() {
    override val id = "city_union"
    override val bankName: String? = "City Union Bank"
    override val senderIds = listOf("CUBANK")

    override val shapes: List<Rx> = listOf(
        ri("""^Your\sa/c\sno\.\sX{2,14}\d{4}\sis\s(?:debited|credited)\sfor\sRs\.?\s?[\d,.]{1,15}\son\s\S{1,12}\sand\s(?:credited\sto|debited\sfrom)\sa/c\sno\.\sX{2,14}\d{4}\s\(UPI\sRef\sno\s\d{6,22}\)"""),
    )

    override fun account(text: String, type: String): FoundAccount? = verbAccount(text, type) ?: super.account(text, type)
}
