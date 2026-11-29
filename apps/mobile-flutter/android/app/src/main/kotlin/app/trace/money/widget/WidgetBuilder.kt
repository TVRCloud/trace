package app.trace.money.widget

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.YearMonth
import java.time.ZoneId

/** One of Home's newest transactions, reduced to what the Recent activity widget needs. */
data class HomeTxn(val type: String, val amount: Long, val category: String, val description: String, val date: Instant, val recurring: Boolean = false)

/** The part of Home's `spendLimit` the Left today widget reads. */
data class HomeLimit(
    val paused: Boolean,
    val alertAt: Int,
    val todayLimit: Long?,
    val todayLeft: Long?,
    val todaySpent: Long,
    val excludeCategories: List<String> = emptyList(),
)

/** What `GET /api/integrations/home` told us, reduced to what the widgets need. */
data class HomeInput(val expenseMonth: Long, val latest: List<HomeTxn>, val limit: HomeLimit?)

/**
 * Builds the three widget snapshots from the server's answers. This is the Kotlin twin of `buildWidgetData`,
 * `buildRecentData` and `buildMonthData` in `lib/core/widget_sync.dart` (and of `HomeData`, `SpendLimit` and
 * `LimitBar` parsing): the app and the background refresh must write the same numbers for the same answers. The
 * shared golden fixtures in `test/fixtures/widget_snapshots/` are asserted by a Dart test and a Kotlin test, so a
 * change to one side that is not made on the other fails a build. No Android types, so JVM tests cover it.
 */
object WidgetBuilder {
    const val MAX_RECENT_ROWS = 8

    /** How many newest transactions a large Spent widget asks Home for (the app's own request asks for the same). */
    const val MAX_SPENT_ROWS = 20

    /** Digits after the point, as `currencyExponent` in `lib/core/money.dart`. */
    fun exponent(code: String): Int = when (code.uppercase()) {
        "JPY", "KRW", "VND", "CLP" -> 0
        "KWD", "BHD", "OMR", "JOD" -> 3
        else -> 2
    }

    fun dayKey(at: Instant, zone: ZoneId): String = at.atZone(zone).toLocalDate().toString()

    fun monthKey(at: Instant, zone: ZoneId): String = YearMonth.from(at.atZone(zone)).toString()

    /** "food" -> "Food", "personal_care" -> "Personal care" (`categoryLabel` in `lib/core/category_style.dart`). */
    fun categoryLabel(category: String): String {
        val c = category.trim().replace('_', ' ')
        return if (c.isEmpty()) "Other" else c.substring(0, 1).uppercase() + c.substring(1)
    }

    /** A merchant or, without one, the category; "Transfer" for a transfer; at most 40 characters. */
    fun rowTitle(t: HomeTxn): String {
        if (t.type == "transfer") return "Transfer"
        val d = t.description.trim()
        val text = if (d.isNotEmpty()) d else categoryLabel(t.category)
        return if (text.length > 40) text.substring(0, 40) else text
    }

    fun left(home: HomeInput, fetchedAt: Instant, currency: String, hidden: Boolean, zone: ZoneId, flagsUnknown: Boolean = false): WidgetSnapshot {
        val limit = home.limit
        val daily = limit != null && !limit.paused && limit.todayLimit != null
        val left = if (daily) limit?.todayLeft else null
        return WidgetSnapshot(
            leftTodayMinor = left,
            dailyLimitMinor = if (left == null) null else limit?.todayLimit,
            spentMonthMinor = home.expenseMonth,
            currency = currency.uppercase(),
            exponent = exponent(currency),
            alertAtPercent = (limit?.alertAt ?: 80).coerceIn(1, 100),
            updatedAtMillis = fetchedAt.toEpochMilli(),
            dayKey = dayKey(fetchedAt, zone),
            hidden = hidden,
            flagsUnknown = flagsUnknown,
        )
    }

    fun recent(home: HomeInput, fetchedAt: Instant, currency: String, hidden: Boolean, zone: ZoneId, flagsUnknown: Boolean = false): RecentSnapshot {
        fun title(t: HomeTxn): String = rowTitle(t)
        return RecentSnapshot(
            rows = home.latest.take(MAX_RECENT_ROWS).map {
                RecentRow(
                    title = title(it),
                    category = if (it.type == "transfer") "Transfer" else categoryLabel(it.category),
                    dayKey = dayKey(it.date, zone),
                    amountMinor = Math.abs(it.amount),
                    kind = if (it.type == "income" || it.type == "transfer") it.type else "expense",
                )
            },
            currency = currency.uppercase(),
            exponent = exponent(currency),
            updatedAtMillis = fetchedAt.toEpochMilli(),
            hidden = hidden,
            flagsUnknown = flagsUnknown,
        )
    }

    /**
     * Today's expenses out of Home's newest transactions: what "spent today" counts (expenses, no recurring payments, no
     * excluded categories, never transfers) on the phone's local day, at most [MonthSnapshot.MAX_ROWS]. [asked] is how
     * many transactions the request asked for: the list is complete (all of today's) when Home returned fewer than
     * that, or when one of them is from an earlier day; only then is it sorted biggest first (a cut list in that order
     * would be a wrong "biggest"), else it stays newest first. Second value: complete.
     */
    fun todayRows(home: HomeInput, fetchedAt: Instant, zone: ZoneId, asked: Int): Pair<List<MonthRow>, Boolean> {
        val today = dayKey(fetchedAt, zone)
        val excluded = home.limit?.excludeCategories.orEmpty()
        val complete = home.latest.size < asked || home.latest.any { dayKey(it.date, zone) < today }
        val rows = home.latest
            .filter { it.type == "expense" && !it.recurring && it.category !in excluded && dayKey(it.date, zone) == today }
            .map { MonthRow(rowTitle(it), categoryLabel(it.category), Math.abs(it.amount)) }
        val ordered = if (complete) rows.withIndex().sortedWith(compareBy({ -it.value.amountMinor }, { it.index })).map { it.value } else rows
        return ordered.take(MonthSnapshot.MAX_ROWS) to complete
    }

    /**
     * The last days of this month up to today (oldest first, at most 7): the expense of each from a stats answer's
     * `daily` ([dailyExpense][0] is day 1). Empty when there is no answer or it does not reach today. Days of the
     * month before are not asked for: the strip is the month so far, shorter in its first days.
     */
    fun week(dailyExpense: List<Long>?, fetchedAt: Instant, zone: ZoneId): List<Long> {
        val day = fetchedAt.atZone(zone).dayOfMonth
        if (dailyExpense == null || dailyExpense.size < day) return emptyList()
        return dailyExpense.subList(maxOf(0, day - MonthSnapshot.MAX_WEEK), day).map { it.coerceAtLeast(0) }
    }

    /** The Spent widget: today's spending is Home's `spendLimit.today.spent` (null with no `spendLimit`), the month's is `stats.expense`. */
    fun month(
        home: HomeInput,
        fetchedAt: Instant,
        currency: String,
        hidden: Boolean,
        zone: ZoneId,
        flagsUnknown: Boolean = false,
        asked: Int = MAX_RECENT_ROWS,
        dailyExpense: List<Long>? = null,
    ): MonthSnapshot {
        val limit = home.limit
        val daily = limit != null && !limit.paused && limit.todayLimit != null
        val left = if (daily) limit?.todayLeft else null
        val (rows, complete) = todayRows(home, fetchedAt, zone, asked)
        return MonthSnapshot(
            spentTodayMinor = limit?.todaySpent,
            spentMonthMinor = home.expenseMonth,
            currency = currency.uppercase(),
            exponent = exponent(currency),
            updatedAtMillis = fetchedAt.toEpochMilli(),
            dayKey = dayKey(fetchedAt, zone),
            monthKey = monthKey(fetchedAt, zone),
            hidden = hidden,
            flagsUnknown = flagsUnknown,
            leftTodayMinor = left,
            dailyLimitMinor = if (left == null) null else limit?.todayLimit,
            alertAtPercent = (limit?.alertAt ?: 80).coerceIn(1, 100),
            rows = rows,
            rowsComplete = complete,
            week = week(dailyExpense, fetchedAt, zone),
        )
    }
}

/** Reads the server's JSON the way the Dart models do (same defaults, same rounding). Null when a row is unreadable. */
object WidgetParsers {
    /** `data` of the home envelope, or null when the body is not the expected envelope. */
    fun home(body: String?, zone: ZoneId): HomeInput? {
        val data = envelope(body)?.optJSONObject("data") ?: return null
        return try {
            val stats = data.optJSONObject("stats")
            val latest = data.optJSONArray("latest") ?: JSONArray()
            val limit = data.optJSONObject("spendLimit")?.let { l ->
                val settings = l.optJSONObject("settings")
                val today = l.optJSONObject("today")
                HomeLimit(
                    paused = l.opt("paused") == true,
                    alertAt = round(settings?.opt("alertAt"))?.toInt() ?: 80,
                    todayLimit = round(today?.opt("limit")),
                    todayLeft = round(today?.opt("left")),
                    todaySpent = round(today?.opt("spent")) ?: 0L,
                    excludeCategories = settings?.optJSONArray("excludeCategories")?.let { a -> (0 until a.length()).mapNotNull { a.optString(it).takeIf { c -> c.isNotEmpty() } } }.orEmpty(),
                )
            }
            HomeInput(
                // The app's model cuts to a whole number (`toInt`), unlike the spend limit figures, which round.
                expenseMonth = (stats?.opt("expense") as? Number)?.toLong() ?: 0L,
                latest = (0 until latest.length()).map { i ->
                    val o = latest.optJSONObject(i) ?: return null
                    HomeTxn(
                        type = o.optString("type", ""),
                        amount = (o.opt("amount") as? Number)?.toLong() ?: return null,
                        category = (o.opt("category") as? String) ?: "other",
                        description = (o.opt("description") as? String) ?: "",
                        date = parseInstant((o.opt("date") as? String) ?: return null, zone) ?: return null,
                        recurring = (o.opt("recurringId") as? String)?.isNotEmpty() == true,
                    )
                },
                limit = limit,
            )
        } catch (_: Exception) {
            null
        }
    }

    /** Each day's expense of a stats answer's month (`daily`, index 0 is day 1), or null when it is not one. */
    fun statsDaily(body: String?): List<Long>? {
        val data = envelope(body)?.optJSONObject("data") ?: return null
        val daily = data.optJSONArray("daily") ?: return null
        return try {
            val out = MutableList(daily.length().coerceAtLeast(31)) { 0L }
            var top = 0
            for (i in 0 until daily.length()) {
                val d = daily.optJSONObject(i) ?: continue
                val day = (d.opt("day") as? Number)?.toInt() ?: continue
                if (day !in 1..31) continue
                out[day - 1] = (d.opt("expense") as? Number)?.toLong() ?: 0L
                if (day > top) top = day
            }
            out.subList(0, top)
        } catch (_: Exception) {
            null
        }
    }

    /** The base currency code from `GET /currencies`, or null. */
    fun baseCurrency(body: String?): String? {
        val base = envelope(body)?.optJSONObject("data")?.opt("base") as? String ?: return null
        return base.takeIf { it.isNotEmpty() }?.uppercase()
    }

    private fun envelope(body: String?): JSONObject? {
        if (body.isNullOrBlank()) return null
        return try {
            JSONObject(body).takeIf { it.opt("success") == true && it.has("data") }
        } catch (_: Exception) {
            null
        }
    }

    /** Dart's `num.round()`: half away from zero. Null when the value is not a number. */
    private fun round(v: Any?): Long? {
        val n = v as? Number ?: return null
        val d = n.toDouble()
        return if (d < 0) -Math.floor(-d + 0.5).toLong() else Math.floor(d + 0.5).toLong()
    }

    /** Dart's `DateTime.parse`: an offset or Z is honoured, a bare date-time is the phone's local time. */
    internal fun parseInstant(raw: String, zone: ZoneId): Instant? {
        // Dart also takes a space between the date and the time.
        val text = if (raw.length > 10 && raw[10] == ' ') raw.substring(0, 10) + "T" + raw.substring(11) else raw
        try {
            return OffsetDateTime.parse(text).toInstant()
        } catch (_: Exception) {
        }
        try {
            return LocalDateTime.parse(text).atZone(zone).toInstant()
        } catch (_: Exception) {
        }
        return try {
            LocalDate.parse(text).atStartOfDay(zone).toInstant()
        } catch (_: Exception) {
            null
        }
    }
}
