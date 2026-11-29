package app.trace.money.widget

import android.content.Intent

/**
 * A widget button or row opens the app with one of the actions below ([ACTION_QUICK_ADD] and its siblings). Android hands that intent to
 * `MainActivity` before Flutter is ready, so it waits here until Dart asks for it (once, on start and on each
 * resume). The app opens the add sheet or screen only after it is unlocked and signed in; nothing about the widget's
 * numbers travels in the intent.
 */
object WidgetLaunch {
    const val ACTION_QUICK_ADD = "app.trace.money.action.QUICK_ADD"
    const val ACTION_ADD = "add"

    /** The Quick add widget's Income and Transfer buttons, and a Recent activity row or header (opens Activity). */
    const val ACTION_ADD_INCOME = "app.trace.money.action.ADD_INCOME"
    const val ACTION_TRANSFER = "app.trace.money.action.TRANSFER"
    const val ACTION_OPEN_ACTIVITY = "app.trace.money.action.OPEN_ACTIVITY"
    const val ACTION_OPEN_BUDGETS = "app.trace.money.action.OPEN_BUDGETS"

    @Volatile
    private var pending: String? = null

    /** What Dart is told for an intent action of ours: add, income, transfer, activity or budgets; null for any other. */
    fun launchFor(intentAction: String?): String? = when (intentAction) {
        ACTION_QUICK_ADD -> ACTION_ADD
        ACTION_ADD_INCOME -> "income"
        ACTION_TRANSFER -> "transfer"
        ACTION_OPEN_ACTIVITY -> "activity"
        ACTION_OPEN_BUDGETS -> "budgets"
        else -> null
    }

    /** Remembers the action an intent carries, if it is one of ours. */
    fun offer(intent: Intent?) {
        launchFor(intent?.action)?.let { pending = it }
    }

    /** The waiting action, once. */
    fun take(): String? {
        val a = pending
        pending = null
        return a
    }
}
