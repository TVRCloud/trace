package com.trace.app.capture

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class OutboxMergeTest {
    private val sms = "Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678"
    private val notif = "Paid ₹250.00 to Swiggy from A/c XX1234"
    private val creds = SecureCreds.Creds("https://money.example.com", "better-auth.session_token=" + "a".repeat(40) + ".sig", "better-auth.session_token=" + "a".repeat(40) + ".sig" + "; better-auth.session_data=cache")

    @Test fun smsInsideHoldMergesAndUploadsOnce() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val nId = repo.captureNotification("com.snapwork.hdfc", "HDFC Bank", notif, clock.now)!!
        assertEquals(OutboxStatus.HELD, store.get(nId)!!.status)

        clock.advance(2 * 60 * 1000) // SMS 2 min later, inside the 5-min hold
        val sId = repo.captureSms("VM-HDFCBK", sms, clock.now)

        val n = store.get(nId)!!
        assertEquals(OutboxStatus.MERGED_INTO_SMS, n.status)
        assertNull("merged notification text wiped", n.encryptedText)
        assertEquals(sId, n.mergedInto)

        // Even after the hold would have expired, only the SMS goes up.
        clock.advance(10 * 60 * 1000)
        val http = ScriptedHttp(ScriptedHttp.ok("created"))
        val result = UploadRunner(repo, http) { clock.now }.run(creds, reconnectNeeded = false)
        assertEquals(UploadRunner.Result.Done(1), result)
        assertEquals(1, http.calls.size)
        val body = JSONObject(http.calls[0].third)
        val item = body.getJSONArray("items").getJSONObject(0)
        assertEquals("the outbox row id is the item id", sId, item.getString("id"))
        assertEquals("sms", item.getString("channel"))
        assertEquals("VM-HDFCBK", item.getString("sender"))
        assertEquals(OutboxRepository.textHash(sms), item.getString("contentHash"))
        assertTrue(item.getLong("receivedAt") > 0)
        assertTrue(item.getString("localDate").matches(Regex("\\d{4}-\\d{2}-\\d{2}")))
        val parse = item.getJSONObject("parse")
        assertEquals("money", parse.getString("kind"))
        assertEquals("expense", parse.getString("type"))
        assertEquals(25_000L, parse.getLong("amount"))
        assertEquals("1234", parse.getString("last4"))
        // Parsed fields go up (merchant, reference), never the message text itself.
        assertFalse("raw text never leaves the phone", body.toString().contains(sms))
        assertFalse(body.toString().contains("debited from"))
        assertEquals("https://money.example.com/api/captures/sync", http.calls[0].first)
        assertEquals("the token and the session cache cookie", creds.cookie, http.calls[0].second)
        assertTrue(creds.cookie.contains("session_data"))

        val s = store.get(sId)!!
        assertEquals(OutboxStatus.ACKED, s.status)
        assertNotNull("booked, still waits in Review: text kept", s.encryptedText)
        assertEquals("created", s.serverStatus)
    }

    @Test fun clearAllRemovesEveryRowAndItsText() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        repo.captureNotification("com.snapwork.hdfc", "HDFC Bank", notif, clock.now)
        repo.captureSms("VM-HDFCBK", sms, clock.now)
        assertEquals(2, repo.clearAll())
        assertTrue(store.rows.isEmpty())
        assertEquals(0, repo.pendingCount())
    }

    @Test fun smsAfterHoldDoesNotMerge() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val nId = repo.captureNotification("com.snapwork.hdfc", "HDFC Bank", notif, clock.now)!!
        clock.advance(6 * 60 * 1000)
        val http = ScriptedHttp(ScriptedHttp.ok("queued", "low_confidence"), ScriptedHttp.ok("created"))
        UploadRunner(repo, http) { clock.now }.run(creds, false)
        assertEquals("queued", store.get(nId)!!.serverStatus)

        val sId = repo.captureSms("VM-HDFCBK", sms, clock.now)
        assertNull(store.get(sId)!!.alsoSeenIn)
        UploadRunner(repo, http) { clock.now }.run(creds, false)
        assertEquals(2, http.calls.size)
        assertEquals("created", store.get(sId)!!.serverStatus)
    }

    @Test fun differentAmountDoesNotMerge() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val nId = repo.captureNotification("com.snapwork.hdfc", "HDFC Bank", "Paid ₹260.00 to Swiggy", clock.now)!!
        clock.advance(60_000)
        repo.captureSms("VM-HDFCBK", sms, clock.now)
        assertEquals(OutboxStatus.HELD, store.get(nId)!!.status)
    }

    @Test fun oneSmsMergesOneNotification() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val a = repo.captureNotification("com.phonepe.app", "PhonePe", "Paid ₹250 to Swiggy", clock.now)!!
        clock.advance(1000)
        val b = repo.captureNotification("com.snapwork.hdfc", "HDFC", "Rs 250 debited from A/c XX1234", clock.now)!!
        clock.advance(1000)
        repo.captureSms("VM-HDFCBK", sms, clock.now)
        assertEquals("oldest match merged", OutboxStatus.MERGED_INTO_SMS, store.get(a)!!.status)
        assertEquals(OutboxStatus.HELD, store.get(b)!!.status)
    }

    @Test fun repeatedNotificationPostIsDropped() {
        val clock = Clock()
        val (repo, _) = newRepo(clock)
        assertNotNull(repo.captureNotification("com.phonepe.app", "PhonePe", notif, clock.now))
        clock.advance(30_000)
        assertNull(repo.captureNotification("com.phonepe.app", "PhonePe", "  $notif ", clock.now))
    }

    @Test fun twoSmsSameSecondBothUploadInOrder() {
        val clock = Clock()
        val (repo, _) = newRepo(clock)
        val first = repo.captureSms("VM-HDFCBK", "Rs 200.00 debited from A/c XX1234 to VPA a@upi Ref 1", clock.now)
        val second = repo.captureSms("VM-HDFCBK", "Rs 200.00 debited from A/c XX1234 to VPA b@upi Ref 2", clock.now)
        val http = ScriptedHttp(ScriptedHttp.ok("created"))
        assertEquals(UploadRunner.Result.Done(2), UploadRunner(repo, http) { clock.now }.run(creds, false))
        assertEquals("one batch, oldest first", listOf(listOf(first, second)), http.batches)
    }

    @Test fun heldNotificationNotUploadedBeforeHoldEnds() {
        val clock = Clock()
        val (repo, _) = newRepo(clock)
        repo.captureNotification("com.phonepe.app", "PhonePe", notif, clock.now)
        clock.advance(4 * 60 * 1000)
        val http = ScriptedHttp()
        assertEquals(UploadRunner.Result.Done(0), UploadRunner(repo, http) { clock.now }.run(creds, false))
        assertTrue(http.calls.isEmpty())
        assertEquals(1, repo.pendingCount())
    }
}
