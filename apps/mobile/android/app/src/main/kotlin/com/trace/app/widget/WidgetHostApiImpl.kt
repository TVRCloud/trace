package com.trace.app.widget

import android.content.Context

/**
 * Pigeon host API for the widget. Everything here is best effort: a widget that cannot be drawn or stored must
 * never break the app, so errors are swallowed (and, by design, nothing about the numbers is logged).
 */
class WidgetHostApiImpl(
    context: Context,
    private val store: () -> WidgetStore = { WidgetStores.leftToday(context.applicationContext) },
    private val recentStore: () -> SectionStore<RecentSnapshot> = { WidgetSections.recentStore(context.applicationContext) },
    private val marker: () -> ConnectionMarker = { WidgetSections.marker(context.applicationContext) },
    private val hasRecent: () -> Boolean = { WidgetSections.hasRecent(context.applicationContext) },
    private val refreshSections: () -> Unit = { WidgetSections.refreshAll(context.applicationContext) },
    private val meta: () -> WidgetMeta = { PrefsWidgetMeta(context.applicationContext) },
    private val nowMillis: () -> Long = System::currentTimeMillis,
) : WidgetHostApi {
    /**
     * The Left today message. No widget draws it any more, so nothing is stored: only the currency and Hide balance flag
     * are remembered (Quick add and Recent read them), and a signed-in write clears the "Not connected" marker.
     */
    override fun update(data: WidgetData) {
        // Kept even with no widget placed: a widget added later reads them.
        safely { remember(data.currencyCode.uppercase(), data.hidden) }
        // Signed in and syncing: a Quick add widget stops asking to connect.
        safely { marker().markConnected() }
        safely { refreshSections() }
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
            if (recentStore().saveFlags(hidden)) refreshSections()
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
            // The old Left today numbers of an earlier install never outlive Disconnect.
            safely { store().wipe() }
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
