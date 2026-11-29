package com.trace.capture

import android.content.Context
import android.content.Intent
import com.facebook.react.HeadlessJsTaskService
import com.facebook.react.bridge.Arguments
import com.facebook.react.jstasks.HeadlessJsTaskConfig

/**
 * Runs the JavaScript task "TraceCaptureSync" (registered in the app's entry
 * file): it parses waiting messages with @trace/sms-parser and sends the
 * batch. Allowed to run while the app is in the background.
 */
class CaptureSyncService : HeadlessJsTaskService() {
  override fun getTaskConfig(intent: Intent?): HeadlessJsTaskConfig =
    HeadlessJsTaskConfig(TASK, Arguments.createMap(), TIMEOUT_MS, true)

  companion object {
    const val TASK = "TraceCaptureSync"
    private const val TIMEOUT_MS = 60_000L
  }
}

object CaptureSync {
  /**
   * Starts the sync task. An SMS broadcast and a bound notification listener
   * may start a service from the background; if Android refuses anyway, the
   * messages wait in the outbox and the app sends them when it next opens.
   */
  fun start(context: Context) {
    try {
      HeadlessJsTaskService.acquireWakeLockNow(context)
      context.startService(Intent(context, CaptureSyncService::class.java))
    } catch (_: Exception) {
      // Background start refused: the app's foreground sync picks these up.
    }
  }
}
