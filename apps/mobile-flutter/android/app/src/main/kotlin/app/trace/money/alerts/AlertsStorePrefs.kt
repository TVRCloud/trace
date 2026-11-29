package app.trace.money.alerts

import android.content.Context

/** The alert check's memory in plain SharedPreferences (ids and a time, no alert text). */
class PrefsAlertsStore(context: Context) : AlertsStore {
    private val prefs = context.applicationContext.getSharedPreferences("alerts_state", Context.MODE_PRIVATE)

    override var enabled: Boolean
        get() = prefs.getBoolean("enabled", false)
        set(v) = prefs.edit().putBoolean("enabled", v).apply()

    override var watermark: Long?
        get() = prefs.getLong("watermark", -1L).takeIf { it >= 0 }
        set(v) = prefs.edit().apply { if (v == null) remove("watermark") else putLong("watermark", v) }.apply()

    override var notifiedIds: List<String>
        get() = prefs.getString("notified", "")?.split(',')?.filter { it.isNotEmpty() } ?: emptyList()
        set(v) = prefs.edit().putString("notified", v.joinToString(",")).apply()

    override var keyFingerprint: String?
        get() = prefs.getString("key_fp", null)
        set(v) = prefs.edit().apply { if (v == null) remove("key_fp") else putString("key_fp", v) }.apply()

    fun wipe() {
        prefs.edit().clear().apply()
    }
}
