package com.trace.app.widget

import android.content.Context

/**
 * Pigeon host API for the widget. Everything here is best effort: a widget that cannot be drawn or stored must
 * never break the app, so errors are swallowed (and, by design, nothing about the numbers is logged).
 */
class WidgetHostApiImpl(
    context: Context,
    private val recentStore: () -> SectionStore<RecentSnapshot> = { WidgetSections.recentStore(context.applicationContext) },
    private val marker: () -> ConnectionMarker = { WidgetSections.marker(context.applicationContext) },
    private val hasRecent: () -> Boolean = { WidgetSections.hasRecent(context.applicationContext) },
    private val todayStore: () -> SectionStore<TodaySnapshot> = { WidgetSections.todayStore(context.applicationContext) },
    private val hasToday: () -> Boolean = { WidgetSections.hasToday(context.applicationContext) },
    private val flags: () -> TodayFlags = { PrefsTodayFlags(context.applicationContext) },
    private val cancelToday: () -> Unit = { TodayScheduler.cancelAll(context.applicationContext) },
    private val legacyWipe: () -> Unit = { WidgetLegacy.wipe(context.applicationContext) },
    private val ensureToday: () -> Unit = { TodayScheduler.ensure(context.applicationContext) },
    private val pin: () -> PinTodayHelper = { AppPinTodayHelper(context.applicationContext) },
    private val refreshSections: () -> Unit = { WidgetSections.refreshAll(context.applicationContext) },
    private val meta: () -> WidgetMeta = { PrefsWidgetMeta(context.applicationContext) },
    private val nowMillis: () -> Long = System::currentTimeMillis,
) : WidgetHostApi {
    override fun updateToday(data: WidgetTodayData) {
        val week = data.weekDates.size
        val snapshot = if (week == 7 && data.weekSpentMinor.size == 7 && data.weekFuture.size == 7) {
            TodaySnapshot(
                leftTodayMinor = data.leftTodayMinor,
                perDayMinor = data.perDayMinor,
                spentTodayMinor = data.spentTodayMinor,
                spentMonthMinor = data.spentMonthMinor,
                week = (0 until 7).map { TodayDay(data.weekDates[it], data.weekSpentMinor[it], data.weekFuture[it]) },
                todayKey = data.todayKey,
                currency = data.currencyCode.uppercase(),
                exponent = data.currencyExponent.toInt().coerceIn(0, 3),
                updatedAtMillis = data.updatedAtMillis,
                hidden = data.hidden,
            )
        } else {
            null
        }
        val currency = data.currencyCode.uppercase()
        // Kept even with no widget placed: a widget added later (and Quick add and Recent) read them.
        safely { remember(currency, data.hidden) }
        // Signed in and syncing: a Quick add widget stops asking to connect.
        safely { marker().markConnected() }
        safely {
            if (snapshot != null && hasToday()) {
                synchronized(WidgetLock.lock) {
                    val stored = (todayStore().state() as? SectionState.Data)?.value?.updatedAtMillis
                    if (isNewer(snapshot.updatedAtMillis, stored)) todayStore().save(snapshot) else todayStore().saveFlags(snapshot.hidden)
                }
                flags().apply {
                    signedOut = false
                    loading = false
                }
            }
        }
        // A Today widget is placed: make sure its hourly and midnight jobs exist (Disconnect cancelled them).
        safely { if (snapshot != null && hasToday()) ensureToday() }
        safely { refreshSections() }
    }

    override fun canPinToday(): Boolean {
        var can = false
        safely { can = !hasToday() && pin().supported() }
        return can
    }

    override fun requestPinToday(): Boolean {
        var shown = false
        safely { shown = pin().request() }
        return shown
    }

    override fun updateRecent(data: WidgetRecentData) {
        val snapshot = RecentSnapshot(
            rows = data.rows.take(RecentSnapshot.MAX_ROWS).map {
                RecentRow(it.title, it.category, it.dayKey, Math.abs(it.amountMinor), it.kind)
            },
            currency = data.currencyCode.uppercase(),
            exponent = data.currencyExponent.toInt().coerceIn(0, 3),
            updatedAtMillis = data.updatedAtMillis,
            hidden = data.hidden,
        )
        safely { remember(snapshot.currency, snapshot.hidden) }
        safely {
            if (hasRecent()) {
                synchronized(WidgetLock.lock) {
                    val stored = (recentStore().state() as? SectionState.Data)?.value?.updatedAtMillis
                    if (isNewer(snapshot.updatedAtMillis, stored)) recentStore().save(snapshot) else recentStore().saveFlags(snapshot.hidden)
                }
                refreshSections()
            }
        }
    }

    override fun setFlags(hidden: Boolean) {
        // Written even with no widget placed and no stored numbers: the app calls this at every start.
        safely { meta().apply { this.hidden = hidden } }
        safely {
            val recent = recentStore().saveFlags(hidden)
            val today = todayStore().saveFlags(hidden)
            if (recent || today) refreshSections()
        }
    }

    override fun clear() {
        // No account: nothing remembered for it.
        safely { meta().wipe() }
        markDisconnected()
    }

    /** Every widget says "Not connected": Disconnect, or the server said the key is dead. */
    fun markDisconnected() {
        // Always, even with no widget placed: a snapshot must not outlive Disconnect.
        synchronized(WidgetLock.lock) {
            // A kind with no widget placed is wiped, not marked: a widget of that kind added after reconnecting must say
            // "Open the app", not "Not connected".
            // Jobs already in flight drop their answer: it is for the account that is gone.
            safely { meta().bump() }
            safely { legacyWipe() }
            safely { if (hasToday()) todayStore().clear() else todayStore().wipe() }
            safely { flags().reset() }
            safely { cancelToday() }
            safely { if (hasRecent()) recentStore().clear() else recentStore().wipe() }
            safely { marker().markDisconnected() }
        }
        safely { refreshSections() }
    }

    override fun takeLaunchAction(): String? = WidgetLaunch.take()

    private fun remember(currency: String, hidden: Boolean) {
        meta().apply {
            this.currency = currency
            this.hidden = hidden
        }
    }

    /** Last writer wins by time: older numbers do not replace newer ones. A stored time in the future is a wrong clock and never blocks. */
    private fun isNewer(at: Long, stored: Long?): Boolean = stored == null || stored <= at || stored > nowMillis()

    private inline fun safely(block: () -> Unit) {
        try {
            block()
        } catch (_: Exception) {
        }
    }
}

/** Pinning the Today widget from the app (Android 8+): behind an interface so the host API runs in plain JVM tests. */
interface PinTodayHelper {
    fun supported(): Boolean
    fun request(): Boolean
}

class AppPinTodayHelper(private val context: Context) : PinTodayHelper {
    private fun manager() = android.appwidget.AppWidgetManager.getInstance(context)

    override fun supported(): Boolean = manager()?.isRequestPinAppWidgetSupported == true

    override fun request(): Boolean {
        val m = manager() ?: return false
        if (!m.isRequestPinAppWidgetSupported) return false
        return m.requestPinAppWidget(android.content.ComponentName(context, TodayWidgetProvider::class.java), null, null)
    }
}
