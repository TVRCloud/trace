package com.trace.app.capture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MiscTest {
    @Test fun multipartSmsReassembled() {
        val parts = listOf(
            SmsReceiver.Pdu("VM-HDFCBK", "Rs 250.00 debited from A/c XX1234 on 26-09-26 ", 1000),
            SmsReceiver.Pdu("VM-HDFCBK", "to VPA swiggy@icici. UPI Ref 426912345678", 1001),
            SmsReceiver.Pdu("+919876543210", "hi", 1002),
        )
        val joined = SmsReceiver.reassemble(parts, now = 5000)
        assertEquals(2, joined.size)
        assertEquals("Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678", joined[0].body)
        assertEquals(1000L, joined[0].receivedAt)
        assertEquals("future SMSC clock clamped", 5000L, SmsReceiver.reassemble(listOf(SmsReceiver.Pdu("VM-X1234", "a", 9999)), 5000)[0].receivedAt)
    }

    @Test fun serverUrlHttpsOnly() {
        assertEquals("https://money.example.com", ServerUrl.normalize(" https://money.example.com/ ", false))
        assertEquals("http://10.0.2.2:3000", ServerUrl.normalize("http://10.0.2.2:3000", true))
        assertThrows { ServerUrl.normalize("http://10.0.2.2:3000", false) }
        assertThrows { ServerUrl.normalize("http://money.example.com", true) }
        assertThrows { ServerUrl.normalize("ftp://money.example.com", true) }
        assertThrows { ServerUrl.normalize("https://user:pw@money.example.com", false) }
        assertThrows { ServerUrl.normalize("money.example.com", false) }
    }

    @Test fun sameServerComparesSchemeHostAndPort() {
        assertTrue(ServerUrl.sameServer("https://Money.example.com/", "https://money.example.com"))
        assertFalse(ServerUrl.sameServer("https://money.example.com", "https://other.example.com"))
        assertFalse(ServerUrl.sameServer("https://money.example.com", "https://money.example.com:8443"))
        assertFalse(ServerUrl.sameServer("https://money.example.com", "not a url"))
    }

    @Test fun sessionCookieShape() {
        assertTrue(ServerUrl.isValidSession("better-auth.session_token=abc123.sig%2Bnature"))
        assertTrue(ServerUrl.isValidSession("__Secure-better-auth.session_token=abc123.sig"))
        assertFalse(ServerUrl.isValidSession(""))
        assertFalse(ServerUrl.isValidSession("   "))
        assertFalse(ServerUrl.isValidSession("a=b\r\nX-Evil: 1"))
        assertFalse(ServerUrl.isValidSession("a=" + "x".repeat(ServerUrl.MAX_SESSION_LENGTH)))
    }

    private fun assertThrows(block: () -> Unit) {
        try {
            block()
        } catch (_: IllegalArgumentException) {
            return
        }
        throw AssertionError("expected IllegalArgumentException")
    }
}
