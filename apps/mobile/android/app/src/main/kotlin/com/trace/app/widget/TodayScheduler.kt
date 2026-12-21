package com.trace.app.widget

import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import com.trace.app.capture.CaptureGraph
import com.trace.app.pending.UrlConnectionPendingHttp
import com.trace.app.pending.clientVersion
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.ZoneId
import java.util.concurrent.TimeUnit

/** Runs [TodayRefresh] in the background and redraws the widget. Never logs a figure. */
class TodayRefreshWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val ctx = applicationContext
        // Before anything else (before the session is read): an account change after this point makes the answer be dropped.
        val generation = try { PrefsWidgetMeta(ctx).generation } catch (_: Exception) { 0 }
        if (!WidgetSections.hasToday(ctx)) {
            TodayScheduler.cancelAll(ctx)
            return@withContext Result.success()
        }
        val flags = PrefsTodayFlags(ctx)
        val creds = try {
            CaptureGraph.get(ctx).creds
        } catch (_: Exception) {
            null
        }
        val c = try {
            creds?.get()
        } catch (_: Exception) {
            null
        }
        // The slot this job was scheduled in, when it is a midnight job: the next midnight goes in the other slot, so
        // rescheduling never cancels the job that is running (and its retry).
        val slot = inputData.getInt(TodayScheduler.KEY_SLOT, -1).takeIf { it >= 0 }
        if (creds == null || c == null) { // signed out: the account is gone, nothing to fetch
            flags.loading = false
            TodayWidgetProvider.refresh(ctx)
            TodayScheduler.afterRun(ctx, slot)
            return@withContext Result.success()
        }
        val refresh = TodayRefresh(
            UrlConnectionPendingHttp(clientVersion(ctx)), WidgetSections.todayStore(ctx), PrefsWidgetMeta(ctx), flags,
            signedIn = { try { creds.get() != null } catch (_: Exception) { false } },
        )
        flags.updating = true // before the redraw, so it says "Updating…"
        TodayWidgetProvider.refresh(ctx)
        val outcome = try {
            refresh.run(c.baseUrl, creds.cookieHeader() ?: c.apiKey, generation)
        } catch (e: kotlinx.coroutines.CancellationException) {
            flags.updating = false
            throw e
        } catch (_: Exception) {
            TodayRefresh.Outcome.RETRY
        }
        TodayScheduler.afterRun(ctx, slot)
        TodayWidgetProvider.refresh(ctx)
        if (outcome == TodayRefresh.Outcome.RETRY && runAttemptCount < MAX_ATTEMPTS) {
            Result.retry()
        } else {
            if (outcome == TodayRefresh.Outcome.RETRY) refresh.giveUp()
            Result.success()
        }
    }

    private companion object {
        const val MAX_ATTEMPTS = 6
    }
}

/** The WorkManager jobs of the Today widget: all exist only while a Today widget is placed. */
object TodayScheduler {
    private const val NOW = "today_widget_now"
    private const val HOURLY = "today_widget_hourly"
    private const val MIDNIGHT = "today_widget_midnight_"
    internal const val KEY_SLOT = "slot"

    private fun constraints() = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()

    private fun request(delayMs: Long = 0, slot: Int? = null) = OneTimeWorkRequestBuilder<TodayRefreshWorker>()
        .setConstraints(constraints())
        .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
        .setInitialDelay(delayMs.coerceAtLeast(0), TimeUnit.MILLISECONDS)
        .apply { if (slot != null) setInputData(workDataOf(KEY_SLOT to slot)) }
        .build()

    /**
     * A refresh now (first placement, a captured payment). Not stacked: one already queued or running is enough.
     * [replace] (an account change) always starts a new one, since a running or queued one belongs to the old account.
     */
    fun refreshNow(context: Context, replace: Boolean = false) {
        WorkManager.getInstance(context).enqueueUniqueWork(NOW, if (replace) ExistingWorkPolicy.REPLACE else ExistingWorkPolicy.KEEP, request())
    }

    /**
     * A tap on the Updated row: replaces a job that is only waiting (ENQUEUED: backoff or no network yet) so the tap
     * runs now, and keeps one that is already running. The state is read off the calling thread.
     */
    fun refreshOnTap(context: Context) {
        Thread {
            try {
                val wm = WorkManager.getInstance(context)
                val waiting = wm.getWorkInfosForUniqueWork(NOW).get().any { it.state == androidx.work.WorkInfo.State.ENQUEUED }
                wm.enqueueUniqueWork(NOW, if (waiting) ExistingWorkPolicy.REPLACE else ExistingWorkPolicy.KEEP, request())
            } catch (_: Exception) {
            }
        }.start()
    }

    /** First placed: fill it at once and keep it fresh (hourly, network, battery not low) and across midnight. */
    fun onEnabled(context: Context) {
        ensure(context)
        refreshNow(context)
    }

    /**
     * Makes sure the hourly and the midnight job exist (each kept if already there). Called on every redraw and every
     * write from the app, so they come back after Disconnect and sign-in, a cleared WorkManager or an update.
     */
    fun ensure(context: Context) {
        val wm = WorkManager.getInstance(context)
        val hourly = PeriodicWorkRequestBuilder<TodayRefreshWorker>(1, TimeUnit.HOURS)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).setRequiresBatteryNotLow(true).build())
            .build()
        wm.enqueueUniquePeriodicWork(HOURLY, ExistingPeriodicWorkPolicy.KEEP, hourly)
        // A midnight job in either slot is enough; the read goes off the calling thread (a receiver's main thread).
        Thread {
            try {
                val pending = listOf(0, 1).any { slot ->
                    wm.getWorkInfosForUniqueWork(MIDNIGHT + slot).get().any { !it.state.isFinished }
                }
                if (!pending) wm.enqueueUniqueWork(MIDNIGHT + 0, ExistingWorkPolicy.KEEP, request(delayToMidnight(), 0))
            } catch (_: Exception) {
            }
        }.start()
    }

    /**
     * A run finished. A midnight job (in [slot]) schedules the next one in the other slot, replacing only that slot, so
     * the running job and its retry stay; any other run just makes sure a midnight job exists.
     */
    fun afterRun(context: Context, slot: Int?) {
        try {
            if (slot == null) {
                ensure(context)
            } else {
                val next = 1 - slot
                WorkManager.getInstance(context).enqueueUniqueWork(MIDNIGHT + next, ExistingWorkPolicy.REPLACE, request(delayToMidnight(), next))
            }
        } catch (_: Exception) {
        }
    }

    private fun delayToMidnight() = untilNextMidnight(System.currentTimeMillis(), ZoneId.systemDefault())

    /**
     * The last Today widget was removed, or Disconnect. A job that is running at that moment may call [ensure] again
     * when it ends; that is harmless, since a job without a session stops at once.
     */
    fun cancelAll(context: Context) {
        val wm = WorkManager.getInstance(context)
        wm.cancelUniqueWork(NOW)
        wm.cancelUniqueWork(HOURLY)
        wm.cancelUniqueWork(MIDNIGHT + 0)
        wm.cancelUniqueWork(MIDNIGHT + 1)
    }

    /** The capture hook: a sync that created a transaction refreshes a placed Today widget. One line at the call site. */
    fun onCaptured(context: Context, created: Int) {
        if (created <= 0) return
        try {
            if (WidgetSections.hasToday(context)) refreshNow(context)
        } catch (_: Exception) {
        }
    }

    /** Milliseconds from [nowMillis] to 00:01 of the next local day. */
    fun untilNextMidnight(nowMillis: Long, zone: ZoneId): Long {
        val now = Instant.ofEpochMilli(nowMillis).atZone(zone)
        val next = now.toLocalDate().plusDays(1).atStartOfDay(zone).plusMinutes(1)
        return next.toInstant().toEpochMilli() - nowMillis
    }
}
