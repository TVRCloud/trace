package com.trace.app.alerts

import com.trace.app.capture.HttpResult
import com.trace.app.capture.SecureCreds
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException
import java.time.Instant

private fun iso(ms: Long) = Instant.ofEpochMilli(ms).toString()

private fun row(id: String, at: Long, title: String = "Budget", body: String = "Food is at 90%", read: Boolean = false) =
    """{"_id":"$id","type":"budget_alert","title":"$title","body":"$body","isRead":$read,"createdAt":"${iso(at)}"}"""

private fun envelope(vararg rows: String) =
    """{"success":true,"data":{"items":[${rows.joinToString(",")}],"total":${rows.size},"unreadCount":${rows.size},"skip":0,"limit":50},"requestId":"r"}"""

private fun blocked() = AlertsNotifier { false }

private class MemStore(
    override var enabled: Boolean = true,
    override var watermark: Long? = 1_000,
    override var notifiedIds: List<String> = emptyList(),
    override var keyFingerprint: String? = KeyFingerprint.of("key"),
) : AlertsStore

class AlertParserTest {
    @Test fun readsTheServerShape() {
        val a = AlertParser.parse(envelope(row("a1", 5_000, "Over budget", "Food 90%")))!!
        assertEquals(listOf(Alert("a1", "Over budget", "Food 90%", 5_000)), a)
    }

    @Test fun badJsonOrWrongShapeIsNull() {
        assertNull(AlertParser.parse("not json"))
        assertNull(AlertParser.parse(null))
        assertNull(AlertParser.parse("""{"success":true,"data":{}}"""))
        assertNull(AlertParser.parse("[]"))
    }

    @Test fun skipsRowsWithoutIdTitleOrDateAndReadOnes() {
        val body = envelope(
            row("ok", 2_000),
            """{"title":"no id","createdAt":"${iso(2_000)}"}""",
            """{"_id":"x","title":"","createdAt":"${iso(2_000)}"}""",
            """{"_id":"y","title":"t","createdAt":"yesterday"}""",
            row("read", 2_000, read = true),
        )
        assertEquals(listOf("ok"), AlertParser.parse(body)!!.map { it.id })
    }
}

class AlertPlannerTest {
    private fun alert(id: String, at: Long) = Alert(id, "t$id", "b", at)

    @Test fun onlyNewerThanTheWatermark() {
        val p = AlertPlanner.plan(listOf(alert("old", 999), alert("new", 1_001)), 1_000, emptyList())
        assertEquals(listOf("new"), p.individual.map { it.id })
        assertEquals(1_001L, p.watermark)
    }

    @Test fun alreadyNotifiedIdsAreSkippedEvenIfNewer() {
        val p = AlertPlanner.plan(listOf(alert("a", 5_000)), 1_000, listOf("a"))
        assertTrue(p.isEmpty)
        assertEquals(1_000L, p.watermark)
    }

    @Test fun capsAtFiveWithASummaryCount() {
        val all = (1..8).map { alert("a$it", 2_000L + it) }
        val p = AlertPlanner.plan(all, 1_000, emptyList())
        assertEquals(5, p.individual.size)
        assertEquals(3, p.extra)
        // The newest five, oldest of them first.
        assertEquals(listOf("a4", "a5", "a6", "a7", "a8"), p.individual.map { it.id })
        assertEquals(2_008L, p.watermark)
        assertEquals(8, p.notifiedIds.size)
    }

    @Test fun remembersAtMostAHundredIds() {
        val seen = (1..100).map { "s$it" }
        val p = AlertPlanner.plan(listOf(alert("n", 9_000)), 1_000, seen)
        assertEquals(100, p.notifiedIds.size)
        assertEquals("n", p.notifiedIds.last())
        assertFalse("s1" in p.notifiedIds)
    }
}

class AlertsRunnerTest {
    private val creds = SecureCreds.Creds("https://example.test/", "key")
    private val posted = mutableListOf<AlertPlan>()
    private val notifier = AlertsNotifier { posted += it; true }

    private fun runner(store: AlertsStore, http: AlertsHttp) = AlertsRunner(http, store, notifier, backendAvailable = true)
    private fun ok(body: String) = AlertsHttp { _, _ -> HttpResult(200, body, null) }
    private fun code(c: Int) = AlertsHttp { _, _ -> HttpResult(c, null, null) }

    @Test fun makesNoRequestWhileTraceHasNoRouteForIt() {
        var asked = false
        val off = AlertsRunner(AlertsHttp { _, _ -> asked = true; HttpResult(200, "{}", null) }, MemStore(), notifier)
        assertEquals(AlertsRunner.Outcome.STOP, off.run(creds))
        assertFalse(asked)
    }

    @Test fun postsNewAlertsThenAdvances() {
        val store = MemStore()
        val out = runner(store, ok(envelope(row("a", 2_000), row("b", 3_000)))).run(creds)
        assertEquals(AlertsRunner.Outcome.DONE, out)
        assertEquals(2, posted.single().individual.size)
        assertEquals(3_000L, store.watermark)
        assertEquals(listOf("a", "b"), store.notifiedIds)
    }

    @Test fun blockedNotificationsMarkNothingSeen() {
        val store = MemStore()
        AlertsRunner(ok(envelope(row("a", 2_000))), store, blocked(), backendAvailable = true).run(creds)
        assertEquals(1_000L, store.watermark)
        assertTrue(store.notifiedIds.isEmpty())
    }

    @Test fun anAlertAtTheWatermarkMillisecondIsStillSeenOnce() {
        val store = MemStore(watermark = 2_000)
        val http = ok(envelope(row("tie", 2_000)))
        runner(store, http).run(creds)
        runner(store, http).run(creds)
        assertEquals(1, posted.size)
    }

    @Test fun aDifferentKeyOnTheSameServerStartsOverFromNow() {
        val store = MemStore(notifiedIds = listOf("x"))
        val other = SecureCreds.Creds("https://example.test/", "other-key")
        val out = AlertsRunner(ok(envelope(row("a", 2_000))), store, notifier, clock = { 7_000 }, backendAvailable = true).run(other)
        assertEquals(AlertsRunner.Outcome.DONE, out)
        assertTrue(posted.isEmpty())
        assertEquals(7_000L, store.watermark)
        assertTrue(store.notifiedIds.isEmpty())
        assertEquals(KeyFingerprint.of("other-key"), store.keyFingerprint)
        assertTrue(store.enabled)
    }

    @Test fun fingerprintIsShortAndNotTheKey() {
        val f = KeyFingerprint.of("secret-key-123")
        assertEquals(16, f.length)
        assertFalse("secret" in f)
        assertEquals(f, KeyFingerprint.of("secret-key-123"))
    }

    @Test fun aSecondRunPostsNothingNew() {
        val store = MemStore()
        val http = ok(envelope(row("a", 2_000)))
        runner(store, http).run(creds)
        runner(store, http).run(creds)
        assertEquals(1, posted.size)
    }

    @Test fun retryAfterAFailedPostDoesNotDoubleNotifyOrLose() {
        val store = MemStore()
        val boom = AlertsRunner(ok(envelope(row("a", 2_000))), store, AlertsNotifier { throw IllegalStateException() }, backendAvailable = true)
        try { boom.run(creds) } catch (_: IllegalStateException) {}
        assertEquals(1_000L, store.watermark)
        assertEquals(AlertsRunner.Outcome.DONE, runner(store, ok(envelope(row("a", 2_000)))).run(creds))
        assertEquals(1, posted.size)
    }

    @Test fun sendsSessionCookieToTheUnreadList() {
        var url = ""
        var auth = ""
        runner(MemStore(), AlertsHttp { u, a -> url = u; auth = a; HttpResult(200, envelope(), null) }).run(creds)
        assertEquals("https://example.test/api/integrations/notifications?unread=true&skip=0&limit=50", url)
        assertEquals("key", auth)
    }

    @Test fun unauthorizedAndNotFoundStopQuietly() {
        assertEquals(AlertsRunner.Outcome.STOP, runner(MemStore(), code(401)).run(creds))
        assertEquals(AlertsRunner.Outcome.STOP, runner(MemStore(), code(404)).run(creds))
        assertTrue(posted.isEmpty())
    }

    @Test fun networkAndServerErrorsRetry() {
        assertEquals(AlertsRunner.Outcome.RETRY, runner(MemStore(), AlertsHttp { _, _ -> throw IOException() }).run(creds))
        assertEquals(AlertsRunner.Outcome.RETRY, runner(MemStore(), code(503)).run(creds))
        assertEquals(AlertsRunner.Outcome.RETRY, runner(MemStore(), code(429)).run(creds))
    }

    @Test fun otherClientErrorsAreQuietSuccess() {
        assertEquals(AlertsRunner.Outcome.DONE, runner(MemStore(), code(400)).run(creds))
        assertEquals(AlertsRunner.Outcome.DONE, runner(MemStore(), code(403)).run(creds))
    }

    @Test fun badJsonIsIgnored() {
        val store = MemStore()
        assertEquals(AlertsRunner.Outcome.DONE, runner(store, ok("<html>")).run(creds))
        assertTrue(posted.isEmpty())
        assertEquals(1_000L, store.watermark)
    }

    @Test fun neverSwitchedOnOrWipedPostsNothingAndAsksNothing() {
        var asked = false
        val http = AlertsHttp { _, _ -> asked = true; HttpResult(200, envelope(row("a", 9_000)), null) }
        assertEquals(AlertsRunner.Outcome.STOP, runner(MemStore(watermark = null), http).run(creds))
        assertEquals(AlertsRunner.Outcome.STOP, runner(MemStore(enabled = false), http).run(creds))
        assertEquals(AlertsRunner.Outcome.STOP, runner(MemStore(), http).run(null))
        assertFalse(asked)
    }

    @Test fun launchActionsAreStable() {
        assertEquals("com.trace.app.action.OPEN_ALERTS", AlertsLaunch.ACTION_OPEN_ALERTS)
        AlertsLaunch.take()
        AlertsLaunch.offer(null)
        assertNull(AlertsLaunch.take())
    }
}
