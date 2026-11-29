package app.trace.money.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import app.trace.money.R

/**
 * The "Quick add" widget: Expense, Income and Transfer buttons that open the matching add form. It draws no
 * number, so the only state is whether the phone was disconnected (then a Connect prompt replaces the buttons).
 * Each button carries only an action; the app opens the form once it is unlocked and signed in.
 */
class QuickAddWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        draw(context, manager, ids)
        WidgetRefreshScheduler.onUpdateIfEmpty(context)
    }

    /** The first widget of any kind: book the background refresh (Quick add holds no numbers, but a later widget will). */
    override fun onEnabled(context: Context) = WidgetRefreshScheduler.onWidgetEnabled(context)

    override fun onDisabled(context: Context) = WidgetRefreshScheduler.cancelIfNone(context)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, newOptions: Bundle) =
        draw(context, manager, intArrayOf(id))

    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, QuickAddWidgetProvider::class.java))
            if (ids.isNotEmpty()) draw(context, manager, ids)
        }

        private fun draw(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val disconnected = try {
                WidgetSections.marker(context).isDisconnected()
            } catch (_: Exception) {
                false
            }
            val view = QuickAddPresenter.present(disconnected)
            for (id in ids) {
                try {
                    val options = manager.getAppWidgetOptions(id)
                    val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
                    val height = WidgetSizing.heightDp(options)
                    manager.updateAppWidget(id, render(context, view, WidgetSizing.quickAddShowsLabels(width, height)))
                } catch (_: Exception) {
                }
            }
        }

        internal fun render(context: Context, view: QuickAddView, labels: Boolean): RemoteViews {
            val rv = RemoteViews(context.packageName, R.layout.widget_quick_add)
            // Round icon buttons by default; labelled chips only when there is room. Disconnected: neither, a prompt.
            rv.setViewVisibility(R.id.widget_qa_compact, if (view.connected && !labels) View.VISIBLE else View.GONE)
            rv.setViewVisibility(R.id.widget_qa_full, if (view.connected && labels) View.VISIBLE else View.GONE)
            val actions = listOf(
                WidgetLaunch.ACTION_QUICK_ADD to listOf(R.id.widget_qac_expense, R.id.widget_qa_expense),
                WidgetLaunch.ACTION_ADD_INCOME to listOf(R.id.widget_qac_income, R.id.widget_qa_income),
                WidgetLaunch.ACTION_TRANSFER to listOf(R.id.widget_qac_transfer, R.id.widget_qa_transfer),
            )
            for ((i, entry) in actions.withIndex()) {
                val (action, buttons) = entry
                for (button in buttons) rv.setOnClickPendingIntent(button, WidgetIntents.open(context, action, 10 + i))
            }
            rv.setViewVisibility(R.id.widget_qa_connect, if (view.connected) View.GONE else View.VISIBLE)
            // Disconnected: the whole widget opens the app (Connect).
            rv.setOnClickPendingIntent(R.id.widget_qa_connect, WidgetIntents.open(context, null, 13))
            if (!view.connected) rv.setContentDescription(R.id.widget_qa_connect, view.description)
            return rv
        }
    }
}
