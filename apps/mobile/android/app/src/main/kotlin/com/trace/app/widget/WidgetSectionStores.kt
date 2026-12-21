package com.trace.app.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import com.trace.app.capture.KeystoreTextCipher

/** Where the newer widgets keep their data on the phone, and how the app asks them to redraw. */
object WidgetSections {
    fun recentStore(context: Context) = SectionStore(
        PrefsBlobStore(context, "widget_recent"),
        KeystoreTextCipher("widget_recent_key"),
        RecentSnapshot::encode, RecentSnapshot::decode, RecentSnapshot::withFlags,
    )

    fun todayStore(context: Context) = SectionStore(
        PrefsBlobStore(context, "widget_today"),
        KeystoreTextCipher("widget_today_key"),
        TodaySnapshot::encode, TodaySnapshot::decode, TodaySnapshot::withFlags,
    )

    fun marker(context: Context) = ConnectionMarker(PrefsBlobStore(context, "widget_connection"))

    fun hasRecent(context: Context) = ids(context, RecentWidgetProvider::class.java).isNotEmpty()

    fun hasToday(context: Context) = ids(context, TodayWidgetProvider::class.java).isNotEmpty()

    /** Redraws every placed widget of the newer kinds from what is stored. */
    fun refreshAll(context: Context) {
        QuickAddWidgetProvider.refresh(context)
        RecentWidgetProvider.refresh(context)
        TodayWidgetProvider.refresh(context)
    }

    internal fun ids(context: Context, cls: Class<*>): IntArray {
        val manager = AppWidgetManager.getInstance(context) ?: return IntArray(0)
        return manager.getAppWidgetIds(ComponentName(context, cls))
    }
}
