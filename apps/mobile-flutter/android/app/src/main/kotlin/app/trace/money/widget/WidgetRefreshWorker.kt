package app.trace.money.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import app.trace.money.alerts.UrlConnectionAlertsHttp
import app.trace.money.capture.CaptureGraph
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.Duration
import java.time.ZonedDateTime
import java.util.concurrent.TimeUnit

/** Where each placed widget kind is, and the production wiring of [WidgetRefresher]. */
object WidgetRefreshing {
    fun placed(context: Context): PlacedWidgets = PlacedWidgets(
        left = ExpenseWidgetProvider.hasWidgets(context),
        recent = WidgetSections.hasRecent(context),
        month = WidgetSections.hasMonth(context),
    )

    /** True when any widget of any kind (Quick add included) is on a home screen. */
    fun anyPlaced(context: Context): Boolean =
        placed(context).needsData || WidgetSections.ids(context, QuickAddWidgetProvider::class.java).isNotEmpty()

    fun refresher(context: Context): WidgetRefresher {
        val app = context.applicationContext
        val graph = CaptureGraph.get(app)
        return WidgetRefresher(
            http = UrlConnectionAlertsHttp,
            left = ExpenseWidgetProvider.store(app),
            recent = WidgetSections.recentStore(app),
            month = WidgetSections.monthStore(app),
            marker = WidgetSections.marker(app),
            meta = PrefsWidgetMeta(app),
            placed = { placed(app) },
            currentCreds = { graph.creds.get() },
            redraw = {
                ExpenseWidgetProvider.refreshAll(app)
                WidgetSections.refreshAll(app)
            },
            // A dead key is the same signal the upload path uses: the app asks for a reconnect, the widgets say so.
            onDeadKey = {
                graph.settings.reconnectNeeded = true
                WidgetHostApiImpl(app).markDisconnected()
            },
        )
    }
}

/** Fills the widgets from the server without the app running: every 30 minutes, once on add, once after midnight. */
class WidgetRefreshWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val graph = CaptureGraph.get(applicationContext)
        try {
            // A dead key waits for the app's own reconnect flow, and with no widget there is nothing to fill.
            if (graph.settings.reconnectNeeded || !WidgetRefreshScheduler.anyWidget(applicationContext)) return@withContext Result.success()
            when (WidgetRefreshing.refresher(applicationContext).run(graph.creds.get())) {
                WidgetRefresher.Outcome.RETRY -> Result.retry()
                else -> Result.success()
            }
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (_: Exception) {
            // Never log: the message could carry a figure. The next period tries again.
            Result.success()
        }
    }
}

object WidgetRefreshScheduler {
    private const val PERIODIC = "widget_refresh"
    private const val NOW = "widget_refresh_now"
    private const val MIDNIGHT = "widget_refresh_midnight"
    private val online = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()

    @Volatile private var ensuredThisProcess = false

    fun anyWidget(context: Context): Boolean = WidgetRefreshing.anyPlaced(context)

    /**
     * Whether a key is saved. Nothing is booked without one: cancelling work makes Android reload the app's widget
     * providers and tell them again that they were enabled, which would otherwise book the work straight back after
     * Disconnect.
     */
    private fun signedIn(context: Context): Boolean =
        try {
            CaptureGraph.get(context).creds.get() != null
        } catch (_: Exception) {
            false
        }

    /** Books the 30-minute check (WorkManager keeps it across reboots; KEEP leaves a booked one alone). */
    fun ensure(context: Context) {
        if (!signedIn(context)) return
        val request = PeriodicWorkRequestBuilder<WidgetRefreshWorker>(30, TimeUnit.MINUTES).setConstraints(online).build()
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(PERIODIC, ExistingPeriodicWorkPolicy.KEEP, request)
        scheduleMidnight(context)
        ensuredThisProcess = true
    }

    /** Cheap guard for callers that run often (every write from the app). */
    fun ensureOnce(context: Context) {
        if (!ensuredThisProcess && anyWidget(context)) ensure(context)
    }

    /** One refresh as soon as the network allows. Repeated calls while one waits are one refresh (KEEP). */
    fun refreshNow(context: Context) {
        if (!signedIn(context)) return
        val request = OneTimeWorkRequestBuilder<WidgetRefreshWorker>().setConstraints(online).build()
        WorkManager.getInstance(context).enqueueUniqueWork(NOW, ExistingWorkPolicy.KEEP, request)
    }

    /** A widget was added: book the schedule and fill it now. */
    fun onWidgetEnabled(context: Context) {
        safely { ensure(context) }
        safely { refreshNow(context) }
    }

    /** The phone booted or the app was updated: book the schedule and fill once, if a widget is placed. */
    fun onWidgetEnabledIfAny(context: Context) {
        safely { if (anyWidget(context)) onWidgetEnabled(context) }
    }

    /**
     * The app was given a key. A different key (another account, maybe on the same server) means the numbers on the
     * widgets are not this person's: they go, the remembered flags with them, and the refresh fills them again.
     */
    fun onCredentialsSet(context: Context, apiKey: String) {
        safely {
            val meta = PrefsWidgetMeta(context)
            val fingerprint = app.trace.money.alerts.KeyFingerprint.of(apiKey)
            val known = meta.keyFingerprint
            // A missing mark is an install from before the refresh existed: its figures are of unknown account, so they go too.
            if (known != fingerprint) {
                synchronized(WidgetLock.lock) {
                    ExpenseWidgetProvider.store(context).wipe()
                    WidgetSections.recentStore(context).wipe()
                    WidgetSections.monthStore(context).wipe()
                    meta.wipe()
                }
                ExpenseWidgetProvider.refreshAll(context)
                WidgetSections.refreshAll(context)
            }
            meta.keyFingerprint = fingerprint
        }
        onWidgetEnabledIfAny(context)
    }

    /** Disconnect, done natively so it does not depend on the app's Dart side: no job, widgets say "Not connected", nothing remembered. */
    fun onDisconnect(context: Context) {
        safely { WidgetHostApiImpl(context.applicationContext).clear() }
        safely { cancel(context) }
    }

    /** The launcher asked a widget to draw (add, resize, every 30 minutes) and a kind has nothing yet: fill it. */
    fun onUpdateIfEmpty(context: Context) {
        safely {
            // The first draw in a fresh process also refreshes once: the launcher's own 30-minute update then backs up
            // the job, and it covers work Android dropped (a Force stop cancels WorkManager's jobs).
            val freshProcess = !ensuredThisProcess
            ensureOnce(context)
            if (freshProcess || hasEmptyKind(context)) refreshNow(context)
        }
    }

    /** The last widget of every kind is gone: no reason to wake the phone. */
    fun cancelIfNone(context: Context) {
        safely { if (!anyWidget(context)) cancel(context) }
    }

    fun cancel(context: Context) {
        ensuredThisProcess = false
        val wm = WorkManager.getInstance(context)
        wm.cancelUniqueWork(PERIODIC)
        wm.cancelUniqueWork(NOW)
        wm.cancelUniqueWork(MIDNIGHT)
    }

    /**
     * A daily run that first fires a minute after the phone's next midnight, so "left today" and "this month" turn
     * over at once instead of waiting for the next 30-minute slot. A daily periodic rather than a chained one-time
     * request: a worker cannot replace its own unique work while it runs.
     */
    private fun scheduleMidnight(context: Context) {
        val now = ZonedDateTime.now()
        val next = now.toLocalDate().plusDays(1).atStartOfDay(now.zone).plusMinutes(1)
        val request = PeriodicWorkRequestBuilder<WidgetRefreshWorker>(24, TimeUnit.HOURS)
            .setConstraints(online)
            .setInitialDelay(Duration.between(now, next))
            .build()
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(MIDNIGHT, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    private fun hasEmptyKind(context: Context): Boolean {
        val p = WidgetRefreshing.placed(context)
        return (p.left && ExpenseWidgetProvider.store(context).state() == WidgetState.NoData) ||
            (p.recent && WidgetSections.recentStore(context).state() == SectionState.NoData) ||
            (p.month && WidgetSections.monthStore(context).state() == SectionState.NoData)
    }

    private inline fun safely(block: () -> Unit) {
        try {
            block()
        } catch (_: Exception) {
        }
    }
}
