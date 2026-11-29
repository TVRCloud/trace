package app.trace.money.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class WidgetSectionPresentersTest {
    private val now = 1_800_000_000_000L
    private val today = LocalDate.of(2026, 10, 25)

    private fun row(title: String, kind: String = "expense", day: String = "2026-10-25", amount: Long = 45_000, category: String = "food") =
        RecentRow(title, category, day, amount, kind)

    private fun recent(vararg rows: RecentRow, hidden: Boolean = false, unknown: Boolean = false, updated: Long = now) =
        RecentSnapshot(rows.toList(), "INR", 2, updated, hidden, unknown)

    private fun view(s: RecentSnapshot, at: Long = now) = RecentPresenter.present(SectionState.Data(s), at, today)

    // ---- Recent activity

    @Test fun recentStatesWithoutRows() {
        assertEquals(WidgetMode.NO_DATA, RecentPresenter.present(SectionState.NoData, now, today).mode)
        val gone = RecentPresenter.present(SectionState.Disconnected, now, today)
        assertEquals(WidgetMode.DISCONNECTED, gone.mode)
        assertTrue(gone.message.startsWith("Not connected"))
        assertTrue(gone.items.isEmpty())
    }

    @Test fun recentRowsShowSignedAmountsDaysAndTones() {
        val v = view(recent(row("Swiggy"), row("Salary", "income", "2026-10-24", 8_500_000, "income"), row("Transfer", "transfer", "2026-10-20", 100_000, "Transfer")))
        assertEquals(WidgetMode.READY, v.mode)
        assertEquals(listOf("Swiggy", "Salary", "Transfer"), v.items.map { it.title })
        assertEquals(listOf("-₹450.00", "+₹85,000.00", "₹1,000.00"), v.items.map { it.amount })
        assertEquals(listOf(AmountTone.EXPENSE, AmountTone.INCOME, AmountTone.TRANSFER), v.items.map { it.tone })
        assertEquals("food · Today", v.items[0].subtitle)
        assertEquals("income · Yesterday", v.items[1].subtitle)
        assertEquals("Swiggy, food · Today, -₹450.00", v.items[0].description)
    }

    @Test fun titleThatIsTheCategoryIsNotRepeated() {
        assertEquals("Today", view(recent(row("Transfer", "transfer", category = "transfer"))).items[0].subtitle)
    }

    @Test fun hideBalanceKeepsMerchantsButNoAmount() {
        val v = view(recent(row("Swiggy"), hidden = true))
        assertEquals(WidgetMode.MASKED, v.mode)
        assertEquals("Swiggy", v.items[0].title)
        assertEquals(WidgetPrivacy.MASK, v.items[0].amount)
        assertEquals(AmountTone.MASKED, v.items[0].tone)
        assertFalse(v.items[0].description.contains("450"))
        assertTrue(v.items[0].description.contains("amount hidden"))
        assertEquals("Recent activity. Amounts hidden by Hide balance. Open the app to view.", v.description)
    }

    @Test fun recentWithFlagsNeverToldDrawsNoRowsAndAsksForSetup() {
        val v = view(recent(row("Swiggy"), hidden = true, unknown = true))
        assertEquals(WidgetMode.SETUP, v.mode)
        assertTrue(v.items.isEmpty())
        assertEquals("Open the app once to set up", v.message)
    }

    @Test fun recentUnknownFlagsWithRowsAndNotHiddenStillDrawNothing() {
        val v = view(recent(row("Swiggy"), row("Zomato"), hidden = false, unknown = true))
        assertEquals(WidgetMode.SETUP, v.mode)
        assertTrue(v.items.isEmpty())
    }

    @Test fun recentOldNumbersAreNotDrawn() {
        val day = 24L * 60 * 60 * 1000
        val v = view(recent(row("Swiggy"), updated = now - day - 1))
        assertEquals(WidgetMode.REFRESH, v.mode)
        assertTrue(v.items.isEmpty())
        assertEquals("Open the app to refresh", v.message)
        assertEquals(WidgetMode.REFRESH, view(recent(row("Swiggy"), updated = now + day + 1)).mode) // clock set back
        assertEquals(WidgetMode.READY, view(recent(row("Swiggy"), updated = now - day)).mode)
    }

    @Test fun recentMaskedStillGoesStaleButFreshMaskedKeepsRows() {
        val old = now - 3L * 24 * 60 * 60 * 1000
        val v = view(recent(row("Swiggy"), hidden = true, updated = old))
        assertEquals(WidgetMode.REFRESH, v.mode)
        assertTrue(v.items.isEmpty())
        assertEquals("Open the app to refresh", v.message)
        assertEquals(WidgetMode.MASKED, view(recent(row("Swiggy"), hidden = true)).mode)
    }

    @Test fun recentEmptyHasAMessage() {
        val none = view(recent())
        assertEquals(WidgetMode.READY, none.mode)
        assertEquals("No transactions yet", none.message)
    }

    @Test fun dayLabels() {
        assertEquals("Today", WidgetDays.label("2026-10-25", today))
        assertEquals("Yesterday", WidgetDays.label("2026-10-24", today))
        assertEquals("Wed", WidgetDays.label("2026-10-21", today))
        assertEquals("Mon", WidgetDays.label("2026-10-19", today))
        assertEquals("18 Oct", WidgetDays.label("2026-10-18", today))
        assertEquals("3 Jan", WidgetDays.label("2026-01-03", today))
        assertEquals("", WidgetDays.label("garbage", today))
        assertEquals("30 Oct", WidgetDays.label("2026-10-30", today)) // a future day is a date, not a weekday
    }

    // ---- Spent

    private fun month(
        todayMinor: Long? = 64_000, spent: Long = 4_567_800,
        hidden: Boolean = false, unknown: Boolean = false, day: String = "2026-10-25", key: String = "2026-10", updated: Long = now,
    ) = MonthSnapshot(todayMinor, spent, "INR", 2, updated, day, key, hidden, unknown)

    private fun mv(s: MonthSnapshot, at: Long = now, day: LocalDate = today) = MonthPresenter.present(SectionState.Data(s), at, day)

    @Test fun spentStates() {
        val none = MonthPresenter.present(SectionState.NoData, now, today)
        assertEquals(WidgetMode.NO_DATA, none.mode)
        assertEquals("Not set up", none.figure)
        val gone = MonthPresenter.present(SectionState.Disconnected, now, today)
        assertEquals(WidgetMode.DISCONNECTED, gone.mode)
        assertEquals("Not connected", gone.figure)
    }

    @Test fun spentTodayIsTheFigureAndTheMonthIsUnderIt() {
        val v = mv(month())
        assertEquals(WidgetMode.READY, v.mode)
        assertEquals("Spent today", v.caption)
        assertEquals("₹640.00", v.figure)
        assertEquals("₹45,678.00 this month", v.note)
        assertEquals("Spent today, ₹640.00, ₹45,678.00 this month", v.description)
        assertEquals("₹0.00", mv(month(todayMinor = 0)).figure) // a day with nothing spent is a figure, not a blank
    }

    @Test fun spentWithoutATodayFigureShowsTheMonthAlone() {
        val v = mv(month(todayMinor = null))
        assertEquals("Spent this month", v.caption)
        assertEquals("₹45,678.00", v.figure)
        assertEquals("", v.note)
        assertEquals(WidgetMode.READY, v.mode)
    }

    @Test fun spentPrivacyOrder() {
        val v = mv(month(hidden = true))
        assertEquals(WidgetMode.MASKED, v.mode)
        assertEquals(WidgetPrivacy.MASK, v.figure)
        assertEquals("Hidden by Hide balance", v.note)
        assertEquals("Spent today, hidden by Hide balance. Open the app to view.", v.description)
        assertFalse(v.description.contains("640"))
        assertFalse(v.description.contains("45,678"))
        // never told: its own words, not the privacy wording
        val u = mv(month(hidden = true, unknown = true))
        assertEquals(WidgetMode.SETUP, u.mode)
        assertEquals("Open the app once to set up", u.note)
        // Hide balance off shows the amounts (the app lock is not a snapshot field at all)
        assertEquals(WidgetMode.READY, mv(month()).mode)
        // masked beats stale, a new day and a wrong month: no amount, whatever else is true
        assertEquals(WidgetMode.MASKED, mv(month(hidden = true, day = "2026-09-01", key = "2026-09", updated = now - 9L * 24 * 3600 * 1000)).mode)
    }

    @Test fun spentStaleIsNotDrawn() {
        val day = 24L * 60 * 60 * 1000
        val stale = mv(month(updated = now - day - 1))
        assertEquals(WidgetMode.REFRESH, stale.mode)
        assertEquals("—", stale.figure)
        assertEquals("Open the app to refresh", stale.note)
        assertEquals(WidgetMode.REFRESH, mv(month(updated = now + day + 1)).mode) // clock set back
        assertEquals(WidgetMode.READY, mv(month(updated = now - day)).mode)
    }

    @Test fun aNewDayResetsTodayToZeroAndAMonthKeepsItsOwnReset() {
        // Written yesterday (still under a day old): today reads zero, not yesterday's figure; the month stays.
        val nextDay = mv(month(day = "2026-10-24"))
        assertEquals("₹0.00", nextDay.figure)
        assertEquals("₹45,678.00 this month", nextDay.note)
        assertFalse(nextDay.description.contains("640"))
        // A new month as well: both read zero.
        val nextMonth = mv(month(day = "2026-10-31", key = "2026-10"), day = LocalDate.of(2026, 11, 1))
        assertEquals("₹0.00", nextMonth.figure)
        assertEquals("₹0.00 this month", nextMonth.note)
        // Month alone (no today figure) in a new month reads zero too.
        assertEquals("₹0.00", mv(month(todayMinor = null, key = "2026-09"), day = LocalDate.of(2026, 10, 25)).figure)
    }

    // ---- Quick add and sizing

    @Test fun quickAddNeverShowsNumbersAndAsksToConnectAfterDisconnect() {
        assertTrue(QuickAddPresenter.present(false).connected)
        val gone = QuickAddPresenter.present(true)
        assertFalse(gone.connected)
        assertTrue(gone.description.startsWith("Not connected"))
    }

    @Test fun quickAddLabelsNeedRoom() {
        assertFalse(WidgetSizing.quickAddShowsLabels(319, 100))
        assertFalse(WidgetSizing.quickAddShowsLabels(400, 79)) // wide but one slim row: round icons
        assertTrue(WidgetSizing.quickAddShowsLabels(320, 80))
        assertFalse(WidgetSizing.spentShowsMonth(79))
        assertTrue(WidgetSizing.spentShowsMonth(80))
        assertFalse(WidgetSizing.recentIsRoomy(199))
        assertTrue(WidgetSizing.recentIsRoomy(200))
    }

    @Test fun launchActionsMapToWhatDartIsTold() {
        assertEquals("add", WidgetLaunch.launchFor(WidgetLaunch.ACTION_QUICK_ADD))
        assertEquals("income", WidgetLaunch.launchFor(WidgetLaunch.ACTION_ADD_INCOME))
        assertEquals("transfer", WidgetLaunch.launchFor(WidgetLaunch.ACTION_TRANSFER))
        assertEquals("activity", WidgetLaunch.launchFor(WidgetLaunch.ACTION_OPEN_ACTIVITY))
        assertEquals("budgets", WidgetLaunch.launchFor(WidgetLaunch.ACTION_OPEN_BUDGETS))
        assertNull(WidgetLaunch.launchFor("android.intent.action.MAIN"))
        assertNull(WidgetLaunch.launchFor(null))
        // the strings are in the PendingIntents of installed widgets: they must not change
        assertEquals("app.trace.money.action.ADD_INCOME", WidgetLaunch.ACTION_ADD_INCOME)
        assertEquals("app.trace.money.action.TRANSFER", WidgetLaunch.ACTION_TRANSFER)
        assertEquals("app.trace.money.action.OPEN_ACTIVITY", WidgetLaunch.ACTION_OPEN_ACTIVITY)
        assertEquals("app.trace.money.action.OPEN_BUDGETS", WidgetLaunch.ACTION_OPEN_BUDGETS)
    }
}
