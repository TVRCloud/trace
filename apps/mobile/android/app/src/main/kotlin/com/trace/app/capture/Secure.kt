package com.trace.app.capture

import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import java.net.URI
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

interface TextCipher {
    fun encrypt(plain: String): ByteArray
    fun decrypt(blob: ByteArray): String
}

/**
 * AES-256-GCM with a non-exportable key in Android Keystore. Blob layout:
 * 12-byte IV followed by ciphertext+tag.
 */
class KeystoreTextCipher(private val alias: String = "capture_text_key") : TextCipher {
    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getEntry(alias, null) as? KeyStore.SecretKeyEntry)?.let { return it.secretKey }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return gen.generateKey()
    }

    override fun encrypt(plain: String): ByteArray {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key())
        return c.iv + c.doFinal(plain.toByteArray(Charsets.UTF_8))
    }

    override fun decrypt(blob: ByteArray): String {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, blob, 0, 12))
        return String(c.doFinal(blob, 12, blob.size - 12), Charsets.UTF_8)
    }
}

object ServerUrl {
    private val EMULATOR_HOSTS = setOf("10.0.2.2")

    /**
     * Normalizes and validates the backend base URL. HTTPS only; a debuggable
     * build may also use cleartext to the emulator host loopback (10.0.2.2),
     * matching the debug network_security_config.
     */
    fun normalize(raw: String, allowEmulatorCleartext: Boolean): String {
        val trimmed = raw.trim().trimEnd('/')
        val uri = try {
            URI(trimmed)
        } catch (_: Exception) {
            throw IllegalArgumentException("Server URL is not valid")
        }
        val host = uri.host ?: throw IllegalArgumentException("Server URL needs a host")
        when (uri.scheme?.lowercase()) {
            "https" -> Unit
            "http" -> if (!(allowEmulatorCleartext && host in EMULATOR_HOSTS)) {
                throw IllegalArgumentException("Server URL must start with https://")
            }
            else -> throw IllegalArgumentException("Server URL must start with https://")
        }
        if (!uri.rawQuery.isNullOrEmpty() || !uri.rawFragment.isNullOrEmpty() || !uri.userInfo.isNullOrEmpty()) {
            throw IllegalArgumentException("Server URL must not contain credentials, a query or a fragment")
        }
        return trimmed
    }

    /** True when both URLs point at the same scheme, host and port (case-insensitive). */
    fun sameServer(a: String, b: String): Boolean = try {
        val x = URI(a.trim().trimEnd('/'))
        val y = URI(b.trim().trimEnd('/'))
        x.scheme?.lowercase() == y.scheme?.lowercase() && x.host?.lowercase() == y.host?.lowercase() && x.port == y.port
    } catch (_: Exception) {
        false
    }

    const val MAX_SESSION_LENGTH = 2048

    /**
     * The Better Auth session cookie as sent in a `Cookie` header (`better-auth.session_token=<token>.<sig>` or the
     * `__Secure-` variant). Opaque here: non-empty, one line, a sane length. The server decides if it is alive.
     */
    fun isValidSession(session: String): Boolean {
        val v = session.trim()
        return v.isNotEmpty() && v.length <= MAX_SESSION_LENGTH && v.none { it == '\r' || it == '\n' || it == '\u0000' }
    }
}

/**
 * Server URL + session cookie in EncryptedSharedPreferences backed by a Keystore
 * master key. The cookie is only read here and by the upload worker; Dart gets
 * the last 4 characters and a per-request header, never the stored value.
 */
@Suppress("DEPRECATION") // security-crypto 1.1.0 deprecates the API; still the specified store.
class SecureCreds(context: Context) {
    private val prefs: SharedPreferences = run {
        val master = MasterKey.Builder(context.applicationContext)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build()
        EncryptedSharedPreferences.create(
            context.applicationContext,
            "secure_creds",
            master,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    }

    /** [cookie] is the `Cookie` header to send: the token plus the session cache cookie when there is one (audit H3). */
    data class Creds(val baseUrl: String, val apiKey: String, val cookie: String = apiKey)

    fun set(baseUrl: String, apiKey: String) {
        // A new session token: the old session's cache cookie belongs to it, so it goes.
        prefs.edit().putString("url", baseUrl).putString("key", apiKey).remove("session_data").apply()
    }

    /**
     * Better Auth's signed session cache cookie (`name=value`), kept beside the token so the API can answer from it
     * instead of the database (ADR 0014, audit H3). Null removes it. Cleared with everything in [clear].
     */
    fun setSessionData(pair: String?) {
        if (pair.isNullOrEmpty()) prefs.edit().remove("session_data").apply()
        else prefs.edit().putString("session_data", pair).apply()
    }

    /** The `Cookie` header for a request: the session token, then the cache cookie when there is one. */
    fun cookieHeader(): String? {
        val key = prefs.getString("key", null) ?: return null
        val data = prefs.getString("session_data", null)
        return if (data.isNullOrEmpty()) key else "$key; $data"
    }

    fun clear() {
        prefs.edit().clear().apply()
    }

    fun get(): Creds? {
        val url = prefs.getString("url", null) ?: return null
        val key = prefs.getString("key", null) ?: return null
        return Creds(url, key, cookieHeader() ?: key)
    }
}

/** Non-secret capture settings (plain SharedPreferences). */
class CaptureSettings(context: Context) : RereadState {
    private val prefs = context.applicationContext.getSharedPreferences("capture_settings", Context.MODE_PRIVATE)

    var smsEnabled: Boolean
        get() = prefs.getBoolean("sms_enabled", false)
        set(v) = prefs.edit().putBoolean("sms_enabled", v).apply()

    var notificationEnabled: Boolean
        get() = prefs.getBoolean("notification_enabled", false)
        set(v) = prefs.edit().putBoolean("notification_enabled", v).apply()

    var bankApps: Set<String>
        get() = prefs.getStringSet("bank_apps", emptySet())?.toSet() ?: emptySet()
        set(v) = prefs.edit().putStringSet("bank_apps", v.toSet()).apply()

    var senderAllowlist: Set<String>
        get() = prefs.getStringSet("sender_allowlist", emptySet())?.toSet() ?: emptySet()
        set(v) = prefs.edit().putStringSet("sender_allowlist", v.map { it.trim().uppercase() }.filter { it.isNotEmpty() }.toSet()).apply()

    /** Accept any "XX-NAME" header, not just known banks. Off by default: headers are spoofable. */
    var allowGenericSenders: Boolean
        get() = prefs.getBoolean("allow_generic_senders", false)
        set(v) = prefs.edit().putBoolean("allow_generic_senders", v).apply()

    var lastSyncMillis: Long?
        get() = prefs.getLong("last_sync", -1L).takeIf { it > 0 }
        set(v) = prefs.edit().putLong("last_sync", v ?: -1L).apply()

    var reconnectNeeded: Boolean
        get() = prefs.getBoolean("reconnect_needed", false)
        set(v) = prefs.edit().putBoolean("reconnect_needed", v).apply()

    // The re-read after a parser update (RereadRunner): numbers only, never text.
    override var rereadParserVersion: Int
        get() = prefs.getInt("reread_parser_version", 0)
        set(v) = prefs.edit().putInt("reread_parser_version", v).apply()

    override var rereadAttempts: Int
        get() = prefs.getInt("reread_attempts", 0)
        set(v) = prefs.edit().putInt("reread_attempts", v).apply()

    override var rereadNotBefore: Long
        get() = prefs.getLong("reread_not_before", 0L)
        set(v) = prefs.edit().putLong("reread_not_before", v).apply()

    /**
     * How many messages the on-device filter skipped, by reason. Counts
     * only: the text and sender of a skipped message are never stored.
     */
    fun countSkip(decision: CaptureFilter.Decision) {
        val key = when (decision) {
            CaptureFilter.Decision.DROP_OTP -> "skip_otp"
            CaptureFilter.Decision.DROP_NO_MONEY -> "skip_not_payment"
            CaptureFilter.Decision.DROP_SENDER -> "skip_sender"
            else -> return
        }
        prefs.edit().putInt(key, prefs.getInt(key, 0) + 1).apply()
    }

    val skippedOtp: Int get() = prefs.getInt("skip_otp", 0)
    val skippedNotPayment: Int get() = prefs.getInt("skip_not_payment", 0)
    val skippedSender: Int get() = prefs.getInt("skip_sender", 0)
}
