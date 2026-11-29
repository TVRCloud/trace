package app.trace.money.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import app.trace.money.R
import java.time.LocalDate

/**
 * The "Spent" widget (named `Month*` since it replaced "This month"): today's spending big, this month's under it, and
 * more as the person stretches it: four layouts picked from the launcher's size ([SpentTier], [WidgetSizing]). Like the
 * first widget it draws only what the app saved and follows the same privacy, staleness and new-day rules (see
 * [MonthPresenter]). Tap opens Activity; the largest layout also has the three add buttons and a list that scrolls
 * ([MonthWidgetService]).
 */
class MonthWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        draw(context, manager, ids)
        WidgetRefreshScheduler.onUpdateIfEmpty(context)
    }

    /** The first widget of any kind: book the background refresh and fill it now, without the app. */
    override fun onEnabled(context: Context) = WidgetRefreshScheduler.onWidgetEnabled(context)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, newOptions: android.os.Bundle) =
        draw(context, manager, intArrayOf(id))

    /** A widget was removed: the biggest layout placed may have gone, so the job stops asking for more than is shown. */
    override fun onDeleted(context: Context, ids: IntArray) {
        try {
            val manager = AppWidgetManager.getInstance(context) ?: return
            rememberTier(context, manager, context.resources.configuration.fontScale)
        } catch (_: Exception) {
        }
    }

    /** The last Spent widget was removed: its figures do not stay on the phone. */
    override fun onDisabled(context: Context) {
        try {
            WidgetSections.monthStore(context).wipe()
        } catch (_: Exception) {
        }
        try {
            PrefsWidgetMeta(context).spentTier = 0
        } catch (_: Exception) {
        }
        WidgetRefreshScheduler.cancelIfNone(context)
    }

    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, MonthWidgetProvider::class.java))
            if (ids.isNotEmpty()) draw(context, manager, ids)
        }

        /** What the Spent widgets say now, from the encrypted store (the list reads it too). */
        fun load(context: Context): MonthView {
            val state = try {
                WidgetSections.monthStore(context).state()
            } catch (_: Exception) {
                SectionState.NoData
            }
            return MonthPresenter.present(state, System.currentTimeMillis(), LocalDate.now())
        }

        private class Room(val width: Int, val height: Int, val tier: SpentTier)

        private fun room(manager: AppWidgetManager, id: Int, fontScale: Float): Room {
            val options = manager.getAppWidgetOptions(id)
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
            val height = WidgetSizing.heightDp(options)
            return Room(width, height, WidgetSizing.spentTier(width, height, fontScale))
        }

        private fun draw(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val view = load(context)
            val fontScale = context.resources.configuration.fontScale
            for (id in ids) {
                try {
                    val room = room(manager, id, fontScale)
                    val rv = when (room.tier) {
                        SpentTier.ONE -> render(context, view, WidgetSizing.spentShowsMonth(room.height))
                        else -> renderTier(context, id, view, room.tier, WidgetSizing.spentRows(room.tier, room.height, fontScale), room.width >= SPENT_LABELS_FROM_DP)
                    }
                    manager.updateAppWidget(id, rv)
                } catch (_: Exception) {
                }
            }
            // The list of the largest layout too (also on the 30-minute update, so a new day starts empty).
            try {
                manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_month_list)
            } catch (_: Exception) {
            }
            rememberTier(context, manager, fontScale)
        }

        /** Tells the background job the biggest layout placed, so it asks for the last days and more rows only when they show. */
        internal fun rememberTier(context: Context, manager: AppWidgetManager, fontScale: Float) {
            try {
                val all = manager.getAppWidgetIds(ComponentName(context, MonthWidgetProvider::class.java))
                val biggest = all.maxOfOrNull { room(manager, it, fontScale).tier.number } ?: 0
                val meta = PrefsWidgetMeta(context)
                val before = meta.spentTier
                if (before == biggest) return
                meta.spentTier = biggest
                // A widget just stretched to show more has nothing of it stored yet: fetch it now.
                if (biggest >= SpentTier.THREE.number && biggest > before) WidgetRefreshScheduler.refreshNow(context)
            } catch (_: Exception) {
            }
        }

        /** From this width (about four columns, as in Quick add) the three add buttons are labelled chips, else round icons. */
        const val SPENT_LABELS_FROM_DP = 320

        /** The smallest layout, as it always was: a caption, the figure and (from 80dp tall) this month. */
        internal fun render(context: Context, view: MonthView, showNote: Boolean): RemoteViews {
            val rv = RemoteViews(context.packageName, R.layout.widget_month)
            // A slim single row keeps one caption and one figure; a state that needs words ("Hidden by Hide balance", "Open the
            // app to refresh") then follows the caption so nothing is lost.
            val caption = if (!showNote && view.mode != WidgetMode.READY && view.note.isNotEmpty()) "${view.caption} · ${view.note}" else view.caption
            rv.setTextViewText(R.id.widget_month_caption, caption)
            rv.setTextViewText(R.id.widget_month_figure, view.figure)
            rv.setTextViewText(R.id.widget_month_note, view.note)
            rv.setViewVisibility(R.id.widget_month_note, if (showNote && view.note.isNotEmpty()) View.VISIBLE else View.GONE)
            rv.setContentDescription(android.R.id.background, view.description)
            val action = if (view.mode == WidgetMode.READY) WidgetLaunch.ACTION_OPEN_ACTIVITY else null
            rv.setOnClickPendingIntent(android.R.id.background, WidgetIntents.open(context, action, 30))
            return rv
        }

        private val BARS = listOf(
            BarLevel.OK to R.id.widget_month_bar_ok,
            BarLevel.WARN to R.id.widget_month_bar_warn,
            BarLevel.OVER to R.id.widget_month_bar_over,
        )
        private val WEEK = listOf(
            Triple(R.id.widget_month_w0, R.id.widget_month_w0_bar, R.id.widget_month_w0_today),
            Triple(R.id.widget_month_w1, R.id.widget_month_w1_bar, R.id.widget_month_w1_today),
            Triple(R.id.widget_month_w2, R.id.widget_month_w2_bar, R.id.widget_month_w2_today),
            Triple(R.id.widget_month_w3, R.id.widget_month_w3_bar, R.id.widget_month_w3_today),
            Triple(R.id.widget_month_w4, R.id.widget_month_w4_bar, R.id.widget_month_w4_today),
            Triple(R.id.widget_month_w5, R.id.widget_month_w5_bar, R.id.widget_month_w5_today),
            Triple(R.id.widget_month_w6, R.id.widget_month_w6_bar, R.id.widget_month_w6_today),
        )
        private val WEEK_LABELS = listOf(
            R.id.widget_month_w0_label, R.id.widget_month_w1_label, R.id.widget_month_w2_label, R.id.widget_month_w3_label,
            R.id.widget_month_w4_label, R.id.widget_month_w5_label, R.id.widget_month_w6_label,
        )
        private val ROWS = listOf(
            R.id.widget_month_row1 to (R.id.widget_month_row1_title to R.id.widget_month_row1_amount),
            R.id.widget_month_row2 to (R.id.widget_month_row2_title to R.id.widget_month_row2_amount),
            R.id.widget_month_row3 to (R.id.widget_month_row3_title to R.id.widget_month_row3_amount),
            R.id.widget_month_row4 to (R.id.widget_month_row4_title to R.id.widget_month_row4_amount),
            R.id.widget_month_row5 to (R.id.widget_month_row5_title to R.id.widget_month_row5_amount),
        )

        private fun vis(on: Boolean) = if (on) View.VISIBLE else View.GONE

        /**
         * The taller layouts. A block with nothing to say is hidden (never an empty slot) and the layouts are
         * top-aligned, so spare height is spare. [rowCount] is how many expenses the stacked layouts have room for
         * ([WidgetSizing.spentRows]); the largest layout lists them all; [labels] picks labelled chips over round icons.
         */
        internal fun renderTier(context: Context, id: Int, view: MonthView, tier: SpentTier, rowCount: Int, labels: Boolean): RemoteViews {
            val layout = when (tier) {
                SpentTier.TWO -> R.layout.widget_month_tall
                SpentTier.THREE -> R.layout.widget_month_wide
                else -> R.layout.widget_month_full
            }
            val rv = RemoteViews(context.packageName, layout)
            rv.setTextViewText(R.id.widget_month_caption, view.caption)
            rv.setTextViewText(R.id.widget_month_figure, view.figure)
            rv.setTextViewText(R.id.widget_month_note, view.note)
            rv.setViewVisibility(R.id.widget_month_note, vis(view.note.isNotEmpty()))
            rv.setContentDescription(android.R.id.background, listOf(view.description, view.more).filter { it.isNotEmpty() }.joinToString(". "))

            val left = view.left
            rv.setViewVisibility(R.id.widget_month_left, vis(left != null))
            if (left != null) {
                rv.setTextViewText(R.id.widget_month_left_line, left.line)
                rv.setTextViewText(R.id.widget_month_left_of, left.of)
                rv.setViewVisibility(R.id.widget_month_left_of, vis(left.of.isNotEmpty()))
                for ((level, bar) in BARS) {
                    val show = left.level == level
                    rv.setViewVisibility(bar, vis(show))
                    if (show) rv.setProgressBar(bar, 100, left.percent, false)
                }
            }

            // The last days: the strip is hidden with fewer than two (the first day of a month, or not fetched).
            val week = view.week
            rv.setViewVisibility(R.id.widget_month_week, vis(week.isNotEmpty() && tier != SpentTier.TWO))
            for ((i, ids) in WEEK.withIndex()) {
                val bar = week.getOrNull(i)
                rv.setViewVisibility(ids.first, vis(bar != null))
                if (bar == null) continue
                rv.setViewVisibility(ids.second, vis(!bar.today))
                rv.setViewVisibility(ids.third, vis(bar.today))
                rv.setInt(if (bar.today) ids.third else ids.second, "setImageLevel", bar.level)
                rv.setTextViewText(WEEK_LABELS[i], bar.label)
            }

            val hasText = view.rows.isNotEmpty() || view.rowsMessage.isNotEmpty()
            rv.setTextViewText(R.id.widget_month_rows_label, view.rowsLabel)
            if (tier == SpentTier.FOUR) {
                rv.setViewVisibility(R.id.widget_month_rows_label, vis(hasText))
                rv.setViewVisibility(R.id.widget_month_rows_message, vis(view.rows.isEmpty() && view.rowsMessage.isNotEmpty()))
                rv.setTextViewText(R.id.widget_month_rows_message, view.rowsMessage)
                rv.setViewVisibility(R.id.widget_month_list, vis(view.rows.isNotEmpty()))
                val service = Intent(context, MonthWidgetService::class.java).apply {
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                    data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME)) // unique per widget
                }
                rv.setRemoteAdapter(R.id.widget_month_list, service)
                rv.setPendingIntentTemplate(R.id.widget_month_list, WidgetIntents.open(context, WidgetLaunch.ACTION_OPEN_ACTIVITY, 34, mutable = true))
                val connected = view.mode != WidgetMode.DISCONNECTED
                val showChips = connected && labels
                rv.setViewVisibility(R.id.widget_month_qa_chips, vis(showChips))
                rv.setViewVisibility(R.id.widget_month_qa_icons, vis(connected && !labels))
                val buttons = listOf(
                    WidgetLaunch.ACTION_QUICK_ADD to listOf(R.id.widget_month_qa_expense, R.id.widget_month_qai_expense),
                    WidgetLaunch.ACTION_ADD_INCOME to listOf(R.id.widget_month_qa_income, R.id.widget_month_qai_income),
                    WidgetLaunch.ACTION_TRANSFER to listOf(R.id.widget_month_qa_transfer, R.id.widget_month_qai_transfer),
                )
                for ((i, entry) in buttons.withIndex()) {
                    for (button in entry.second) rv.setOnClickPendingIntent(button, WidgetIntents.open(context, entry.first, 31 + i))
                }
            } else {
                rv.setViewVisibility(R.id.widget_month_rows, vis(hasText))
                val shown = view.rows.take(rowCount)
                for ((i, ids) in ROWS.withIndex()) {
                    val row = shown.getOrNull(i)
                    rv.setViewVisibility(ids.first, vis(row != null))
                    if (row == null) continue
                    rv.setTextViewText(ids.second.first, row.title)
                    rv.setTextViewText(ids.second.second, row.amount)
                }
                rv.setViewVisibility(R.id.widget_month_rows_message, vis(view.rows.isEmpty() && view.rowsMessage.isNotEmpty()))
                rv.setTextViewText(R.id.widget_month_rows_message, view.rowsMessage)
            }
            val action = if (view.mode == WidgetMode.READY) WidgetLaunch.ACTION_OPEN_ACTIVITY else null
            rv.setOnClickPendingIntent(android.R.id.background, WidgetIntents.open(context, action, 30))
            return rv
        }
    }
}
