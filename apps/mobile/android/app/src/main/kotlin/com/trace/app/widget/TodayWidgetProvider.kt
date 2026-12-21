package com.trace.app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.text.SpannableString
import android.text.Spanned
import android.text.style.StyleSpan
import android.graphics.Typeface
import android.view.View
import android.widget.RemoteViews
import com.trace.app.R

/**
 * The "Today" widget (default 2x1; 2x2, 4x1 and 4x2 by resize): what is left to spend today (or what was spent), a
 * bar of today against the amount, and from 2x2 the week as seven bars with a line at the daily amount. Draws what the
 * app (or the background refresh) saved, encrypted; [TodayPresenter] decides every word and privacy rule. The tap on
 * the Updated row asks for a refresh; every other tap opens the app.
 */
class TodayWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        draw(context, manager, ids)
        // Every system update (30 minutes) makes sure the jobs exist: they are cancelled by Disconnect (a running job may bring them back, harmless) or lost with a cleared WorkManager.
        try {
            TodayScheduler.ensure(context)
        } catch (_: Exception) {
        }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, newOptions: Bundle) =
        draw(context, manager, intArrayOf(id))

    /** The first Today widget was placed: say "Loading" until the first refresh fills it. */
    override fun onEnabled(context: Context) {
        try {
            PrefsTodayFlags(context).loading = true
            TodayScheduler.onEnabled(context)
        } catch (_: Exception) {
        }
    }

    /** The last Today widget was removed: its figures and jobs do not stay on the phone. */
    override fun onDisabled(context: Context) {
        try {
            WidgetSections.todayStore(context).wipe()
            PrefsTodayFlags(context).reset()
            TodayScheduler.cancelAll(context)
        } catch (_: Exception) {
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH) {
            try {
                // The broadcast is exported: taps closer than 30 seconds are ignored, and the job is never stacked.
                val flags = PrefsTodayFlags(context)
                if (flags.allowTap(System.currentTimeMillis())) {
                    flags.updating = true
                    refresh(context)
                    TodayScheduler.refreshOnTap(context)
                }
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        const val ACTION_REFRESH = "com.trace.app.action.TODAY_REFRESH"

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, TodayWidgetProvider::class.java))
            if (ids.isNotEmpty()) draw(context, manager, ids)
        }

        fun load(context: Context): TodayView {
            val state = try {
                WidgetSections.todayStore(context).state()
            } catch (_: Exception) {
                SectionState.NoData
            }
            val status = try {
                PrefsTodayFlags(context).status()
            } catch (_: Exception) {
                TodayStatus()
            }
            return TodayPresenter.present(state, status, System.currentTimeMillis())
        }

        private fun draw(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val view = load(context)
            for (id in ids) {
                try {
                    manager.updateAppWidget(id, build(context, manager, id, view))
                } catch (_: Exception) {
                }
            }
        }

        /**
         * Android 12+: one RemoteViews per size and the launcher picks the biggest that fits the widget as it is now
         * (portrait or landscape). Before: the size from the options for the current orientation.
         */
        private fun build(context: Context, manager: AppWidgetManager, id: Int, view: TodayView): RemoteViews {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val wide = WidgetSizing.TODAY_WIDE_FROM_DP.toFloat()
                val narrow = WidgetSizing.TODAY_NARROW_DP.toFloat()
                val tall = WidgetSizing.TODAY_TALL_FROM_DP.toFloat()
                val bar = WidgetSizing.TODAY_BAR_MIN_HEIGHT_DP.toFloat()
                val sizes = linkedMapOf(
                    SizeF(narrow, 40f) to render(context, view, TodaySize.SMALL, false),
                    SizeF(narrow, bar) to render(context, view, TodaySize.SMALL, true),
                    SizeF(narrow, tall) to render(context, view, TodaySize.SQUARE, true),
                    SizeF(wide, 40f) to render(context, view, TodaySize.WIDE, true),
                    SizeF(wide, tall) to render(context, view, TodaySize.WIDE_TALL, true),
                )
                return RemoteViews(sizes)
            }
            val landscape = context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
            val (width, height) = WidgetSizing.currentDp(manager.getAppWidgetOptions(id), landscape)
            return render(context, view, WidgetSizing.todaySize(width, height), WidgetSizing.todayShowsBar(height))
        }

        private val BARS = intArrayOf(R.id.today_bar_0, R.id.today_bar_1, R.id.today_bar_2, R.id.today_bar_3, R.id.today_bar_4, R.id.today_bar_5, R.id.today_bar_6)
        private val LETTERS = intArrayOf(R.id.today_letter_0, R.id.today_letter_1, R.id.today_letter_2, R.id.today_letter_3, R.id.today_letter_4, R.id.today_letter_5, R.id.today_letter_6)

        internal fun layoutFor(size: TodaySize): Int = when (size) {
            TodaySize.SMALL -> R.layout.widget_today_2x1
            TodaySize.SQUARE -> R.layout.widget_today_2x2
            TodaySize.WIDE -> R.layout.widget_today_4x1
            TodaySize.WIDE_TALL -> R.layout.widget_today_4x2
        }

        internal fun render(context: Context, view: TodayView, size: TodaySize, showBar: Boolean): RemoteViews {
            val rv = RemoteViews(context.packageName, layoutFor(size))
            val compact = size == TodaySize.SMALL || size == TodaySize.WIDE
            rv.setTextViewText(R.id.today_caption, view.caption)
            rv.setTextViewText(R.id.today_note, if (compact) view.compactNote else view.note)

            // The figure, or the loading block in its place. The over colour is a second view, never a colour set in code.
            val loading = view.mode == TodayMode.LOADING
            rv.setViewVisibility(R.id.today_figure, vis(!loading && !view.over))
            rv.setViewVisibility(R.id.today_figure_over, vis(!loading && view.over))
            rv.setViewVisibility(R.id.today_skeleton, vis(loading))
            rv.setTextViewText(R.id.today_figure, view.figure)
            rv.setTextViewText(R.id.today_figure_over, view.figure)
            rv.setViewVisibility(R.id.today_note, vis(!loading))

            // Today's thin bar (2x1 only: the others have today's bar in the strip).
            val bar = view.bar
            rv.setViewVisibility(R.id.today_bar_frame, vis(bar != null && showBar))
            if (bar != null) {
                rv.setViewVisibility(R.id.today_bar_ok, vis(!bar.over))
                rv.setViewVisibility(R.id.today_bar_over, vis(bar.over))
                rv.setProgressBar(R.id.today_bar_ok, 100, bar.percent, false)
            }

            // The week strip.
            val strip = view.strip
            rv.setViewVisibility(R.id.today_strip, vis(strip != null))
            rv.setViewVisibility(R.id.today_strip_group, vis(strip != null))
            if (strip != null) {
                rv.setViewVisibility(R.id.today_line, vis(strip.showLine))
                strip.bars.forEachIndexed { i, b ->
                    rv.setImageViewResource(BARS[i], drawableFor(b.look))
                    rv.setInt(BARS[i], "setImageLevel", b.level)
                    val letter = SpannableString(b.letter)
                    if (b.today) {
                        letter.setSpan(StyleSpan(Typeface.BOLD), 0, letter.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                    }
                    rv.setTextViewText(LETTERS[i], letter)
                }
            }
            rv.setViewVisibility(R.id.today_week_note, vis(view.weekNote.isNotEmpty()))
            rv.setTextViewText(R.id.today_week_note, view.weekNote)

            // The Updated row: its own 48dp target that refreshes.
            rv.setViewVisibility(R.id.today_updated, vis(view.updatedLine != null))
            rv.setTextViewText(R.id.today_updated_text, view.updatedLine.orEmpty())
            rv.setOnClickPendingIntent(R.id.today_updated, refreshIntent(context))

            // + opens the add sheet; with nowhere to add (not connected, signed out) it is hidden.
            val canAdd = view.mode != TodayMode.DISCONNECTED && view.mode != TodayMode.SIGNED_OUT
            rv.setViewVisibility(R.id.today_add, vis(canAdd))
            rv.setOnClickPendingIntent(R.id.today_add, WidgetIntents.open(context, WidgetLaunch.ACTION_QUICK_ADD, 31))

            // The body opens Home. A direct activity PendingIntent, so the system launch transition plays.
            rv.setOnClickPendingIntent(android.R.id.background, WidgetIntents.open(context, WidgetLaunch.ACTION_OPEN_HOME, 30))
            rv.setContentDescription(android.R.id.background, view.description)
            return rv
        }

        private fun drawableFor(look: DayLook): Int = when (look) {
            DayLook.PAST -> R.drawable.widget_today_bar_past
            DayLook.TODAY -> R.drawable.widget_today_bar_today
            DayLook.OVER -> R.drawable.widget_today_bar_over
            DayLook.CLIPPED -> R.drawable.widget_today_bar_clipped
            DayLook.FUTURE -> R.drawable.widget_today_bar_future
        }

        private fun vis(visible: Boolean) = if (visible) View.VISIBLE else View.GONE

        private fun refreshIntent(context: Context): PendingIntent {
            val intent = Intent(context, TodayWidgetProvider::class.java).apply { action = ACTION_REFRESH }
            return PendingIntent.getBroadcast(context, 32, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }
    }
}
