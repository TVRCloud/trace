package com.trace.app.capture

import com.trace.smsparser.MoneyParse
import com.trace.smsparser.PARSER_VERSION
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException

/**
 * Where the re-read stands. On the phone this is [CaptureSettings] (plain prefs: numbers only, no text); in JVM tests
 * a plain object.
 */
interface RereadState {
    /** The parser version the kept Review messages were last read with. 0 when never stored. */
    var rereadParserVersion: Int

    /** Failed re-read requests in a row, for the backoff. */
    var rereadAttempts: Int

    /** No re-read request before this time (Retry-After or backoff), Unix ms. 0 for none. */
    var rereadNotBefore: Long
}

/**
 * Pure reading of one `POST /api/captures/reread` answer: `{ results: [{ captureId, outcome, reason, transactionId }] }`.
 * created and queued carry the server's new state; duplicate marks the row like an upload's duplicate; skipped (nothing better), an outcome we do not know, or a capture
 * the server left out all mean "leave the row as it is".
 */
object RereadPolicy {
    sealed class Outcome {
        data class Created(val reason: String?, val transactionId: String?) : Outcome()
        data class Queued(val reason: String?) : Outcome()
        /** The same payment as another capture (SMS and notification): the row is a duplicate, as an upload's duplicate. */
        data class Duplicate(val transactionId: String?) : Outcome()
        data object Skipped : Outcome()
    }

    /** The outcome per capture id, or null when the body is not our shape (a captive portal, a proxy page). */
    fun parseResults(body: String?): Map<String, Outcome>? {
        val arr = body?.let { runCatching { JSONObject(it) }.getOrNull() }?.optJSONArray("results") ?: return null
        val map = HashMap<String, Outcome>()
        for (i in 0 until arr.length()) {
            val r = arr.optJSONObject(i) ?: continue
            val id = r.stringOrNull("captureId") ?: continue
            map[id] = when (r.stringOrNull("outcome")) {
                "created" -> Outcome.Created(r.stringOrNull("reason"), r.stringOrNull("transactionId"))
                "queued" -> Outcome.Queued(r.stringOrNull("reason"))
                "duplicate" -> Outcome.Duplicate(r.stringOrNull("transactionId"))
                else -> Outcome.Skipped
            }
        }
        return map
    }

    private fun JSONObject.stringOrNull(key: String): String? =
        if (has(key) && !isNull(key)) optString(key).takeIf { it.isNotEmpty() } else null
}

/**
 * After an app update brings a newer parser ([PARSER_VERSION] above [RereadState.rereadParserVersion]), reads the
 * messages still waiting in Review again and sends the new parse, so a message the old parser could not read (v6:
 * "Couldn't find an amount" for HDFC card UPI spends) can be booked. The server never had the text; only the phone
 * kept it (encrypted, [OutboxRepository.REVIEW_TEXT_RETENTION_MS]).
 *
 * Runs from [UploadWorker] after a clean upload run, so it rides the same WorkManager network constraint. Only rows
 * acked as `queued` with kept text and a capture id are read; a message the new parser still cannot read as money (or
 * now skips) is not sent: nothing could be better. Batches of [UploadPayload.BATCH_MAX], one request at a time. A 400 or
 * 422 on a batch is resent one item at a time; an item still refused alone is dropped from this run (row untouched). The
 * new version is stored only once every batch was answered, so a network error, 403/408/429/5xx (Retry-After honoured
 * through [UploadPolicy]) or any other non-2xx (404: a server without the endpoint) leaves it as it was and the next
 * run tries again. 401 stops like an upload.
 * Rows an earlier batch already updated are not sent twice: a created one is no longer `queued`, and a queued one the
 * server simply skips. Nothing here logs text or a parse.
 */
class RereadRunner(
    private val repo: OutboxRepository,
    private val http: CaptureHttp,
    private val state: RereadState,
    private val clock: () -> Long = System::currentTimeMillis,
    private val parserVersion: Int = PARSER_VERSION,
) {
    sealed class Result {
        /** The kept messages were already read with this parser. */
        data object UpToDate : Result()
        data class Done(val sent: Int, val created: Int) : Result()
        data object Reconnect : Result()
        data class RetryLater(val delayMs: Long) : Result()
    }

    fun run(creds: SecureCreds.Creds, onChange: () -> Unit = {}): Result {
        if (parserVersion <= state.rereadParserVersion) return Result.UpToDate
        val items = repo.keptForReview().mapNotNull { row ->
            val text = repo.plainText(row) ?: return@mapNotNull null
            val money = (CaptureParsing.parse(row, text) as? CaptureParsing.Parsed.Money)?.parse ?: return@mapNotNull null
            row to money
        }.distinctBy { it.first.captureId }
        if (items.isEmpty()) return finish(0, 0)

        val now = clock()
        if (state.rereadNotBefore > now) return Result.RetryLater(state.rereadNotBefore - now)
        val url = creds.baseUrl.trimEnd('/') + "/api/captures/reread"
        var created = 0
        for (chunk in items.chunked(UploadPayload.BATCH_MAX)) {
            when (val step = send(url, creds, chunk, onChange)) {
                is Step.Progress -> created += step.created
                is Step.Stop -> return step.result
            }
        }
        return finish(items.size, created)
    }

    private sealed class Step {
        data class Progress(val created: Int) : Step()
        data class Stop(val result: Result) : Step()
    }

    private fun send(url: String, creds: SecureCreds.Creds, chunk: List<Pair<OutboxRow, MoneyParse>>, onChange: () -> Unit): Step {
        val attempt = state.rereadAttempts + 1
        val response = try {
            http.post(url, creds.cookie, body(chunk))
        } catch (_: IOException) {
            return Step.Stop(retry(UploadPolicy.backoffMs(attempt)))
        }
        if (response.code in 200..299) {
            val results = RereadPolicy.parseResults(response.body) ?: return Step.Stop(retry(UploadPolicy.backoffMs(attempt)))
            val created = apply(chunk, results)
            onChange()
            return Step.Progress(created)
        }
        // The request itself is refused (validation): one bad item must not block the rest. A batch goes again one
        // item at a time; an item that is still refused alone is dropped from this run, its row left as it is.
        if (response.code == 400 || response.code == 422) {
            return if (chunk.size > 1) sendOneByOne(url, creds, chunk, onChange) else Step.Progress(0)
        }
        return Step.Stop(
            when (val d = UploadPolicy.decide(response.code, response.body, response.retryAfter, attempt, clock())) {
                UploadPolicy.Decision.Reconnect -> Result.Reconnect
                is UploadPolicy.Decision.Retry -> retry(d.delayMs)
                // Any other 4xx (a server without this endpoint yet answers 404): try again later, never give up the version.
                else -> retry(UploadPolicy.backoffMs(attempt))
            },
        )
    }

    private fun sendOneByOne(url: String, creds: SecureCreds.Creds, chunk: List<Pair<OutboxRow, MoneyParse>>, onChange: () -> Unit): Step {
        var created = 0
        for (one in chunk) {
            when (val step = send(url, creds, listOf(one), onChange)) {
                is Step.Progress -> created += step.created
                is Step.Stop -> return step
            }
        }
        return Step.Progress(created)
    }

    private fun body(chunk: List<Pair<OutboxRow, MoneyParse>>): String = JSONObject().put(
        "items",
        JSONArray().apply {
            chunk.forEach { (row, money) ->
                put(
                    JSONObject()
                        .put("captureId", row.captureId)
                        .put("parserVersion", parserVersion)
                        .put("parse", UploadPayload.parse(money)),
                )
            }
        },
    ).toString()

    /** Returns how many became transactions. */
    private fun apply(chunk: List<Pair<OutboxRow, MoneyParse>>, results: Map<String, RereadPolicy.Outcome>): Int {
        var created = 0
        for ((row, _) in chunk) {
            when (val r = results[row.captureId]) {
                is RereadPolicy.Outcome.Created -> {
                    repo.markReread(row, created = true, reason = r.reason, transactionId = r.transactionId)
                    created++
                }
                is RereadPolicy.Outcome.Queued -> repo.markReread(row, created = false, reason = r.reason, transactionId = null)
                is RereadPolicy.Outcome.Duplicate -> repo.markRereadDuplicate(row, r.transactionId)
                RereadPolicy.Outcome.Skipped, null -> Unit
            }
        }
        return created
    }

    private fun finish(sent: Int, created: Int): Result {
        state.rereadParserVersion = parserVersion
        state.rereadAttempts = 0
        state.rereadNotBefore = 0L
        return Result.Done(sent, created)
    }

    private fun retry(delayMs: Long): Result {
        state.rereadAttempts += 1
        state.rereadNotBefore = clock() + delayMs
        return Result.RetryLater(delayMs)
    }
}
