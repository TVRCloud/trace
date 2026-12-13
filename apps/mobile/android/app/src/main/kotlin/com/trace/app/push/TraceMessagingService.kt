package com.trace.app.push

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.trace.app.capture.CaptureGraph

/**
 * FCM data messages and token changes. Nothing here is logged: not a title, a body, an id or the token.
 * Started by Google Play services only after Firebase issued this phone a token, which only happens once the person
 * turned phone notifications on.
 */
@Suppress("OVERRIDE_DEPRECATION")
class TraceMessagingService : FirebaseMessagingService() {
    override fun onCreate() {
        super.onCreate()
        PushFirebase.ensureInit(this)
    }

    override fun onMessageReceived(message: RemoteMessage) {
        try {
            // Signed out: a message for a previous account is dropped, never shown.
            if (CaptureGraph.get(this).creds.get() == null) return
            // No stored token: push was turned off (or the phone was signed out offline) and Firebase's delete has not
            // reached Google yet. Nothing more is shown.
            val store = PushTokenStore.get(this)
            if (store.token == null) return
            val parsed = PushPayload.parse(message.data) ?: return
            // A push for another account (or an old one with no mark) is dropped.
            if (!PushPayload.isForUser(parsed, store.userMark)) return
            PushNotifier.show(this, parsed)
        } catch (_: Exception) {
            // Never crash the service; the notification is also in the inbox.
        }
    }

    override fun onNewToken(token: String) {
        try {
            PushTokenStore.get(this).token = token
            // With a session: register in the background. Without: Dart registers on the next start.
            if (CaptureGraph.get(this).creds.get() != null) PushScheduler.schedule(this)
        } catch (_: Exception) {
        }
    }
}
