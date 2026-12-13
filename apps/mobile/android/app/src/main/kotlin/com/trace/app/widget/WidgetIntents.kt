package com.trace.app.widget

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.trace.app.MainActivity

/**
 * The intents every widget uses to open the app. Always an explicit intent to `MainActivity` carrying only an
 * action (no figure, no id): the app decides what to open once it is unlocked and signed in.
 */
object WidgetIntents {
    /** [action] null opens the app as the launcher would. [request] keeps each button's PendingIntent apart. */
    fun open(context: Context, action: String?, request: Int, mutable: Boolean = false): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            this.action = action ?: Intent.ACTION_MAIN
            if (action == null) addCategory(Intent.CATEGORY_LAUNCHER)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        // A list's click template must be mutable (rows fill it in); the component stays explicit, so that is safe.
        val flag = if (mutable) PendingIntent.FLAG_MUTABLE else PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getActivity(context, request, intent, flag or PendingIntent.FLAG_UPDATE_CURRENT)
    }
}
