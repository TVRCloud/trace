package app.trace.money.widget

import app.trace.money.capture.FakeCipher
import app.trace.money.capture.TextCipher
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
    private val month = MonthSnapshot(45_000, 4_567_800, "INR", 2, 1_800_000_000_000L, "2026-10-25", "2026-10", false)

    private fun recentStore(blob: BlobStore = MemoryBlob(), cipher: TextCipher = FakeCipher()) =
        SectionStore(blob, cipher, RecentSnapshot::encode, RecentSnapshot::decode, RecentSnapshot::withFlags)

    private fun monthStore(blob: BlobStore = MemoryBlob(), cipher: TextCipher = FakeCipher()) =
        SectionStore(blob, cipher, MonthSnapshot::encode, MonthSnapshot::decode, MonthSnapshot::withFlags)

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

    @Test fun monthCodecRoundTripsAndRejectsDamage() {
        assertEquals(month, MonthSnapshot.decode(month.encode()))
        val none = month.copy(spentTodayMinor = null)
        assertEquals(none, MonthSnapshot.decode(none.encode()))
        for (bad in listOf(
            null, "", "m2", "m3|45000|4567800|INR|2|1|2026-10-25|2026-10|0|0", month.encode().replace("m4|", "m1|"), month.encode() + "|x", month.encode().replace("2026-10-25", "26-10-25"),
            month.encode().replace("|2026-10|", "|26-10|"), month.encode().replace("INR", "rs"), "m4|x|1|INR|2|1|2026-10-25|2026-10|0|0|||80|0|",
            "m2|4000|5000|INR|2|1792929600000|2026-10-25|2026-10|0|1", // old rule (app lock flag): no data, never masks
            "m1|1||5|INR|2|1|2026-10|0|0", // the budgets design of the widget: reads as no data
        )) {
            assertNull("should reject: $bad", MonthSnapshot.decode(bad))
        }
    }

    // ---- the section store (privacy at rest, flags, Disconnect, removal)

    @Test fun rowsAndFiguresAreEncryptedAtRest() {
        val blob = MemoryBlob()
        recentStore(blob).save(recent)
        assertFalse(blob.value!!.contains("Swiggy"))
        assertFalse(blob.value!!.contains("450"))
        assertEquals(SectionState.Data(recent), recentStore(blob).state())
        val mblob = MemoryBlob()
        monthStore(mblob).save(month)
        assertFalse(mblob.value!!.contains("5000000"))
        assertEquals(SectionState.Data(month), monthStore(mblob).state())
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
        val store = monthStore()
        assertFalse(store.saveFlags(true))
        store.save(month)
        assertTrue(store.saveFlags(true))
        val s = (store.state() as SectionState.Data).value
        assertTrue(s.hidden)
        assertFalse(s.flagsUnknown)
        assertEquals(month.updatedAtMillis, s.updatedAtMillis)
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

    // ---- the host API

    @Test fun hostApiWritesPerWidgetKindAndClearsEverything() {
        val recentBlob = MemoryBlob()
        val monthBlob = MemoryBlob()
        val markerBlob = MemoryBlob()
        val rs = recentStore(recentBlob)
        val ms = monthStore(monthBlob)
        var refreshed = 0
        var hasRecent = false
        var hasMonth = false
        val api = WidgetHostApiImpl(
            context = android.content.ContextWrapper(null),
            store = { WidgetStore(MemoryBlob(), FakeCipher()) },
            refresh = {},
            hasWidgets = { false },
            recentStore = { rs },
            monthStore = { ms },
            marker = { ConnectionMarker(markerBlob) },
            hasRecent = { hasRecent },
            hasMonth = { hasMonth },
            refreshSections = { refreshed++ },
        )
        val recentData = WidgetRecentData(
            listOf(WidgetRecentRow("Swiggy", "food", "2026-10-25", -45_000, "expense")), "inr", 2, 1_800_000_000_000L, false,
        )
        val monthData = WidgetMonthData(45_000, 4_567_800, "INR", 2, 1_800_000_000_000L, "2026-10-25", "2026-10", false, null, null, 80, emptyList(), false, emptyList())

        api.updateRecent(recentData)
        api.updateMonth(monthData)
        assertNull(recentBlob.value) // no widget of that kind placed: nothing stored
        assertNull(monthBlob.value)

        hasRecent = true
        hasMonth = true
        api.updateRecent(recentData)
        api.updateMonth(monthData)
        val saved = (rs.state() as SectionState.Data).value
        assertEquals(listOf(RecentRow("Swiggy", "food", "2026-10-25", 45_000, "expense")), saved.rows) // amount kept positive
        assertEquals("INR", saved.currency)
        assertEquals(month.copy(), (ms.state() as SectionState.Data).value)

        api.setFlags(hidden = true)
        assertTrue((rs.state() as SectionState.Data).value.hidden)
        assertTrue((ms.state() as SectionState.Data).value.hidden)

        markerBlob.put("disconnected")
        api.update(WidgetData(1, 2, 3, "INR", 2, 80, 1L, "2026-10-25", false))
        assertFalse(ConnectionMarker(markerBlob).isDisconnected()) // a signed-in write clears the marker

        val before = refreshed
        api.clear() // widgets placed: they say "Not connected"
        assertEquals(SectionState.Disconnected, rs.state())
        assertEquals(SectionState.Disconnected, ms.state())
        assertTrue(ConnectionMarker(markerBlob).isDisconnected())
        assertTrue(refreshed > before)

        // No widget of a kind placed: nothing of it stays, not even the marker, so one added later says "Open the app".
        rs.save(saved)
        ms.save(month)
        hasRecent = false
        hasMonth = false
        api.clear()
        assertEquals(SectionState.NoData, rs.state())
        assertEquals(SectionState.NoData, ms.state())
        assertTrue(ConnectionMarker(markerBlob).isDisconnected())
    }
}
