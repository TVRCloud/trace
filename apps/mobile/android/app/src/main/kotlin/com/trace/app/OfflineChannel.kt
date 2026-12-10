package com.trace.app

import android.content.Context
import com.trace.app.capture.CaptureGraph
import com.trace.app.pending.PendingScheduler
import com.trace.app.pending.PendingStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Dart's `ChannelOfflineNative` (`lib/core/offline/offline_native.dart`): the pending writes list (encrypted file,
 * lease, the background job) and Better Auth's `session_data` cookie kept beside the session token in encrypted
 * storage (audit H3). Work runs off the main thread; nothing here is logged.
 */
class OfflineChannel(private val context: Context) {
    private val io = Executors.newSingleThreadExecutor()

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            io.execute {
                try {
                    val store = PendingStore.get(context)
                    val value: Any? = when (call.method) {
                        "loadPending" -> store.load()
                        "savePending" -> (call.arguments as? String)?.let { store.save(it) }
                        "clearPending" -> store.clear()
                        "schedulePending" -> PendingScheduler.schedule(context)
                        "cancelPending" -> PendingScheduler.cancel(context)
                        "lease" -> store.lease((call.arguments as? String) ?: "app")
                        "release" -> store.release((call.arguments as? String) ?: "app")
                        "setSessionData" -> {
                            val pair = call.arguments as? String
                            // One line, never a newline or NUL; the signed cache (session and user) is longer than the token.
                            val ok = pair == null || (pair.length <= 4096 && pair.none { it == '\r' || it == '\n' || it == '\u0000' })
                            if (ok) CaptureGraph.get(context).creds.setSessionData(pair)
                            null
                        }
                        else -> {
                            result.notImplementedOnMain()
                            return@execute
                        }
                    }
                    android.os.Handler(android.os.Looper.getMainLooper()).post { result.success(if (value is Unit) null else value) }
                } catch (_: Exception) {
                    android.os.Handler(android.os.Looper.getMainLooper()).post { result.error("offline_failed", "Offline storage failed", null) }
                }
            }
        }
    }

    private fun MethodChannel.Result.notImplementedOnMain() =
        android.os.Handler(android.os.Looper.getMainLooper()).post { notImplemented() }

    fun unregister(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(null)
    }

    companion object {
        const val CHANNEL = "trace/offline"
    }
}
