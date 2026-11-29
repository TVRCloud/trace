package com.trace.app.alerts

import android.content.Context
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.trace.app.capture.CaptureGraph
import com.trace.app.capture.HttpResult
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit

object UrlConnectionAlertsHttp : AlertsHttp {
    override fun get(url: String, authorization: String): HttpResult {
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.requestMethod = "GET"
            conn.connectTimeout = 15_000
            conn.readTimeout = 30_000
            conn.instanceFollowRedirects = false
            conn.setRequestProperty("Accept", "application/json")
            conn.setRequestProperty("Cookie", authorization)
            conn.setRequestProperty("expo-origin", "trace://")
            conn.setRequestProperty("x-trace-client", "android")
            val code = conn.responseCode
            val stream = if (code >= 400) conn.errorStream else conn.inputStream
            return HttpResult(code, stream?.bufferedReader()?.use { it.readText() }, conn.getHeaderField("Retry-After"))
        } finally {
            conn.disconnect()
        }
    }
}

class AlertsWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val graph = CaptureGraph.get(applicationContext)
        // A dead key waits for the app's own reconnect flow.
        if (graph.settings.reconnectNeeded) return@withContext Result.success()
        val runner = AlertsRunner(UrlConnectionAlertsHttp, PrefsAlertsStore(applicationContext), SystemAlertsNotifier(applicationContext))
        try {
            when (runner.run(graph.creds.get())) {
                AlertsRunner.Outcome.RETRY -> Result.retry()
                else -> Result.success()
            }
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (_: Exception) {
            // Never log: the message could carry alert text. The next period tries again.
            Result.success()
        }
    }
}

object AlertsScheduler {
    private const val WORK = "alerts_poll"

    /** Starts the check every 15 minutes. Switching on from off starts from now, so old unread alerts stay quiet. */
    fun enable(context: Context) {
        val store = PrefsAlertsStore(context)
        if (!store.enabled || store.watermark == null) {
            store.notifiedIds = emptyList()
            store.watermark = System.currentTimeMillis()
            store.keyFingerprint = CaptureGraph.get(context).creds.get()?.let { KeyFingerprint.of(it.apiKey) }
            store.enabled = true
        }
        SystemAlertsNotifier.ensureChannel(context)
        val request = PeriodicWorkRequestBuilder<AlertsWorker>(15, TimeUnit.MINUTES)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    /** Stops the check and forgets what it knew. Also used by Disconnect. */
    fun disable(context: Context) {
        WorkManager.getInstance(context).cancelUniqueWork(WORK)
        PrefsAlertsStore(context).wipe()
        SystemAlertsNotifier.cancelAll(context)
    }

    /** New credentials (another key may be another account on the same server): start over from now, switch stays on. */
    fun resetForNewCredentials(context: Context, newApiKey: String) {
        val store = PrefsAlertsStore(context)
        if (!store.enabled) return
        store.notifiedIds = emptyList()
        store.watermark = System.currentTimeMillis()
        store.keyFingerprint = KeyFingerprint.of(newApiKey)
    }
}
