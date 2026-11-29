package app.trace.money.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test


class WidgetPresenterTest {
    private val now = 1_800_000_000_000L
    private val today = "2026-10-25"

    private fun snap(
        left: Long? = 125_000,
        limit: Long? = 200_000,
        spentMonth: Long = 4_567_800,
        currency: String = "INR",
        exponent: Int = 2,
        alert: Int = 80,
        updated: Long = now - 60_000,
        day: String = today,
        hidden: Boolean = false,
        unknown: Boolean = false,
    ) = WidgetSnapshot(left, limit, spentMonth, currency, exponent, alert, updated, day, hidden, unknown)

    private fun present(s: WidgetSnapshot, at: Long = now, day: String = today) =
        WidgetPresenter.present(WidgetState.Data(s), at, day)

    @Test fun readyShowsLeftTodayWithBar() {
        val v = present(snap())
        assertEquals(WidgetMode.READY, v.mode)
        assertEquals("Left today", v.caption)
        assertEquals("₹1,250.00", v.figure)
        assertEquals("of ₹2,000.00 a day", v.note)
        assertEquals(38, v.percent) // 75,000 of 200,000 used: 37.5%, shown rounded
        assertEquals(BarLevel.OK, v.level)
        assertTrue(v.description.contains("₹1,250.00"))
    }

    @Test fun barTurnsAmberAtTheAlertLevelAndRedWhenUsedUp() {
        assertEquals(BarLevel.OK, present(snap(left = 41_000)).level) // 79.5% used
        assertEquals(BarLevel.WARN, present(snap(left = 40_000)).level) // 80% used
        assertEquals(BarLevel.OVER, present(snap(left = 0)).level)
        assertEquals(100, present(snap(left = 0)).percent)
    }

    @Test fun overTheLimitSaysSoAndShowsHowMuch() {
        val v = present(snap(left = -25_050))
        assertEquals("Over today by", v.caption)
        assertEquals("₹250.50", v.figure)
        assertEquals(BarLevel.OVER, v.level)
        assertEquals(100, v.percent)
    }

    @Test fun noDailyLimitShowsTheMonthsSpendingWithoutABar() {
        val v = present(snap(left = null, limit = null))
        assertEquals("Spent this month", v.caption)
        assertEquals("₹45,678.00", v.figure)
        assertNull(v.percent)
        assertEquals(BarLevel.NONE, v.level)
    }

    @Test fun hideBalanceShowsNoAmountAtAllAndSaysWhy() {
        val v = present(snap(hidden = true))
        assertEquals(WidgetMode.MASKED, v.mode)
        assertEquals("••••", v.figure)
        assertEquals("Hidden by Hide balance", v.note)
        assertEquals("Left today, hidden by Hide balance. Open the app to view.", v.description)
        assertNull(v.percent)
        // Nothing that leaks a figure anywhere in the view, spoken text included.
        val all = listOf(v.caption, v.figure, v.note, v.description).joinToString(" ")
        assertFalse(all.contains("₹"))
        assertFalse(all.any { it.isDigit() })
        // Month mode too.
        val m = present(snap(left = null, limit = null, hidden = true))
        assertEquals("Spent this month", m.caption)
        assertEquals("••••", m.figure)
    }

    @Test fun flagsNeverToldAreNotAPrivacyChoiceAndDrawNoAmount() {
        for (s in listOf(snap(hidden = true, unknown = true), snap(hidden = false, unknown = true))) {
            val v = present(s)
            assertEquals(WidgetMode.SETUP, v.mode)
            assertEquals("Left today", v.caption)
            assertEquals("••••", v.figure)
            assertEquals("Open the app once to set up", v.note)
            assertFalse(v.note.contains("Hide balance"))
            assertFalse(v.description.contains("hidden"))
            assertFalse(listOf(v.figure, v.note, v.description).joinToString(" ").any { it.isDigit() })
        }
    }

    @Test fun anUnknownCopyWithOldNumbersStillAsksForSetupNotRefresh() {
        assertEquals(WidgetMode.SETUP, present(snap(unknown = true, updated = now - 3 * WidgetPresenter.STALE_MILLIS)).mode)
    }

    @Test fun maskingWinsOverStaleness() {
        val v = present(snap(hidden = true, updated = now - 3 * WidgetPresenter.STALE_MILLIS))
        assertEquals(WidgetMode.MASKED, v.mode)
    }

    @Test fun numbersOlderThanADayAreNotShown() {
        val v = present(snap(updated = now - WidgetPresenter.STALE_MILLIS - 1))
        assertEquals(WidgetMode.REFRESH, v.mode)
        assertEquals("—", v.figure)
        assertEquals("Open the app to refresh", v.note)
        assertFalse(v.description.contains("₹"))
        // Exactly a day old is still fine.
        assertEquals(WidgetMode.READY, present(snap(updated = now - WidgetPresenter.STALE_MILLIS)).mode)
    }

    @Test fun aClockSetBackwardsIsTreatedAsStale() {
        assertEquals(WidgetMode.REFRESH, present(snap(updated = now + 2 * WidgetPresenter.STALE_MILLIS)).mode)
    }

    @Test fun leftTodayFromEarlierDayAsksForRefreshButMonthSpendingStays() {
        val v = present(snap(day = "2026-10-24"))
        assertEquals(WidgetMode.REFRESH, v.mode)
        assertEquals("New day: open the app to refresh", v.note)
        assertEquals(WidgetMode.READY, present(snap(left = null, limit = null, day = "2026-10-24")).mode)
    }

    @Test fun noDataAndDisconnected() {
        val none = WidgetPresenter.present(WidgetState.NoData, now, today)
        assertEquals(WidgetMode.NO_DATA, none.mode)
        assertEquals("Left today", none.caption)
        assertEquals("Not set up", none.figure)
        assertEquals("Open the app to set up", none.note)
        val gone = WidgetPresenter.present(WidgetState.Disconnected, now, today)
        assertEquals(WidgetMode.DISCONNECTED, gone.mode)
        assertEquals("Left today", gone.caption)
        assertEquals("Not connected", gone.figure)
    }

    @Test fun otherBaseCurrencyUsesItsOwnSignAndGrouping() {
        val v = present(snap(left = 125_050, limit = 200_000, spentMonth = 123_456_789, currency = "USD"))
        assertEquals("$1,250.50", v.figure)
        assertEquals("of $2,000.00 a day", v.note)
        val month = present(snap(left = null, limit = null, spentMonth = 123_456_789, currency = "USD"))
        assertEquals("$1,234,567.89", month.figure)
    }

    @Test fun yenHasNoDecimalsAndDinarHasThree() {
        val yen = present(snap(left = 150_000, limit = 300_000, spentMonth = 98_765_400, currency = "JPY", exponent = 0))
        assertEquals("¥150,000", yen.figure)
        assertEquals("of ¥300,000 a day", yen.note)
        assertEquals("¥98,765,400", present(snap(left = null, limit = null, spentMonth = 98_765_400, currency = "JPY", exponent = 0)).figure)
        val dinar = present(snap(left = 1_250, limit = 2_000, currency = "KWD", exponent = 3))
        assertEquals("KWD 1.250", dinar.figure)
        assertEquals("of KWD 2.000 a day", dinar.note)
    }

    @Test fun layoutFollowsTheHeightTheLauncherGives() {
        // One row (40 to 70dp): the 4x1 row, at any width: narrow rows ellipsize instead of switching layout.
        assertFalse(WidgetLayoutChoice.isTall(40))
        assertFalse(WidgetLayoutChoice.isTall(56))
        assertFalse(WidgetLayoutChoice.isTall(70))
        assertFalse(WidgetLayoutChoice.isTall(89))
        // Two rows or more: 2x2.
        assertTrue(WidgetLayoutChoice.isTall(90))
        assertTrue(WidgetLayoutChoice.isTall(110))
        assertTrue(WidgetLayoutChoice.isTall(180))
        // A narrow single row (two columns, about 110dp) has no room for the Add button; wider rows and 2x2 do.
        assertFalse(WidgetLayoutChoice.showsAdd(56, 110))
        assertFalse(WidgetLayoutChoice.showsAdd(56, 159))
        assertTrue(WidgetLayoutChoice.showsAdd(56, 160))
        assertTrue(WidgetLayoutChoice.showsAdd(56, 250))
        assertTrue(WidgetLayoutChoice.showsAdd(110, 110))
        // The note line needs three rows.
        assertFalse(WidgetLayoutChoice.showsNote(110))
        assertTrue(WidgetLayoutChoice.showsNote(180))
    }
}
