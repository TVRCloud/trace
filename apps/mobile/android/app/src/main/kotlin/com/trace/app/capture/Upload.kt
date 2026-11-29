package com.trace.app.capture

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant
import java.time.ZoneId
import java.util.concurrent.TimeUnit

/**
 * Builds the `POST /api/captures/sync` body (`syncCapturesSchema` in `packages/shared/src/captures.ts`).
 * The server never gets the message text: only parsed fields and a content hash. The on-device parse is the cheap
 * [DeviceMatcher] one (amount, direction, last four digits), sent at confidence 0.5 so Trace queues it in Review for
 * a tap instead of auto-creating it. The full `@trace/sms-parser` has no Kotlin port yet.
 */
object UploadPayload {
    const val BATCH_MAX = 50
    const val PARSER_ID = "device-lite"
    const val PARSER_VERSION = 1
    const val LITE_CONFIDENCE = 0.5

    fun build(rows: List<Pair<OutboxRow, String>>, zone: ZoneId = ZoneId.systemDefault()): String =
        JSONObject().put("items", JSONArray().apply { rows.forEach { (row, text) -> put(item(row, text, zone)) } }).toString()

    fun item(row: OutboxRow, text: String, zone: ZoneId = ZoneId.systemDefault()): JSONObject {
        val p = DeviceMatcher.parse(text)
        val money = p.amountPaise != null && p.direction != null
        val parse = JSONObject().apply {
            put("kind", if (money) "money" else "unknown")
            put("parserId", PARSER_ID)
            put("parserVersion", PARSER_VERSION)
            put("confidence", if (money) LITE_CONFIDENCE else 0.0)
            put("type", if (money) (if (p.direction == "debit") "expense" else "income") else JSONObject.NULL)
            put("amount", if (money) p.amountPaise else JSONObject.NULL)
            put("currency", if (money) "INR" else JSONObject.NULL)
            put("last4", p.last4 ?: JSONObject.NULL)
            put("instrument", JSONObject.NULL)
            put("merchant", JSONObject.NULL)
            put("ref", JSONObject.NULL)
            put("bankName", JSONObject.NULL)
            put("occurredAt", JSONObject.NULL)
            put("atm", false)
            put("cardPayment", false)
            put("balance", JSONObject.NULL)
        }
        return JSONObject().apply {
            put("id", row.id)
            put("channel", row.channel)
            put("sender", row.sender.trim().take(40).ifEmpty { null } ?: JSONObject.NULL)
            put("packageName", row.packageName?.take(120) ?: JSONObject.NULL)
            put("contentHash", row.textHash)
            put("receivedAt", row.receivedAt)
            put("localDate", Instant.ofEpochMilli(row.receivedAt).atZone(zone).toLocalDate().toString())
            put("parse", parse)
        }
    }
}

data class HttpResult(val code: Int, val body: String?, val retryAfter: String?)

fun interface CaptureHttp {
    /** [cookie] is the session cookie string for the `Cookie` header. Throws IOException on network failure. */
    fun post(url: String, cookie: String, json: String): HttpResult
}

class UrlConnectionHttp(private val clientVersion: String) : CaptureHttp {
    override fun post(url: String, cookie: String, json: String): HttpResult {
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.requestMethod = "POST"
            conn.connectTimeout = 15_000
            conn.readTimeout = 30_000
            conn.doOutput = true
            conn.instanceFollowRedirects = false
            conn.setRequestProperty("Content-Type", "application/json")
            conn.setRequestProperty("Accept", "application/json")
            conn.setRequestProperty("Cookie", cookie)
            conn.setRequestProperty("expo-origin", "trace://")
            conn.setRequestProperty("x-trace-client", "android/$clientVersion")
            conn.outputStream.use { it.write(json.toByteArray(Charsets.UTF_8)) }
            val code = conn.responseCode
            val stream = if (code >= 400) conn.errorStream else conn.inputStream
            val body = stream?.bufferedReader()?.use { it.readText() }
            return HttpResult(code, body, conn.getHeaderField("Retry-After"))
        } finally {
            conn.disconnect()
        }
    }
}

/**
 * Sequential upload loop, independent of WorkManager so it is unit-tested.
 * Oldest rows first, up to [UploadPayload.BATCH_MAX] per request, one request at a time. Stops at the first
 * retryable failure (the network or server is the problem, not the rows) or at a 401. A 400 on a batch is retried
 * one row at a time so one bad row cannot drop its neighbours.
 */
class UploadRunner(
    private val repo: OutboxRepository,
    private val http: CaptureHttp,
    private val clock: () -> Long = System::currentTimeMillis,
) {
    sealed class Result {
        data class Done(val uploaded: Int) : Result()
        data object Reconnect : Result()
        data class RetryLater(val delayMs: Long) : Result()
        data object NoCredentials : Result()
    }

    private sealed class Step {
        data class Progress(val uploaded: Int) : Step()
        data class Stop(val result: Result) : Step()
    }

    fun run(creds: SecureCreds.Creds?, reconnectNeeded: Boolean, onChange: () -> Unit = {}): Result {
        if (creds == null) return Result.NoCredentials
        if (reconnectNeeded) return Result.Reconnect
        val now = clock()
        repo.blockedUntil(now)?.let { return Result.RetryLater(it - now) }
        val url = creds.baseUrl.trimEnd('/') + "/api/captures/sync"
        var uploaded = 0
        val readable = mutableListOf<Pair<OutboxRow, String>>()
        for (row in repo.dueForUpload(now)) {
            val text = repo.plainText(row)
            if (text == null) {
                repo.markUnreadable(row)
                onChange()
            } else {
                readable += row to text
            }
        }
        for (chunk in readable.chunked(UploadPayload.BATCH_MAX)) {
            when (val step = send(url, creds, chunk, onChange)) {
                is Step.Progress -> uploaded += step.uploaded
                is Step.Stop -> return step.result
            }
        }
        return Result.Done(uploaded)
    }

    private fun send(url: String, creds: SecureCreds.Creds, chunk: List<Pair<OutboxRow, String>>, onChange: () -> Unit): Step {
        val attempt = chunk.maxOf { it.first.attempts } + 1
        val response = try {
            http.post(url, creds.apiKey, UploadPayload.build(chunk))
        } catch (_: IOException) {
            return retry(chunk, UploadPolicy.backoffMs(attempt))
        }
        return when (val d = UploadPolicy.decide(response.code, response.body, response.retryAfter, attempt, clock())) {
            is UploadPolicy.Decision.Results -> {
                var done = 0
                var missing = false
                for ((row, _) in chunk) {
                    when (val r = d.byId[row.id]) {
                        is UploadPolicy.Decision.Ack -> {
                            repo.markAcked(row, r)
                            done++
                        }
                        is UploadPolicy.Decision.Failed -> repo.markFailed(row, r.httpCode, r.errorCode)
                        else -> missing = true // the server skipped it: ask again later
                    }
                }
                onChange()
                if (missing) {
                    val missed = chunk.filter { d.byId[it.first.id] == null }
                    repo.markRetryAll(missed.map { it.first }, UploadPolicy.backoffMs(attempt))
                    Step.Stop(Result.RetryLater(UploadPolicy.backoffMs(attempt)))
                } else {
                    Step.Progress(done)
                }
            }
            is UploadPolicy.Decision.Failed ->
                if (chunk.size > 1) sendOneByOne(url, creds, chunk, onChange)
                else {
                    repo.markFailed(chunk[0].first, d.httpCode, d.errorCode)
                    onChange()
                    Step.Progress(0)
                }
            UploadPolicy.Decision.Reconnect -> Step.Stop(Result.Reconnect)
            is UploadPolicy.Decision.Retry -> retry(chunk, d.delayMs)
            is UploadPolicy.Decision.Ack -> retry(chunk, UploadPolicy.backoffMs(attempt)) // decide() never returns this alone
        }
    }

    private fun sendOneByOne(url: String, creds: SecureCreds.Creds, chunk: List<Pair<OutboxRow, String>>, onChange: () -> Unit): Step {
        var uploaded = 0
        for (one in chunk) {
            when (val step = send(url, creds, listOf(one), onChange)) {
                is Step.Progress -> uploaded += step.uploaded
                is Step.Stop -> return step
            }
        }
        return Step.Progress(uploaded)
    }

    private fun retry(chunk: List<Pair<OutboxRow, String>>, delayMs: Long): Step {
        repo.markRetryAll(chunk.map { it.first }, delayMs)
        return Step.Stop(Result.RetryLater(delayMs))
    }
}

class UploadWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val graph = CaptureGraph.get(applicationContext)
        graph.repo.prune()
        // The user tapped "Send now": they are asking to retry immediately,
        // so drop any backoff left over from earlier failures.
        if (inputData.getBoolean(UploadScheduler.KEY_MANUAL, false)) graph.repo.resetRetryTimers()
        val runner = UploadRunner(graph.repo, UrlConnectionHttp(clientVersion(applicationContext)))
        val result = runner.run(graph.creds.get(), graph.settings.reconnectNeeded) { CaptureEvents.notifyChanged() }
        when (result) {
            is UploadRunner.Result.Done -> {
                if (result.uploaded > 0) graph.settings.lastSyncMillis = System.currentTimeMillis()
                UploadScheduler.scheduleHeld(applicationContext, graph.repo.nextHoldExpiry())
            }
            UploadRunner.Result.Reconnect -> {
                // Stop: no retries with a dead session. setCredentials re-kicks us.
                graph.settings.reconnectNeeded = true
            }
            is UploadRunner.Result.RetryLater -> UploadScheduler.scheduleRetry(applicationContext, result.delayMs)
            UploadRunner.Result.NoCredentials -> Unit
        }
        CaptureEvents.notifyChanged()
        Result.success()
    }
}

private fun clientVersion(context: Context): String = try {
    context.packageManager.getPackageInfo(context.packageName, 0).versionName?.substringBefore('+').orEmpty().ifEmpty { "0" }
} catch (_: Exception) {
    "0"
}

object UploadScheduler {
    private const val NOW = "capture_upload_now"
    private const val RETRY = "capture_upload_retry"
    private const val HELD = "capture_upload_held"
    const val KEY_MANUAL = "manual"

    private fun request(delayMs: Long, manual: Boolean = false) = OneTimeWorkRequestBuilder<UploadWorker>()
        .setInputData(workDataOf(KEY_MANUAL to manual))
        .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
        .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, UploadPolicy.BASE_BACKOFF_MS, TimeUnit.MILLISECONDS)
        .setInitialDelay(delayMs.coerceAtLeast(0), TimeUnit.MILLISECONDS)
        .build()

    /** Upload whatever is due as soon as there is network. */
    fun kick(context: Context, manual: Boolean = false) {
        WorkManager.getInstance(context).enqueueUniqueWork(NOW, ExistingWorkPolicy.APPEND_OR_REPLACE, request(0, manual))
    }

    /** Honour Retry-After / backoff for the whole queue. */
    fun scheduleRetry(context: Context, delayMs: Long) {
        WorkManager.getInstance(context).enqueueUniqueWork(RETRY, ExistingWorkPolicy.REPLACE, request(delayMs))
    }

    /** Wake up when the earliest held notification's 5-minute hold ends. */
    fun scheduleHeld(context: Context, holdUntil: Long?) {
        if (holdUntil == null) return
        val delay = holdUntil - System.currentTimeMillis() + 1_000
        WorkManager.getInstance(context).enqueueUniqueWork(HELD, ExistingWorkPolicy.REPLACE, request(delay))
    }
}

/** Pushes "outbox changed" to the Flutter UI when an engine is attached. */
object CaptureEvents {
    @Volatile var api: CaptureEventsApi? = null
    private val main = Handler(Looper.getMainLooper())

    fun notifyChanged() {
        main.post {
            val a = api ?: return@post
            CoroutineScope(Dispatchers.Main).launch { runCatching { a.onOutboxChanged() } }
        }
    }
}

/** Lazily built singletons shared by receivers, the worker and the host API. */
class CaptureGraph private constructor(context: Context) {
    val settings = CaptureSettings(context)
    val creds = SecureCreds(context)
    val repo = OutboxRepository(OutboxDatabase.get(context).outbox(), KeystoreTextCipher())

    companion object {
        @Volatile private var instance: CaptureGraph? = null
        fun get(context: Context): CaptureGraph =
            instance ?: synchronized(this) { instance ?: CaptureGraph(context.applicationContext).also { instance = it } }
    }
}
