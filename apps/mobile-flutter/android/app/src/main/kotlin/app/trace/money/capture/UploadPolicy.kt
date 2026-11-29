package app.trace.money.capture

import org.json.JSONObject
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import kotlin.math.max
import kotlin.math.min

/**
 * Pure decision logic for one upload response, kept free of Android types so
 * it is unit-tested on the JVM.
 *
 *  - 2xx with success=true: ack. The server's ingest status is recorded and
 *    the encrypted text is wiped.
 *  - 401: stop everything, show "reconnect needed". Never retry a dead key.
 *  - 408 / 429 / 5xx / network error: retry. 429 honours retryAfterSeconds
 *    from the body or a Retry-After header, whichever is longer, and never
 *    shorter than the exponential backoff for this attempt.
 *  - Any other 4xx: permanent failure. The row is kept, marked failed, and
 *    not retried.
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
            httpCode in 200..299 -> {
                val data = json?.optJSONObject("data")
                if (json?.optBoolean("success", false) == true && data != null) {
                    Decision.Ack(
                        status = data.optString("status", "unknown"),
                        reason = data.optStringOrNull("reason"),
                        transactionId = data.optStringOrNull("transactionId") ?: data.optStringOrNull("id"),
                        captureId = data.optStringOrNull("captureId"),
                    )
                } else {
                    // 2xx but not our envelope (captive portal, proxy page).
                    Decision.Retry(backoffMs(attempt))
                }
            }
            httpCode == 401 -> Decision.Reconnect
            httpCode == 408 || httpCode == 429 || httpCode >= 500 -> {
                val bodySeconds = json?.optJSONObject("error")?.let {
                    if (it.has("retryAfterSeconds")) it.optLong("retryAfterSeconds", -1) else -1
                } ?: -1
                val fromBody = if (bodySeconds >= 0) bodySeconds * 1000 else null
                val fromHeader = parseRetryAfterHeader(retryAfterHeader, nowMs)
                val server = listOfNotNull(fromBody, fromHeader).maxOrNull()
                Decision.Retry(retryDelayMs(attempt, server))
            }
            httpCode in 400..499 -> Decision.Failed(httpCode, json?.optJSONObject("error")?.optStringOrNull("code"))
            else -> Decision.Retry(backoffMs(attempt))
        }
    }

    private fun JSONObject.optStringOrNull(key: String): String? =
        if (has(key) && !isNull(key)) optString(key).takeIf { it.isNotEmpty() } else null
}
