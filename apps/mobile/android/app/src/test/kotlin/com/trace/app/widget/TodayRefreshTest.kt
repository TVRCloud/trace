package com.trace.app.widget

import com.trace.app.capture.FakeCipher
import com.trace.app.pending.PendingHttp
import com.trace.app.pending.PendingHttpResult
import java.io.File
import java.io.IOException
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TodayRefreshTest {
    // android/app is the working directory of the unit tests.
    private fun fixture(name: String) = File("../../test/fixtures/$name").readText()

    private class Blob : BlobStore {
        var value: String? = null
        override fun get() = value
        override fun put(value: String) { this.value = value }
        override fun remove() { value = null }
    }

    private class Flags : TodayFlags {
        override var signedOut = false
        override var updating = false
        override var loading = true
        override var lastTapAt = 0L
    }

    private class Meta(override var hidden: Boolean? = false, override var currency: String? = "INR") : WidgetMeta {
        override var keyFingerprint: String? = null
        override var generation = 0
        override fun bump() { generation++ }
        override fun wipe() { generation++ }
    }

    private class Http(val code: Int = 200, val body: String? = null, val fail: Boolean = false, val during: () -> Unit = {}) : PendingHttp {
        var url: String? = null
        var cookie: String? = null
        var method: String? = null
        override fun send(method: String, url: String, cookie: String, body: String?, headers: Map<String, String>): PendingHttpResult {
            during()
            if (fail) throw IOException("offline")
            this.url = url
            this.cookie = cookie
            this.method = method
            return PendingHttpResult(code, this.body)
        }
    }

    private val store = SectionStore(Blob(), FakeCipher(), TodaySnapshot::encode, TodaySnapshot::decode, TodaySnapshot::withFlags)

    private fun refresh(http: Http, meta: Meta = Meta(), flags: Flags = Flags(), now: Long = 1_800_000_000_000L) =
        TodayRefresh(http, store, meta, flags) { now } to flags

    private fun stored() = (store.state() as? SectionState.Data)?.value

    // ---- the shared fixture: Dart extracts the same figures from the same JSON

    @Test fun parsesTheSharedFixtureToTheExpectedFigures() {
        val got = TodayOverview.parse(fixture("widget_today_overview.json"), 5L, false)!!
        val want = JSONObject(fixture("widget_today_expected.json"))
        assertEquals(want.getLong("leftTodayMinor"), got.leftTodayMinor)
        assertEquals(want.getLong("perDayMinor"), got.perDayMinor)
        assertEquals(want.getLong("spentTodayMinor"), got.spentTodayMinor)
        assertEquals(want.getLong("spentMonthMinor"), got.spentMonthMinor)
        assertEquals(want.getString("todayKey"), got.todayKey)
        assertEquals(strings(want.getJSONArray("weekDates")), got.week.map { it.date })
        assertEquals(longs(want.getJSONArray("weekSpentMinor")), got.week.map { it.spentMinor })
        assertEquals(bools(want.getJSONArray("weekFuture")), got.week.map { it.future })
        assertEquals(5L, got.updatedAtMillis)
    }

    private fun strings(a: JSONArray) = (0 until a.length()).map { a.getString(it) }
    private fun longs(a: JSONArray) = (0 until a.length()).map { a.getLong(it) }
    private fun bools(a: JSONArray) = (0 until a.length()).map { a.getBoolean(it) }

    private fun overview(edit: JSONObject.() -> Unit): String = JSONObject(fixture("widget_today_overview.json")).apply(edit).toString()

    @Test fun aPlanThatUsesTheDailyLimitTakesTheLimitsFigures() {
        val got = TodayOverview.parse(overview { getJSONObject("plan").put("usesDailyLimit", true) }, 1L, false)!!
        assertEquals(26_000L, got.leftTodayMinor)
        assertEquals(150_000L, got.perDayMinor)
        assertEquals(124_000L, got.spentTodayMinor)
    }

    @Test fun noPlanUsesTheDailyLimitElseNothing() {
        val limit = TodayOverview.parse(overview { put("plan", JSONObject.NULL) }, 1L, false)!!
        assertEquals(26_000L, limit.leftTodayMinor)
        assertEquals(150_000L, limit.perDayMinor)
        val none = TodayOverview.parse(overview { put("plan", JSONObject.NULL); getJSONObject("limits").put("daily", JSONObject.NULL) }, 1L, false)!!
        assertNull(none.leftTodayMinor)
        assertNull(none.perDayMinor)
        assertEquals(124_000L, none.spentTodayMinor) // from the week's entry for today
    }

    @Test fun aPlanWithNoFigureFallsBackToTheWeekAndMissingTodayIsZero() {
        val noFigure = overview {
            put("plan", JSONObject().put("perDay", JSONObject.NULL).put("leftToday", JSONObject.NULL).put("usesDailyLimit", false))
            put("today", "2026-12-21")
        }
        val got = TodayOverview.parse(noFigure, 1L, false)!!
        assertNull(got.leftTodayMinor)
        assertEquals(0L, got.spentTodayMinor)
    }

    @Test fun notAnOverviewIsNull() {
        assertNull(TodayOverview.parse("not json", 1L, false))
        assertNull(TodayOverview.parse("{}", 1L, false))
        assertNull(TodayOverview.parse(overview { getJSONObject("week").put("days", JSONArray()) }, 1L, false))
    }

    // ---- the snapshot codec

    @Test fun codecRoundTripsAndRejectsOtherVersions() {
        val s = TodayOverview.parse(fixture("widget_today_overview.json"), 7L, true)!!.copy(flagsUnknown = true)
        assertEquals(s, TodaySnapshot.decode(s.encode()))
        val noPlan = s.copy(leftTodayMinor = null, perDayMinor = null)
        assertEquals(noPlan, TodaySnapshot.decode(noPlan.encode()))
        assertNull(TodaySnapshot.decode(s.encode().replaceFirst("t1", "t0")))
        assertNull(TodaySnapshot.decode(null))
        assertNull(TodaySnapshot.decode("t1|garbage"))
        assertFalse(s.withFlags(false).flagsUnknown)
    }

    // ---- the refresh

    @Test fun savesWhatTheServerSaidWithTheRememberedCurrency() {
        val http = Http(body = fixture("widget_today_overview.json"))
        val (r, flags) = refresh(http, Meta(currency = "jpy"))
        assertEquals(TodayRefresh.Outcome.DONE, r.run("https://api.example.com/", "cookie=1"))
        assertEquals("GET", http.method)
        assertEquals("https://api.example.com/api/overview", http.url)
        assertEquals("cookie=1", http.cookie)
        val s = stored()!!
        assertEquals("JPY", s.currency)
        assertEquals(0, s.exponent)
        assertEquals(76_000L, s.leftTodayMinor)
        assertFalse(flags.loading)
        assertFalse(flags.updating)
        assertFalse(s.flagsUnknown)
    }

    @Test fun neverToldHideBalanceFailsClosed() {
        val (r, _) = refresh(Http(body = fixture("widget_today_overview.json")), Meta(hidden = null))
        r.run("https://x", "c")
        assertTrue(stored()!!.flagsUnknown)
    }

    @Test fun anOlderResultNeverReplacesNewerFigures() {
        val newer = TodayOverview.parse(fixture("widget_today_overview.json"), 2_000L, false)!!.copy(spentMonthMinor = 1L)
        store.save(newer)
        // The request started at 1000, the app wrote at 2000 meanwhile, and the phone's clock now says 3000.
        val ticks = longArrayOf(1_000L, 3_000L).iterator()
        val late = TodayRefresh(Http(body = fixture("widget_today_overview.json")), store, Meta(), Flags()) { if (ticks.hasNext()) ticks.next() else 3_000L }
        late.run("https://x", "c")
        assertEquals(1L, stored()!!.spentMonthMinor)
        // A stored time in the future (a clock set back) never blocks.
        store.save(newer.copy(updatedAtMillis = 9_000_000L))
        refresh(Http(body = fixture("widget_today_overview.json")), now = 1_000L).first.run("https://x", "c")
        assertEquals(1_840_000L, stored()!!.spentMonthMinor)
    }

    @Test fun a401SaysSignInAgainAndStops() {
        val (r, flags) = refresh(Http(code = 401))
        assertEquals(TodayRefresh.Outcome.DONE, r.run("https://x", "c"))
        assertTrue(flags.signedOut)
        assertFalse(flags.loading)
        assertFalse(flags.updating)
        assertNull(stored())
    }

    @Test fun networkAndServerTroubleRetryAndKeepTheLastFigures() {
        for (http in listOf(Http(fail = true), Http(code = 408), Http(code = 429), Http(code = 500), Http(code = 503))) {
            val (r, flags) = refresh(http)
            assertEquals(TodayRefresh.Outcome.RETRY, r.run("https://x", "c"))
            assertFalse(flags.updating)
            assertTrue(flags.loading) // still loading: the retry is coming
            assertFalse(flags.signedOut)
        }
    }

    @Test fun otherAnswersStopQuietlyAndAGoodSignInClearsSignedOut() {
        val (r, flags) = refresh(Http(code = 404))
        assertEquals(TodayRefresh.Outcome.DONE, r.run("https://x", "c"))
        assertFalse(flags.loading)
        assertNull(stored())
        flags.signedOut = true
        refresh(Http(body = fixture("widget_today_overview.json")), flags = flags).first.run("https://x", "c")
        assertFalse(flags.signedOut)
        assertNotNull(stored())
    }

    @Test fun aBodyThatIsNotAnOverviewSavesNothing() {
        refresh(Http(body = "<html>")).first.run("https://x", "c")
        assertNull(stored())
    }

    // ---- Disconnect or another account while the request is out

    @Test fun figuresArrivingAfterDisconnectOrAnAccountChangeAreDropped() {
        val meta = Meta()
        val flags = Flags()
        val http = Http(body = fixture("widget_today_overview.json"), during = { meta.wipe() }) // Disconnect during the request
        TodayRefresh(http, store, meta, flags) { 1_000L }.run("https://x", "c")
        assertNull(stored())
        assertFalse(flags.signedOut)
    }

    @Test fun aSignedOutAnswerForAnotherAccountDoesNotSignThisOneOut() {
        val meta = Meta()
        val flags = Flags()
        TodayRefresh(Http(code = 401, during = { meta.bump() }), store, meta, flags) { 1_000L }.run("https://x", "c")
        assertFalse(flags.signedOut)
    }

    @Test fun aStoreSaidNotConnectedIsNeverOverwritten() {
        store.clear() // Disconnect with the widget placed
        refresh(Http(body = fixture("widget_today_overview.json"))).first.run("https://x", "c")
        assertEquals(SectionState.Disconnected, store.state())
    }

    @Test fun noSessionLeftDropsTheFigures() {
        TodayRefresh(Http(body = fixture("widget_today_overview.json")), store, Meta(), Flags(), signedIn = { false }) { 1_000L }.run("https://x", "c")
        assertNull(stored())
    }

    @Test fun refreshTapsCloserThan30SecondsAreIgnored() {
        val flags = Flags()
        assertTrue(flags.allowTap(100_000L))
        assertFalse(flags.allowTap(100_000L + 29_999L))
        assertTrue(flags.allowTap(100_000L + 30_000L))
    }
}
