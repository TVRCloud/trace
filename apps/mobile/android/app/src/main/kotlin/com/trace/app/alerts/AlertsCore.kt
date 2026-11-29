package com.trace.app.alerts

import com.trace.app.capture.HttpResult
import com.trace.app.capture.SecureCreds
import org.json.JSONObject
import java.io.IOException
import java.time.Instant

/** One alert from the server's list, reduced to what a notification needs. */
data class Alert(val id: String, val title: String, val body: String, val createdAtMillis: Long)

/** Reads the `GET /api/integrations/notifications` answer. No Android types, so JVM tests cover it. */
object AlertParser {
    /** Alerts in the body, or null when the body is not the expected envelope (bad JSON, no items). Rows that lack an id, a title or a readable date are skipped. */
    fun parse(body: String?): List<Alert>? {
        if (body.isNullOrBlank()) return null
        return try {
            val root = JSONObject(body)
            val items = root.optJSONObject("data")?.optJSONArray("items") ?: return null
            buildList {
                for (i in 0 until items.length()) {
                    val o = items.optJSONObject(i) ?: continue
                    val id = o.optString("_id", o.optString("id", "")).ifEmpty { continue }
                    val title = o.optString("title", "").trim().ifEmpty { continue }
                    val at = runCatching { Instant.parse(o.optString("createdAt", "")).toEpochMilli() }.getOrNull() ?: continue
                    if (o.optBoolean("isRead", false)) continue
                    add(Alert(id, title, o.optString("body", "").trim(), at))
                }
            }
        } catch (_: Exception) {
            null
        }
    }
}

/** What to post for one run, and what to remember afterwards. */
data class AlertPlan(val individual: List<Alert>, val extra: Int, val watermark: Long, val notifiedIds: List<String>) {
    val isEmpty get() = individual.isEmpty() && extra == 0
}

object AlertPlanner {
    const val MAX_INDIVIDUAL = 5
    const val MAX_IDS = 100

    /**
     * Alerts at or after [watermark] and not yet in [notified] are new. The newest [MAX_INDIVIDUAL] get a
     * notification each (oldest first, so the newest ends on top); the rest are counted in [AlertPlan.extra] for one
     * summary line, so a long gap offline cannot flood the phone. The watermark moves to the newest new alert.
     */
    fun plan(alerts: List<Alert>, watermark: Long, notified: List<String>): AlertPlan {
        val seen = notified.toHashSet()
        val fresh = alerts.filter { it.createdAtMillis >= watermark && it.id !in seen }
            .distinctBy { it.id }
            .sortedBy { it.createdAtMillis }
        if (fresh.isEmpty()) return AlertPlan(emptyList(), 0, watermark, notified)
        val shown = fresh.takeLast(MAX_INDIVIDUAL)
        return AlertPlan(
            individual = shown,
            extra = fresh.size - shown.size,
            watermark = maxOf(watermark, fresh.maxOf { it.createdAtMillis }),
            notifiedIds = (notified + fresh.map { it.id }).takeLast(MAX_IDS),
        )
    }
}

/** What the worker remembers between runs. */
interface AlertsStore {
    var enabled: Boolean

    /** Alerts created after this are new. Null: never switched on (or wiped), so nothing is posted. */
    var watermark: Long?
    var notifiedIds: List<String>

    /** [KeyFingerprint] of the key the memory above belongs to. A different key may be a different account. */
    var keyFingerprint: String?
}

/** A short one-way mark of the session cookie (never the key). Equal marks mean the same key. */
object KeyFingerprint {
    fun of(apiKey: String): String =
        java.security.MessageDigest.getInstance("SHA-256").digest(apiKey.toByteArray(Charsets.UTF_8))
            .take(8).joinToString("") { "%02x".format(it) }
}

/**
 * Trace's API has no notifications feed and no widget "home" answer yet (only /overview, /budgets, /transactions with
 * other shapes). Until those are mapped, the alert poll and widget refresh make no request: they stop quietly.
 * Tests switch it on to keep covering the parsing and decision rules.
 */
object LegacyBackend {
    const val AVAILABLE = false
}

fun interface AlertsHttp {
    /** Throws IOException on network failure. */
    fun get(url: String, authorization: String): HttpResult
}

fun interface AlertsNotifier {
    /** True when the notifications were posted; false when the phone blocks them (nothing is then marked seen). */
    fun post(plan: AlertPlan): Boolean
}

/** Fetch, decide, post, remember. Independent of WorkManager so it is unit-tested. */
class AlertsRunner(
    private val http: AlertsHttp,
    private val store: AlertsStore,
    private val notifier: AlertsNotifier,
    private val clock: () -> Long = System::currentTimeMillis,
    private val backendAvailable: Boolean = LegacyBackend.AVAILABLE,
) {
    enum class Outcome { DONE, RETRY, STOP }

    fun run(creds: SecureCreds.Creds?): Outcome {
        if (!backendAvailable) return Outcome.STOP
        val mark = store.watermark
        if (creds == null || !store.enabled || mark == null) return Outcome.STOP
        val fingerprint = KeyFingerprint.of(creds.apiKey)
        if (store.keyFingerprint != fingerprint) {
            // Another key, maybe another account: its alerts are not ours to announce. Start over from now.
            store.notifiedIds = emptyList()
            store.watermark = clock()
            store.keyFingerprint = fingerprint
            return Outcome.DONE
        }
        val url = creds.baseUrl.trimEnd('/') + "/api/integrations/notifications?unread=true&skip=0&limit=50"
        val response = try {
            http.get(url, creds.apiKey)
        } catch (_: IOException) {
            return Outcome.RETRY
        }
        when {
            response.code in 200..299 -> Unit
            // A dead key (the app's reconnect flow deals with it) or a server too old to have the route.
            response.code == 401 || response.code == 404 -> return Outcome.STOP
            response.code == 408 || response.code == 429 || response.code >= 500 -> return Outcome.RETRY
            else -> return Outcome.DONE
        }
        val alerts = AlertParser.parse(response.body) ?: return Outcome.DONE
        val plan = AlertPlanner.plan(alerts, mark, store.notifiedIds)
        if (plan.isEmpty) return Outcome.DONE
        if (!notifier.post(plan)) return Outcome.DONE
        // Only after posting: a crash in between shows an alert again at worst, never loses one.
        store.notifiedIds = plan.notifiedIds
        store.watermark = plan.watermark
        return Outcome.DONE
    }
}
