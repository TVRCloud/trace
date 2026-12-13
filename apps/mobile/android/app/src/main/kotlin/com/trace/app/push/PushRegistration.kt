package com.trace.app.push

import android.content.Context
import android.os.Build
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.trace.app.capture.CaptureGraph
import com.trace.app.pending.UrlConnectionPendingHttp
import com.trace.app.pending.clientVersion
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.util.concurrent.TimeUnit

/** The pure parts of registering a token with the server (`PUT /api/notifications/endpoints`), tested in `PushRegistrationTest`. */
object PushRegistration {
    const val MAX_LABEL = 60
    const val MAX_ATTEMPTS = 8

    enum class Outcome { DONE, RETRY, STOP }

    /** A short device name for the endpoint list: the phone model, 60 characters at most. */
    fun label(model: String?): String {
        val m = model?.trim().orEmpty().filter { !it.isISOControl() }
        return (m.ifEmpty { "Android phone" }).take(MAX_LABEL)
    }

    fun body(token: String, label: String): String =
        JSONObject().put("kind", "fcm").put("token", token).put("label", label).toString()

    /** 2xx done. Network, 408, 429 and 5xx try again. 401 and 403 stop quietly (Dart registers on the next start). Other 4xx stop. */
    fun outcome(code: Int): Outcome = when {
        code in 200..299 -> Outcome.DONE
        code == 408 || code == 429 || code >= 500 -> Outcome.RETRY
        else -> Outcome.STOP
    }
}

/** Registers the stored token in the background with the stored session cookie (the same way the pending saves go). */
class PushRegisterWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val token = PushTokenStore.get(applicationContext).token ?: return@withContext Result.success()
        val creds = CaptureGraph.get(applicationContext).creds
        val c = creds.get() ?: return@withContext Result.success() // signed out: Dart registers after the next sign-in
        val cookie = creds.cookieHeader() ?: c.apiKey
        try {
            val http = UrlConnectionPendingHttp(clientVersion(applicationContext))
            val body = PushRegistration.body(token, PushRegistration.label(Build.MODEL))
            val result = http.send("PUT", c.baseUrl + "/api/notifications/endpoints", cookie, body, emptyMap())
            when (PushRegistration.outcome(result.code)) {
                PushRegistration.Outcome.RETRY -> if (runAttemptCount >= PushRegistration.MAX_ATTEMPTS) Result.success() else Result.retry()
                else -> Result.success()
            }
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (_: Exception) {
            // Never log: the body holds the token.
            if (runAttemptCount >= PushRegistration.MAX_ATTEMPTS) Result.success() else Result.retry()
        }
    }
}

object PushScheduler {
    private const val WORK = "push_register"

    fun schedule(context: Context) {
        val request = OneTimeWorkRequestBuilder<PushRegisterWorker>()
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
            .build()
        // The newest token wins: a job already waiting reads the stored token when it runs, so replacing is safe.
        WorkManager.getInstance(context).enqueueUniqueWork(WORK, ExistingWorkPolicy.REPLACE, request)
    }

    fun cancel(context: Context) {
        WorkManager.getInstance(context).cancelUniqueWork(WORK)
    }
}
