package com.trace.app.widget

import android.content.Intent

/**
 * A widget button or row opens the app with one of the actions below ([ACTION_QUICK_ADD] and its siblings). Android hands that intent to
 * `MainActivity` before Flutter is ready, so it waits here until Dart asks for it (once, on start and on each
 * resume). The app opens the add sheet or screen only after it is unlocked and signed in; nothing about the widget's
 * numbers travels in the intent.
 */
object WidgetLaunch {
    const val ACTION_QUICK_ADD = "com.trace.app.action.QUICK_ADD"
    const val ACTION_ADD = "add"

    /** The Quick add widget's Received and Moved buttons, and a Recent activity row or header (opens Activity). */
    const val ACTION_ADD_INCOME = "com.trace.app.action.ADD_INCOME"
    const val ACTION_TRANSFER = "com.trace.app.action.TRANSFER"
    const val ACTION_OPEN_ACTIVITY = "com.trace.app.action.OPEN_ACTIVITY"
    const val ACTION_OPEN_BUDGETS = "com.trace.app.action.OPEN_BUDGETS"

    /** The Today widget's body (opens Home). */
    const val ACTION_OPEN_HOME = "com.trace.app.action.OPEN_HOME"

    @Volatile
    private var pending: String? = null

    /** What Dart is told for an intent action of ours: add, income, transfer, activity, budgets or home; null for any other. */
    fun launchFor(intentAction: String?): String? = when (intentAction) {
        ACTION_QUICK_ADD -> ACTION_ADD
        ACTION_ADD_INCOME -> "income"
        ACTION_TRANSFER -> "transfer"
        ACTION_OPEN_ACTIVITY -> "activity"
        ACTION_OPEN_BUDGETS -> "budgets"
        ACTION_OPEN_HOME -> "home"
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
