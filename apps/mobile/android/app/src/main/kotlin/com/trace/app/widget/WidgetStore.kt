package com.trace.app.widget

import android.content.Context
import com.trace.app.capture.KeystoreTextCipher
import com.trace.app.capture.TextCipher
import java.util.Base64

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
