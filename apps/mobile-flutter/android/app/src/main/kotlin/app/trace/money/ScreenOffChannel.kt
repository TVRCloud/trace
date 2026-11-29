package app.trace.money

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Tells Dart when the screen turns off, so the app lock can offer "lock when
 * the screen turns off" (leaving the app for another one does not count).
 * Registered while the engine is attached; only the app can receive it.
 */
class ScreenOffChannel(private val context: Context) {
    private var receiver: BroadcastReceiver? = null

    fun register(messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, CHANNEL)
        val r = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, intent: Intent?) {
                if (intent?.action == Intent.ACTION_SCREEN_OFF) channel.invokeMethod("screenOff", null)
            }
        }
        context.registerReceiver(r, IntentFilter(Intent.ACTION_SCREEN_OFF))
        receiver = r
    }

    fun unregister() {
        receiver?.let { runCatching { context.unregisterReceiver(it) } }
        receiver = null
    }

    companion object {
        const val CHANNEL = "expense_companion/screen"
    }
}
