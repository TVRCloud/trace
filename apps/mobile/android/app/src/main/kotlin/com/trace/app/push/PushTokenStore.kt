package com.trace.app.push

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/**
 * The Firebase token, kept in EncryptedSharedPreferences (Keystore master key) like the session cookie: it is a
 * credential that lets a sender reach this phone. Never logged. The "asked for the permission" mark is not secret and
 * lives in plain prefs.
 */
@Suppress("DEPRECATION") // security-crypto 1.1.0 deprecates the API; still the specified store.
class PushTokenStore private constructor(context: Context) {
    private val secure: SharedPreferences = run {
        val master = MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build()
        EncryptedSharedPreferences.create(
            context,
            "push_secure",
            master,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    }
    private val meta: SharedPreferences = context.getSharedPreferences("push_meta", Context.MODE_PRIVATE)

    var token: String?
        get() = secure.getString("token", null)
        set(v) {
            if (v.isNullOrEmpty()) secure.edit().remove("token").apply() else secure.edit().putString("token", v).apply()
        }

    /** A one-way mark of the signed-in user the pushes are for; a push with another mark is dropped. */
    var userMark: String?
        get() = secure.getString("user_mark", null)
        set(v) {
            if (v.isNullOrEmpty()) secure.edit().remove("user_mark").apply() else secure.edit().putString("user_mark", v).apply()
        }

    /** True once the system permission prompt has been shown (separates "never asked" from "refused"). */
    var asked: Boolean
        get() = meta.getBoolean("asked", false)
        set(v) = meta.edit().putBoolean("asked", v).apply()

    fun clear() {
        secure.edit().clear().apply()
    }

    companion object {
        @Volatile private var instance: PushTokenStore? = null
        fun get(context: Context): PushTokenStore =
            instance ?: synchronized(this) { instance ?: PushTokenStore(context.applicationContext).also { instance = it } }
    }
}
