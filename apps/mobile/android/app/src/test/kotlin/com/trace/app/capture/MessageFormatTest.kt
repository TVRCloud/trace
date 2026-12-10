package com.trace.app.capture

import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The masked `format` sent for a message the phone could not parse: words stay, numbers never leave. */
class MessageFormatTest {
    private fun row() = OutboxRow(
        id = "0195f3a0-0000-7000-8000-000000000001", channel = "sms", sender = "VM-HDFCBK", packageName = null,
        encryptedText = null, textHash = "a".repeat(64), receivedAt = 1_794_465_000_000, holdUntil = null,
        amountPaise = null, last4 = null, direction = null, alsoSeenIn = null, status = OutboxStatus.READY,
        serverStatus = null, serverReason = null, transactionId = null, captureId = null, attempts = 0,
        nextAttemptAt = null, ackedAt = null, mergedInto = null, createdAt = 0,
    )

    private fun assertNoDigits(s: String) = assertFalse("digit left in: $s", s.any { it.isDigit() && it != '9' })

    @Test fun amountsBecomeAPlaceholder() {
        assertEquals("Paid {amt} to {w}", MessageFormat.mask("Paid Rs 1,234.50 to shop"))
        assertEquals("Paid {amt} to {w}", MessageFormat.mask("Paid INR 500 to shop"))
        assertEquals("Paid {amt} to {w}", MessageFormat.mask("Paid ₹99 to shop"))
        assertEquals("Paid {amt} to {w}", MessageFormat.mask("Paid Rs.250.00 to shop"))
        assertEquals("Paid {amt} to {w}", MessageFormat.mask("Paid 500 INR to shop"))
    }

    @Test fun digitRunsBecomeOneNine() {
        assertEquals("A/c XX9 on 9-9-9", MessageFormat.mask("A/c XX1234 on 26-09-2026"))
        assertEquals("Ref 9", MessageFormat.mask("Ref 123"))
    }

    @Test fun codesEmailsUrlsAndPhonesBecomeX() {
        assertEquals("Your OTP is {x} do not share", MessageFormat.mask("Your OTP is 482913 do not share"))
        assertEquals("Mail {x} now", MessageFormat.mask("Mail john.doe1@mail.com now"))
        assertEquals("Visit {x} now", MessageFormat.mask("Visit https://bank.example.com/p?id=77 now"))
        assertEquals("Visit {x} now", MessageFormat.mask("Visit bit.ly/ab12 now"))
        assertEquals("Call {x} now", MessageFormat.mask("Call 9876543210 now"))
        assertEquals("Call {x} now", MessageFormat.mask("Call +91 9876543210 now"))
    }

    @Test fun bankWordsStayAndWhitespaceCollapses() {
        assertEquals("Dear customer your statement is {w}", MessageFormat.mask("  Dear   customer\nyour statement\tis ready "))
    }

    @Test fun namesAndNotesBecomeOneWordPlaceholder() {
        assertEquals("Dear {w} paid {amt} to {w} for {w}", MessageFormat.mask("Dear Rahul Sharma paid Rs 500 to Anita Stores for birthday cake"))
        assertEquals("sent to {x}", MessageFormat.mask("sent to ramesh.kumar@okaxis"))
        assertEquals("{w}", MessageFormat.mask("राहुल"))
        assertEquals("paid {w}", MessageFormat.mask("paid ரமேஷ் குமார்"))
        assertEquals("{w}", MessageFormat.mask("Bob"))
        assertFalse(MessageFormat.mask("Hi Priya, thanks for the dinner")!!.contains("Priya"))
    }

    @Test fun vocabularyMatchesTheServerList() {
        assertTrue(listOf("debited", "upi", "hdfc", "xxxx", "withdrawal").all { it in MessageFormat.VOCAB })
        assertEquals(false, "priya" in MessageFormat.VOCAB)
        assertEquals(false, "bob" in MessageFormat.VOCAB)
    }

    @Test fun truncatesToFourHundred() {
        val out = MessageFormat.mask("word ".repeat(300))!!
        assertTrue(out.length <= MessageFormat.MAX)
    }

    @Test fun nothingLeftIsNull() {
        assertNull(MessageFormat.mask("   "))
    }

    @Test fun neverALeftoverDigit() {
        val nasty = listOf(
            "Bal 1,23,456.78 on 12/05/26 ref #A1B2C3 card 4111 1111 1111 1111 ending 1234",
            "٣٤٥ अंक १२३ Rs 5 XX0001 x9999 +1-800-555-0199 user99@x.in",
            "OTP: 12-34-56 pin 0000 txn 000000000000000",
        )
        nasty.forEach { assertNoDigits(MessageFormat.mask(it)!!) }
    }

    @Test fun unknownItemCarriesFormatButNeverTheRawText() {
        val text = "Dear customer your statement for card ending 1234 is ready, total due Rs 4,200 by 05 Oct"
        val item = UploadPayload.item(row(), text, ZoneId.of("UTC"))
        val format = item.getString("format")
        assertEquals("unknown", item.getJSONObject("parse").getString("kind"))
        assertTrue(format.contains("{amt}"))
        assertNoDigits(format)
        assertFalse(item.toString().contains("1234"))
        assertFalse(item.toString().contains("4,200"))
    }

    @Test fun parsedItemHasNoFormat() {
        val text = "Spent Rs.93.00 On HDFC Bank Card 5150 At PINE CORNER On 2026-10-03:14:22:10. Not You? To Block+Reissue Call 18002586161"
        assertFalse(UploadPayload.item(row(), text, ZoneId.of("UTC")).has("format"))
    }
}
