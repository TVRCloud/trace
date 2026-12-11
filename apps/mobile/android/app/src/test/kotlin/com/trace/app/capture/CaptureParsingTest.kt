package com.trace.app.capture

import com.trace.smsparser.PARSER_VERSION
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The full parser is wired into the upload: confident reads carry their fields, non-payments stay on the phone. */
class CaptureParsingTest {
    private fun row(channel: String = "sms", sender: String = "VM-HDFCBK", pkg: String? = null) = OutboxRow(
        id = "0195f3a0-0000-7000-8000-000000000001", channel = channel, sender = sender, packageName = pkg,
        encryptedText = null, textHash = "a".repeat(64), receivedAt = 1_794_465_000_000, holdUntil = null,
        amountPaise = null, last4 = null, direction = null, alsoSeenIn = null, status = OutboxStatus.READY,
        serverStatus = null, serverReason = null, transactionId = null, captureId = null, attempts = 0,
        nextAttemptAt = null, ackedAt = null, mergedInto = null, createdAt = 0,
    )

    @Test fun confidentDebitCarriesItsFields() {
        val text = "Spent Rs.93.00 On HDFC Bank Card 5150 At PINE CORNER On 2026-10-03:14:22:10. Not You? To Block+Reissue Call 18002586161"
        val p = UploadPayload.item(row(), text, ZoneId.of("Asia/Kolkata")).getJSONObject("parse")
        assertEquals("money", p.getString("kind"))
        assertEquals("hdfc", p.getString("parserId"))
        assertEquals(PARSER_VERSION, p.getInt("parserVersion"))
        assertEquals(9300, p.getLong("amount"))
        assertEquals("5150", p.getString("last4"))
        assertEquals("card", p.getString("instrument"))
        assertTrue(p.getDouble("confidence") >= 0.8)
    }

    @Test fun offerIsSkippedOnThePhone() {
        val parsed = CaptureParsing.parse(row(), "Pre-approved offer! Get a loan of Rs 5,00,000 now. Apply now")
        assertTrue(parsed is CaptureParsing.Parsed.Skip)
    }

    @Test fun unreadableMessageGoesUpAsUnknown() {
        val p = UploadPayload.item(row(), "hello there", ZoneId.of("UTC")).getJSONObject("parse")
        assertEquals("unknown", p.getString("kind"))
        assertEquals(0.0, p.getDouble("confidence"), 0.0)
    }
}
