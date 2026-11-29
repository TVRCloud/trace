package com.trace.capture

import android.content.Context

/** Capture switches and the bank apps whose notifications are read. Kept in plain preferences: no secrets here. */
class CaptureSettings(context: Context) {
  private val prefs = context.applicationContext.getSharedPreferences("trace_capture", Context.MODE_PRIVATE)

  var smsEnabled: Boolean
    get() = prefs.getBoolean("sms", false)
    set(v) = prefs.edit().putBoolean("sms", v).apply()

  var notificationEnabled: Boolean
    get() = prefs.getBoolean("notification", false)
    set(v) = prefs.edit().putBoolean("notification", v).apply()

  /** Picked bank apps; every known app until the person changes the list. */
  var bankApps: Set<String>
    get() = prefs.getStringSet("bank_apps", null) ?: KNOWN_BANK_APPS.toSet()
    set(v) = prefs.edit().putStringSet("bank_apps", v).apply()

  /** Extra SMS senders the person allowed ("HDFCBK"). */
  var senderAllowlist: Set<String>
    get() = prefs.getStringSet("allowlist", emptySet()) ?: emptySet()
    set(v) = prefs.edit().putStringSet("allowlist", v).apply()

  companion object {
    /** Bank and payment apps the old app offered (CaptureHostApiImpl). Matches the manifest's <queries>. */
    val KNOWN_BANK_APPS = listOf(
      "com.snapwork.hdfc", "com.hdfcbank.payzapp", "com.csam.icici.bank.imobile", "com.sbi.lotusintouch",
      "com.sbi.SBIFreedomPlus", "com.axis.mobile", "com.msf.kbank.mobile", "com.idfcfirstbank.optimus",
      "com.google.android.apps.nbu.paisa.user", "com.phonepe.app", "net.one97.paytm", "in.org.npci.upiapp",
      "com.naviapp", "com.dreamplug.androidapp", "com.bankofbaroda.mconnect", "com.infrasofttech.indianbank",
    )
  }
}
