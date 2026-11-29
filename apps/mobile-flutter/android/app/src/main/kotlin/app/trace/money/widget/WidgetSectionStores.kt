package app.trace.money.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import app.trace.money.capture.KeystoreTextCipher

/** Where the newer widgets keep their data on the phone, and how the app asks them to redraw. */
object WidgetSections {
    fun recentStore(context: Context) = SectionStore(
        PrefsBlobStore(context, "widget_recent"),
        KeystoreTextCipher("widget_recent_key"),
        RecentSnapshot::encode, RecentSnapshot::decode, RecentSnapshot::withFlags,
    )

    fun monthStore(context: Context) = SectionStore(
        PrefsBlobStore(context, "widget_month"),
        KeystoreTextCipher("widget_month_key"),
        MonthSnapshot::encode, MonthSnapshot::decode, MonthSnapshot::withFlags,
    )

    fun marker(context: Context) = ConnectionMarker(PrefsBlobStore(context, "widget_connection"))

    fun hasRecent(context: Context) = ids(context, RecentWidgetProvider::class.java).isNotEmpty()
    fun hasMonth(context: Context) = ids(context, MonthWidgetProvider::class.java).isNotEmpty()

    /** Redraws every placed widget of the newer kinds from what is stored. */
    fun refreshAll(context: Context) {
        QuickAddWidgetProvider.refresh(context)
        RecentWidgetProvider.refresh(context)
        MonthWidgetProvider.refresh(context)
    }

    internal fun ids(context: Context, cls: Class<*>): IntArray {
        val manager = AppWidgetManager.getInstance(context) ?: return IntArray(0)
        return manager.getAppWidgetIds(ComponentName(context, cls))
    }
}
