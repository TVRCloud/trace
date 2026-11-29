package app.trace.money.widget

import java.net.URLDecoder
import java.net.URLEncoder
import java.util.Base64
import app.trace.money.capture.TextCipher

/** What a section store (Recent activity, This month) holds: the same three states as [WidgetState]. */
sealed interface SectionState<out T> {
    data object NoData : SectionState<Nothing>
    data object Disconnected : SectionState<Nothing>
    data class Data<T>(val value: T) : SectionState<T>
}

/**
 * One widget kind's numbers at rest: encrypted with the same non-exportable Keystore key pattern as [WidgetStore]
 * (see there for the rules), kept apart so removing the last widget of one kind wipes only its own data. [encode],
 * [decode] and [withFlags] are the section's codec; a damaged or foreign blob reads as no data and is dropped.
 */
class SectionStore<T>(
    private val blobs: BlobStore,
    private val cipher: TextCipher,
    private val encode: (T) -> String,
    private val decode: (String) -> T?,
    private val withFlags: (T, Boolean) -> T,
) {
    private val lock = WidgetLock.lock

    fun state(): SectionState<T> = synchronized(lock) {
        val raw = blobs.get() ?: return SectionState.NoData
        if (raw == DISCONNECTED) return SectionState.Disconnected
        if (!raw.startsWith(DATA)) return SectionState.NoData
        val value = try {
            decode(cipher.decrypt(Base64.getDecoder().decode(raw.removePrefix(DATA))))
        } catch (_: Exception) {
            null
        }
        if (value == null) {
            blobs.remove()
            return SectionState.NoData
        }
        SectionState.Data(value)
    }

    fun save(value: T) = synchronized(lock) {
        try {
            blobs.put(DATA + Base64.getEncoder().encodeToString(cipher.encrypt(encode(value))))
        } catch (_: Exception) {
            blobs.remove() // never keep an old copy, never write plain text
        }
    }

    /** Changes only the privacy flag of what is stored. False when there is nothing to change. */
    fun saveFlags(hidden: Boolean): Boolean = synchronized(lock) {
        val current = state() as? SectionState.Data<T> ?: return false
        save(withFlags(current.value, hidden))
        true
    }

    /** Disconnect: the numbers go, the marker says "Not connected". */
    fun clear() = synchronized(lock) { blobs.put(DISCONNECTED) }

    /** The last widget of this kind was removed: nothing stays, the marker included. */
    fun wipe() = synchronized(lock) { blobs.remove() }

    private companion object {
        const val DISCONNECTED = "disconnected"
        const val DATA = "d:"
    }
}

/**
 * Whether the phone was disconnected, for the Quick add widget (it holds no numbers, so it needs only this).
 * Not secret: a plain flag. Set by Disconnect, cleared when the app next writes widget data signed in.
 */
class ConnectionMarker(private val blobs: BlobStore) {
    fun isDisconnected(): Boolean = blobs.get() == DISCONNECTED
    fun markDisconnected() = blobs.put(DISCONNECTED)
    fun markConnected() = blobs.remove()

    private companion object {
        const val DISCONNECTED = "disconnected"
    }
}

/** Escapes a free-text field for the one-line codecs (`|` and newlines never appear in the output). */
internal fun escapeField(text: String): String = URLEncoder.encode(text, "UTF-8")
internal fun unescapeField(text: String): String = URLDecoder.decode(text, "UTF-8")
