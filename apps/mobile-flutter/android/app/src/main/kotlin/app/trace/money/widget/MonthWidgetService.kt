package app.trace.money.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import app.trace.money.R

/** Feeds the list of the largest Spent layout: today's expenses, rebuilt from the encrypted store on every data refresh. */
class MonthWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory =
        Factory(applicationContext, intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID))

    private class Factory(private val context: Context, @Suppress("unused") private val widgetId: Int) : RemoteViewsFactory {
        private var items: List<MonthRowView> = emptyList()

        private fun load() {
            items = MonthWidgetProvider.load(context).rows
        }

        override fun onCreate() = load() // not every launcher calls onDataSetChanged before the first getCount
        override fun onDataSetChanged() = load()
        override fun onDestroy() {
            items = emptyList()
        }

        override fun getCount(): Int = items.size

        override fun getViewAt(position: Int): RemoteViews {
            val rv = RemoteViews(context.packageName, R.layout.widget_month_list_row)
            val item = items.getOrNull(position) ?: return rv
            rv.setTextViewText(R.id.widget_month_list_title, item.title)
            rv.setTextViewText(R.id.widget_month_list_sub, item.subtitle)
            rv.setViewVisibility(R.id.widget_month_list_sub, if (item.subtitle.isEmpty()) android.view.View.GONE else android.view.View.VISIBLE)
            rv.setTextViewText(R.id.widget_month_list_amount, item.amount)
            rv.setContentDescription(R.id.widget_month_list_row, item.description)
            rv.setOnClickFillInIntent(R.id.widget_month_list_row, Intent())
            return rv
        }

        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount(): Int = 1
        override fun getItemId(position: Int): Long = position.toLong()
        override fun hasStableIds(): Boolean = false
    }
}
