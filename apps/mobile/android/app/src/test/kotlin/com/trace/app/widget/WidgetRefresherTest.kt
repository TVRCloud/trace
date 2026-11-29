package com.trace.app.widget

import com.trace.app.alerts.AlertsHttp
import com.trace.app.alerts.KeyFingerprint
import com.trace.app.capture.FakeCipher
import com.trace.app.capture.HttpResult
import com.trace.app.capture.SecureCreds
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.io.IOException
import java.time.Instant
import java.time.ZoneOffset

class WidgetRefresherTest {
    private class MemoryBlob : BlobStore {
        var value: String? = null
        override fun get() = value
        override fun put(value: String) { this.value = value }
        override fun remove() { value = null }
    }

    private class MemMeta : WidgetMeta {
        override var spentTier: Int = 0
        override var hidden: Boolean? = null
        override var currency: String? = null
        override var keyFingerprint: String? = null
        override fun wipe() { hidden = null; currency = null; keyFingerprint = null }
    }

    private class FakeHttp : AlertsHttp {
        val urls = mutableListOf<String>()
        var home = HttpResult(200, HOME, null)
        var currencies = HttpResult(200, """{"success":true,"data":{"base":"USD","currencies":[]}}""", null)
        var stats = HttpResult(200, STATS, null)
        var failWith: IOException? = null
        override fun get(url: String, authorization: String): HttpResult {
            urls += url
            failWith?.let { throw it }
            return when {
                "/home" in url -> home
                "/currencies" in url -> currencies
                "/stats" in url -> stats
                else -> HttpResult(404, null, null)
            }
        }
    }

    private val now = 1_792_929_600_000L // 2026-10-25T12:00:00Z
    private val creds = SecureCreds.Creds("https://example.test", "key-one")

    private val http = FakeHttp()
    private val left = WidgetStore(MemoryBlob(), FakeCipher())
    private val recent = SectionStore(MemoryBlob(), FakeCipher(), RecentSnapshot::encode, RecentSnapshot::decode, RecentSnapshot::withFlags)
    private val month = SectionStore(MemoryBlob(), FakeCipher(), MonthSnapshot::encode, MonthSnapshot::decode, MonthSnapshot::withFlags)
    private val marker = ConnectionMarker(MemoryBlob())
    private val meta = MemMeta().apply { hidden = false; currency = "INR" }
    private var placed = PlacedWidgets(left = true, recent = true, month = true)
    private var current: SecureCreds.Creds? = creds
    private var redraws = 0
    private var deadKeys = 0
    private var clock = { now }

    private fun refresher() = WidgetRefresher(
        http, left, recent, month, marker, meta,
        placed = { placed }, currentCreds = { current }, redraw = { redraws++ }, onDeadKey = { deadKeys++ },
        clock = { clock() }, zone = { ZoneOffset.UTC }, backendAvailable = true,
    )

    @Test fun makesNoRequestWhileTraceHasNoRouteForIt() {
        val off = WidgetRefresher(
            http, left, recent, month, marker, meta,
            placed = { placed }, currentCreds = { current }, redraw = {}, onDeadKey = {},
            clock = { clock() }, zone = { ZoneOffset.UTC },
        )
        assertEquals(WidgetRefresher.Outcome.STOP, off.run(creds))
        assertTrue(http.urls.isEmpty())
    }

    private fun leftSnap() = (left.state() as? WidgetState.Data)?.snapshot
    private fun recentSnap() = (recent.state() as? SectionState.Data)?.value
    private fun monthSnap() = (month.state() as? SectionState.Data)?.value

    @Test fun fillsEveryPlacedKindFromOneHomeRequest() {
        assertEquals(WidgetRefresher.Outcome.DONE, refresher().run(creds))
        assertEquals(
            listOf(
                "https://example.test/api/integrations/currencies",
                "https://example.test/api/integrations/home?latest=8",
            ),
            http.urls,
        )
        assertEquals(60_000L, leftSnap()!!.leftTodayMinor)
        assertEquals("Swiggy", recentSnap()!!.rows.single().title)
        assertEquals(40_000L, monthSnap()!!.spentTodayMinor)
        assertEquals(123_400L, monthSnap()!!.spentMonthMinor)
        assertEquals("2026-10-25", monthSnap()!!.dayKey)
        assertEquals(now, monthSnap()!!.updatedAtMillis)
        assertEquals("2026-10", monthSnap()!!.monthKey)
        assertEquals(1, redraws)
        assertFalse(marker.isDisconnected())
    }

    @Test fun fetchesOnlyWhatThePlacedKindsNeed() {
        placed = PlacedWidgets(left = true, recent = false, month = false)
        refresher().run(creds)
        assertEquals(listOf("/currencies", "/home?latest=1"), http.urls.map { it.removePrefix("https://example.test/api/integrations") })
        assertNull(recentSnap())
        assertNull(monthSnap())
        http.urls.clear()
        placed = PlacedWidgets(left = false, recent = true, month = false)
        refresher().run(creds)
        assertEquals(listOf("/currencies", "/home?latest=8"), http.urls.map { it.removePrefix("https://example.test/api/integrations") })
        http.urls.clear()
        placed = PlacedWidgets(left = false, recent = false, month = true)
        refresher().run(creds)
        // Spent lists today's expenses from the same Home answer: the eight newest, and no other request in the small sizes.
        assertEquals(listOf("/currencies", "/home?latest=8"), http.urls.map { it.removePrefix("https://example.test/api/integrations") })
        assertTrue(monthSnap() != null)
    }

    @Test fun theLastDaysAreFetchedOnlyForALargeSpentWidget() {
        placed = PlacedWidgets(left = false, recent = false, month = true)
        for (tier in 0..2) {
            meta.spentTier = tier
            http.urls.clear()
            refresher().run(creds)
            assertFalse("tier $tier", http.urls.any { "/stats" in it })
            assertTrue(monthSnap()!!.week.isEmpty())
        }
        meta.spentTier = 3
        http.urls.clear()
        refresher().run(creds)
        assertEquals(
            listOf("/currencies", "/home?latest=8", "/stats?month=10&year=2026"),
            http.urls.map { it.removePrefix("https://example.test/api/integrations") },
        )
        // the month so far, 25 October: the last seven days, oldest first, ending on today
        assertEquals(listOf(0L, 0L, 0L, 0L, 0L, 0L, 0L), monthSnap()!!.week.map { 0L })
        assertEquals(listOf(100L, 200L, 300L, 400L, 500L, 600L, 700L), monthSnap()!!.week)
    }

    @Test fun theLargestSpentLayoutAsksHomeForTwentyAndStillOnlyOnce() {
        placed = PlacedWidgets(left = false, recent = false, month = true)
        meta.spentTier = 4
        refresher().run(creds)
        assertEquals(1, http.urls.count { "/home" in it })
        assertTrue(http.urls.any { it.endsWith("/home?latest=20") })
    }

    @Test fun aFailedStatsRequestKeepsTheStripStoredForTheSameDay() {
        placed = PlacedWidgets(left = false, recent = false, month = true)
        meta.spentTier = 3
        refresher().run(creds)
        val good = monthSnap()!!.week
        assertEquals(7, good.size)
        http.stats = HttpResult(500, null, null)
        clock = { now + 60_000 }
        refresher().run(creds)
        assertEquals(good, monthSnap()!!.week) // the same day: not erased
        assertEquals(now + 60_000, monthSnap()!!.updatedAtMillis)
    }

    @Test fun aStatsAnswerThatFailsLeavesOutTheStripOnly() {
        placed = PlacedWidgets(left = false, recent = false, month = true)
        meta.spentTier = 3
        http.stats = HttpResult(500, null, null)
        assertEquals(WidgetRefresher.Outcome.DONE, refresher().run(creds))
        assertTrue(monthSnap()!!.week.isEmpty())
        assertEquals(40_000L, monthSnap()!!.spentTodayMinor)
    }

    @Test fun onlyQuickAddMeansNoRequestAtAll() {
        placed = PlacedWidgets(left = false, recent = false, month = false)
        assertEquals(WidgetRefresher.Outcome.DONE, refresher().run(creds))
        assertTrue(http.urls.isEmpty())
    }

    @Test fun noCredentialsMeansNothing() {
        assertEquals(WidgetRefresher.Outcome.STOP, refresher().run(null))
        assertTrue(http.urls.isEmpty())
    }

    @Test fun theBaseCurrencyIsAskedEveryRunSoAChangeIsPickedUp() {
        meta.currency = "INR"
        refresher().run(creds)
        assertEquals("USD", leftSnap()!!.currency)
        assertEquals("USD", meta.currency)
        assertEquals(1, http.urls.count { "/currencies" in it })
    }

    @Test fun whenCurrenciesCannotBeReadTheLastKnownOneIsUsedAndTheDefaultIsNeverRemembered() {
        http.currencies = HttpResult(404, null, null)
        meta.currency = "JPY"
        refresher().run(creds)
        assertEquals("JPY", leftSnap()!!.currency)
        meta.currency = null
        refresher().run(creds)
        assertEquals("INR", leftSnap()!!.currency)
        assertNull(meta.currency)
    }

    @Test fun aCurrenciesOutageWithNothingKnownRetriesInsteadOfGuessing() {
        meta.currency = null
        http.currencies = HttpResult(503, null, null)
        assertEquals(WidgetRefresher.Outcome.RETRY, refresher().run(creds))
        assertNull(leftSnap())
    }

    @Test fun aDeadKeyAnswerForAKeyThatIsNoLongerSavedDoesNotUndoTheReconnect() {
        current = SecureCreds.Creds("https://example.test", "key-two")
        http.home = HttpResult(401, null, null)
        assertEquals(WidgetRefresher.Outcome.STOP, refresher().run(creds))
        assertEquals(0, deadKeys)
    }

    @Test fun a401MarksTheKeyDeadWritesNothingAndStops() {
        http.home = HttpResult(401, null, null)
        assertEquals(WidgetRefresher.Outcome.STOP, refresher().run(creds))
        assertEquals(1, deadKeys)
        assertNull(leftSnap())
    }

    @Test fun a404IsQuiet() {
        http.home = HttpResult(404, null, null)
        assertEquals(WidgetRefresher.Outcome.STOP, refresher().run(creds))
        assertEquals(0, deadKeys)
        assertNull(leftSnap())
    }

    @Test fun serverErrorsAndTheNetworkAskForARetry() {
        for (code in listOf(500, 502, 503, 408, 429)) {
            http.home = HttpResult(code, null, null)
            assertEquals("code $code", WidgetRefresher.Outcome.RETRY, refresher().run(creds))
        }
        http.failWith = IOException("offline")
        assertEquals(WidgetRefresher.Outcome.RETRY, refresher().run(creds))
        assertEquals(0, deadKeys)
        assertNull(leftSnap())
    }

    @Test fun otherClientErrorsAndBadBodiesAreQuietSuccess() {
        http.home = HttpResult(403, null, null)
        assertEquals(WidgetRefresher.Outcome.DONE, refresher().run(creds))
        http.home = HttpResult(200, "not json", null)
        assertEquals(WidgetRefresher.Outcome.DONE, refresher().run(creds))
        assertNull(leftSnap())
    }

    @Test fun anOlderResultNeverReplacesANewerAppWrite() {
        // The app wrote at now + 500; this run's result is stamped now (the clock steps on after the stamp).
        var calls = 0
        clock = { now + 1000L * calls++ }
        left.save(WidgetSnapshot(1, 2, 3, "INR", 2, 80, now + 500, "2026-10-25", false, false))
        placed = PlacedWidgets(left = true, recent = false, month = false)
        refresher().run(creds)
        assertEquals(now + 500, leftSnap()!!.updatedAtMillis)
        assertEquals(1L, leftSnap()!!.leftTodayMinor)
    }

    @Test fun aStoredTimeInTheFutureIsAWrongClockAndNeverBlocks() {
        left.save(WidgetSnapshot(1, 2, 3, "INR", 2, 80, now + 10 * 24 * 3_600_000L, "2026-10-25", false, false))
        refresher().run(creds)
        assertEquals(now, leftSnap()!!.updatedAtMillis)
        assertEquals(60_000L, leftSnap()!!.leftTodayMinor)
    }

    @Test fun aDifferentKeyWipesTheOldAccountBeforeFilling() {
        meta.keyFingerprint = KeyFingerprint.of("another-key")
        left.save(WidgetSnapshot(7, 8, 9, "INR", 2, 80, now - 1000, "2026-10-25", false, false))
        recent.save(RecentSnapshot(listOf(RecentRow("Old", "Food", "2026-10-25", 1, "expense")), "INR", 2, now - 1000, false, false))
        http.home = HttpResult(503, null, null) // the refill fails: the old account's numbers must be gone anyway
        refresher().run(creds)
        assertNull(leftSnap())
        assertNull(recentSnap())
        assertNull(meta.hidden) // flags start unknown for the new account
        assertEquals(KeyFingerprint.of("key-one"), meta.keyFingerprint)
        assertTrue(redraws >= 1)
    }

    @Test fun theFirstRunAdoptsTheKeyWithoutWipingWhatThereIs() {
        meta.keyFingerprint = null
        val old = WidgetSnapshot(7, 8, 9, "INR", 2, 80, now - 1000, "2026-10-25", false, false)
        left.save(old)
        http.home = HttpResult(503, null, null)
        refresher().run(creds)
        assertEquals(old, leftSnap())
        assertEquals(KeyFingerprint.of("key-one"), meta.keyFingerprint)
    }

    @Test fun nothingIsWrittenIfTheAccountChangedWhileTheRequestsRan() {
        current = SecureCreds.Creds("https://example.test", "key-two")
        assertEquals(WidgetRefresher.Outcome.STOP, refresher().run(creds))
        assertNull(leftSnap())
        current = null // Disconnect
        assertEquals(WidgetRefresher.Outcome.STOP, refresher().run(creds))
        assertNull(leftSnap())
    }

    @Test fun nothingAtAllIsPersistedIfTheKeyChangedMidRun() {
        // The old key's run fetches a currency and numbers, then the account switches before it writes.
        meta.currency = null
        meta.hidden = null
        meta.keyFingerprint = KeyFingerprint.of("key-one")
        var calls = 0
        val switching = AlertsHttp { url, auth ->
            if (calls++ == 1) current = SecureCreds.Creds("https://example.test", "key-two") // while Home is being asked
            http.get(url, auth)
        }
        val r = WidgetRefresher(
            switching, left, recent, month, marker, meta,
            placed = { placed }, currentCreds = { current }, redraw = {}, onDeadKey = {},
            clock = { now }, zone = { ZoneOffset.UTC }, backendAvailable = true,
        )
        assertEquals(WidgetRefresher.Outcome.STOP, r.run(creds))
        assertNull(leftSnap())
        assertNull(recentSnap())
        assertNull(monthSnap())
        assertNull(meta.currency)
        assertEquals(KeyFingerprint.of("key-one"), meta.keyFingerprint)
    }

    @Test fun aRunStartedWithAnOldKeyNeverWipesTheNewAccount() {
        current = SecureCreds.Creds("https://example.test", "key-two")
        meta.keyFingerprint = KeyFingerprint.of("key-two")
        val mine = WidgetSnapshot(7, 8, 9, "INR", 2, 80, now - 1000, "2026-10-25", false, false)
        left.save(mine)
        assertEquals(WidgetRefresher.Outcome.STOP, refresher().run(creds)) // creds is key-one
        assertEquals(mine, leftSnap())
        assertEquals(KeyFingerprint.of("key-two"), meta.keyFingerprint)
        assertTrue(http.urls.isEmpty())
    }

    @Test fun aWidgetRemovedWhileTheRequestsRanLeavesNothingBehind() {
        val ids = listOf(PlacedWidgets(true, true, true), PlacedWidgets(true, false, false))
        var n = 0
        val r = WidgetRefresher(
            http, left, recent, month, marker, meta,
            placed = { ids[minOf(n++, ids.size - 1)] }, currentCreds = { creds }, redraw = {}, onDeadKey = {},
            clock = { now }, zone = { ZoneOffset.UTC }, backendAvailable = true,
        )
        r.run(creds)
        assertTrue(leftSnap() != null)
        assertNull(recentSnap())
        assertNull(monthSnap())
    }

    @Test fun theAppsFlagsAreWrittenWithTheNumbers() {
        meta.hidden = true
        refresher().run(creds)
        assertTrue(leftSnap()!!.hidden)
        assertTrue(recentSnap()!!.hidden)
        assertTrue(monthSnap()!!.hidden)
        assertFalse(leftSnap()!!.flagsUnknown)
    }

    @Test fun unknownFlagsFailClosedAndAskForOneAppLaunch() {
        meta.hidden = null
        refresher().run(creds)
        for (u in listOf(leftSnap()!!.flagsUnknown, recentSnap()!!.flagsUnknown, monthSnap()!!.flagsUnknown)) assertTrue(u)
        assertTrue(leftSnap()!!.hidden)
        val v = WidgetPresenter.present(WidgetState.Data(leftSnap()!!), now, "2026-10-25")
        assertEquals(WidgetMode.SETUP, v.mode)
        assertEquals("Open the app once to set up", v.note)
    }

    @Test fun oneAppLaunchClearsTheUnknownStateAtOnce() {
        meta.hidden = null
        refresher().run(creds)
        assertTrue(leftSnap()!!.flagsUnknown)
        // The app starts and tells native the flag (WidgetHostApiImpl.setFlags): meta, then every stored copy.
        meta.hidden = false
        left.saveFlags(false)
        recent.saveFlags(false)
        month.saveFlags(false)
        assertFalse(leftSnap()!!.flagsUnknown)
        assertEquals(WidgetMode.READY, WidgetPresenter.present(WidgetState.Data(leftSnap()!!), now, "2026-10-25").mode)
    }

    @Test fun appLockOnAndHideBalanceOffTheJobWritesAmounts() {
        // The app lock is not an input of the job: only Hide balance is (meta.hidden false = amounts shown).
        meta.hidden = false
        refresher().run(creds)
        val v = WidgetPresenter.present(WidgetState.Data(leftSnap()!!), now, "2026-10-25")
        assertEquals(WidgetMode.READY, v.mode)
    }

    @Test fun hideBalanceOnMakesTheJobWriteMaskedNumbersWithTheAppClosed() {
        meta.hidden = true
        refresher().run(creds)
        assertEquals(WidgetMode.MASKED, WidgetPresenter.present(WidgetState.Data(leftSnap()!!), now, "2026-10-25").mode)
    }

    @Test fun flagsFromAnAppThatPredatesTheRefreshComeFromItsSnapshots() {
        meta.hidden = null
        left.save(WidgetSnapshot(1, 2, 3, "INR", 2, 80, now - 5000, "2026-10-25", true))
        refresher().run(creds)
        assertTrue(leftSnap()!!.hidden)
        assertTrue(recentSnap()!!.hidden)
        assertFalse(leftSnap()!!.flagsUnknown)
    }

    @Test fun aNewDayAndANewMonthAreStampedOnTheNextRun() {
        placed = PlacedWidgets(left = true, recent = false, month = true)
        clock = { Instant.parse("2026-10-31T23:59:00Z").toEpochMilli() }
        refresher().run(creds)
        assertEquals("2026-10-31", leftSnap()!!.dayKey)
        assertEquals("2026-10", monthSnap()!!.monthKey)
        clock = { Instant.parse("2026-11-01T00:01:00Z").toEpochMilli() }
        refresher().run(creds)
        assertEquals("2026-11-01", leftSnap()!!.dayKey)
        assertEquals("2026-11", monthSnap()!!.monthKey)
        assertEquals("2026-11-01", monthSnap()!!.dayKey)
    }

    @Test fun successMarksQuickAddConnectedAgain() {
        marker.markDisconnected()
        refresher().run(creds)
        assertFalse(marker.isDisconnected())
    }

    @Test fun theRefreshCodeNeverLogs() {
        val dir = File("src/main/kotlin/com/trace/app/widget")
        for (name in listOf("WidgetRefresher.kt", "WidgetBuilder.kt", "WidgetRefreshWorker.kt", "WidgetMeta.kt")) {
            val text = File(dir, name).readText()
            for (bad in listOf("Log.", "println", "printStackTrace", "Timber")) {
                assertFalse("$name must not use $bad", text.contains(bad))
            }
        }
    }

    private companion object {
        val STATS = """{"success":true,"data":{"month":10,"year":2026,"income":0,"expense":9,"daily":[""" +
            (1..31).joinToString(",") { """{"day":$it,"income":0,"expense":${if (it in 19..25) (it - 18) * 100 else 0}}""" } + "]}}"
        const val HOME = """{"success":true,"data":{"stats":{"income":0,"expense":123400,"net":0},
          "latest":[{"_id":"t1","account":"a","type":"expense","amount":4500,"category":"food","description":"Swiggy","date":"2026-10-25T10:00:00.000Z"}],
          "spendLimit":{"settings":{"dailyAmount":100000,"alertAt":80},"paused":false,"today":{"spent":40000,"limit":100000,"left":60000,"percent":40}}}}"""
    }
}
