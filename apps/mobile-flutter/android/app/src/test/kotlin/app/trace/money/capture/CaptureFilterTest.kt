package app.trace.money.capture

import app.trace.money.capture.CaptureFilter.Decision
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CaptureFilterTest {
    private val none = emptySet<String>()

    // Anonymised shapes of real bank SMS.
    private val bankSms = listOf(
        "VM-HDFCBK" to "Sent Rs.250.00\nFrom HDFC Bank A/C *1234\nTo SWIGGY\nOn 26/09/26\nRef 426912345678\nNot You?\nCall 18002586161/SMS BLOCK UPI to 7308080808",
        "AD-HDFCBK-S" to "Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678",
        "JM-ICICIB" to "ICICI Bank Acct XX123 debited for Rs 1,250.00 on 26-Sep-26; SWIGGY credited. UPI:426912345678. Call 18002662 for dispute.",
        "BZ-ICICIT-S" to "INR 4,999.00 spent using ICICI Bank Card XX4321 on 26-Sep-26 on AMAZON. Avl Limit: INR 1,20,000.00",
        "VK-SBIUPI" to "Dear UPI user A/C X1234 debited by 250.0 on date 26Sep26 trf to SWIGGY Refno 426912345678. If not u? call 1800111109. -SBI",
        "AX-SBIINB-T" to "Your A/C XXXXX1234 Credited INR 50,000.00 on 26/09/26 -Deposit by transfer from ACME PVT LTD. Avl Bal INR 75,000.00-SBI",
        "VM-AXISBK" to "INR 250.00 debited\nA/c no. XX1234\n26-09-26, 12:04:11\nUPI/P2M/426912345678/SWIGGY\nNot you? SMS BLOCKUPI Cust ID to 919951860002\nAxis Bank",
        "VD-KOTAKB" to "Sent Rs.250.00 from Kotak Bank a/c X1234 to swiggy@icici on 26-09-26.UPI Ref 426912345678. Not you, https://kotak.com/KBANKT/Fraud",
        "JD-IDFCFB-S" to "Your IDFC FIRST Bank Credit Card ending XX4321 has been used for INR 399.00 at NETFLIX on 26-SEP-2026 at 09:15 AM. Transaction ID 12345 - IDFC FIRST Bank",
        "AD-IDFCFB" to "Your A/C XXXXXXX1234 has been credited with INR 12,000.00 on 26/09/26. New Bal: INR 30,000.00. Received from ACME via NEFT. - IDFC FIRST Bank",
    )

    @Test fun bankSmsPass() {
        for ((sender, body) in bankSms) {
            assertEquals("$sender: $body", Decision.ACCEPT, CaptureFilter.checkSms(sender, body, none))
        }
    }

    @Test fun otpAlwaysDropped() {
        val otps = listOf(
            "VM-HDFCBK" to "OTP is 482913 for txn of Rs 250.00 at SWIGGY on HDFC Bank card ending 1234. Valid till 12:10. Do not share.",
            "AD-ICICIB" to "Dear Customer, 482913 is the One Time Password for your transaction of INR 1,250.00. Never share it.",
            "VK-SBIINB" to "Your verification code is 1234 to authorise the debit of Rs 99 from A/c X1234.",
            "JD-AXISBK" to "482913 is your one-time password to confirm payment of Rs 500 credited to wallet",
        )
        for ((sender, body) in otps) assertEquals(body, Decision.DROP_OTP, CaptureFilter.checkSms(sender, body, none))
        // Even an allow-listed sender or a bank app.
        assertEquals(Decision.DROP_OTP, CaptureFilter.checkSms("HDFCBK", otps[0].second, setOf("HDFCBK")))
        assertEquals(Decision.DROP_OTP, CaptureFilter.checkNotification("com.snapwork.hdfc", "OTP 1234 for Rs 250 paid", setOf("com.snapwork.hdfc")))
    }

    @Test fun personalSmsDropped() {
        assertEquals(Decision.DROP_SENDER, CaptureFilter.checkSms("+919876543210", "Sent you Rs 250 for dinner, paid via gpay", none))
        assertEquals(Decision.DROP_SENDER, CaptureFilter.checkSms("9876543210", "Rs 500 received, thanks!", none))
        assertEquals(Decision.DROP_SENDER, CaptureFilter.checkSms("Mom", "Paid Rs 200 to milkman", none))
    }

    @Test fun promoWithoutAmountDropped() {
        assertEquals(Decision.DROP_NO_MONEY, CaptureFilter.checkSms("VM-HDFCBK", "Get flat 20% off with HDFC Bank credit cards on Amazon this festive season. T&C apply.", none))
        assertEquals(Decision.DROP_NO_MONEY, CaptureFilter.checkSms("AD-SBICRD", "Your SBI Card statement is ready. Login to view.", none))
        assertEquals(Decision.DROP_NO_MONEY, CaptureFilter.checkSms("VM-AXISBK", "Upgrade to Axis Magnus. Apply now at axisbank.com", none))
    }

    @Test fun allowlistMatchesWholeOrHeader() {
        assertTrue(CaptureFilter.senderAllowed("HDFCBK", setOf("hdfcbk")))
        assertTrue(CaptureFilter.senderAllowed("VM-HDFCBK", emptySet()))
        assertTrue(CaptureFilter.senderAllowed("AD-HDFCBK-S", emptySet()))
        assertFalse(CaptureFilter.senderAllowed("SOMEBK", emptySet()))
        assertFalse(CaptureFilter.senderAllowed("vm-hdfcbk-extra", emptySet()))
        assertEquals(Decision.ACCEPT, CaptureFilter.checkSms("HDFCBK", bankSms[1].second, setOf("HDFCBK")))
    }

    @Test fun unknownDltHeaderNeedsTheToggle() {
        val body = "Rs 250.00 debited from A/c XX1234 on 26-09-26. UPI Ref 426912345678."
        // Spoofable: a made-up header with the DLT shape is dropped by default.
        assertFalse(CaptureFilter.senderAllowed("VM-LOANAPP", emptySet()))
        assertFalse(CaptureFilter.senderAllowed("AD-WINBIG", emptySet()))
        assertEquals(Decision.DROP_SENDER, CaptureFilter.checkSms("VM-LOANAPP", body, none))
        // On request any DLT-shaped header passes; personal numbers still never do.
        assertTrue(CaptureFilter.senderAllowed("VM-LOANAPP", emptySet(), allowGenericDlt = true))
        assertEquals(Decision.ACCEPT, CaptureFilter.checkSms("VM-LOANAPP", body, none, allowGenericDlt = true))
        assertFalse(CaptureFilter.senderAllowed("+919876543210", emptySet(), allowGenericDlt = true))
        assertFalse(CaptureFilter.senderAllowed("Mom", emptySet(), allowGenericDlt = true))
        // The allowlist is the stricter way in.
        assertTrue(CaptureFilter.senderAllowed("VM-LOANAPP", setOf("LOANAPP")))
    }

    @Test fun dltPatternExact() {
        val r = CaptureFilter.DLT_SENDER
        assertTrue(r.matches("VM-HDFCBK"))
        assertTrue(r.matches("JD-IDFCFB-S"))
        assertFalse(r.matches("V-HDFCBK"))
        assertFalse(r.matches("VM-HD"))
        assertFalse(r.matches("VM-HDFCBANKLTD"))
        assertFalse(r.matches("VM-HDFCBK-ST"))
    }

    @Test fun notificationNeedsPickedApp() {
        val text = "Paid ₹250 to Swiggy - UPI Ref 426912345678"
        assertEquals(Decision.DROP_PACKAGE, CaptureFilter.checkNotification("com.whatsapp", text, setOf("com.phonepe.app")))
        assertEquals(Decision.ACCEPT, CaptureFilter.checkNotification("com.phonepe.app", text, setOf("com.phonepe.app")))
        assertEquals(Decision.DROP_NO_MONEY, CaptureFilter.checkNotification("com.phonepe.app", "Win cashback on your next recharge!", setOf("com.phonepe.app")))
        assertEquals(Decision.DROP_EMPTY, CaptureFilter.checkNotification("com.phonepe.app", " ", setOf("com.phonepe.app")))
    }

    @Test fun paymentAlertWithFraudWarningIsNotAnOtp() {
        val alerts = listOf(
            "VM-HDFCBK" to "Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678. Never share OTP, PIN or CVV with anyone.",
            "AD-ICICIB" to "ICICI Bank Acct XX123 debited for Rs 1,250.00 on 26-Sep-26. DO NOT SHARE YOUR OTP WITH ANYONE. Call 18002662 if not you.",
            "JD-AXISBK" to "INR 250.00 debited A/c no. XX1234 26-09-26. Banks never ask for your OTP. Don\u2019t share it.",
        )
        for ((sender, body) in alerts) assertEquals(body, Decision.ACCEPT, CaptureFilter.checkSms(sender, body, none))
        // The OTP itself is still dropped.
        assertEquals(Decision.DROP_OTP, CaptureFilter.checkSms("VM-HDFCBK", "Your OTP is 482913 to pay Rs 250. Never share OTP.", none))
    }

    @Test fun broaderMoneyPhrasingPasses() {
        val msgs = listOf(
            "VM-HDFCBK" to "Debit Alert: A/c XX1234 debited 250.00 on 26-09-26 at SWIGGY",
            "AX-AXISBK" to "Txn of USD 12.99 done on Axis Bank Card XX4321 at NETFLIX on 26-09-26",
            "BZ-ICICIT" to "Amt Rs 499 charged to ICICI Bank Card XX4321 for autopay mandate SPOTIFY",
            "VM-SBIUPI" to "A/c X1234 credit alert: Rupees 5000 received via NEFT from ACME. Cashback Rs 10 added.",
            "AD-KOTAKB" to "EMI of Rs 3,980 deducted from Kotak a/c X1234 on 26-09-26",
            "VK-SBIINB" to "Dear Customer, Dr. Rs.250.00 from A/c XXXX1234 on 26-09-26 via IMPS",
        )
        for ((sender, body) in msgs) assertEquals("$sender: $body", Decision.ACCEPT, CaptureFilter.checkSms(sender, body, none))
    }

    @Test fun nonPaymentsStillDropped() {
        assertEquals(Decision.DROP_NO_MONEY, CaptureFilter.checkSms("VM-HDFCBK", "Paid 5 days ago? Your statement is ready.", none))
        assertEquals(Decision.DROP_NO_MONEY, CaptureFilter.checkSms("AD-ICICIB", "Your card ending 1234 is now active. Use it for contactless payment.", none))
        assertEquals(Decision.DROP_NO_MONEY, CaptureFilter.checkSms("VM-HDFCBK", "Win cashback on your next recharge. T&C apply.", none))
    }

    @Test fun bareBankHeadersPassPersonalNumbersDont() {
        assertTrue(CaptureFilter.senderAllowed("HDFCBK", emptySet()))
        assertTrue(CaptureFilter.senderAllowed("ICICIT", emptySet()))
        assertTrue(CaptureFilter.senderAllowed("AX-AXISBANK-S", emptySet()))
        assertFalse(CaptureFilter.senderAllowed("+919876543210", emptySet()))
        assertFalse(CaptureFilter.senderAllowed("Mom", emptySet()))
        assertFalse(CaptureFilter.senderAllowed("AMAZONSHOP", emptySet()))
    }

    @Test fun notificationTextUsesEveryField() {
        val text = NotificationText.join(listOf("HDFC Bank", "Paid", "Paid ₹250 to Swiggy", null, " ", "UPI Ref 426912345678", "paid ₹250 to swiggy"))
        assertEquals("HDFC Bank - Paid ₹250 to Swiggy - UPI Ref 426912345678", text)
        assertEquals(Decision.ACCEPT, CaptureFilter.checkNotification("com.phonepe.app", text, setOf("com.phonepe.app")))
    }
}
