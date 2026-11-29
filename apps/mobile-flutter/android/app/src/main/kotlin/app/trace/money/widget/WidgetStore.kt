package app.trace.money.widget

import android.content.Context
import app.trace.money.capture.KeystoreTextCipher
import app.trace.money.capture.TextCipher
import java.util.Base64

/**
 * One lock for every widget store and every compare-and-save on them, in the whole process: the app's binder thread,
 * the background refresh and the providers each build their own store objects, so a lock per object would exclude
 * nothing.
 */
object WidgetLock {
    val lock = Any()
}

/** Where the encrypted blob lives; a plain in-memory one in unit tests. */
interface BlobStore {
    fun get(): String?
    fun put(value: String)
    fun remove()
}

class PrefsBlobStore(context: Context, name: String = "widget_snapshot") : BlobStore {
    private val prefs = context.applicationContext.getSharedPreferences(name, Context.MODE_PRIVATE)
    override fun get(): String? = prefs.getString(KEY, null)
    override fun put(value: String) = prefs.edit().putString(KEY, value).apply()
    override fun remove() = prefs.edit().remove(KEY).apply()

    private companion object {
        const val KEY = "v"
    }
}

/**
 * The widget's numbers at rest: encrypted with a non-exportable Keystore key (the same pattern as the Home
 * cache), never written as plain text. If the Keystore cannot encrypt, nothing is stored and the widget says
 * "Open the app". "Disconnected" is a marker, not a snapshot, so the widget can say "Not connected" after
 * Disconnect rather than the "set up" text a fresh install shows.
 */
class WidgetStore(private val blobs: BlobStore, private val cipher: TextCipher) {
    private val lock = WidgetLock.lock

    fun state(): WidgetState = synchronized(lock) {
        val raw = blobs.get() ?: return WidgetState.NoData
        if (raw == DISCONNECTED) return WidgetState.Disconnected
        if (!raw.startsWith(DATA)) return WidgetState.NoData
        val snapshot = try {
            WidgetSnapshot.decode(cipher.decrypt(Base64.getDecoder().decode(raw.removePrefix(DATA))))
        } catch (_: Exception) {
            null
        }
        if (snapshot == null) {
            blobs.remove() // damaged or from a lost key: drop it, the next Home refresh writes a new one
            return WidgetState.NoData
        }
        WidgetState.Data(snapshot)
    }

    fun save(snapshot: WidgetSnapshot) = synchronized(lock) {
        try {
            blobs.put(DATA + Base64.getEncoder().encodeToString(cipher.encrypt(snapshot.encode())))
        } catch (_: Exception) {
            blobs.remove() // never keep an old copy, never write plain text
        }
    }

    /** Changes only the privacy flag of what is stored. False when there is nothing to change. */
    fun saveFlags(hidden: Boolean): Boolean = synchronized(lock) {
        val current = state() as? WidgetState.Data ?: return false
        save(current.snapshot.withFlags(hidden))
        true
    }

    fun clear() = synchronized(lock) { blobs.put(DISCONNECTED) }

    /** Removes everything, the marker too: the last widget was taken off the home screen. */
    fun wipe() = synchronized(lock) { blobs.remove() }

    private companion object {
        const val DISCONNECTED = "disconnected"
        const val DATA = "d:"
    }
}
