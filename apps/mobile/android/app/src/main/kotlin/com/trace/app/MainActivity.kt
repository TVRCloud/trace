package com.trace.app

import com.trace.app.capture.CaptureEvents
import com.trace.app.capture.CaptureEventsApi
import com.trace.app.capture.CaptureHostApi
import com.trace.app.capture.CaptureHostApiImpl
import com.trace.app.push.PushEvents
import com.trace.app.push.PushEventsApi
import com.trace.app.push.PushHostApi
import com.trace.app.push.PushHostApiImpl
import com.trace.app.push.PushLaunch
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
    private var pushApi: PushHostApiImpl? = null
    private var screenOff: ScreenOffChannel? = null
    private var offline: OfflineChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        UpgradeCleanup.start(this)
        // Not after the system recreates the activity (process death): the launch intent is then an old one.
        if (savedInstanceState == null) {
            WidgetLaunch.offer(intent)
            // A tap on a push notification: Dart asks for it once the app is up (the lock comes first).
            PushLaunch.offer(intent)
        }
    }

    // singleTask (manifest): the widget's quick-add button or the installer's Open button reaches a running app here, then Dart asks on resume.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        WidgetLaunch.offer(intent)
        // The app may be open already (no resume follows): tell Dart.
        if (PushLaunch.offer(intent)) PushEvents.notifyOpened()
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
        val push = PushHostApiImpl(applicationContext) { this }
        pushApi = push
        PushHostApi.setUp(messenger, push)
        PushEvents.api = PushEventsApi(messenger)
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
        PushHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        PushEvents.api = null
        pushApi = null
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
        if (pushApi?.onPermissionResult(requestCode) == true) return
        if (hostApi?.onPermissionResult(requestCode, grantResults) != true) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }
}
