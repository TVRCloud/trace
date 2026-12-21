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
import com.trace.smsparser.EXPENSE
import com.trace.smsparser.IgnoredParse
import com.trace.smsparser.InvestmentParse
import com.trace.smsparser.LoanEmiParse
import com.trace.smsparser.MandateParse
import com.trace.smsparser.MessageSource
import com.trace.smsparser.MoneyParse
import com.trace.smsparser.PARSER_VERSION
import com.trace.smsparser.UnknownParse
import com.trace.smsparser.parseCapture
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant
import java.time.ZoneId
import java.util.concurrent.TimeUnit

/**
 * What the phone makes of one captured message: the full `@trace/sms-parser` port (`packages/sms-parser-kotlin`).
 * A money read goes up; a message that is not a payment (an OTP is already gone, so: offers, reminders, failed
 * attempts, mandate and fund notices) stays on the phone ([Parsed.Skip]).
 */
object CaptureParsing {
    sealed class Parsed {
        data class Money(val parse: MoneyParse) : Parsed()
        data class Unknown(val reason: String? = null) : Parsed()
        data class Skip(val reason: String) : Parsed()
    }

    /** At most this many minor units: the server's limit for one amount. */
    private const val AMOUNT_MAX = 1_000_000_000_000L

    fun parse(row: OutboxRow, text: String): Parsed {
        // An SMS names its sender header, a notification the app that showed it.
        val source = if (row.channel == "sms") MessageSource(sender = row.sender) else MessageSource(packageName = row.packageName)
        return when (val r = parseCapture(text, row.receivedAt, source)) {
            is MoneyParse -> if (r.amountMinor in 1..AMOUNT_MAX) Parsed.Money(r) else Parsed.Unknown()
            // A loan EMI payment: money left, so it goes up for a look (no account digits, never auto-booked).
            is LoanEmiParse -> Parsed.Money(
                MoneyParse(
                    parserId = r.parserId,
                    confidence = 0.5,
                    type = EXPENSE,
                    amountMinor = r.amountMinor,
                    currency = r.currency,
                    merchant = r.lenderName,
                ),
            ).takeIf { r.amountMinor in 1..AMOUNT_MAX } ?: Parsed.Unknown()
            is IgnoredParse -> Parsed.Skip(r.reason)
            is MandateParse -> Parsed.Skip("mandate")
            is InvestmentParse -> Parsed.Skip("investment")
            UnknownParse -> Parsed.Unknown()
        }
    }
}

/**
 * Builds the `POST /api/captures/sync` body (`syncCapturesSchema` in `packages/shared/src/captures.ts`).
 * The server never gets the message text: only parsed fields and a content hash, plus, for a message the parser
 * could not read, a masked template of its wording (`format`, see [MessageFormat]). A confident read (0.8 or more,
 * a rupee amount) is booked by the server; the rest waits in Review.
 */
object UploadPayload {
    const val BATCH_MAX = 50

    fun build(rows: List<Pair<OutboxRow, String>>, zone: ZoneId = ZoneId.systemDefault()): String =
        JSONObject().put("items", JSONArray().apply { rows.forEach { (row, text) -> put(item(row, text, zone)) } }).toString()

    fun item(row: OutboxRow, text: String, zone: ZoneId = ZoneId.systemDefault()): JSONObject {
        val money = (CaptureParsing.parse(row, text) as? CaptureParsing.Parsed.Money)?.parse
        val parse = parse(money)
        return JSONObject().apply {
            put("id", row.id)
            put("channel", row.channel)
            put("sender", row.sender.trim().take(40).ifEmpty { null } ?: JSONObject.NULL)
            put("packageName", row.packageName?.take(120) ?: JSONObject.NULL)
            put("contentHash", row.textHash)
            put("receivedAt", row.receivedAt)
            put("localDate", Instant.ofEpochMilli(row.receivedAt).atZone(zone).toLocalDate().toString())
            put("parse", parse)
            // Only for a message that will land unmatched (the same test that flags the unmatched log): a masked
            // template, never the text. Absent for everything the parser read.
            if (money == null) MessageFormat.mask(text)?.let { put("format", it) }
        }
    }

    /**
     * The item's `parse` object: a money read, or `unknown` when [money] is null. Shared with the re-read after a
     * parser update ([RereadRunner]), which must send exactly this shape.
     */
    fun parse(money: MoneyParse?): JSONObject = JSONObject().apply {
        put("kind", if (money != null) "money" else "unknown")
        put("parserId", money?.parserId?.take(40) ?: "none")
        put("parserVersion", PARSER_VERSION)
        put("confidence", money?.confidence ?: 0.0)
        put("type", money?.type ?: JSONObject.NULL)
        put("amount", money?.amountMinor ?: JSONObject.NULL)
        put("currency", money?.currency ?: JSONObject.NULL)
        put("last4", money?.last4 ?: JSONObject.NULL)
        put("instrument", money?.instrument ?: JSONObject.NULL)
        put("merchant", money?.merchant?.take(100) ?: JSONObject.NULL)
        put("ref", money?.ref?.take(60) ?: JSONObject.NULL)
        put("bankName", money?.bankName?.take(60) ?: JSONObject.NULL)
        put("occurredAt", money?.date?.takeIf { it > 0 } ?: JSONObject.NULL)
        put("atm", money?.atm ?: false)
        put("cardPayment", money?.cardPayment ?: false)
        put("balance", money?.balanceMinor ?: JSONObject.NULL)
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
        data class Done(val uploaded: Int) : Result() {
            /** Acknowledged rows that became a transaction (not part of equality: only the Today widget hook reads it). */
            var created: Int = 0
                internal set
        }
        data object Reconnect : Result()
        data class RetryLater(val delayMs: Long) : Result()
        data object NoCredentials : Result()
    }

    private sealed class Step {
        data class Progress(val uploaded: Int) : Step()
        data class Stop(val result: Result) : Step()
    }

    /** How many acknowledged rows of the current run became a transaction (the Today widget refreshes on those). */
    private var created = 0

    fun run(creds: SecureCreds.Creds?, reconnectNeeded: Boolean, onChange: () -> Unit = {}): Result {
        created = 0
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
                continue
            }
            // Not a payment (an offer, a reminder, a failed attempt, a mandate or fund notice): it stays on the phone.
            val parsed = CaptureParsing.parse(row, text)
            if (parsed is CaptureParsing.Parsed.Skip) {
                repo.markSkipped(row, parsed.reason)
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
        return Result.Done(uploaded).also { it.created = created }
    }

    private fun send(url: String, creds: SecureCreds.Creds, chunk: List<Pair<OutboxRow, String>>, onChange: () -> Unit): Step {
        val attempt = chunk.maxOf { it.first.attempts } + 1
        val response = try {
            http.post(url, creds.cookie, UploadPayload.build(chunk))
        } catch (_: IOException) {
            return retry(chunk, UploadPolicy.backoffMs(attempt))
        }
        return when (val d = UploadPolicy.decide(response.code, response.body, response.retryAfter, attempt, clock())) {
            is UploadPolicy.Decision.Results -> {
                var done = 0
                var missing = false
                for ((row, text) in chunk) {
                    when (val r = d.byId[row.id]) {
                        is UploadPolicy.Decision.Ack -> {
                            // No parser format matched and the server queued it: keep the message in the on-device unmatched log.
                            if (r.transactionId != null) created++
                            repo.markAcked(row, r, unmatched = r.status == "queued" && CaptureParsing.parse(row, text) is CaptureParsing.Parsed.Unknown)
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
        val http = UrlConnectionHttp(clientVersion(applicationContext))
        val creds = graph.creds.get()
        val result = UploadRunner(graph.repo, http).run(creds, graph.settings.reconnectNeeded) { CaptureEvents.notifyChanged() }
        when (result) {
            is UploadRunner.Result.Done -> {
                if (result.uploaded > 0) graph.settings.lastSyncMillis = System.currentTimeMillis()
                com.trace.app.widget.TodayScheduler.onCaptured(applicationContext, result.created)
                UploadScheduler.scheduleHeld(applicationContext, graph.repo.nextHoldExpiry())
                // After an app update with a newer parser: read the messages waiting in Review again (once per version).
                if (creds != null) {
                    when (val reread = RereadRunner(graph.repo, http, graph.settings).run(creds) { CaptureEvents.notifyChanged() }) {
                        RereadRunner.Result.Reconnect -> graph.settings.reconnectNeeded = true
                        is RereadRunner.Result.RetryLater -> UploadScheduler.scheduleRetry(applicationContext, reread.delayMs)
                        is RereadRunner.Result.Done -> com.trace.app.widget.TodayScheduler.onCaptured(applicationContext, reread.created)
                        else -> Unit
                    }
                }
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
