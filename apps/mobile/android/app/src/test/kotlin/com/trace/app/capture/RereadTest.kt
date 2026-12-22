package com.trace.app.capture

import java.io.IOException
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The re-read after a parser update: which kept Review messages go up again, and what the answer does to them. */
class RereadTest {
    private val creds = SecureCreds.Creds("https://money.example.com", "better-auth.session_token=" + "c".repeat(40) + ".sig", "better-auth.session_token=" + "c".repeat(40) + ".sig" + "; better-auth.session_data=cache")
    private val hdfcUpi = "Txn Rs.40.00 On HDFC Bank Card 5150 At *9978@ybl by UPI 604455501122 On 10-12 Not You? Call 18002586161"
    private val payment = "Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678"
    private val noFormat = "Dear customer your statement for card ending 1234 is ready, total due Rs 4,200 by 05 Oct"

    private class State(
        override var rereadParserVersion: Int = 6,
        override var rereadAttempts: Int = 0,
        override var rereadNotBefore: Long = 0L,
    ) : RereadState

    /** Answers every item of a re-read request with [outcome]. */
    private fun answer(outcome: String, reason: String? = null, transactionId: String? = null) = Reply { body ->
        val items = body.getJSONArray("items")
        val results = (0 until items.length()).joinToString(",") { i ->
            val id = items.getJSONObject(i).getString("captureId")
            """{"captureId":"$id","outcome":"$outcome","reason":${reason?.let { "\"$it\"" } ?: "null"},"transactionId":${transactionId?.let { "\"$it\"" } ?: "null"}}"""
        }
        HttpResult(200, """{"results":[$results]}""", null)
    }

    /** Captures [texts] and has the server queue each one for Review, like a v6 upload did. */
    private fun queued(repo: OutboxRepository, clock: Clock, vararg texts: String): List<String> {
        val ids = texts.map { repo.captureSms("VM-HDFCBK", it, clock.now).also { clock.advance(1) } }
        val replies = Array<Any>((texts.size + UploadPayload.BATCH_MAX - 1) / UploadPayload.BATCH_MAX) { ScriptedHttp.ok("queued", "not_money", transactionId = null) }
        UploadRunner(repo, ScriptedHttp(*replies)) { clock.now }.run(creds, false)
        return ids
    }

    private fun ids(http: ScriptedHttp) = http.calls.map { c ->
        val items = JSONObject(c.third).getJSONArray("items")
        (0 until items.length()).map { items.getJSONObject(it).getString("captureId") }
    }

    @Test fun runsOnlyWhenTheParserVersionWentUp() {
        val clock = Clock()
        val (repo, _) = newRepo(clock)
        queued(repo, clock, hdfcUpi)
        val http = ScriptedHttp(answer("skipped"))
        val state = State(rereadParserVersion = 7)
        assertEquals(RereadRunner.Result.UpToDate, RereadRunner(repo, http, state, { clock.now }, parserVersion = 7).run(creds))
        assertTrue(http.calls.isEmpty())
    }

    @Test fun nothingKeptStoresTheVersionWithoutARequest() {
        val clock = Clock()
        val (repo, _) = newRepo(clock)
        val http = ScriptedHttp()
        val state = State(rereadParserVersion = 0)
        assertEquals(RereadRunner.Result.Done(0, 0), RereadRunner(repo, http, state, { clock.now }, parserVersion = 7).run(creds))
        assertTrue(http.calls.isEmpty())
        assertEquals(7, state.rereadParserVersion)
    }

    @Test fun sendsTheSameParseTheUploadWouldAndOnlyForKeptQueuedRowsWithACaptureId() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val (upi, unread) = queued(repo, clock, hdfcUpi, noFormat)
        // Wiped by resolve in Review: nothing to read.
        val (resolved) = queued(repo, clock, payment.replace("250", "251"))
        repo.forgetMessage(resolved)
        // Created by the server: not queued, so a parser update does not read it again (its text is kept for the Review check).
        val created = repo.captureSms("VM-HDFCBK", payment, clock.now)
        UploadRunner(repo, ScriptedHttp(ScriptedHttp.ok("created"))) { clock.now }.run(creds, false)
        // Queued but no capture id (cannot be named to the server).
        val (noId) = queued(repo, clock, payment.replace("250", "252"))
        store.update(store.get(noId)!!.copy(captureId = null))
        // Still unsent: the upload's job, not the re-read's.
        val pending = repo.captureSms("VM-HDFCBK", payment.replace("250", "253"), clock.now)

        val http = ScriptedHttp(answer("skipped"))
        val result = RereadRunner(repo, http, State(), { clock.now }, parserVersion = 7).run(creds)
        assertEquals(RereadRunner.Result.Done(1, 0), result)
        assertEquals(listOf(listOf(upi)), ids(http))
        assertEquals("https://money.example.com/api/captures/reread", http.calls[0].first)
        assertEquals(creds.cookie, http.cookies[0])
        assertTrue(creds.cookie.contains("session_data"))

        val item = JSONObject(http.calls[0].third).getJSONArray("items").getJSONObject(0)
        assertEquals(setOf("captureId", "parserVersion", "parse"), item.keys().asSequence().toSet())
        assertEquals(7, item.getInt("parserVersion"))
        val row = store.get(upi)!!
        val expected = UploadPayload.item(row, hdfcUpi).getJSONObject("parse")
        assertEquals(expected.toString(), item.getJSONObject("parse").toString())
        assertEquals("money", item.getJSONObject("parse").getString("kind"))
        // The parsed merchant may hold the payee UPI id, so check text that is only in the raw message.
        assertFalse("never the text", http.calls[0].third.contains("Not You"))
        listOf(unread, created, pending).forEach { assertNotNull(store.get(it)) }
    }

    @Test fun createdBooksAndKeepsTheTextQueuedUpdatesTheReasonSkippedLeavesIt() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val (a, b, c) = queued(repo, clock, hdfcUpi, payment, payment.replace("250", "260"))
        store.update(store.get(a)!!.copy(unmatched = true)) // v6 could not read it: in the unmatched log
        val http = ScriptedHttp(Reply { body ->
            val items = body.getJSONArray("items")
            assertEquals(3, items.length())
            HttpResult(
                200,
                """{"results":[{"captureId":"$a","outcome":"created","reason":null,"transactionId":"tx9"},""" +
                    """{"captureId":"$b","outcome":"queued","reason":"no_matching_account","transactionId":null},""" +
                    """{"captureId":"$c","outcome":"skipped","reason":null,"transactionId":null}]}""",
                null,
            )
        })
        val state = State()
        assertEquals(RereadRunner.Result.Done(3, 1), RereadRunner(repo, http, state, { clock.now }, parserVersion = 7).run(creds))

        val ra = store.get(a)!!
        assertEquals("created", ra.serverStatus)
        assertEquals("tx9", ra.transactionId)
        assertEquals("created waits in Review for a check: text kept", hdfcUpi, repo.messageText(a))
        assertFalse(ra.unmatched)
        assertEquals(OutboxStatus.ACKED, ra.status)

        val rb = store.get(b)!!
        assertEquals("queued", rb.serverStatus)
        assertEquals("no_matching_account", rb.serverReason)
        assertEquals("still in Review: text kept", payment, repo.messageText(b))

        val rc = store.get(c)!!
        assertEquals("not_money", rc.serverReason)
        assertNotNull(rc.encryptedText)
        assertEquals(7, state.rereadParserVersion)
    }

    @Test fun duplicateMarksTheRowLikeAnUploadDuplicateAndWipesTheText() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val (a) = queued(repo, clock, hdfcUpi)
        store.update(store.get(a)!!.copy(unmatched = true))
        val http = ScriptedHttp(answer("duplicate", transactionId = "tx5"))
        val state = State()
        assertEquals(RereadRunner.Result.Done(1, 0), RereadRunner(repo, http, state, { clock.now }, parserVersion = 7).run(creds))
        val ra = store.get(a)!!
        assertEquals("duplicate", ra.serverStatus)
        assertEquals("tx5", ra.transactionId)
        assertFalse(ra.unmatched)
        assertNull(ra.encryptedText)
        assertEquals(OutboxStatus.ACKED, ra.status)
        assertTrue(repo.keptForReview().none { it.id == a })
    }

    @Test fun batchesOfFifty() {
        val clock = Clock()
        val (repo, _) = newRepo(clock)
        queued(repo, clock, *Array(51) { payment.replace("250", "${300 + it}") })
        val http = ScriptedHttp(answer("skipped"), answer("skipped"))
        assertEquals(RereadRunner.Result.Done(51, 0), RereadRunner(repo, http, State(), { clock.now }, parserVersion = 7).run(creds))
        assertEquals(listOf(50, 1), ids(http).map { it.size })
    }

    @Test fun aFailedBatchKeepsTheVersionAndTriesAgainAfterTheWait() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val rows = queued(repo, clock, *Array(51) { payment.replace("250", "${300 + it}") })
        val state = State()
        val http = ScriptedHttp(answer("created", transactionId = "tx"), ScriptedHttp.error(429, "RATE_LIMITED", header = "120"), answer("created", transactionId = "tx"))
        val runner = RereadRunner(repo, http, state, { clock.now }, parserVersion = 7)
        assertEquals(RereadRunner.Result.RetryLater(120_000), runner.run(creds))
        assertEquals("first batch already applied", "created", store.get(rows[0])!!.serverStatus)
        assertEquals("version kept until every batch worked", 6, state.rereadParserVersion)
        assertEquals(1, state.rereadAttempts)

        clock.advance(60_000)
        assertEquals(RereadRunner.Result.RetryLater(60_000), runner.run(creds))
        assertEquals("no request while waiting", 2, http.calls.size)

        clock.advance(60_000)
        assertEquals(RereadRunner.Result.Done(1, 1), runner.run(creds))
        assertEquals("only the row still waiting goes again", listOf(rows[50]), ids(http)[2])
        assertEquals(7, state.rereadParserVersion)
        assertEquals(0, state.rereadAttempts)
        assertEquals(0L, state.rereadNotBefore)
    }

    @Test fun networkErrorsServerErrorsAndOddAnswersKeepTheVersion() {
        listOf<Any>(
            IOException("offline"),
            ScriptedHttp.error(503, "UNAVAILABLE"),
            ScriptedHttp.error(404, "NOT_FOUND"),
            HttpResult(200, "<html>portal</html>", null),
        ).forEach { reply ->
            val clock = Clock()
            val (repo, _) = newRepo(clock)
            queued(repo, clock, hdfcUpi)
            val state = State()
            val r = RereadRunner(repo, ScriptedHttp(reply), state, { clock.now }, parserVersion = 7).run(creds)
            assertEquals("$reply", RereadRunner.Result.RetryLater(UploadPolicy.backoffMs(1)), r)
            assertEquals(6, state.rereadParserVersion)
        }
    }

    @Test fun aRefusedBatchIsSplitAndOnlyTheBadItemIsDropped() {
        listOf(400, 422).forEach { code ->
            val clock = Clock()
            val (repo, store) = newRepo(clock)
            val (bad, good) = queued(repo, clock, payment, payment.replace("250", "260"))
            val state = State()
            // batch -> refused, bad alone -> refused, good alone -> created
            val http = ScriptedHttp(
                ScriptedHttp.error(code, "VALIDATION_ERROR"),
                ScriptedHttp.error(code, "VALIDATION_ERROR"),
                answer("created", transactionId = "tx"),
            )
            val r = RereadRunner(repo, http, state, { clock.now }, parserVersion = 7).run(creds)
            assertEquals("$code", RereadRunner.Result.Done(2, 1), r)
            assertEquals(listOf(listOf(bad, good), listOf(bad), listOf(good)), ids(http))
            assertEquals("bad row untouched", "queued", store.get(bad)!!.serverStatus)
            assertNotNull(store.get(bad)!!.encryptedText)
            assertEquals("created", store.get(good)!!.serverStatus)
            assertEquals("the run counts as done", 7, state.rereadParserVersion)
        }
    }

    @Test fun notFoundIsNotSplitAndKeepsTheVersion() {
        val clock = Clock()
        val (repo, _) = newRepo(clock)
        queued(repo, clock, payment, payment.replace("250", "260"))
        val state = State()
        val http = ScriptedHttp(ScriptedHttp.error(404, "NOT_FOUND"))
        val r = RereadRunner(repo, http, state, { clock.now }, parserVersion = 7).run(creds)
        assertEquals(RereadRunner.Result.RetryLater(UploadPolicy.backoffMs(1)), r)
        assertEquals("no split on 404", 1, http.calls.size)
        assertEquals(6, state.rereadParserVersion)
        assertEquals(1, state.rereadAttempts)
    }

    @Test fun unauthorizedStopsAndKeepsEverything() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val rows = queued(repo, clock, *Array(51) { payment.replace("250", "${300 + it}") })
        val state = State()
        val http = ScriptedHttp(ScriptedHttp.error(401, "UNAUTHORIZED"))
        assertEquals(RereadRunner.Result.Reconnect, RereadRunner(repo, http, state, { clock.now }, parserVersion = 7).run(creds))
        assertEquals("stopped at the 401", 1, http.calls.size)
        assertEquals(6, state.rereadParserVersion)
        assertNotNull(store.get(rows[0])!!.encryptedText)
    }

    @Test fun policyReadsOutcomesAndRejectsOtherShapes() {
        assertNull(RereadPolicy.parseResults("""{"code":"X"}"""))
        assertNull(RereadPolicy.parseResults("nope"))
        val r = RereadPolicy.parseResults(
            """{"results":[{"captureId":"a","outcome":"created","transactionId":"t"},{"captureId":"b","outcome":"queued","reason":"r"},""" +
                """{"captureId":"c","outcome":"skipped"},{"captureId":"d","outcome":"weird"},{"outcome":"created"},""" +
                """{"captureId":"e","outcome":"duplicate","transactionId":"t2"}]}""",
        )!!
        assertEquals(RereadPolicy.Outcome.Created(null, "t"), r["a"])
        assertEquals(RereadPolicy.Outcome.Queued("r"), r["b"])
        assertEquals(RereadPolicy.Outcome.Skipped, r["c"])
        assertEquals(RereadPolicy.Outcome.Skipped, r["d"])
        assertEquals(RereadPolicy.Outcome.Duplicate("t2"), r["e"])
        assertEquals(5, r.size)
    }
}
