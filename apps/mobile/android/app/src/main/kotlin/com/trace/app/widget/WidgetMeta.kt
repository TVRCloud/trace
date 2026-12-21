package com.trace.app.widget

import android.content.Context

/**
 * The few facts the widgets keep when the app is not running, kept as a plain preferences file
 * (`widget_meta`). Nothing here is an amount, a name or a key: the privacy flag (Hide balance) the app last wrote, the base
 * currency code, and a short one-way mark of the API key (see `KeyFingerprint`) that says which account the
 * widget numbers belong to. Wiped on Disconnect. An unknown flag (null) makes the widgets say "Open the app once to set up". A `locked` entry an older build wrote is never read (the app lock does not hide amounts).
 */
interface WidgetMeta {
    var hidden: Boolean?
    var currency: String?
    var keyFingerprint: String?

    /**
     * Counts every wipe (Disconnect, another account). A background job takes it when it starts and drops its result if
     * it changed, so a request in flight never saves figures onto the wrong account.
     */
    val generation: Int

    /** Makes every job that started before now drop its result (Disconnect does not wipe the flags in some paths). */
    fun bump()

    fun wipe()
}

class PrefsWidgetMeta(context: Context) : WidgetMeta {
    private val prefs = context.applicationContext.getSharedPreferences("widget_meta", Context.MODE_PRIVATE)

    override var hidden: Boolean?
        get() = bool("hidden")
        set(v) = putBool("hidden", v)
    override var currency: String?
        get() = prefs.getString("currency", null)
        set(v) = prefs.edit().apply { if (v == null) remove("currency") else putString("currency", v) }.apply()
    override var keyFingerprint: String?
        get() = prefs.getString("fingerprint", null)
        set(v) = prefs.edit().apply { if (v == null) remove("fingerprint") else putString("fingerprint", v) }.apply()

    override val generation: Int get() = prefs.getInt("generation", 0)

    override fun bump() = prefs.edit().putInt("generation", generation + 1).apply()

    /** Clears every fact but keeps counting: the generation only goes up. */
    override fun wipe() = prefs.edit().clear().putInt("generation", generation + 1).apply()

    private fun bool(key: String): Boolean? = if (prefs.contains(key)) prefs.getBoolean(key, false) else null
    private fun putBool(key: String, v: Boolean?) =
        prefs.edit().apply { if (v == null) remove(key) else putBoolean(key, v) }.apply()
}

/** A short one-way mark of the session cookie (never the key). Equal marks mean the same key. */
object KeyFingerprint {
    fun of(apiKey: String): String =
        java.security.MessageDigest.getInstance("SHA-256").digest(apiKey.toByteArray(Charsets.UTF_8))
            .take(8).joinToString("") { "%02x".format(it) }
}
