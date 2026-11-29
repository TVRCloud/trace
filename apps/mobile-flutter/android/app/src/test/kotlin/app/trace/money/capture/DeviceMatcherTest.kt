package app.trace.money.capture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DeviceMatcherTest {
    @Test fun parsesCommonShapes() {
        assertEquals(
            DeviceMatcher.Parsed(25000, "1234", "debit"),
            DeviceMatcher.parse("Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678"),
        )
        assertEquals(
            DeviceMatcher.Parsed(125000, null, "debit"),
            DeviceMatcher.parse("ICICI Bank Acct XX123 debited for Rs 1,250.00 on 26-Sep-26; SWIGGY credited."),
        )
        assertEquals(DeviceMatcher.Parsed(25000, "1234", "debit"), DeviceMatcher.parse("Dear UPI user A/C X1234 debited by 250.0 on date 26Sep26 trf to SWIGGY"))
        assertEquals(DeviceMatcher.Parsed(5000000, "1234", "credit"), DeviceMatcher.parse("Your A/C XXXXX1234 Credited INR 50,000.00 on 26/09/26"))
        assertEquals(DeviceMatcher.Parsed(39900, "4321", "debit"), DeviceMatcher.parse("Credit Card ending XX4321 has been used for INR 399.00 at NETFLIX; purchase"))
        assertEquals(DeviceMatcher.Parsed(25000, null, "debit"), DeviceMatcher.parse("Paid ₹250 to Swiggy"))
        assertEquals(DeviceMatcher.Parsed(25050, "1234", "debit"), DeviceMatcher.parse("Sent Rs.250.50 From HDFC Bank A/C *1234 To SWIGGY"))
    }

    @Test fun paiseIsExact() {
        assertEquals(1999L, DeviceMatcher.toPaise("19.99"))
        assertEquals(10000000L, DeviceMatcher.toPaise("1,00,000"))
        assertEquals(5L, DeviceMatcher.toPaise("0.05"))
        assertNull(DeviceMatcher.toPaise("abc"))
    }

    @Test fun sameEventRules() {
        val sms = DeviceMatcher.Parsed(25000, "1234", "debit")
        assertTrue(DeviceMatcher.sameEvent(sms, DeviceMatcher.Parsed(25000, "1234", "debit")))
        assertTrue("notification without last4", DeviceMatcher.sameEvent(sms, DeviceMatcher.Parsed(25000, null, "debit")))
        assertFalse("amount differs", DeviceMatcher.sameEvent(sms, DeviceMatcher.Parsed(26000, "1234", "debit")))
        assertFalse("last4 differs", DeviceMatcher.sameEvent(sms, DeviceMatcher.Parsed(25000, "9999", "debit")))
        assertFalse("direction differs", DeviceMatcher.sameEvent(sms, DeviceMatcher.Parsed(25000, "1234", "credit")))
        assertFalse("no amount", DeviceMatcher.sameEvent(DeviceMatcher.Parsed(null, "1234", "debit"), DeviceMatcher.Parsed(null, "1234", "debit")))
        assertFalse("no direction", DeviceMatcher.sameEvent(DeviceMatcher.Parsed(25000, null, null), DeviceMatcher.Parsed(25000, null, null)))
    }
}
