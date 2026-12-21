package com.trace.app.widget

import java.time.Instant
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TodayPresenterTest {
    private val zone = ZoneId.of("UTC")
    private val now = Instant.parse("2026-12-17T12:00:00Z").toEpochMilli()
    private val fresh = now - 5 * 60_000

    private val week = listOf(
        TodayDay("2026-12-14", 82_000, false), TodayDay("2026-12-15", 0, false), TodayDay("2026-12-16", 204_000, false),
        TodayDay("2026-12-17", 124_000, false), TodayDay("2026-12-18", 0, true), TodayDay("2026-12-19", 0, true), TodayDay("2026-12-20", 0, true),
    )

    private fun snap(
        left: Long? = 76_000, perDay: Long? = 200_000, spentToday: Long = 124_000, month: Long = 1_840_000,
        updated: Long = fresh, hidden: Boolean = false, unknown: Boolean = false, key: String = "2026-12-17",
    ) = TodaySnapshot(left, perDay, spentToday, month, week, key, "INR", 2, updated, hidden, unknown)

    private fun view(s: TodaySnapshot, status: TodayStatus = TodayStatus(), at: Long = now) =
        TodayPresenter.present(SectionState.Data(s), status, at, zone)

    // ---- the hero table

    @Test fun underWithPlan() {
        val v = view(snap())
        assertEquals(TodayMode.READY, v.mode)
        assertEquals("Left today", v.caption)
        assertEquals("₹760", v.figure.replace(".00", ""))
        assertEquals("₹1,240.00 spent of ₹2,000.00", v.note)
        assertFalse(v.over)
        assertEquals(TodayBar(62, false), v.bar)
    }

    @Test fun overUsesHomesWordsAndTheExpenseColour() {
        val v = view(snap(left = -34_000, spentToday = 234_000))
        assertEquals("Past today's amount", v.caption)
        assertEquals("₹340.00", v.figure)
        assertEquals("₹2,340.00 spent of ₹2,000.00", v.note)
        assertTrue(v.over)
        assertEquals(TodayBar(100, true), v.bar)
    }

    @Test fun noPlanLeadsWithSpentAndTheMonth() {
        val v = view(snap(left = null, perDay = null, spentToday = 124_000, month = 1_840_000))
        assertEquals("Spent today", v.caption)
        assertEquals("₹1,240.00", v.figure)
        assertEquals("₹18,400.00 this month", v.note)
        assertNull(v.bar)
        assertFalse(v.strip!!.showLine)
        assertEquals("", v.weekNote)
    }

    @Test fun nothingSpentWithPlan() {
        val v = view(snap(left = 200_000, spentToday = 0))
        assertEquals("Left today", v.caption)
        assertEquals("₹2,000.00", v.figure)
        assertEquals("Nothing spent yet today", v.note)
        assertEquals(TodayBar(0, false), v.bar)
    }

    @Test fun nothingSpentWithoutPlan() {
        val v = view(snap(left = null, perDay = null, spentToday = 0))
        assertEquals("Spent today", v.caption)
        assertEquals("₹0.00", v.figure)
        assertEquals("Nothing spent yet today", v.note)
    }

    @Test fun exactlyAtTheAmountIsNotOver() {
        val v = view(snap(left = 0, spentToday = 200_000))
        assertEquals("Left today", v.caption)
        assertFalse(v.over)
    }

    // ---- freshness

    @Test fun recentNumbersKeepTheNoteAndOldOnesShowTheTimeOnSmallSizes() {
        assertEquals(v(fresh).note, v(fresh).compactNote)
        val old = now - 2 * 3_600_000 // 10:00 UTC
        val v = v(old)
        assertEquals("Updated 10:00 am", v.compactNote)
        assertEquals("₹1,240.00 spent of ₹2,000.00", v.note) // 2x2 and 4x2 keep the note and add a row
        assertEquals("Updated 10:00 am", v.updatedLine)
    }

    private fun v(updated: Long) = view(snap(updated = updated))

    @Test fun clockIsLocalLowercaseWithNoLeadingZero() {
        assertEquals("Updated 2:40 pm", TodayPresenter.updatedText(Instant.parse("2026-12-17T14:40:00Z").toEpochMilli(), zone))
        assertEquals("Updated 12:05 am", TodayPresenter.updatedText(Instant.parse("2026-12-17T00:05:00Z").toEpochMilli(), zone))
        assertEquals("Updated 8:10 pm", TodayPresenter.updatedText(Instant.parse("2026-12-17T14:40:00Z").toEpochMilli(), ZoneId.of("Asia/Kolkata")))
    }

    @Test fun updatingReplacesTheUpdatedLine() {
        assertEquals("Updating…", view(snap(), TodayStatus(updating = true)).updatedLine)
    }

    // ---- states, in the privacy order

    @Test fun noDataLoadingThenRefreshThenSignedOut() {
        val none = SectionState.NoData
        assertEquals(TodayMode.LOADING, TodayPresenter.present(none, TodayStatus(loading = true), now, zone).mode)
        val plain = TodayPresenter.present(none, TodayStatus(), now, zone)
        assertEquals(TodayMode.NO_DATA, plain.mode)
        assertEquals("Open the app to refresh", plain.note)
        assertEquals(TodayMode.SIGNED_OUT, TodayPresenter.present(none, TodayStatus(signedOut = true, loading = true), now, zone).mode)
    }

    @Test fun disconnected() {
        val v = TodayPresenter.present(SectionState.Disconnected, TodayStatus(), now, zone)
        assertEquals(TodayMode.DISCONNECTED, v.mode)
        assertEquals("Not connected", v.figure)
        assertNull(v.strip)
    }

    @Test fun flagsUnknownFailsClosedBeforeAnythingElse() {
        val v = view(snap(unknown = true, hidden = false), TodayStatus(signedOut = true))
        assertEquals(TodayMode.SETUP, v.mode)
        assertEquals("••••", v.figure)
        assertEquals("Open the app once to set up", v.note)
        assertNull(v.strip)
        assertNull(v.bar)
        assertFalse(v.description.contains("1,240"))
    }

    @Test fun signedOutShowsNoFigure() {
        val v = view(snap(), TodayStatus(signedOut = true))
        assertEquals(TodayMode.SIGNED_OUT, v.mode)
        assertEquals("Open Trace to sign in again", v.note)
        assertEquals("—", v.figure)
        assertNull(v.strip)
    }

    @Test fun hideBalanceMasksEveryAmountButKeepsTheBars() {
        val v = view(snap(hidden = true, left = -34_000, spentToday = 234_000))
        assertEquals(TodayMode.MASKED, v.mode)
        assertEquals("••••", v.figure)
        assertEquals("Amounts hidden", v.note)
        assertEquals("Amounts hidden", v.compactNote)
        assertFalse(v.over)
        assertNotNull(v.bar)
        assertNotNull(v.strip)
        assertEquals("Under on 3 of 4 days", v.weekNote)
        listOf(v.caption, v.figure, v.note, v.weekNote, v.description, v.updatedLine.orEmpty()).forEach {
            assertFalse(it, it.contains("₹") || it.contains("2,340") || it.contains("340"))
        }
    }

    @Test fun hiddenNoPlanAlsoMasks() {
        val v = view(snap(hidden = true, left = null, perDay = null))
        assertEquals("••••", v.figure)
        assertEquals("Amounts hidden", v.note)
    }

    @Test fun olderThanADayIsNotDrawnMaskedOrNot() {
        for (hidden in listOf(false, true)) {
            val v = view(snap(updated = now - 25 * 3_600_000, hidden = hidden))
            assertEquals(TodayMode.REFRESH, v.mode)
            assertEquals("—", v.figure)
            assertEquals("Open the app to refresh", v.note)
            assertNull(v.strip)
        }
    }

    @Test fun aWeekFromAnEarlierDayIsNotDrawn() {
        // The phone is at 12:00 on the 17th; the figures were fetched at 11:55 yesterday-keyed, but a day behind and fetched
        // today is the time zone case below, so use two days behind for "plainly yesterday's".
        assertEquals(TodayMode.REFRESH, view(snap(key = "2026-12-15", updated = now - 60_000)).mode)
        // One day behind and fetched before the phone's midnight (the 16th at 23:00): yesterday's figures.
        assertEquals(TodayMode.REFRESH, view(snap(key = "2026-12-16", updated = Instant.parse("2026-12-16T23:00:00Z").toEpochMilli())).mode)
    }

    @Test fun aServerDayOneBehindThePhoneIsCurrentWhenFetchedAfterTheLocalMidnight() {
        // Account in a zone behind the phone's: the server still says the 16th, fetched 5 minutes ago today.
        assertEquals(TodayMode.READY, view(snap(key = "2026-12-16", updated = now - 5 * 60_000)).mode)
        // A server day ahead of the phone's is current too.
        assertEquals(TodayMode.READY, view(snap(key = "2026-12-18", updated = now - 5 * 60_000)).mode)
    }

    @Test fun aClockSetBackIsNotDrawn() {
        assertEquals(TodayMode.REFRESH, view(snap(updated = now + 25 * 3_600_000)).mode)
    }

    @Test fun localMidnightMovesTheDay() {
        // 00:30 on the 18th in Kolkata is still the 17th UTC; the stored day is the 17th (the phone's day was 17th too).
        val kolkata = ZoneId.of("Asia/Kolkata")
        val at = Instant.parse("2026-12-17T19:00:00Z").toEpochMilli() // 00:30 on the 18th in India
        val v = TodayPresenter.present(SectionState.Data(snap(updated = Instant.parse("2026-12-17T17:30:00Z").toEpochMilli())), TodayStatus(), at, kolkata) // fetched at 23:00 IST on the 17th
        assertEquals(TodayMode.REFRESH, v.mode)
    }

    // ---- words for TalkBack and the week

    @Test fun weekNoteCountsPastDaysAndTodayUnderTheAmount() {
        assertEquals("Under on 3 of 4 days", view(snap()).weekNote) // 820, 0, 2040 (over), 1240 against 2000: 3 of 4
        assertTrue(view(snap()).description.contains("This week: under on 3 of 4 days"))
    }

    @Test fun descriptionReadsTheWholeWidget() {
        val d = view(snap()).description
        assertTrue(d.startsWith("Left today. ₹760.00"))
    }

    // ---- bars

    @Test fun barsScaleToTwoThirdsAtTheAmount() {
        val strip = TodayBars.strip(week, 200_000, "2026-12-17")
        assertTrue(strip.showLine)
        assertEquals(DayBar(3, DayLook.PAST, "M"), strip.bars[0]) // 41% of the amount -> 3 of 12
        assertEquals(DayBar(0, DayLook.PAST, "T"), strip.bars[1])
        assertEquals(DayBar(8, DayLook.OVER, "W"), strip.bars[2]) // 102%: just past the line, in the expense look
        assertEquals(DayBar(5, DayLook.TODAY, "T", true), strip.bars[3])
        assertEquals(DayLook.FUTURE, strip.bars[4].look)
    }

    @Test fun aDayAtOneAndAHalfTimesOrMoreIsClipped() {
        val days = week.map { it.copy(spentMinor = 0) }.toMutableList()
        days[0] = days[0].copy(spentMinor = 300_000)
        days[1] = days[1].copy(spentMinor = 300_001)
        days[2] = days[2].copy(spentMinor = 200_000)
        val bars = TodayBars.strip(days, 200_000, "2026-12-17").bars
        assertEquals(DayLook.OVER, bars[0].look) // exactly 1.5x is not clipped
        assertEquals(DayLook.CLIPPED, bars[1].look)
        assertEquals(TodayBars.LEVELS, bars[1].level)
        assertEquals(DayLook.PAST, bars[2].look)
        assertEquals(TodayBars.LINE_LEVEL, bars[2].level) // at the amount, on the line
    }

    @Test fun noAmountScalesToTheWeeksMaxAndDrawsNoLine() {
        val strip = TodayBars.strip(week, null, "2026-12-17")
        assertFalse(strip.showLine)
        assertEquals(TodayBars.LEVELS, strip.bars[2].level)
        assertEquals(DayLook.PAST, strip.bars[2].look)
        assertEquals(DayLook.TODAY, strip.bars[3].look)
        assertEquals(0, strip.bars[1].level)
        assertEquals(DayLook.FUTURE, strip.bars[5].look)
    }

    @Test fun anEmptyWeekStaysFlat() {
        val strip = TodayBars.strip(week.map { it.copy(spentMinor = 0) }, null, "2026-12-17")
        assertTrue(strip.bars.all { it.level == 0 })
    }

    @Test fun thinBarSharesAndSizes() {
        assertEquals(TodayBar(0, false), TodayBars.today(200_000, 200_000))
        assertEquals(TodayBar(50, false), TodayBars.today(200_000, 100_000))
        assertEquals(TodayBar(100, false), TodayBars.today(200_000, 0)) // used up, not past
        assertEquals(TodayBar(100, true), TodayBars.today(200_000, -1))
        assertNull(TodayBars.today(null, null))
        assertNull(TodayBars.underDays(week, null))
    }

    @Test fun sizesFollowTheBreakpoints() {
        assertEquals(TodaySize.SMALL, WidgetSizing.todaySize(110, 96))
        assertEquals(TodaySize.SQUARE, WidgetSizing.todaySize(110, 190))
        assertEquals(TodaySize.WIDE, WidgetSizing.todaySize(250, 96))
        assertEquals(TodaySize.WIDE_TALL, WidgetSizing.todaySize(250, 190))
        assertFalse(WidgetSizing.todayShowsBar(0))
        assertTrue(WidgetSizing.todayShowsBar(92))
        assertFalse(WidgetSizing.todayShowsBar(91))
        assertFalse(WidgetSizing.todayShowsBar(60))
    }

    @Test fun midnightJobIsAMinutePastLocalMidnight() {
        val at = Instant.parse("2026-12-17T23:30:00Z").toEpochMilli()
        assertEquals(31 * 60_000L, TodayScheduler.untilNextMidnight(at, zone))
        val kolkata = ZoneId.of("Asia/Kolkata")
        assertEquals((13 * 60 + 2) * 60_000L, TodayScheduler.untilNextMidnight(Instant.parse("2026-12-17T05:29:00Z").toEpochMilli(), kolkata))
    }
}
