package app.trace.money.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.Bundle
import android.widget.RemoteViews
import app.trace.money.R
import app.trace.money.capture.KeystoreTextCipher
import java.time.LocalDate

/**
 * The "Left today" home screen widget. It only draws what [WidgetStore] holds (written by the app): no network,
 * no service, no alarms. Android asks for a redraw every 30 minutes (`updatePeriodMillis`) and the app asks
 * for one whenever it writes a new snapshot or a privacy flag changes. Two layouts from one provider: the
 * launcher's size picks 4x1 or 2x2.
 */
class ExpenseWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        draw(context, manager, ids)
        WidgetRefreshScheduler.onUpdateIfEmpty(context)
    }

    /** The first widget of any kind: book the background refresh and fill it now, without the app. */
    override fun onEnabled(context: Context) = WidgetRefreshScheduler.onWidgetEnabled(context)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, newOptions: Bundle) {
        draw(context, manager, intArrayOf(id))
    }

    /** The last widget was removed: nothing of the numbers stays on the phone for it. */
    override fun onDisabled(context: Context) {
        try {
            store(context).wipe()
        } catch (_: Exception) {
        }
        WidgetRefreshScheduler.cancelIfNone(context)
    }

    companion object {
        fun store(context: Context) = WidgetStore(PrefsBlobStore(context), KeystoreTextCipher("widget_snapshot_key"))

        /** Draws every widget again from what is stored. Safe to call with no widget placed. */
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, ExpenseWidgetProvider::class.java))
            if (ids.isNotEmpty()) draw(context, manager, ids)
        }

        /** True when at least one widget is on a home screen (writes are skipped when not). */
        fun hasWidgets(context: Context): Boolean {
            val manager = AppWidgetManager.getInstance(context) ?: return false
            return manager.getAppWidgetIds(ComponentName(context, ExpenseWidgetProvider::class.java)).isNotEmpty()
        }

        private fun draw(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val state = try {
                store(context).state()
            } catch (_: Exception) {
                WidgetState.NoData
            }
            val view = WidgetPresenter.present(state, System.currentTimeMillis(), LocalDate.now().toString())
            for (id in ids) {
                // One widget that cannot be drawn must not stop the others, or throw out of onUpdate.
                try {
                    val options = manager.getAppWidgetOptions(id)
                    val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
                    val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, WidgetLayoutChoice.ADD_FROM_DP)
                    val tall = WidgetLayoutChoice.isTall(minHeight)
                    val showAdd = WidgetLayoutChoice.showsAdd(minHeight, minWidth)
                    manager.updateAppWidget(id, render(context, view, tall, tall && WidgetLayoutChoice.showsNote(minHeight), showAdd))
                } catch (_: Exception) {
                }
            }
        }

        internal fun render(context: Context, view: WidgetView, tall: Boolean, showNote: Boolean, showAdd: Boolean): RemoteViews {
            val rv = RemoteViews(context.packageName, if (tall) R.layout.widget_2x2 else R.layout.widget_4x1)
            // Only a roomy 2x2 has a line for the note. A single row stays quiet: one caption, one figure. A state that
            // needs words ("Hidden by Hide balance", "Open the app to refresh") puts them after the caption so nothing is lost.
            val joined = if (!showNote && view.mode != WidgetMode.READY && view.note.isNotEmpty()) "${view.caption} · ${view.note}" else view.caption
            rv.setTextViewText(R.id.widget_caption, joined)
            rv.setTextViewText(R.id.widget_figure, view.figure)
            if (showNote) rv.setTextViewText(R.id.widget_note, view.note)
            rv.setContentDescription(android.R.id.background, view.description)
            if (tall) {
                rv.setViewVisibility(R.id.widget_note, if (showNote) android.view.View.VISIBLE else android.view.View.GONE)
                val levels = listOf(
                    BarLevel.OK to R.id.widget_bar_ok,
                    BarLevel.WARN to R.id.widget_bar_warn,
                    BarLevel.OVER to R.id.widget_bar_over,
                )
                rv.setViewVisibility(R.id.widget_bar_none, if (view.percent == null) android.view.View.VISIBLE else android.view.View.GONE)
                for ((level, id) in levels) {
                    val show = view.percent != null && view.level == level
                    rv.setViewVisibility(id, if (show) android.view.View.VISIBLE else android.view.View.GONE)
                    if (show) rv.setProgressBar(id, 100, view.percent, false)
                }
            }
            rv.setOnClickPendingIntent(android.R.id.background, open(context, null, 0))
            rv.setOnClickPendingIntent(R.id.widget_add, open(context, WidgetLaunch.ACTION_QUICK_ADD, 1))
            rv.setViewVisibility(R.id.widget_add, if (view.mode == WidgetMode.DISCONNECTED || !showAdd) android.view.View.GONE else android.view.View.VISIBLE)
            return rv
        }

        private fun open(context: Context, action: String?, request: Int): PendingIntent =
            WidgetIntents.open(context, action, request)
    }
}
