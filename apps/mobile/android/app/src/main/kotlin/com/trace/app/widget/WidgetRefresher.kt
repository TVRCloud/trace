package com.trace.app.widget

import com.trace.app.alerts.AlertsHttp
import com.trace.app.alerts.KeyFingerprint
import com.trace.app.capture.HttpResult
import com.trace.app.capture.SecureCreds
import java.io.IOException
import java.time.Instant
import java.time.ZoneId

/** Which widget kinds are on a home screen right now. Quick add holds no numbers, so it asks for nothing. */
data class PlacedWidgets(val left: Boolean, val recent: Boolean, val month: Boolean) {
    val needsData get() = left || recent || month
}

/**
 * The background refresh: fetch what the placed widgets need with the saved key, build the same snapshots the app
 * writes ([WidgetBuilder]), save them, redraw. Independent of WorkManager so JVM tests cover it. Rules:
 *
 *  - Only what is placed is fetched: Home when any data widget is there (eight newest transactions for Recent
 *    activity and Spent, 20 for the largest Spent layout, `widget_meta.spentTier`), the base currency every run, and
 *    for a Spent widget that shows the last days one stats request. Nothing else.
 *  - Last writer wins by `updatedAtMillis`: a result older than what is stored (the app wrote while this ran) is
 *    dropped; a stored time in the future (a clock set back) never blocks a write.
 *  - The Hide balance flag comes from [WidgetMeta], else from a stored snapshot (the app wrote it), else the widgets say
 *    "Open the app once to set up" (never told: fail closed, no amount drawn).
 *  - 401 marks the widgets "Not connected" and the key as needing a reconnect, and stops. 404 (an older server)
 *    stops quietly. Network, 408, 429 and 5xx ask for a retry with backoff. Anything else is a quiet success.
 *  - A different key (another account) wipes every snapshot first, then fills again.
 *  - Nothing is logged: not an amount, a merchant, the address or the key.
 */
class WidgetRefresher(
    private val http: AlertsHttp,
    private val left: WidgetStore,
    private val recent: SectionStore<RecentSnapshot>,
    private val month: SectionStore<MonthSnapshot>,
    private val marker: ConnectionMarker,
    private val meta: WidgetMeta,
    private val placed: () -> PlacedWidgets,
    private val currentCreds: () -> SecureCreds.Creds?,
    private val redraw: () -> Unit,
    private val onDeadKey: () -> Unit,
    private val clock: () -> Long = System::currentTimeMillis,
    private val zone: () -> ZoneId = { ZoneId.systemDefault() },
    private val backendAvailable: Boolean = com.trace.app.alerts.LegacyBackend.AVAILABLE,
) {
    enum class Outcome { DONE, RETRY, STOP }

    private sealed interface Fetch {
        data class Ok(val body: String?) : Fetch
        data class Fail(val outcome: Outcome) : Fetch
        data object DeadKey : Fetch
    }

    fun run(creds: SecureCreds.Creds?): Outcome {
        if (creds == null) return Outcome.STOP
        if (!backendAvailable) return Outcome.STOP // no Trace route for these figures yet: see LegacyBackend
        val kinds = placed()
        var wiped = false
        if (!kinds.needsData) return Outcome.DONE
        val fingerprint = KeyFingerprint.of(creds.apiKey)
        // Everything this run persists happens under the one lock and only while this is still the saved key, so a run
        // that started before an account switch (or a Disconnect) writes nothing into the new state.
        val stale = synchronized(WidgetLock.lock) {
            val now = currentCreds()
            if (now == null || KeyFingerprint.of(now.apiKey) != fingerprint) return@synchronized true
            val known = meta.keyFingerprint
            if (known != null && known != fingerprint) {
                // Another key, maybe another account: nothing of the old one stays, and the flags start unknown.
                wipeAll()
                meta.wipe()
                wiped = true
            }
            meta.keyFingerprint = fingerprint
            false
        }
        if (stale) return Outcome.STOP
        if (wiped) redraw()
        val base = creds.baseUrl.trimEnd('/')
        val auth = creds.apiKey

        // The base currency is asked every run (one small request): it can be changed on the server, and a wrong
        // code or digits would make every figure wrong. When the answer cannot be had, the last known one is used for
        // this run; the default is never remembered.
        var currency = meta.currency
        var fetchedCurrency: String? = null
        when (val r = get("$base/api/integrations/currencies", auth)) {
            is Fetch.Ok -> WidgetParsers.baseCurrency(r.body)?.let {
                currency = it
                fetchedCurrency = it
            }
            is Fetch.Fail -> if (currency == null && r.outcome == Outcome.RETRY) return r.outcome
            Fetch.DeadKey -> return deadKey(fingerprint)
        }
        val code = currency ?: DEFAULT_CURRENCY

        // Spent lists today's expenses from the same answer (8 newest; 20 for the largest layout). Still one Home request.
        val spentTier = if (kinds.month) meta.spentTier else 0
        val rows = when {
            spentTier >= SpentTier.FOUR.number -> WidgetBuilder.MAX_SPENT_ROWS
            kinds.recent || kinds.month -> WidgetBuilder.MAX_RECENT_ROWS
            else -> 1
        }
        val zoneId = zone()
        val home = when (val r = get("$base/api/integrations/home?latest=$rows", auth)) {
            is Fetch.Ok -> WidgetParsers.home(r.body, zoneId) ?: return Outcome.DONE
            is Fetch.Fail -> return r.outcome
            Fetch.DeadKey -> return deadKey(fingerprint)
        }

        // The last days of the month: one more request, only while a Spent widget big enough for the strip is placed.
        // Without an answer the strip is simply not drawn.
        var dailyExpense: List<Long>? = null
        var statsAsked = false
        if (kinds.month && spentTier >= SpentTier.THREE.number) {
            statsAsked = true
            val month = java.time.YearMonth.from(Instant.ofEpochMilli(clock()).atZone(zoneId))
            when (val r = get("$base/api/integrations/stats?month=${month.monthValue}&year=${month.year}", auth)) {
                is Fetch.Ok -> dailyExpense = WidgetParsers.statsDaily(r.body)
                is Fetch.Fail -> {}
                Fetch.DeadKey -> return deadKey(fingerprint)
            }
        }

        val refused = synchronized(WidgetLock.lock) {
            // The account may have been switched or disconnected while the requests ran: write nothing then.
            val now = currentCreds()
            if (now == null || KeyFingerprint.of(now.apiKey) != fingerprint) return@synchronized Outcome.STOP

            fetchedCurrency?.let { meta.currency = it }
            val fetchedAt = Instant.ofEpochMilli(clock())
            val before = flags()
            val writeNow = placed()
            if (writeNow.left) saveLeft(WidgetBuilder.left(home, fetchedAt, code, before.hidden, zoneId, before.unknown))
            // Only if the rows were asked for (a Recent widget added mid-run would get one row until the next run).
            if (writeNow.recent && kinds.recent) saveRecent(WidgetBuilder.recent(home, fetchedAt, code, before.hidden, zoneId, before.unknown))
            if (writeNow.month) saveMonth(WidgetBuilder.month(home, fetchedAt, code, before.hidden, zoneId, before.unknown, rows, dailyExpense), keepWeek = statsAsked && dailyExpense == null)
            marker.markConnected()
            // The app may have changed a flag while the data was being saved; make the saved copies follow it.
            val after = flags()
            if (after != before && !after.unknown) {
                left.saveFlags(after.hidden)
                recent.saveFlags(after.hidden)
                month.saveFlags(after.hidden)
            }
            null
        }
        if (refused != null) return refused
        redraw()
        return Outcome.DONE
    }

    /** Hide balance as far as this run knows it. [unknown]: nobody told yet, so nothing is drawn (fail closed). */
    private data class Flags(val hidden: Boolean, val unknown: Boolean)

    private fun flags(): Flags {
        meta.hidden?.let { return Flags(it, false) }
        // An app from before this refresh existed wrote the flag into its snapshots; use it (a snapshot that was itself
        // written unknown stays unknown).
        (left.state() as? WidgetState.Data)?.snapshot?.let { return Flags(it.hidden, it.flagsUnknown) }
        (recent.state() as? SectionState.Data)?.value?.let { return Flags(it.hidden, it.flagsUnknown) }
        (month.state() as? SectionState.Data)?.value?.let { return Flags(it.hidden, it.flagsUnknown) }
        return Flags(hidden = true, unknown = true) // never told: nothing is drawn until the app opens once
    }

    private fun saveLeft(s: WidgetSnapshot) {
        val stored = (left.state() as? WidgetState.Data)?.snapshot?.updatedAtMillis
        if (!newer(s.updatedAtMillis, stored)) return
        left.save(s)
    }

    private fun saveRecent(s: RecentSnapshot) {
        val stored = (recent.state() as? SectionState.Data)?.value?.updatedAtMillis
        if (!newer(s.updatedAtMillis, stored)) return
        recent.save(s)
    }

    /** [keepWeek]: the stats request failed, so a strip stored for the same day is kept rather than erased. */
    private fun saveMonth(s: MonthSnapshot, keepWeek: Boolean = false) {
        val old = (month.state() as? SectionState.Data)?.value
        if (!newer(s.updatedAtMillis, old?.updatedAtMillis)) return
        month.save(if (keepWeek && old != null && old.dayKey == s.dayKey && s.week.isEmpty()) s.copy(week = old.week) else s)
    }

    /** Whether a result made at [at] may replace what is stored (made at [stored], null for nothing). */
    private fun newer(at: Long, stored: Long?): Boolean {
        if (stored == null || stored <= at) return true
        return stored > clock() // a stored time in the future is a wrong clock, not fresher data
    }

    private fun wipeAll() {
        left.wipe()
        recent.wipe()
        month.wipe()
    }

    /** Only if the key that was refused is still the saved one: a request made before a reconnect must not undo it. */
    private fun deadKey(fingerprint: String): Outcome {
        val now = currentCreds()
        if (now != null && KeyFingerprint.of(now.apiKey) == fingerprint) onDeadKey()
        return Outcome.STOP
    }

    private fun get(url: String, authorization: String): Fetch {
        val response: HttpResult = try {
            http.get(url, authorization)
        } catch (_: IOException) {
            return Fetch.Fail(Outcome.RETRY)
        }
        return when {
            response.code in 200..299 -> Fetch.Ok(response.body)
            response.code == 401 -> Fetch.DeadKey
            response.code == 404 -> Fetch.Fail(Outcome.STOP)
            response.code == 408 || response.code == 429 || response.code >= 500 -> Fetch.Fail(Outcome.RETRY)
            else -> Fetch.Fail(Outcome.DONE)
        }
    }

    private companion object {
        const val DEFAULT_CURRENCY = "INR"
    }
}
