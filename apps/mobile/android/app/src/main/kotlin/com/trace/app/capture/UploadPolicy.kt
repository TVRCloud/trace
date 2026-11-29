package com.trace.app.capture

import org.json.JSONObject
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import kotlin.math.max
import kotlin.math.min

/**
 * Pure decision logic for one `POST /api/captures/sync` response, kept free of Android types so it is unit-tested on
 * the JVM.
 *
 *  - 200 with `results`: one answer per item. created, queued and duplicate are acks (the server's outcome is
 *    recorded and the encrypted text is wiped). rejected (the id belongs to another account) fails the row.
 *  - 401: the session is gone. Stop everything, show "reconnect needed", keep every row.
 *  - 403 / 408 / 429 / 5xx / network error / a 2xx that is not our shape: retry. 429 honours Retry-After, never
 *    shorter than the exponential backoff for this attempt. 403 is retried rather than dropped: it means the request
 *    was refused as a whole (origin check), not that the rows are bad.
 *  - Any other 4xx (400 validation, 404, 409): permanent failure for the item. The row is kept, marked failed, and
 *    not retried. A 400 on a batch is split by the runner so only the bad row fails.
 *  - Error bodies are `{ code, message, issues? }` (ADR 0016).
 */
object UploadPolicy {

    const val BASE_BACKOFF_MS = 30_000L
    const val MAX_BACKOFF_MS = 6 * 60 * 60 * 1000L

    sealed class Decision {
        data class Ack(
            val status: String,
            val reason: String?,
            val transactionId: String?,
            val captureId: String?,
        ) : Decision()

        data class Failed(val httpCode: Int, val errorCode: String?) : Decision()

        /** A 200 answer: the decision for each item id the server mentioned (Ack or Failed). */
        data class Results(val byId: Map<String, Decision>) : Decision()
        data object Reconnect : Decision()
        data class Retry(val delayMs: Long) : Decision()
    }

    /** Exponential: 30s, 60s, 120s ... capped at 6h. attempt is 1-based. */
    fun backoffMs(attempt: Int): Long {
        val n = max(1, attempt)
        val shift = min(n - 1, 30)
        return min(MAX_BACKOFF_MS, BASE_BACKOFF_MS shl shift)
    }

    /** Retry-After header: delta-seconds or an HTTP date. */
    fun parseRetryAfterHeader(value: String?, nowMs: Long): Long? {
        val v = value?.trim().orEmpty()
        if (v.isEmpty()) return null
        v.toLongOrNull()?.let { return if (it >= 0) it * 1000 else null }
        return try {
            val at = ZonedDateTime.parse(v, DateTimeFormatter.RFC_1123_DATE_TIME).toInstant().toEpochMilli()
            max(0L, at - nowMs)
        } catch (_: Exception) {
            null
        }
    }

    fun retryDelayMs(attempt: Int, serverDelayMs: Long?): Long =
        min(MAX_BACKOFF_MS, max(backoffMs(attempt), serverDelayMs ?: 0L))

    fun decide(
        httpCode: Int,
        body: String?,
        retryAfterHeader: String?,
        attempt: Int,
        nowMs: Long,
    ): Decision {
        val json = body?.let { runCatching { JSONObject(it) }.getOrNull() }
        return when {
            httpCode in 200..299 -> parseResults(json) ?: Decision.Retry(backoffMs(attempt)) // captive portal, proxy page
            httpCode == 401 -> Decision.Reconnect
            httpCode == 403 || httpCode == 408 || httpCode == 429 || httpCode >= 500 -> {
                val server = parseRetryAfterHeader(retryAfterHeader, nowMs)
                Decision.Retry(retryDelayMs(attempt, server))
            }
            httpCode in 400..499 -> Decision.Failed(httpCode, json?.optStringOrNull("code"))
            else -> Decision.Retry(backoffMs(attempt))
        }
    }

    private fun parseResults(json: JSONObject?): Decision.Results? {
        val arr = json?.optJSONArray("results") ?: return null
        val map = HashMap<String, Decision>()
        for (i in 0 until arr.length()) {
            val r = arr.optJSONObject(i) ?: continue
            val id = r.optStringOrNull("id") ?: continue
            map[id] = when (val outcome = r.optStringOrNull("outcome")) {
                "created", "queued", "duplicate" ->
                    Decision.Ack(outcome, r.optStringOrNull("reason"), r.optStringOrNull("transactionId"), id)
                else -> Decision.Failed(200, outcome ?: "rejected")
            }
        }
        return Decision.Results(map)
    }

    private fun JSONObject.optStringOrNull(key: String): String? =
        if (has(key) && !isNull(key)) optString(key).takeIf { it.isNotEmpty() } else null
}
