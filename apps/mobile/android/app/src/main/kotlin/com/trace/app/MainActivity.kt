package com.trace.app

import com.trace.app.capture.CaptureEvents
import com.trace.app.capture.CaptureEventsApi
import com.trace.app.capture.CaptureHostApi
import com.trace.app.capture.CaptureHostApiImpl
import com.trace.app.update.UpdateHostApi
import com.trace.app.update.UpdateHostApiImpl
import com.trace.app.widget.WidgetHostApi
import com.trace.app.widget.WidgetHostApiImpl
import com.trace.app.widget.WidgetLaunch
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

// The biometric prompt (local_auth) needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    private var hostApi: CaptureHostApiImpl? = null
    private var screenOff: ScreenOffChannel? = null
    private var offline: OfflineChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        UpgradeCleanup.start(this)
        // Not after the system recreates the activity (process death): the launch intent is then an old one.
        if (savedInstanceState == null) WidgetLaunch.offer(intent)
    }

    // singleTop: the widget's quick-add button reaches a running app here, then Dart asks on resume.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        WidgetLaunch.offer(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val api = CaptureHostApiImpl(applicationContext) { this }
        hostApi = api
        CaptureHostApi.setUp(messenger, api)
        CaptureEvents.api = CaptureEventsApi(messenger)
        UpdateHostApi.setUp(messenger, UpdateHostApiImpl(applicationContext))
        WidgetHostApi.setUp(messenger, WidgetHostApiImpl(applicationContext))
        HapticsChannel(applicationContext).register(messenger)
        offline = OfflineChannel(applicationContext).also { it.register(messenger) }
        SecureWindowChannel { this }.register(messenger)
        screenOff?.unregister()
        screenOff = ScreenOffChannel(applicationContext).also { it.register(messenger) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        CaptureHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        UpdateHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        WidgetHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        SecureWindowChannel { this }.unregister(flutterEngine.dartExecutor.binaryMessenger)
        offline?.unregister(flutterEngine.dartExecutor.binaryMessenger)
        offline = null
        CaptureEvents.api = null
        hostApi = null
        screenOff?.unregister()
        screenOff = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Deprecated("Activity result API is not available without a plugin; this is the supported hook.")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (hostApi?.onPermissionResult(requestCode, grantResults) != true) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }
}
