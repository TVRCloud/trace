package app.trace.money.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews
import app.trace.money.R

/**
 * The "Munshi" widget: one tap opens Munshi's floating window over the home screen (not the app), where you ask by
 * voice or type. It draws no number and holds no data, so there is nothing to refresh, mask or wipe: the window
 * itself checks the connection and the app lock when it opens.
 */
class MunshiWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            try {
                manager.updateAppWidget(id, render(context))
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        internal fun render(context: Context): RemoteViews {
            val rv = RemoteViews(context.packageName, R.layout.widget_munshi)
            rv.setOnClickPendingIntent(R.id.widget_munshi_root, WidgetIntents.openMunshiWindow(context, 20))
            return rv
        }
    }
}
