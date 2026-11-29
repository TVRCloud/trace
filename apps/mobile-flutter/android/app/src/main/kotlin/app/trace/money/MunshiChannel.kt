package app.trace.money

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import app.trace.money.widget.WidgetLaunch
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * What Munshi needs from Android that has no plugin: this app's Settings page (to turn the microphone back on),
 * and, from the home screen's floating window, opening the full app or closing the window. Carries no figures.
 */
class MunshiChannel(private val activity: () -> Activity?) {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, NAME).setMethodCallHandler { call, result ->
            val a = activity()
            if (a == null) {
                result.success(null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "openAppSettings" -> {
                    a.startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + a.packageName))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                    result.success(null)
                }
                "openApp" -> {
                    a.startActivity(openAppIntent(a, call.argument<String>("action")))
                    // Only the floating window closes itself; the app stays where it is.
                    if (a is MunshiQuickActivity) a.finish()
                    result.success(null)
                }
                "closeQuick" -> {
                    if (a is MunshiQuickActivity) a.finish()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun unregister(messenger: BinaryMessenger) = MethodChannel(messenger, NAME).setMethodCallHandler(null)

    companion object {
        const val NAME = "expense_companion/munshi"

        /** The full app: on Activity for "activity", where it was otherwise. An explicit intent carrying only an action. */
        internal fun openAppIntent(a: Activity, action: String?): Intent =
            Intent(a, MainActivity::class.java).apply {
                this.action = if (action == "activity") WidgetLaunch.ACTION_OPEN_ACTIVITY else Intent.ACTION_MAIN
                if (action != "activity") addCategory(Intent.CATEGORY_LAUNCHER)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
    }
}
