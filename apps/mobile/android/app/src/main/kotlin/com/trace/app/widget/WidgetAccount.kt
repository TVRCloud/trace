package com.trace.app.widget

import android.content.Context

/**
 * What the widgets do when the account changes. The app writes every widget's numbers (there is no background fetch),
 * so this only keeps another account's numbers from outliving a switch or a Disconnect.
 */
object WidgetAccount {
    /**
     * The app was given a key. A different key (another account, maybe on the same server) means the numbers on the
     * widgets are not this person's: they go, the remembered flags with them, and the app writes them again.
     */
    fun onCredentialsSet(context: Context, apiKey: String) {
        safely {
            val meta = PrefsWidgetMeta(context)
            val fingerprint = KeyFingerprint.of(apiKey)
            // A missing mark is an install from before the mark existed: its figures are of unknown account, so they go too.
            if (meta.keyFingerprint != fingerprint) {
                synchronized(WidgetLock.lock) {
                    ExpenseWidgetProvider.store(context).wipe()
                    WidgetSections.recentStore(context).wipe()
                    meta.wipe()
                }
                ExpenseWidgetProvider.refreshAll(context)
                WidgetSections.refreshAll(context)
            }
            meta.keyFingerprint = fingerprint
        }
    }

    /** Disconnect, done natively so it does not depend on the app's Dart side: widgets say "Not connected", nothing remembered. */
    fun onDisconnect(context: Context) {
        safely { WidgetHostApiImpl(context.applicationContext).clear() }
    }

    private inline fun safely(block: () -> Unit) {
        try {
            block()
        } catch (_: Exception) {
        }
    }
}
