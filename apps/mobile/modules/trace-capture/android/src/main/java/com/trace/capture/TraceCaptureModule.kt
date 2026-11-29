package com.trace.capture

import android.Manifest
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat
import expo.modules.kotlin.exception.Exceptions
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition

/**
 * What JavaScript can ask of capture (ADR 0025): status, switches, the
 * settings screens to open, the bank apps to watch, and the outbox (read the
 * waiting messages, then mark them sent or dropped).
 */
class TraceCaptureModule : Module() {
  private val context: Context
    get() = appContext.reactContext ?: throw Exceptions.ReactContextLost()

  private fun setComponent(cls: Class<*>, on: Boolean) {
    context.packageManager.setComponentEnabledSetting(
      ComponentName(context, cls),
      if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
      PackageManager.DONT_KILL_APP,
    )
  }

  private fun notificationAccess(): Boolean {
    val enabled = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: return false
    val me = ComponentName(context, BankNotificationListener::class.java)
    return enabled.split(":").any { ComponentName.unflattenFromString(it) == me }
  }

  private fun openScreen(intent: Intent) {
    context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
  }

  override fun definition() = ModuleDefinition {
    Name("TraceCapture")

    Function("status") {
      val settings = CaptureSettings(context)
      val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
      mapOf(
        "smsEnabled" to settings.smsEnabled,
        "notificationEnabled" to settings.notificationEnabled,
        "smsPermission" to (ContextCompat.checkSelfPermission(context, Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED),
        "notificationAccess" to notificationAccess(),
        "batteryUnrestricted" to power.isIgnoringBatteryOptimizations(context.packageName),
        "waiting" to Outbox.get(context).count("ready"),
      )
    }

    Function("setSmsEnabled") { on: Boolean ->
      CaptureSettings(context).smsEnabled = on
      setComponent(SmsReceiver::class.java, on)
    }

    Function("setNotificationEnabled") { on: Boolean ->
      CaptureSettings(context).notificationEnabled = on
      setComponent(BankNotificationListener::class.java, on)
    }

    Function("openNotificationAccess") { openScreen(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)) }

    // App info: where "Allow restricted settings" lives (Android 13+, sideloaded apps).
    Function("openAppDetails") { openScreen(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))) }

    Function("openBatterySettings") { openScreen(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) }

    Function("bankApps") {
      val picked = CaptureSettings(context).bankApps
      CaptureSettings.KNOWN_BANK_APPS.map { pkg ->
        val label = runCatching {
          val pm = context.packageManager
          pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
        }.getOrNull()
        mapOf("packageName" to pkg, "label" to (label ?: pkg), "installed" to (label != null), "picked" to (pkg in picked))
      }
    }

    Function("setBankApps") { packages: List<String> ->
      CaptureSettings(context).bankApps = packages.filter { it in CaptureSettings.KNOWN_BANK_APPS }.toSet()
    }

    Function("readyItems") { limit: Int ->
      Outbox.get(context).ready(limit.coerceIn(1, 50)).map {
        mapOf(
          "id" to it.id,
          "channel" to it.channel,
          "sender" to it.sender,
          "packageName" to it.packageName,
          "text" to it.text,
          "hash" to it.hash,
          "receivedAt" to it.receivedAt.toDouble(),
        )
      }
    }

    Function("markItems") { ids: List<String>, status: String ->
      if (status != "sent" && status != "dropped") throw IllegalArgumentException("status must be sent or dropped")
      Outbox.get(context).mark(ids, status)
    }

    /** Starts the background sync task now (the app also syncs in the foreground). */
    Function("syncInBackground") { CaptureSync.start(context) }
  }
}
