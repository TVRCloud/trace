package app.trace.money.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import app.trace.money.R

/** Feeds the Recent activity list. The rows are rebuilt from the encrypted store on every data refresh. */
class RecentWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory =
        Factory(applicationContext, intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID))

    private companion object {
        val ICON_VIEWS = mapOf(
            "income" to R.id.widget_row_icon_income,
            "transfer" to R.id.widget_row_icon_transfer,
            "expense" to R.id.widget_row_icon_expense,
        )
        val AMOUNT_VIEWS = listOf(R.id.widget_row_amount, R.id.widget_row_amount_income, R.id.widget_row_amount_quiet)
    }

    private class Factory(private val context: Context, private val widgetId: Int) : RemoteViewsFactory {
        private var items: List<RecentItem> = emptyList()
        private var roomy = true

        /** Rows with an icon need about three columns; a narrower widget gets the compact row. */
        private fun measure() {
            roomy = try {
                val width = AppWidgetManager.getInstance(context)
                    .getAppWidgetOptions(widgetId).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, WidgetSizing.RECENT_ROOMY_FROM_DP)
                WidgetSizing.recentIsRoomy(width)
            } catch (_: Exception) {
                true
            }
        }

        override fun onCreate() {
            // Not every launcher calls onDataSetChanged before the first getCount.
            measure()
            items = RecentWidgetProvider.load(context).items
        }

        override fun onDataSetChanged() {
            measure()
            items = RecentWidgetProvider.load(context).items
        }

        override fun onDestroy() {
            items = emptyList()
        }

        override fun getCount(): Int = items.size

        override fun getViewAt(position: Int): RemoteViews {
            val rv = RemoteViews(context.packageName, if (roomy) R.layout.widget_recent_row else R.layout.widget_recent_row_compact)
            val item = items.getOrNull(position) ?: return rv
            rv.setTextViewText(R.id.widget_row_title, item.title)
            rv.setTextViewText(R.id.widget_row_sub, item.subtitle)
            // The amount's colour comes from the layout (one view per tone), not from a colour read here: a colour
            // read here would stay as it was if the phone switches between light and dark before the next redraw.
            for (id in AMOUNT_VIEWS) {
                val show = viewFor(item.tone) == id
                rv.setViewVisibility(id, if (show) View.VISIBLE else View.GONE)
                if (show) rv.setTextViewText(id, item.amount)
            }
            // One icon per kind, shown one at a time (the vector colours resolve per theme in the launcher).
            if (roomy) {
                val icon = ICON_VIEWS[item.kind] ?: R.id.widget_row_icon_expense
                for (id in ICON_VIEWS.values) rv.setViewVisibility(id, if (id == icon) View.VISIBLE else View.GONE)
            }
            rv.setContentDescription(R.id.widget_recent_row, item.description)
            rv.setOnClickFillInIntent(R.id.widget_recent_row, Intent())
            return rv
        }

        private fun viewFor(tone: AmountTone): Int = when (tone) {
            AmountTone.INCOME -> R.id.widget_row_amount_income
            AmountTone.TRANSFER, AmountTone.MASKED -> R.id.widget_row_amount_quiet
            AmountTone.EXPENSE -> R.id.widget_row_amount
        }

        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount(): Int = 2
        override fun getItemId(position: Int): Long = position.toLong()
        override fun hasStableIds(): Boolean = false
    }
}
