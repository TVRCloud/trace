package app.trace.money.capture

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class OutboxMergeTest {
    private val sms = "Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678"
    private val notif = "Paid ₹250.00 to Swiggy from A/c XX1234"
    private val creds = SecureCreds.Creds("https://money.example.com", "etk_" + "a".repeat(64))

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
        assertEquals("sms", body.getString("channel"))
        assertEquals("notification", body.getJSONArray("alsoSeenIn").getString(0))
        assertEquals(sms, body.getString("text"))
        assertEquals("VM-HDFCBK", body.getString("sender"))
        assertTrue(body.getString("receivedAt").endsWith("Z"))
        assertEquals("Idempotency-Key is the outbox row id", sId, http.calls[0].second)
        assertEquals("https://money.example.com/api/integrations/captures", http.calls[0].first)

        val s = store.get(sId)!!
        assertEquals(OutboxStatus.ACKED, s.status)
        assertNull("acked text wiped", s.encryptedText)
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
        val http = ScriptedHttp(ScriptedHttp.ok("pending", 202, "waiting_for_sms"), ScriptedHttp.ok("updated", 200))
        UploadRunner(repo, http) { clock.now }.run(creds, false)
        assertEquals("pending", store.get(nId)!!.serverStatus)

        val sId = repo.captureSms("VM-HDFCBK", sms, clock.now)
        assertNull(store.get(sId)!!.alsoSeenIn)
        UploadRunner(repo, http) { clock.now }.run(creds, false)
        assertEquals(2, http.calls.size)
        assertEquals("updated", store.get(sId)!!.serverStatus)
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
        val http = ScriptedHttp(ScriptedHttp.ok("created"), ScriptedHttp.ok("created"))
        assertEquals(UploadRunner.Result.Done(2), UploadRunner(repo, http) { clock.now }.run(creds, false))
        assertEquals(listOf(first, second), http.calls.map { it.second })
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
