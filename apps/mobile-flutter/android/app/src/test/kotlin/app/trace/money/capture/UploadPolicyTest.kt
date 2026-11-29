package app.trace.money.capture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException

class UploadPolicyTest {
    private val now = 1_790_000_000_000L
    private val creds = SecureCreds.Creds("https://money.example.com", "etk_" + "b".repeat(64))
    private val sms = "Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678"

    @Test fun backoffDoublesAndCaps() {
        assertEquals(30_000L, UploadPolicy.backoffMs(1))
        assertEquals(60_000L, UploadPolicy.backoffMs(2))
        assertEquals(120_000L, UploadPolicy.backoffMs(3))
        assertEquals(UploadPolicy.MAX_BACKOFF_MS, UploadPolicy.backoffMs(40))
        assertEquals(30_000L, UploadPolicy.backoffMs(0))
    }

    @Test fun retryAfterFromBodyWins() {
        val r = ScriptedHttp.error(429, "RATE_LIMITED", retryAfterSeconds = 90)
        assertEquals(UploadPolicy.Decision.Retry(90_000), UploadPolicy.decide(r.code, r.body, null, 1, now))
    }

    @Test fun retryAfterNeverShorterThanBackoff() {
        val r = ScriptedHttp.error(429, "RATE_LIMITED", retryAfterSeconds = 5)
        assertEquals(UploadPolicy.Decision.Retry(120_000), UploadPolicy.decide(r.code, r.body, null, 3, now))
    }

    @Test fun retryAfterHeaderSecondsAndDate() {
        assertEquals(120_000L, UploadPolicy.parseRetryAfterHeader("120", now))
        assertEquals(0L, UploadPolicy.parseRetryAfterHeader("Wed, 21 Oct 2015 07:28:00 GMT", now))
        assertNull(UploadPolicy.parseRetryAfterHeader("soon", now))
        val r = ScriptedHttp.error(503, "INTERNAL_ERROR", header = "300")
        assertEquals(UploadPolicy.Decision.Retry(300_000), UploadPolicy.decide(r.code, r.body, r.retryAfter, 1, now))
    }

    @Test fun statusClassification() {
        assertEquals(UploadPolicy.Decision.Reconnect, UploadPolicy.decide(401, "{}", null, 1, now))
        assertTrue(UploadPolicy.decide(400, ScriptedHttp.error(400, "VALIDATION_ERROR").body, null, 1, now) is UploadPolicy.Decision.Failed)
        assertTrue(UploadPolicy.decide(404, null, null, 1, now) is UploadPolicy.Decision.Failed)
        assertTrue(UploadPolicy.decide(409, null, null, 1, now) is UploadPolicy.Decision.Failed)
        assertTrue(UploadPolicy.decide(408, null, null, 1, now) is UploadPolicy.Decision.Retry)
        assertTrue(UploadPolicy.decide(500, "<html>", null, 1, now) is UploadPolicy.Decision.Retry)
        assertTrue("2xx without our envelope", UploadPolicy.decide(200, "<html>portal</html>", null, 1, now) is UploadPolicy.Decision.Retry)
        val ack = UploadPolicy.decide(202, ScriptedHttp.ok("queued", 202, "no_matching_account").body, null, 1, now)
        assertEquals(UploadPolicy.Decision.Ack("queued", "no_matching_account", "tx1", "cap1"), ack)
    }

    @Test fun unauthorizedStopsQueueAndKeepsRows() {
        val clock = Clock(now)
        val (repo, store) = newRepo(clock)
        val a = repo.captureSms("VM-HDFCBK", sms, clock.now)
        repo.captureSms("VM-HDFCBK", sms.replace("250", "260"), clock.now)
        val http = ScriptedHttp(ScriptedHttp.error(401, "UNAUTHORIZED"))
        assertEquals(UploadRunner.Result.Reconnect, UploadRunner(repo, http) { clock.now }.run(creds, false))
        assertEquals("stopped after the first 401", 1, http.calls.size)
        assertEquals(OutboxStatus.READY, store.get(a)!!.status)
        assertTrue("text kept for after reconnect", store.get(a)!!.encryptedText != null)
        assertEquals(2, repo.pendingCount())

        // While reconnect is flagged nothing is sent at all.
        val again = ScriptedHttp()
        assertEquals(UploadRunner.Result.Reconnect, UploadRunner(repo, again) { clock.now }.run(creds, true))
        assertTrue(again.calls.isEmpty())
    }

    @Test fun rateLimitBlocksWholeQueueUntilRetryAfter() {
        val clock = Clock(now)
        val (repo, _) = newRepo(clock)
        repo.captureSms("VM-HDFCBK", sms, clock.now)
        repo.captureSms("VM-HDFCBK", sms.replace("250", "260"), clock.now)
        val http = ScriptedHttp(ScriptedHttp.error(429, "RATE_LIMITED", retryAfterSeconds = 60), ScriptedHttp.ok("created"), ScriptedHttp.ok("created"))
        val runner = UploadRunner(repo, http) { clock.now }
        assertEquals(UploadRunner.Result.RetryLater(60_000), runner.run(creds, false))
        clock.advance(10_000)
        assertEquals(UploadRunner.Result.RetryLater(50_000), runner.run(creds, false))
        assertEquals("no request while blocked", 1, http.calls.size)
        clock.advance(50_000)
        assertEquals(UploadRunner.Result.Done(2), runner.run(creds, false))
        assertEquals("retried row keeps its idempotency key", http.calls[0].second, http.calls[1].second)
    }

    @Test fun networkErrorRetriesWithBackoff() {
        val clock = Clock(now)
        val (repo, store) = newRepo(clock)
        val id = repo.captureSms("VM-HDFCBK", sms, clock.now)
        val http = ScriptedHttp(IOException("offline"))
        assertEquals(UploadRunner.Result.RetryLater(30_000), UploadRunner(repo, http) { clock.now }.run(creds, false))
        assertEquals(1, store.get(id)!!.attempts)
        assertEquals(OutboxStatus.READY, store.get(id)!!.status)
    }

    @Test fun validationErrorFailsRowAndContinues() {
        val clock = Clock(now)
        val (repo, store) = newRepo(clock)
        val bad = repo.captureSms("VM-HDFCBK", sms, clock.now)
        val good = repo.captureSms("VM-HDFCBK", sms.replace("250", "270"), clock.now)
        val http = ScriptedHttp(ScriptedHttp.error(400, "VALIDATION_ERROR"), ScriptedHttp.ok("created"))
        assertEquals(UploadRunner.Result.Done(1), UploadRunner(repo, http) { clock.now }.run(creds, false))
        assertEquals(OutboxStatus.FAILED, store.get(bad)!!.status)
        assertEquals("VALIDATION_ERROR", store.get(bad)!!.serverReason)
        assertEquals(OutboxStatus.ACKED, store.get(good)!!.status)
        // Failed rows are never retried.
        val again = ScriptedHttp()
        UploadRunner(repo, again) { clock.now }.run(creds, false)
        assertTrue(again.calls.isEmpty())
        assertEquals("Bearer etk_" + "b".repeat(64), http.auths[0])
    }

    @Test fun noCredentialsSendsNothing() {
        val clock = Clock(now)
        val (repo, _) = newRepo(clock)
        repo.captureSms("VM-HDFCBK", sms, clock.now)
        val http = ScriptedHttp()
        assertEquals(UploadRunner.Result.NoCredentials, UploadRunner(repo, http) { clock.now }.run(null, false))
        assertTrue(http.calls.isEmpty())
    }

    @Test fun pruneRemovesOldLogAndWipesOldFailedText() {
        val clock = Clock(now)
        val (repo, store) = newRepo(clock)
        val id = repo.captureSms("VM-HDFCBK", sms, clock.now)
        UploadRunner(repo, ScriptedHttp(ScriptedHttp.error(422, "VALIDATION_ERROR"))) { clock.now }.run(creds, false)
        clock.advance(OutboxRepository.FAILED_TEXT_RETENTION_MS + 1)
        repo.prune()
        assertNull(store.get(id)!!.encryptedText)
        clock.advance(OutboxRepository.LOG_RETENTION_MS)
        repo.prune()
        assertNull(store.get(id))
    }
}
