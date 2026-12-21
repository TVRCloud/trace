package com.trace.app.widget

import com.trace.app.capture.FakeCipher
import com.trace.app.capture.TextCipher
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetSectionsTest {
    private class MemoryBlob : BlobStore {
        var value: String? = null
        override fun get() = value
        override fun put(value: String) { this.value = value }
        override fun remove() { value = null }
    }

    private class BrokenCipher : TextCipher {
        override fun encrypt(plain: String): ByteArray = throw IllegalStateException("no keystore")
        override fun decrypt(blob: ByteArray): String = throw IllegalStateException("no keystore")
    }

    private val recent = RecentSnapshot(
        listOf(
            RecentRow("Swiggy | \"Bangalore\"\nline", "food", "2026-10-25", 45_000, "expense"),
            RecentRow("Salary ₹ ü", "income", "2026-10-24", 8_500_000, "income"),
            RecentRow("Transfer", "Transfer", "2026-10-20", 100_000, "transfer"),
        ),
        "INR", 2, 1_800_000_000_000L, false,
    )

    private fun recentStore(blob: BlobStore = MemoryBlob(), cipher: TextCipher = FakeCipher()) =
        SectionStore(blob, cipher, RecentSnapshot::encode, RecentSnapshot::decode, RecentSnapshot::withFlags)

    // ---- codecs

    @Test fun recentCodecRoundTripsFreeText() {
        assertEquals(recent, RecentSnapshot.decode(recent.encode()))
        val empty = recent.copy(rows = emptyList(), hidden = true, flagsUnknown = true)
        assertEquals(empty, RecentSnapshot.decode(empty.encode()))
        assertFalse(recent.encode().lines().drop(1).any { it.split("|").size != 5 })
    }

    @Test fun recentCodecRejectsDamage() {
        val good = recent.encode()
        val head = good.lines().first()
        for (bad in listOf(
            null, "", "r1", good.replace("r2|", "r3|"),
            "r1|INR|2|1792929600000|0|1\nTea|food|2026-10-25|100|expense", // old rule (app lock flag): no data, never masks good.replace("INR", "inr"), good.replace("|2|", "|4|"),
            "$head\nonly|three|fields", "$head\na|b|25-10-2026|1|expense", "$head\na|b|2026-10-25|x|expense",
            "$head\na|b|2026-10-25|1|refund", "$head\na|%zz|2026-10-25|1|expense",
            head + "\na|b|2026-10-25|1|expense".repeat(9),
        )) {
            assertNull("should reject: $bad", RecentSnapshot.decode(bad))
        }
    }

    // ---- the section store (privacy at rest, flags, Disconnect, removal)

    @Test fun rowsAndFiguresAreEncryptedAtRest() {
        val blob = MemoryBlob()
        recentStore(blob).save(recent)
        assertFalse(blob.value!!.contains("Swiggy"))
        assertFalse(blob.value!!.contains("450"))
        assertEquals(SectionState.Data(recent), recentStore(blob).state())
    }

    @Test fun clearMarksDisconnectedWipeRemovesEverything() {
        val blob = MemoryBlob()
        val store = recentStore(blob)
        assertEquals(SectionState.NoData, store.state())
        store.save(recent)
        store.clear()
        assertEquals(SectionState.Disconnected, store.state())
        assertFalse(blob.value!!.startsWith("d:"))
        store.wipe()
        assertNull(blob.value)
        assertEquals(SectionState.NoData, store.state())
    }

    @Test fun flagsPatchOnlyWhatIsStored() {
        val store = recentStore()
        assertFalse(store.saveFlags(true))
        store.save(recent)
        assertTrue(store.saveFlags(true))
        val s = (store.state() as SectionState.Data).value
        assertTrue(s.hidden)
        assertFalse(s.flagsUnknown)
        assertEquals(recent.updatedAtMillis, s.updatedAtMillis)
        store.clear()
        assertFalse(store.saveFlags(false))
    }

    @Test fun keystoreFailureStoresNothingAndDamageIsDropped() {
        val blob = MemoryBlob()
        blob.put("d:old")
        recentStore(blob, BrokenCipher()).save(recent)
        assertNull(blob.value)
        blob.put("d:@@@")
        assertEquals(SectionState.NoData, recentStore(blob).state())
        assertNull(blob.value)
    }

    @Test fun connectionMarkerFollowsDisconnectAndConnect() {
        val marker = ConnectionMarker(MemoryBlob())
        assertFalse(marker.isDisconnected())
        marker.markDisconnected()
        assertTrue(marker.isDisconnected())
        marker.markConnected()
        assertFalse(marker.isDisconnected())
    }

    @Test fun keyFingerprintIsShortStableAndNeverTheKey() {
        val f = KeyFingerprint.of("secret-key-123")
        assertEquals(f, KeyFingerprint.of("secret-key-123"))
        assertFalse(f == KeyFingerprint.of("other-key"))
        assertEquals(16, f.length)
        assertFalse(f.contains("secret"))
    }

    // ---- the host API

    @Test fun hostApiWritesPerWidgetKindAndClearsEverything() {
        val recentBlob = MemoryBlob()
        val markerBlob = MemoryBlob()
        val rs = recentStore(recentBlob)
        var refreshed = 0
        var hasRecent = false
        val todayBlob = MemoryBlob()
        val ts = SectionStore(todayBlob, FakeCipher(), TodaySnapshot::encode, TodaySnapshot::decode, TodaySnapshot::withFlags)
        var hasToday = false
        var cancelled = 0
        val flags = MemoryFlags()
        val meta = MemoryMeta()
        var legacy = 0
        var ensured = 0
        val api = WidgetHostApiImpl(
            context = android.content.ContextWrapper(null),
            recentStore = { rs },
            marker = { ConnectionMarker(markerBlob) },
            hasRecent = { hasRecent },
            todayStore = { ts },
            hasToday = { hasToday },
            flags = { flags },
            cancelToday = { cancelled++ },
            pin = { FakePin },
            nowMillis = { 1_900_000_000_000L },
            meta = { meta },
            legacyWipe = { legacy++ },
            ensureToday = { ensured++ },
            refreshSections = { refreshed++ },
        )
        val recentData = WidgetRecentData(
            listOf(WidgetRecentRow("Swiggy", "food", "2026-10-25", -45_000, "expense")), "inr", 2, 1_800_000_000_000L, false,
        )

        api.updateRecent(recentData)
        assertNull(recentBlob.value) // no widget of that kind placed: nothing stored

        hasRecent = true
        api.updateRecent(recentData)
        val saved = (rs.state() as SectionState.Data).value
        assertEquals(listOf(RecentRow("Swiggy", "food", "2026-10-25", 45_000, "expense")), saved.rows) // amount kept positive
        assertEquals("INR", saved.currency)

        api.setFlags(hidden = true)
        assertTrue((rs.state() as SectionState.Data).value.hidden)

        markerBlob.put("disconnected")
        api.updateRecent(recentData)
        api.setFlags(hidden = false)
        api.updateToday(todayData())
        assertNull(todayBlob.value) // no Today widget placed: nothing stored
        assertTrue(api.canPinToday()) // none placed yet, the launcher can pin
        assertTrue(api.requestPinToday())
        hasToday = true
        assertFalse(api.canPinToday())
        flags.signedOut = true
        api.updateToday(todayData())
        assertEquals(200_000L, (ts.state() as SectionState.Data).value.perDayMinor)
        assertFalse(flags.signedOut) // a signed-in write clears the signed-out state
        assertEquals(1, ensured) // and makes sure the hourly and midnight jobs exist again
        api.updateToday(todayData(updatedAt = 1L)) // older figures never replace newer ones
        assertEquals(1_800_000_000_000L, (ts.state() as SectionState.Data).value.updatedAtMillis)
        api.setFlags(hidden = true)
        assertTrue((ts.state() as SectionState.Data).value.hidden)
        assertFalse(ConnectionMarker(markerBlob).isDisconnected()) // a signed-in write clears the marker

        val before = refreshed
        api.clear() // widgets placed: they say "Not connected"
        assertEquals(SectionState.Disconnected, rs.state())
        assertTrue(ConnectionMarker(markerBlob).isDisconnected())
        assertTrue(refreshed > before)
        assertEquals(SectionState.Disconnected, ts.state()) // the placed Today widget says "Not connected"
        assertEquals(1, cancelled)
        assertTrue(meta.generation > 0) // a job in flight sees the change and drops its answer
        assertTrue(legacy > 0)
        assertFalse(flags.signedOut)

        // No widget of a kind placed: nothing of it stays, not even the marker, so one added later says "Open the app".
        rs.save(saved)
        hasRecent = false
        api.clear()
        assertEquals(SectionState.NoData, rs.state())
        assertTrue(ConnectionMarker(markerBlob).isDisconnected())
        hasToday = false
        api.clear()
        assertEquals(SectionState.NoData, ts.state()) // no Today widget: wiped, not marked
    }

    private class MemoryFlags : TodayFlags {
        override var signedOut = false
        override var updating = false
        override var loading = false
        override var lastTapAt = 0L
    }

    private class MemoryMeta : WidgetMeta {
        override var hidden: Boolean? = null
        override var currency: String? = null
        override var keyFingerprint: String? = null
        override var generation = 0
        override fun bump() { generation++ }
        override fun wipe() { generation++ }
    }

    private object FakePin : PinTodayHelper {
        override fun supported() = true
        override fun request() = true
    }

    private fun todayData(updatedAt: Long = 1_800_000_000_000L) = WidgetTodayData(
        leftTodayMinor = 76_000, perDayMinor = 200_000, spentTodayMinor = 124_000, spentMonthMinor = 1_840_000,
        weekDates = (14..20).map { "2026-12-$it" }, weekSpentMinor = listOf(1, 2, 3, 4, 0, 0, 0).map { it * 1000L },
        weekFuture = listOf(false, false, false, false, true, true, true), todayKey = "2026-12-17",
        currencyCode = "inr", currencyExponent = 2, updatedAtMillis = updatedAt, hidden = false,
    )
}
