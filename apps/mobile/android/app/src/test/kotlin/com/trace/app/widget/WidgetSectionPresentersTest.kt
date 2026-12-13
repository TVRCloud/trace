package com.trace.app.widget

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
        assertEquals("com.trace.app.action.ADD_INCOME", WidgetLaunch.ACTION_ADD_INCOME)
        assertEquals("com.trace.app.action.TRANSFER", WidgetLaunch.ACTION_TRANSFER)
        assertEquals("com.trace.app.action.OPEN_ACTIVITY", WidgetLaunch.ACTION_OPEN_ACTIVITY)
        assertEquals("com.trace.app.action.OPEN_BUDGETS", WidgetLaunch.ACTION_OPEN_BUDGETS)
    }
}
