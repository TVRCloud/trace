package app.trace.money.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import app.trace.money.R
import java.time.LocalDate

/**
 * The "Recent activity" widget: a header and a scrolling list of the latest transactions, from what the app
 * saved (encrypted). The list is a collection widget: [RecentWidgetService] builds the rows from the same store.
 * With hide balance on (the app lock does not hide amounts) the rows keep merchant and day but show no amount (see [RecentPresenter]).
 */
class RecentWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        draw(context, manager, ids)
        WidgetRefreshScheduler.onUpdateIfEmpty(context)
    }

    /** The first widget of any kind: book the background refresh and fill it now, without the app. */
    override fun onEnabled(context: Context) = WidgetRefreshScheduler.onWidgetEnabled(context)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, newOptions: Bundle) =
        draw(context, manager, intArrayOf(id))

    /** The last Recent activity widget was removed: its rows do not stay on the phone. */
    override fun onDisabled(context: Context) {
        try {
            WidgetSections.recentStore(context).wipe()
        } catch (_: Exception) {
        }
        WidgetRefreshScheduler.cancelIfNone(context)
    }

    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, RecentWidgetProvider::class.java))
            if (ids.isNotEmpty()) draw(context, manager, ids)
        }

        fun load(context: Context): RecentView {
            val state = try {
                WidgetSections.recentStore(context).state()
            } catch (_: Exception) {
                SectionState.NoData
            }
            return RecentPresenter.present(state, System.currentTimeMillis(), LocalDate.now())
        }

        private fun draw(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val view = load(context)
            for (id in ids) {
                try {
                    val width = manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, WidgetSizing.RECENT_ROOMY_FROM_DP)
                    manager.updateAppWidget(id, render(context, id, view, WidgetSizing.recentIsRoomy(width)))
                } catch (_: Exception) {
                }
            }
            // The rows too (also on the 30-minute update, so "Today" is right after midnight).
            try {
                manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_recent_list)
            } catch (_: Exception) {
            }
        }

        internal fun render(context: Context, id: Int, view: RecentView, roomy: Boolean): RemoteViews {
            val rv = RemoteViews(context.packageName, R.layout.widget_recent)
            val service = Intent(context, RecentWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME)) // makes the intent unique per widget
            }
            rv.setTextViewText(R.id.widget_recent_title, context.getString(if (roomy) R.string.widget_recent_title else R.string.widget_recent_title_short))
            rv.setRemoteAdapter(R.id.widget_recent_list, service)
            val hasRows = view.items.isNotEmpty()
            rv.setViewVisibility(R.id.widget_recent_list, if (hasRows) View.VISIBLE else View.GONE)
            rv.setViewVisibility(R.id.widget_recent_empty, if (hasRows) View.GONE else View.VISIBLE)
            if (!hasRows) rv.setTextViewText(R.id.widget_recent_empty, view.message)
            // Disconnected: the add button has nothing to open, and the header just opens the app.
            val connected = view.mode != WidgetMode.DISCONNECTED
            rv.setViewVisibility(R.id.widget_recent_add, if (connected) View.VISIBLE else View.GONE)
            rv.setOnClickPendingIntent(R.id.widget_recent_header, WidgetIntents.open(context, WidgetLaunch.ACTION_OPEN_ACTIVITY, 20))
            rv.setOnClickPendingIntent(R.id.widget_recent_add, WidgetIntents.open(context, WidgetLaunch.ACTION_QUICK_ADD, 21))
            rv.setOnClickPendingIntent(R.id.widget_recent_empty, WidgetIntents.open(context, null, 22))
            rv.setPendingIntentTemplate(R.id.widget_recent_list, WidgetIntents.open(context, WidgetLaunch.ACTION_OPEN_ACTIVITY, 23, mutable = true))
            return rv
        }
    }
}
