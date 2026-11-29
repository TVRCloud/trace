package app.trace.money

import android.app.Activity
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Turns `FLAG_SECURE` on the app window on and off, so a screen that shows a passphrase or a backup summary is
 * left out of screenshots, screen recordings and the recent apps picture while it is open. Dart sets it when the
 * backup screen opens and clears it when the screen closes.
 */
class SecureWindowChannel(private val activity: () -> Activity?) {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "set") return@setMethodCallHandler result.notImplemented()
            val on = call.arguments as? Boolean ?: return@setMethodCallHandler result.error("bad_args", "Expected a boolean", null)
            val a = activity() ?: return@setMethodCallHandler result.error("no_activity", "No window", null)
            a.runOnUiThread {
                if (on) a.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                else a.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
            result.success(null)
        }
    }

    fun unregister(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(null)
    }

    companion object {
        const val CHANNEL = "expense_companion/secure_window"
    }
}
