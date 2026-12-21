package com.trace.app.widget

import com.trace.app.pending.PendingHttp

/**
 * The Today widget's background refresh: `GET /api/overview` with the session cookie the phone holds natively (the
 * request Home makes, so no new route), the same figures Home picks ([TodayOverview]), saved and redrawn by the caller.
 * Independent of WorkManager so JVM tests cover it. Rules:
 *
 *  - Last writer wins by `updatedAtMillis`: a result older than what is stored (the app wrote while this ran) is
 *    dropped; a stored time in the future (a clock set back) never blocks a write.
 *  - Hide balance comes from [WidgetMeta], else from a stored snapshot the app wrote, else the widget fails closed
 *    ("Open the app once to set up", no amount drawn).
 *  - 401: the widget says "Open Trace to sign in again" and the job stops. Network failure, 408, 429 and 5xx retry with
 *    backoff, keeping the last figures with their time. Anything else is a quiet stop.
 *  - A result is dropped when the account changed or Disconnect ran while the request was out (`WidgetMeta.generation`
 *    differs from the one taken at the start), when the store says "Not connected", or when the session is gone.
 *  - Nothing is logged: not a figure, the address or the cookie.
 */
class TodayRefresh(
    private val http: PendingHttp,
    private val store: SectionStore<TodaySnapshot>,
    private val meta: WidgetMeta,
    private val flags: TodayFlags,
    /** True while a session is saved on the phone (false after sign-out or Disconnect). */
    private val signedIn: () -> Boolean = { true },
    private val nowMillis: () -> Long = System::currentTimeMillis,
) {
    enum class Outcome { DONE, RETRY }

    fun run(baseUrl: String, cookie: String, generation: Int = meta.generation): Outcome {
        flags.updating = true
        // Stamped when the request starts: figures read before the app's own write must not replace it.
        val startedAt = nowMillis()
        try {
            val result = try {
                http.send("GET", baseUrl.trimEnd('/') + "/api/overview", cookie, null, emptyMap())
            } catch (_: Exception) {
                return Outcome.RETRY // network: the last figures stay, with their time
            }
            val code = result.code
            return when {
                code == 401 -> {
                    // Only if this is still the account that asked.
                    if (current(generation)) flags.signedOut = true
                    flags.loading = false
                    Outcome.DONE
                }
                code in 200..299 -> {
                    if (save(result.body, startedAt, generation)) flags.signedOut = false
                    flags.loading = false
                    Outcome.DONE
                }
                code == 408 || code == 429 || code >= 500 -> Outcome.RETRY
                else -> {
                    flags.loading = false
                    Outcome.DONE
                }
            }
        } finally {
            flags.updating = false
        }
    }

    /** The loop gave up retrying: stop saying "Loading". */
    fun giveUp() {
        flags.loading = false
    }

    private fun current(generation: Int): Boolean = meta.generation == generation && signedIn()

    private fun save(body: String?, startedAt: Long, generation: Int): Boolean {
        val text = body ?: return false
        return synchronized(WidgetLock.lock) {
            // Disconnect or another account while the request was out: these figures are not this person's any more.
            if (!current(generation) || store.state() == SectionState.Disconnected) return@synchronized false
            val stored = (store.state() as? SectionState.Data)?.value
            val hidden = meta.hidden ?: stored?.takeUnless { it.flagsUnknown }?.hidden
            val parsed = TodayOverview.parse(text, startedAt, hidden ?: false) ?: return@synchronized false
            val currency = (meta.currency ?: stored?.currency ?: parsed.currency).uppercase()
            val exponent = if (stored != null && stored.currency == currency) stored.exponent else WidgetMoney.defaultExponent(currency)
            val snapshot = parsed.copy(currency = currency, exponent = exponent, flagsUnknown = hidden == null)
            if (stored == null || stored.updatedAtMillis <= snapshot.updatedAtMillis || stored.updatedAtMillis > nowMillis()) {
                store.save(snapshot)
            }
            true
        }
    }
}
