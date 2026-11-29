package app.trace.money.capture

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
import java.util.concurrent.TimeUnit

/** Builds the POST /api/integrations/captures body. */
object UploadPayload {
    fun build(row: OutboxRow, text: String): String = JSONObject().apply {
        put("text", text.take(OutboxRepository.MAX_TEXT))
        put("channel", row.channel)
        if (row.sender.isNotBlank()) put("sender", row.sender.take(64))
        row.packageName?.let { put("packageName", it.take(200)) }
        // zod .datetime() wants UTC with a Z suffix.
        put("receivedAt", Instant.ofEpochMilli(row.receivedAt).toString())
        row.alsoSeenIn?.split(',')?.map { it.trim() }?.filter { it == "sms" || it == "notification" }
            ?.takeIf { it.isNotEmpty() }
            ?.let { put("alsoSeenIn", JSONArray(it)) }
    }.toString()
}

data class HttpResult(val code: Int, val body: String?, val retryAfter: String?)

fun interface CaptureHttp {
    /** Throws IOException on network failure. */
    fun post(url: String, authorization: String, idempotencyKey: String, json: String): HttpResult
}

object UrlConnectionHttp : CaptureHttp {
    override fun post(url: String, authorization: String, idempotencyKey: String, json: String): HttpResult {
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.requestMethod = "POST"
            conn.connectTimeout = 15_000
            conn.readTimeout = 30_000
            conn.doOutput = true
            conn.instanceFollowRedirects = false
            conn.setRequestProperty("Content-Type", "application/json")
            conn.setRequestProperty("Accept", "application/json")
            conn.setRequestProperty("Authorization", authorization)
            conn.setRequestProperty("Idempotency-Key", idempotencyKey)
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
 * Oldest row first, one request at a time. Stops at the first retryable
 * failure (the network or server is the problem, not the row) or at a 401.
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

    fun run(creds: SecureCreds.Creds?, reconnectNeeded: Boolean, onChange: () -> Unit = {}): Result {
        if (creds == null) return Result.NoCredentials
        if (reconnectNeeded) return Result.Reconnect
        val now = clock()
        repo.blockedUntil(now)?.let { return Result.RetryLater(it - now) }
        val url = creds.baseUrl.trimEnd('/') + "/api/integrations/captures"
        var uploaded = 0
        for (row in repo.dueForUpload(now)) {
            val text = repo.plainText(row)
            if (text == null) {
                repo.markUnreadable(row)
                onChange()
                continue
            }
            val attempt = row.attempts + 1
            val response = try {
                http.post(url, "Bearer ${creds.apiKey}", row.id, UploadPayload.build(row, text))
            } catch (_: IOException) {
                val delay = UploadPolicy.backoffMs(attempt)
                repo.markRetry(row, delay)
                return Result.RetryLater(delay)
            }
            when (val d = UploadPolicy.decide(response.code, response.body, response.retryAfter, attempt, clock())) {
                is UploadPolicy.Decision.Ack -> {
                    repo.markAcked(row, d)
                    uploaded++
                    onChange()
                }
                is UploadPolicy.Decision.Failed -> {
                    repo.markFailed(row, d.httpCode, d.errorCode)
                    onChange()
                }
                UploadPolicy.Decision.Reconnect -> return Result.Reconnect
                is UploadPolicy.Decision.Retry -> {
                    repo.markRetry(row, d.delayMs)
                    return Result.RetryLater(d.delayMs)
                }
            }
        }
        return Result.Done(uploaded)
    }
}

class UploadWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val graph = CaptureGraph.get(applicationContext)
        graph.repo.prune()
        // The user tapped "Send now": they are asking to retry immediately,
        // so drop any backoff left over from earlier failures.
        if (inputData.getBoolean(UploadScheduler.KEY_MANUAL, false)) graph.repo.resetRetryTimers()
        val runner = UploadRunner(graph.repo, UrlConnectionHttp)
        val result = runner.run(graph.creds.get(), graph.settings.reconnectNeeded) { CaptureEvents.notifyChanged() }
        when (result) {
            is UploadRunner.Result.Done -> {
                if (result.uploaded > 0) graph.settings.lastSyncMillis = System.currentTimeMillis()
                UploadScheduler.scheduleHeld(applicationContext, graph.repo.nextHoldExpiry())
            }
            UploadRunner.Result.Reconnect -> {
                // Stop: no retries with a dead key. setCredentials re-kicks us.
                graph.settings.reconnectNeeded = true
            }
            is UploadRunner.Result.RetryLater -> UploadScheduler.scheduleRetry(applicationContext, result.delayMs)
            UploadRunner.Result.NoCredentials -> Unit
        }
        CaptureEvents.notifyChanged()
        Result.success()
    }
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
