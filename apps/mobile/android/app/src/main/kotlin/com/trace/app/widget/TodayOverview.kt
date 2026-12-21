package com.trace.app.widget

import org.json.JSONArray
import org.json.JSONObject

/**
 * Picks the Today figures out of `GET /api/overview`, the same way Home does (the Dart side does the same in
 * `lib/core/widget_sync.dart`; both are checked against `test/fixtures/widget_today_overview.json`):
 *
 *  - with a plan: the daily limit's own figures when the plan uses one, else the plan's `leftToday` and `perDay`;
 *  - with no plan: the daily limit's, if there is one; else both null;
 *  - spent today is `perDay - leftToday` when both are known, else today's entry of `week.days` (0 when missing).
 *
 * The overview carries no currency, so [parse] marks the result INR with two digits: the caller replaces them with the
 * base currency it remembers. Returns null for a body that is not an overview.
 */
object TodayOverview {
    fun parse(json: String, nowMillis: Long, hidden: Boolean): TodaySnapshot? = try {
        parseObject(JSONObject(json), nowMillis, hidden)
    } catch (_: Exception) {
        null
    }

    private fun parseObject(o: JSONObject, nowMillis: Long, hidden: Boolean): TodaySnapshot? {
        val today = o.optString("today", "")
        val weekDays = o.optJSONObject("week")?.optJSONArray("days") ?: return null
        val month = o.optJSONObject("month") ?: return null
        if (today.isEmpty() || !month.has("spent")) return null
        val limits = o.optJSONObject("limits")
        val daily = limits?.optJSONObject("daily")
        val plan = o.optJSONObject("plan")

        val left: Long?
        val perDay: Long?
        if (plan != null) {
            val own = if (plan.optBoolean("usesDailyLimit", false)) daily else null
            left = own?.longOrNull("left") ?: plan.longOrNull("leftToday")
            perDay = own?.longOrNull("limit") ?: plan.longOrNull("perDay")
        } else if (daily != null) {
            left = daily.longOrNull("left")
            perDay = daily.longOrNull("limit")
        } else {
            left = null
            perDay = null
        }
        val week = days(weekDays)
        if (week.size != 7) return null
        val spentToday = if (left != null && perDay != null) perDay - left else week.firstOrNull { it.date == today }?.spentMinor ?: 0L
        return TodaySnapshot(
            leftTodayMinor = left,
            perDayMinor = perDay,
            spentTodayMinor = spentToday,
            spentMonthMinor = month.getLong("spent"),
            week = week,
            todayKey = today,
            currency = "INR",
            exponent = 2,
            updatedAtMillis = nowMillis,
            hidden = hidden,
        )
    }

    private fun days(a: JSONArray): List<TodayDay> = (0 until a.length()).map {
        val d = a.getJSONObject(it)
        TodayDay(d.getString("date"), d.optLong("spent", 0L), d.optBoolean("future", false))
    }

    private fun JSONObject.longOrNull(key: String): Long? = if (isNull(key)) null else getLong(key)
}
