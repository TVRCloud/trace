package app.trace.money.widget

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.Instant
import java.time.ZoneOffset

/**
 * The golden cases in `test/fixtures/widget_snapshots/` are asserted here and, with the same files, by
 * `test/widget_snapshots_fixtures_test.dart`: the background refresh and the app must write the same widget numbers
 * for the same server answers. Run from `android/app`, so the files are two levels up.
 */
class WidgetBuilderFixturesTest {
    private val dir = File("../../test/fixtures/widget_snapshots")

    private fun cases(): List<JSONObject> {
        val files = dir.listFiles { f -> f.name.endsWith(".json") }?.sortedBy { it.name }.orEmpty()
        assertTrue("fixtures not found in ${dir.absolutePath}", files.size >= 21)
        return files.map { JSONObject(it.readText()) }
    }

    private fun JSONObject.long(key: String): Long? = if (isNull(key)) null else getLong(key)

    @Test fun everyFixtureMatches() {
        for (c in cases()) {
            val name = c.getString("name")
            val zone = ZoneOffset.UTC
            val body = JSONObject().put("success", true).put("data", c.getJSONObject("home")).toString()
            val home = WidgetParsers.home(body, zone)
            assertNotNull("$name: home unreadable", home)
            val at = Instant.ofEpochMilli(c.getLong("nowMillis"))
            val currency = c.getString("currency")
            val hidden = c.getBoolean("hidden")
            val expected = c.getJSONObject("expected")

            val left = WidgetBuilder.left(home!!, at, currency, hidden, zone)
            val el = expected.getJSONObject("left")
            assertEquals(name, el.long("leftTodayMinor"), left.leftTodayMinor)
            assertEquals(name, el.long("dailyLimitMinor"), left.dailyLimitMinor)
            assertEquals(name, el.getLong("spentMonthMinor"), left.spentMonthMinor)
            assertEquals(name, el.getString("currencyCode"), left.currency)
            assertEquals(name, el.getInt("currencyExponent"), left.exponent)
            assertEquals(name, el.getInt("alertAtPercent"), left.alertAtPercent)
            assertEquals(name, el.getLong("updatedAtMillis"), left.updatedAtMillis)
            assertEquals(name, el.getString("dayKey"), left.dayKey)
            assertEquals(name, el.getBoolean("hidden"), left.hidden)

            val recent = WidgetBuilder.recent(home, at, currency, hidden, zone)
            val er = expected.getJSONObject("recent")
            val rows = er.getJSONArray("rows")
            assertEquals("$name: row count", rows.length(), recent.rows.size)
            for (i in 0 until rows.length()) {
                val r = rows.getJSONObject(i)
                val got = recent.rows[i]
                assertEquals("$name row $i", RecentRow(r.getString("title"), r.getString("category"), r.getString("dayKey"), r.getLong("amountMinor"), r.getString("kind")), got)
            }
            assertEquals(name, er.getString("currencyCode"), recent.currency)
            assertEquals(name, er.getInt("currencyExponent"), recent.exponent)
            assertEquals(name, er.getLong("updatedAtMillis"), recent.updatedAtMillis)
            assertEquals(name, er.getBoolean("hidden"), recent.hidden)

            // Some cases carry the stats answer's `daily` (the last-days strip) and how many transactions Home was asked for.
            val daily = if (c.has("statsDaily")) {
                WidgetParsers.statsDaily(JSONObject().put("success", true).put("data", JSONObject().put("daily", c.getJSONArray("statsDaily"))).toString())
            } else {
                null
            }
            val month = WidgetBuilder.month(home, at, currency, hidden, zone, asked = c.optInt("asked", 8), dailyExpense = daily)
            val em = expected.getJSONObject("month")
            assertEquals(name, em.long("spentTodayMinor"), month.spentTodayMinor)
            assertEquals(name, em.getLong("spentMonthMinor"), month.spentMonthMinor)
            assertEquals(name, em.getString("currencyCode"), month.currency)
            assertEquals(name, em.getInt("currencyExponent"), month.exponent)
            assertEquals(name, em.getLong("updatedAtMillis"), month.updatedAtMillis)
            assertEquals(name, em.getString("dayKey"), month.dayKey)
            assertEquals(name, em.getString("monthKey"), month.monthKey)
            assertEquals(name, em.getBoolean("hidden"), month.hidden)
            assertEquals(name, em.long("leftTodayMinor"), month.leftTodayMinor)
            assertEquals(name, em.long("dailyLimitMinor"), month.dailyLimitMinor)
            assertEquals(name, em.getInt("alertAtPercent"), month.alertAtPercent)
            assertEquals(name, em.getBoolean("rowsComplete"), month.rowsComplete)
            val mrows = em.getJSONArray("rows")
            assertEquals("$name: spent rows", (0 until mrows.length()).map { i ->
                mrows.getJSONObject(i).let { MonthRow(it.getString("title"), it.getString("category"), it.getLong("amountMinor")) }
            }, month.rows)
            val mweek = em.getJSONArray("week")
            assertEquals("$name: week", (0 until mweek.length()).map { mweek.getLong(it) }, month.week)
        }
    }

    @Test fun bareDateTimesAreLocalLikeDart() {
        val zone = java.time.ZoneId.of("Asia/Kolkata")
        assertEquals(Instant.parse("2026-10-25T06:30:00Z"), WidgetParsers.parseInstant("2026-10-25T12:00:00", zone))
        assertEquals(Instant.parse("2026-10-25T12:00:00Z"), WidgetParsers.parseInstant("2026-10-25T17:30:00+05:30", zone))
        assertNull(WidgetParsers.parseInstant("not a date", zone))
    }

    @Test fun anUnreadableHomeAnswerIsNotUsed() {
        val zone = ZoneOffset.UTC
        assertNull(WidgetParsers.home(null, zone))
        assertNull(WidgetParsers.home("{", zone))
        assertNull(WidgetParsers.home("""{"success":false,"data":{}}""", zone))
        assertNull(WidgetParsers.home("""{"success":true,"data":{"latest":[{"type":"expense","amount":1}]}}""", zone))
    }
}
