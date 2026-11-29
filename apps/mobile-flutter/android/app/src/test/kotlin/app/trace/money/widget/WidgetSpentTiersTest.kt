package app.trace.money.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

/** The Spent widget's taller layouts: what each says (presenter), when each is chosen (sizing) and how its data is built. All figures are invented. */
class WidgetSpentTiersTest {
    private val now = 1_800_000_000_000L
    private val today = LocalDate.of(2026, 10, 25)
    private val rows = listOf(MonthRow("Corner Cafe", "Food", 32_000), MonthRow("Metro card", "Transport", 28_000), MonthRow("Tea stall", "Tea stall", 2_000))

    private fun snap(
        spentToday: Long? = 62_000, left: Long? = 38_000, limit: Long? = 100_000, alertAt: Int = 80,
        rows: List<MonthRow> = this.rows, complete: Boolean = true, week: List<Long> = listOf(50, 80, 20, 100, 60, 0, 62).map { it * 1000L },
        hidden: Boolean = false, unknown: Boolean = false, day: String = "2026-10-25", updated: Long = now,
    ) = MonthSnapshot(
        spentToday, 4_567_800, "INR", 2, updated, day, "2026-10", hidden, unknown,
        left, limit, alertAt, rows, complete, week,
    )

    private fun view(s: MonthSnapshot, at: Long = now, day: LocalDate = today) = MonthPresenter.present(SectionState.Data(s), at, day)

    // ---- what it says

    @Test fun leftTodayShowsUnderTheLimitWithTheSameBarRulesAsLeftToday() {
        val v = view(snap())
        assertEquals("₹380.00 left today", v.left!!.line)
        assertEquals("of ₹1,000.00 a day", v.left!!.of)
        assertEquals(62, v.left!!.percent)
        assertEquals(BarLevel.OK, v.left!!.level)
        assertEquals(BarLevel.WARN, view(snap(left = 20_000)).left!!.level) // 80% used: amber from the alert level
        assertEquals(BarLevel.OVER, view(snap(left = 0)).left!!.level)
        val over = view(snap(left = -4_000)).left!!
        assertEquals("Over by ₹40.00", over.line)
        assertEquals(100, over.percent)
        assertEquals(BarLevel.OVER, over.level)
        // the same rule object Left today uses
        assertEquals(LimitBar.level(100_000, 20_000, 80), view(snap(left = 20_000)).left!!.level)
    }

    @Test fun noDailyLimitMeansNoBarAndTheRoomGoesToTheExpenses() {
        val v = view(snap(left = null, limit = null))
        assertNull(v.left)
        assertEquals(3, v.rows.size)
        assertNull(view(snap(left = 10, limit = 0)).left) // a zero limit has no bar
    }

    @Test fun onANewDayAllOfTheLimitIsLeftAndTheOldRowsAndStripAreGone() {
        val v = view(snap(day = "2026-10-24"))
        assertEquals("₹1,000.00 left today", v.left!!.line)
        assertEquals("₹0.00", v.figure)
        assertTrue(v.rows.isEmpty())
        assertEquals(MonthPresenter.NOTHING_TODAY, v.rowsMessage)
        assertTrue(v.week.isEmpty())
    }

    @Test fun biggestOnlyWhenTheListIsKnownToBeComplete() {
        assertEquals("Biggest today", view(snap(complete = true)).rowsLabel)
        assertEquals("Latest today", view(snap(complete = false)).rowsLabel)
        // category is not repeated when it is the title
        assertEquals(listOf("Food", "Transport", ""), view(snap()).rows.map { it.subtitle })
        assertEquals(listOf("₹320.00", "₹280.00", "₹20.00"), view(snap()).rows.map { it.amount })
    }

    @Test fun anEmptyListSaysNothingSpentOnlyWhenItIsCertain() {
        val certain = view(snap(spentToday = 0, left = 100_000, rows = emptyList(), complete = true))
        assertEquals("Nothing spent today", certain.rowsMessage)
        assertEquals("₹0.00", certain.figure)
        assertEquals("₹45,678.00 this month", certain.note) // the month is still shown
        // may be incomplete: an empty list could be wrong, so it says nothing
        assertEquals("", view(snap(rows = emptyList(), complete = false)).rowsMessage)
        // Home says money was spent but no expense row is in the answer: say nothing, not "nothing spent"
        assertEquals("", view(snap(spentToday = 5_000, rows = emptyList(), complete = true)).rowsMessage)
    }

    @Test fun theStripIsShapeAndTodayIsTheLastBar() {
        val v = view(snap())
        assertEquals(7, v.week.size)
        assertEquals(listOf(5, 8, 2, 10, 6, 0, 7), v.week.map { it.level })
        assertEquals(listOf(false, false, false, false, false, false, true), v.week.map { it.today })
        // 2026-10-25 is a Sunday: the labels end on it
        assertEquals(listOf("M", "T", "W", "T", "F", "S", "S"), v.week.map { it.label })
        assertTrue(view(snap(week = emptyList())).week.isEmpty())
        assertTrue(view(snap(week = listOf(1000))).week.isEmpty()) // one day is not a trend
        assertEquals(listOf(0, 0), view(snap(week = listOf(0, 0))).week.map { it.level })
    }

    @Test fun hideBalanceKeepsMerchantsAndShapesButNoAmountAnywhere() {
        val v = view(snap(hidden = true))
        assertEquals(WidgetMode.MASKED, v.mode)
        assertEquals(WidgetPrivacy.MASK, v.figure)
        assertEquals(listOf("Corner Cafe", "Metro card", "Tea stall"), v.rows.map { it.title })
        assertEquals(listOf("••••", "••••", "••••"), v.rows.map { it.amount })
        assertEquals("Left today ••••", v.left!!.line)
        assertEquals("", v.left!!.of)
        assertEquals(7, v.week.size)
        val spoken = listOf(v.description, v.more, v.left!!.description) + v.rows.map { it.description }
        for (text in spoken) assertFalse("amount leaked: $text", Regex("[0-9]{2,}").containsMatchIn(text.replace("7", "")))
        assertFalse(v.note.contains("₹"))
    }

    @Test fun neverToldFlagsStaleAndDisconnectedDrawNoFigureOrRow() {
        for (v in listOf(view(snap(unknown = true)), view(snap(updated = now - 25 * 3600_000L)))) {
            assertNull(v.left)
            assertTrue(v.rows.isEmpty())
            assertEquals("", v.rowsMessage)
            assertTrue(v.week.isEmpty())
        }
        assertEquals("Open the app once to set up", view(snap(unknown = true)).note)
        assertEquals("Open the app to refresh", view(snap(updated = now - 25 * 3600_000L)).note)
        val gone = MonthPresenter.present(SectionState.Disconnected, now, today)
        assertEquals(WidgetMode.DISCONNECTED, gone.mode)
        assertNull(gone.left)
        assertTrue(gone.rows.isEmpty())
    }

    @Test fun staleNumbersWithHideBalanceOnDrawNothingButTheMask() {
        val v = view(snap(hidden = true, updated = now - 25 * 3600_000L))
        assertEquals(WidgetPrivacy.MASK, v.figure)
        assertNull(v.left)
        assertTrue(v.rows.isEmpty())
        assertTrue(v.week.isEmpty())
    }

    @Test fun talkBackHearsTheLeftLineAndTheFirstExpenses() {
        val more = view(snap()).more
        assertTrue(more.startsWith("₹380.00 left today, of ₹1,000.00 a day. Biggest today: Corner Cafe, ₹320.00; Metro card"))
    }

    // ---- when each layout is chosen

    @Test fun tiersFromTheRoomTheLauncherGives() {
        assertEquals(SpentTier.ONE, WidgetSizing.spentTier(110, 96))
        assertEquals(SpentTier.ONE, WidgetSizing.spentTier(400, 149)) // wide but one row: the small layout, never stretched
        assertEquals(SpentTier.TWO, WidgetSizing.spentTier(180, 150))
        assertEquals(SpentTier.TWO, WidgetSizing.spentTier(249, 300))
        assertEquals(SpentTier.THREE, WidgetSizing.spentTier(250, 150))
        assertEquals(SpentTier.THREE, WidgetSizing.spentTier(400, 359))
        assertEquals(SpentTier.FOUR, WidgetSizing.spentTier(250, 360))
        assertEquals(SpentTier.FOUR, WidgetSizing.spentTier(110, 400)) // a tall narrow widget is the largest layout too
        assertEquals(SpentTier.FOUR, WidgetSizing.spentTier(300, 2000)) // any height
    }

    @Test fun largeTextTakesTheRoomOutOfTheHeight() {
        assertEquals(SpentTier.TWO, WidgetSizing.spentTier(180, 210, 1f))
        assertEquals(SpentTier.ONE, WidgetSizing.spentTier(180, 210, 2f)) // 105dp of room at 200%
        assertEquals(SpentTier.TWO, WidgetSizing.spentTier(180, 400, 2f))
        assertEquals(SpentTier.TWO, WidgetSizing.spentTier(180, 150, 0.85f)) // smaller text never adds room: same as 100%
        assertEquals(SpentTier.ONE, WidgetSizing.spentTier(180, 149, 0.85f))
    }

    @Test fun howManyExpensesAStackedLayoutHasRoomFor() {
        assertEquals(2, WidgetSizing.spentRows(SpentTier.TWO, 150))
        assertEquals(3, WidgetSizing.spentRows(SpentTier.TWO, 210))
        assertEquals(4, WidgetSizing.spentRows(SpentTier.TWO, 300))
        assertEquals(3, WidgetSizing.spentRows(SpentTier.THREE, 150))
        assertEquals(4, WidgetSizing.spentRows(SpentTier.THREE, 210))
        assertEquals(5, WidgetSizing.spentRows(SpentTier.THREE, 300))
        assertEquals(2, WidgetSizing.spentRows(SpentTier.TWO, 300, 2f)) // 150dp of room at 200%
        assertEquals(0, WidgetSizing.spentRows(SpentTier.FOUR, 800)) // the largest one lists with a scrolling list
    }

    // ---- how its data is built (the Dart twin is asserted with the same fixtures)

    private val zone = ZoneOffset.UTC
    private val at = Instant.parse("2026-10-25T12:00:00Z")

    private fun txn(type: String, amount: Long, category: String, description: String, date: String, recurring: Boolean = false) =
        HomeTxn(type, amount, category, description, Instant.parse(date), recurring)

    private fun home(vararg latest: HomeTxn, exclude: List<String> = emptyList()) = HomeInput(
        123_400, latest.toList(),
        HomeLimit(false, 80, 100_000, 60_000, 40_000, exclude),
    )

    @Test fun todaysRowsAreExpensesOfTheLocalDayWithoutTransfersRecurringOrExcludedCategories() {
        val h = home(
            txn("expense", -2_000, "food", "Tea stall", "2026-10-25T10:00:00Z"),
            txn("transfer", 50_000, "other", "", "2026-10-25T09:00:00Z"),
            txn("income", 90_000, "salary", "Pay", "2026-10-25T08:30:00Z"),
            txn("expense", -9_000, "bills", "Rent", "2026-10-25T08:00:00Z", recurring = true),
            txn("expense", -7_000, "tax", "Fee", "2026-10-25T07:00:00Z"),
            txn("expense", -4_000, "food", "", "2026-10-25T06:00:00Z"),
            txn("expense", -3_000, "food", "Old", "2026-10-24T20:00:00Z"),
        )
        val (rows, complete) = WidgetBuilder.todayRows(h.copy(limit = h.limit!!.copy(excludeCategories = listOf("tax"))), at, zone, 8)
        assertEquals(listOf("Food", "Tea stall"), rows.map { it.title }) // biggest first; the empty description falls back to the category
        assertEquals(listOf(4_000L, 2_000L), rows.map { it.amountMinor })
        assertTrue(complete)
    }

    @Test fun aCutListIsLatestNotBiggest() {
        val eight = (1..8).map { txn("expense", -(it * 100L), "food", "Shop $it", "2026-10-25T${10 + it}:00:00Z".replace("T1", "T1")) }
        val (rows, complete) = WidgetBuilder.todayRows(home(*eight.toTypedArray()), at, zone, 8)
        assertFalse("all eight are today: there may be more", complete)
        assertEquals(eight.map { it.amount.let { a -> -a } }, rows.map { it.amountMinor }) // newest first, as Home sent them
        // one from yesterday in the answer proves nothing of today is cut off
        val withOld = eight.take(7) + txn("expense", -100, "food", "Old", "2026-10-24T10:00:00Z")
        assertTrue(WidgetBuilder.todayRows(home(*withOld.toTypedArray()), at, zone, 8).second)
        // fewer than asked is everything there is
        assertTrue(WidgetBuilder.todayRows(home(*eight.take(3).toTypedArray()), at, zone, 8).second)
        // asked unknown (0): only an older row proves it
        assertFalse(WidgetBuilder.todayRows(home(*eight.take(3).toTypedArray()), at, zone, 0).second)
    }

    @Test fun biggestFirstKeepsHomesOrderForEqualAmountsAndCapsAtTwenty() {
        val tied = listOf(
            txn("expense", -500, "food", "First", "2026-10-25T11:00:00Z"),
            txn("expense", -500, "food", "Second", "2026-10-25T10:00:00Z"),
            txn("expense", -900, "food", "Big", "2026-10-25T09:00:00Z"),
        )
        assertEquals(listOf("Big", "First", "Second"), WidgetBuilder.todayRows(home(*tied.toTypedArray()), at, zone, 20).first.map { it.title })
        val many = (1..25).map { txn("expense", -(it * 10L), "food", "S$it", "2026-10-25T10:00:00Z") }
        assertEquals(MonthSnapshot.MAX_ROWS, WidgetBuilder.todayRows(home(*many.toTypedArray()), at, zone, 30).first.size)
    }

    @Test fun theLastDaysAreTheMonthSoFarUpToSevenAndOnlyWhenTheAnswerReachesToday() {
        val daily = (1..31).map { it * 100L }
        assertEquals(listOf(1_900L, 2_000L, 2_100L, 2_200L, 2_300L, 2_400L, 2_500L), WidgetBuilder.week(daily, at, zone))
        val third = Instant.parse("2026-10-03T12:00:00Z")
        assertEquals(listOf(100L, 200L, 300L), WidgetBuilder.week(daily, third, zone)) // the month so far, not days of the month before
        assertTrue(WidgetBuilder.week(daily.take(10), at, zone).isEmpty()) // an answer that stops before today
        assertTrue(WidgetBuilder.week(null, at, zone).isEmpty())
        assertEquals(listOf(0L), WidgetBuilder.week(listOf(-5L), Instant.parse("2026-10-01T12:00:00Z"), zone)) // never negative
    }

    @Test fun monthBuildsLeftTodayFromTheSameLimitRulesAsLeftToday() {
        val s = WidgetBuilder.month(home(), at, "INR", false, zone)
        assertEquals(60_000L, s.leftTodayMinor)
        assertEquals(100_000L, s.dailyLimitMinor)
        assertEquals(40_000L, s.spentTodayMinor) // the server's figure, not a sum of rows
        val paused = home().copy(limit = home().limit!!.copy(paused = true))
        assertNull(WidgetBuilder.month(paused, at, "INR", false, zone).leftTodayMinor)
        assertNull(WidgetBuilder.month(paused, at, "INR", false, zone).dailyLimitMinor)
        assertEquals(80, WidgetBuilder.month(home().copy(limit = null), at, "INR", false, zone).alertAtPercent)
    }

    @Test fun statsDailyReadsEachDayOfTheMonth() {
        val body = """{"success":true,"data":{"daily":[{"day":1,"income":0,"expense":300},{"day":3,"expense":50},{"day":2}]}}"""
        assertEquals(listOf(300L, 0L, 50L), WidgetParsers.statsDaily(body))
        assertNull(WidgetParsers.statsDaily("""{"success":true,"data":{}}"""))
        assertNull(WidgetParsers.statsDaily("nope"))
    }

    // ---- the snapshot codec

    @Test fun theSnapshotKeepsRowsWithOddCharactersAndTheStrip() {
        val s = snap(rows = listOf(MonthRow("Café | “Déjà”\nvu", "Food & drink", 1_234)), week = listOf(1, 2, 3))
        assertEquals(s, MonthSnapshot.decode(s.encode()))
        val none = snap(left = null, limit = null, rows = emptyList(), week = emptyList(), complete = false)
        assertEquals(none, MonthSnapshot.decode(none.encode()))
        assertNull(MonthSnapshot.decode(s.encode().replace("m4|", "m3|"))) // an older copy reads as no data
        assertNull(MonthSnapshot.decode(s.encode().replace("1,2,3", "1,2,-3")))
        assertNull(MonthSnapshot.decode(s.encode() + "\nx|y")) // a row with the wrong number of fields
    }
}
