package app.trace.money.widget

import app.trace.money.capture.FakeCipher
import app.trace.money.capture.TextCipher
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetStoreTest {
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

    private val snapshot = WidgetSnapshot(125_000, 200_000, 4_567_800, "INR", 2, 80, 1_800_000_000_000L, "2026-10-25", false)

    @Test fun codecRoundTripsAndRejectsDamage() {
        assertEquals(snapshot, WidgetSnapshot.decode(snapshot.encode()))
        val noLimit = snapshot.copy(leftTodayMinor = null, dailyLimitMinor = null)
        assertEquals(noLimit, WidgetSnapshot.decode(noLimit.encode()))
        assertEquals(snapshot.copy(hidden = true, flagsUnknown = true), WidgetSnapshot.decode(snapshot.copy(hidden = true, flagsUnknown = true).encode()))
        for (bad in listOf(
            null, "", "w2", "w1|1|2|3|INR|80|1|2026-10-25|0|0", "w2|1|2|3|INR|2|80|1|2026-10-25|0|0",
            "w2|x|2|3|INR|2|80|1|2026-10-25|0|0", "w2|1|2|3|inr|2|80|1|2026-10-25|0|0",
            "w2|1|2|3|INR|4|80|1|2026-10-25|0|0", "w2|1|2|3|INR|-1|80|1|2026-10-25|0|0",
            "w2|1|2|3|INR|2|0|1|2026-10-25|0|0", "w2|1|2|3|INR|2|80|1|25-10-2026|0|0",
            "w2|1|2|3|INR|2|80|1|2026-10-25|2|0", "w2|1|2|3|INR|2|80|1|2026-10-25|0|0|extra",
        )) {
            assertNull("should reject: $bad", WidgetSnapshot.decode(bad))
        }
    }

    @Test fun exponentSurvivesTheRoundTrip() {
        val yen = snapshot.copy(currency = "JPY", exponent = 0)
        assertEquals(yen, WidgetSnapshot.decode(yen.encode()))
        val dinar = snapshot.copy(currency = "KWD", exponent = 3)
        assertEquals(dinar, WidgetSnapshot.decode(dinar.encode()))
    }

    @Test fun savedNumbersAreEncryptedAtRest() {
        val blob = MemoryBlob()
        WidgetStore(blob, FakeCipher()).save(snapshot)
        val raw = blob.value!!
        // The cipher here is reversible but base64-wrapped: the figures must not appear as plain text.
        assertFalse(raw.contains("125000"))
        assertFalse(raw.contains("INR"))
        assertEquals(WidgetState.Data(snapshot), WidgetStore(blob, FakeCipher()).state())
    }

    @Test fun nothingStoredMeansNoData() {
        assertEquals(WidgetState.NoData, WidgetStore(MemoryBlob(), FakeCipher()).state())
    }

    @Test fun clearMarksDisconnectedAndDropsTheNumbers() {
        val blob = MemoryBlob()
        val store = WidgetStore(blob, FakeCipher())
        store.save(snapshot)
        store.clear()
        assertEquals(WidgetState.Disconnected, store.state())
        assertFalse(blob.value!!.startsWith("d:"))
        store.save(snapshot)
        assertEquals(WidgetState.Data(snapshot), store.state())
    }

    @Test fun wipeRemovesEverythingTheMarkerToo() {
        val blob = MemoryBlob()
        val store = WidgetStore(blob, FakeCipher())
        store.clear()
        store.wipe()
        assertNull(blob.value)
        assertEquals(WidgetState.NoData, store.state())
    }

    @Test fun aCopyWrittenUnderTheOldAppLockRuleReadsAsNoDataSoItNeverMasks() {
        // `w2` carried an app-lock flag (locked = 1 masked the widget). After the update it must not read at all.
        val blobs = MemoryBlob()
        val store = WidgetStore(blobs, FakeCipher())
        val old = "w2|60000|100000|5000|INR|2|80|1792929600000|2026-10-25|0|1"
        assertNull(WidgetSnapshot.decode(old))
        store.save(snapshot)
        assertTrue(store.state() is WidgetState.Data)
    }

    @Test fun savingFlagsMakesAnUnknownCopyKnown() {
        val store = WidgetStore(MemoryBlob(), FakeCipher())
        store.save(snapshot.copy(hidden = true, flagsUnknown = true))
        store.saveFlags(hidden = false)
        val s = (store.state() as WidgetState.Data).snapshot
        assertFalse(s.hidden)
        assertFalse(s.flagsUnknown)
    }

    @Test fun flagsChangeAloneAndNeedStoredNumbers() {
        val store = WidgetStore(MemoryBlob(), FakeCipher())
        assertFalse(store.saveFlags(hidden = true))
        store.save(snapshot)
        assertTrue(store.saveFlags(hidden = true))
        val s = (store.state() as WidgetState.Data).snapshot
        assertTrue(s.hidden)
        assertFalse(s.flagsUnknown)
        assertEquals(snapshot.leftTodayMinor, s.leftTodayMinor)
        assertEquals(snapshot.updatedAtMillis, s.updatedAtMillis) // the numbers keep their own age
        // After Disconnect the flags have nothing to patch.
        store.clear()
        assertFalse(store.saveFlags(hidden = false))
    }

    @Test fun keystoreFailureStoresNothingAndNeverPlainText() {
        val blob = MemoryBlob()
        blob.put("d:old")
        WidgetStore(blob, BrokenCipher()).save(snapshot)
        assertNull(blob.value)
    }

    @Test fun damagedBlobIsDroppedAndTreatedAsNoData() {
        val blob = MemoryBlob()
        blob.put("d:@@@not base64@@@")
        assertEquals(WidgetState.NoData, WidgetStore(blob, FakeCipher()).state())
        assertNull(blob.value)
        blob.put("d:" + java.util.Base64.getEncoder().encodeToString("garbage".toByteArray()))
        assertEquals(WidgetState.NoData, WidgetStore(blob, FakeCipher()).state())
    }

    @Test fun hostApiHonoursWidgetPresenceAndAlwaysClears() {
        val blob = MemoryBlob()
        val store = WidgetStore(blob, FakeCipher())
        var refreshed = 0
        var placed = false
        val api = WidgetHostApiImpl(
            context = fakeContext(),
            store = { store },
            refresh = { refreshed++ },
            hasWidgets = { placed },
        )
        val data = WidgetData(125_000, 200_000, 4_567_800, "INR", 2, 80, 1_800_000_000_000L, "2026-10-25", false)
        api.update(data)
        assertNull(blob.value) // no widget placed: nothing stored
        assertEquals(0, refreshed)
        placed = true
        api.update(data)
        assertEquals(WidgetState.Data(snapshot), store.state())
        assertEquals(1, refreshed)
        api.setFlags(hidden = true)
        assertTrue((store.state() as WidgetState.Data).snapshot.hidden)
        assertEquals(2, refreshed)
        api.clear() // a widget is placed: it says "Not connected"
        assertEquals(WidgetState.Disconnected, store.state())
        // No widget placed: nothing of it stays, not even the marker, so a widget added after reconnecting says
        // "Open the app" until the numbers change.
        api.update(data)
        placed = false
        api.clear()
        assertEquals(WidgetState.NoData, store.state())
    }

    private fun fakeContext(): android.content.Context = android.content.ContextWrapper(null)
}
