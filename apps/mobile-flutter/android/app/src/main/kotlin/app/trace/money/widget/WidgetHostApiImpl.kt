package app.trace.money.widget

import android.content.Context

/**
 * Pigeon host API for the widget. Everything here is best effort: a widget that cannot be drawn or stored must
 * never break the app, so errors are swallowed (and, by design, nothing about the numbers is logged).
 */
class WidgetHostApiImpl(
    context: Context,
    private val store: () -> WidgetStore = { ExpenseWidgetProvider.store(context.applicationContext) },
    private val refresh: () -> Unit = { ExpenseWidgetProvider.refreshAll(context.applicationContext) },
    private val hasWidgets: () -> Boolean = { ExpenseWidgetProvider.hasWidgets(context.applicationContext) },
    private val recentStore: () -> SectionStore<RecentSnapshot> = { WidgetSections.recentStore(context.applicationContext) },
    private val monthStore: () -> SectionStore<MonthSnapshot> = { WidgetSections.monthStore(context.applicationContext) },
    private val marker: () -> ConnectionMarker = { WidgetSections.marker(context.applicationContext) },
    private val hasRecent: () -> Boolean = { WidgetSections.hasRecent(context.applicationContext) },
    private val hasMonth: () -> Boolean = { WidgetSections.hasMonth(context.applicationContext) },
    private val refreshSections: () -> Unit = { WidgetSections.refreshAll(context.applicationContext) },
    private val meta: () -> WidgetMeta = { PrefsWidgetMeta(context.applicationContext) },
    private val ensureRefresh: () -> Unit = { WidgetRefreshScheduler.ensureOnce(context.applicationContext) },
    private val cancelRefresh: () -> Unit = { WidgetRefreshScheduler.cancel(context.applicationContext) },
    private val nowMillis: () -> Long = System::currentTimeMillis,
) : WidgetHostApi {
    override fun update(data: WidgetData) {
        val snapshot = WidgetSnapshot(
            leftTodayMinor = data.leftTodayMinor,
            dailyLimitMinor = data.dailyLimitMinor,
            spentMonthMinor = data.spentMonthMinor,
            currency = data.currencyCode.uppercase(),
            exponent = data.currencyExponent.toInt().coerceIn(0, 3),
            alertAtPercent = data.alertAtPercent.toInt().coerceIn(1, 100),
            updatedAtMillis = data.updatedAtMillis,
            dayKey = data.dayKey,
            hidden = data.hidden,
        )
        // The background refresh needs these when the app is not running, widget placed or not.
        safely { remember(snapshot.currency, snapshot.hidden) }
        // No widget placed: store nothing (the background refresh fills a widget placed later).
        // Signed in and syncing: a Quick add widget stops asking to connect.
        safely { marker().markConnected() }
        safely {
            if (hasWidgets()) {
                synchronized(WidgetLock.lock) {
                    val stored = (store().state() as? WidgetState.Data)?.snapshot?.updatedAtMillis
                    if (isNewer(snapshot.updatedAtMillis, stored)) store().save(snapshot) else store().saveFlags(snapshot.hidden)
                }
                refresh()
            }
        }
        safely { refreshSections() }
        safely { ensureRefresh() }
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

    override fun updateMonth(data: WidgetMonthData) {
        val snapshot = MonthSnapshot(
            spentTodayMinor = data.spentTodayMinor,
            spentMonthMinor = data.spentMonthMinor,
            currency = data.currencyCode.uppercase(),
            exponent = data.currencyExponent.toInt().coerceIn(0, 3),
            updatedAtMillis = data.updatedAtMillis,
            dayKey = data.dayKey,
            monthKey = data.monthKey,
            hidden = data.hidden,
            leftTodayMinor = data.leftTodayMinor,
            dailyLimitMinor = data.dailyLimitMinor,
            alertAtPercent = data.alertAtPercent.toInt().coerceIn(1, 100),
            rows = data.rows.take(MonthSnapshot.MAX_ROWS).map { MonthRow(it.title, it.category, it.amountMinor) },
            rowsComplete = data.rowsComplete,
            week = data.week.take(MonthSnapshot.MAX_WEEK).map { it.coerceAtLeast(0L) },
        )
        safely { remember(snapshot.currency, snapshot.hidden) }
        safely {
            if (hasMonth()) {
                synchronized(WidgetLock.lock) {
                    val stored = (monthStore().state() as? SectionState.Data)?.value?.updatedAtMillis
                    if (isNewer(snapshot.updatedAtMillis, stored)) monthStore().save(snapshot) else monthStore().saveFlags(snapshot.hidden)
                }
                refreshSections()
            }
        }
    }

    override fun spentTier(): Long = try {
        meta().spentTier.toLong()
    } catch (_: Exception) {
        0L
    }

    override fun setFlags(hidden: Boolean) {
        // First, before the stored copies: a background refresh that reads these after saving then follows them.
        // Written even with no widget placed and no stored numbers: the app calls this at every start.
        safely { meta().apply { this.hidden = hidden } }
        safely {
            if (store().saveFlags(hidden)) refresh()
        }
        safely {
            val recent = recentStore().saveFlags(hidden)
            val month = monthStore().saveFlags(hidden)
            if (recent || month) refreshSections()
        }
    }

    override fun clear() {
        // No account, no background refresh and nothing remembered for it.
        safely { cancelRefresh() }
        safely { meta().wipe() }
        markDisconnected()
    }

    /** Every widget says "Not connected": Disconnect, or the server said the key is dead. */
    fun markDisconnected() {
        // Always, even with no widget placed: a snapshot must not outlive Disconnect.
        synchronized(WidgetLock.lock) {
            // A kind with no widget placed is wiped, not marked: a widget of that kind added after reconnecting must say
            // "Open the app", not "Not connected".
            safely { if (hasWidgets()) store().clear() else store().wipe() }
            safely { if (hasRecent()) recentStore().clear() else recentStore().wipe() }
            safely { if (hasMonth()) monthStore().clear() else monthStore().wipe() }
            safely { marker().markDisconnected() }
        }
        safely {
            refresh()
            refreshSections()
        }
    }

    override fun takeLaunchAction(): String? = WidgetLaunch.take()

    private fun remember(currency: String, hidden: Boolean) {
        meta().apply {
            this.currency = currency
            this.hidden = hidden
        }
    }

    /** Last writer wins by time: older numbers (the background refresh made newer ones) do not replace them. A stored time in the future is a wrong clock and never blocks. */
    private fun isNewer(at: Long, stored: Long?): Boolean = stored == null || stored <= at || stored > nowMillis()

    private inline fun safely(block: () -> Unit) {
        try {
            block()
        } catch (_: Exception) {
        }
    }
}
