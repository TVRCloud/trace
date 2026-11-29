package app.trace.money

import app.trace.money.alerts.AlertsHostApi
import app.trace.money.alerts.AlertsHostApiImpl
import app.trace.money.alerts.AlertsLaunch
import app.trace.money.capture.CaptureEvents
import app.trace.money.capture.CaptureEventsApi
import app.trace.money.capture.CaptureHostApi
import app.trace.money.capture.CaptureHostApiImpl
import app.trace.money.update.UpdateHostApi
import app.trace.money.update.UpdateHostApiImpl
import app.trace.money.widget.WidgetHostApi
import app.trace.money.widget.WidgetHostApiImpl
import app.trace.money.widget.WidgetLaunch
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

// The biometric prompt (local_auth) needs a FragmentActivity.
open class MainActivity : FlutterFragmentActivity() {
    /** True in the home screen widget's floating window: same plumbing, but it must not take over the app's own events. */
    protected open val isQuickWindow: Boolean = false

    private var hostApi: CaptureHostApiImpl? = null
    private var alertsApi: AlertsHostApiImpl? = null
    private var screenOff: ScreenOffChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Not after the system recreates the activity (process death): the launch intent is then an old one.
        // The floating window never takes the app's launch actions: they are for MainActivity.
        if (!isQuickWindow && savedInstanceState == null) WidgetLaunch.offer(intent)
        if (!isQuickWindow && savedInstanceState == null) AlertsLaunch.offer(intent)
    }

    // singleTop: the widget's quick-add button reaches a running app here, then Dart asks on resume.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (isQuickWindow) return
        WidgetLaunch.offer(intent)
        AlertsLaunch.offer(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val api = CaptureHostApiImpl(applicationContext) { this }
        hostApi = api
        CaptureHostApi.setUp(messenger, api)
        if (!isQuickWindow) CaptureEvents.api = CaptureEventsApi(messenger)
        // The floating window needs only the saved key (above); the update, widget and alerts bridges are the app's.
        if (!isQuickWindow) {
            UpdateHostApi.setUp(messenger, UpdateHostApiImpl(applicationContext))
            WidgetHostApi.setUp(messenger, WidgetHostApiImpl(applicationContext))
            val alerts = AlertsHostApiImpl(applicationContext) { this }
            alertsApi = alerts
            AlertsHostApi.setUp(messenger, alerts)
        }
        HapticsChannel(applicationContext).register(messenger)
        SecureWindowChannel { this }.register(messenger)
        MunshiChannel { this }.register(messenger)
        if (!isQuickWindow) {
            screenOff?.unregister()
            screenOff = ScreenOffChannel(applicationContext).also { it.register(messenger) }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        CaptureHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        UpdateHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        WidgetHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        AlertsHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        alertsApi = null
        SecureWindowChannel { this }.unregister(flutterEngine.dartExecutor.binaryMessenger)
        MunshiChannel { this }.unregister(flutterEngine.dartExecutor.binaryMessenger)
        if (!isQuickWindow) CaptureEvents.api = null
        hostApi = null
        screenOff?.unregister()
        screenOff = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Deprecated("Activity result API is not available without a plugin; this is the supported hook.")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (hostApi?.onPermissionResult(requestCode, grantResults) != true &&
            alertsApi?.onPermissionResult(requestCode, grantResults) != true
        ) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }
}
