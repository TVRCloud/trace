package com.trace.app.push

import android.content.Context
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.trace.app.BuildConfig

/**
 * The Firebase project's public values, read at build time from `android/firebase.properties` (through `BuildConfig`).
 * Any empty value means push is not set up in this build.
 */
data class PushConfig(
    val projectId: String,
    val applicationId: String,
    val senderId: String,
    val apiKey: String,
) {
    val isComplete: Boolean
        get() = projectId.isNotBlank() && applicationId.isNotBlank() && senderId.isNotBlank() && apiKey.isNotBlank()

    fun toOptions(): FirebaseOptions = FirebaseOptions.Builder()
        .setProjectId(projectId)
        .setApplicationId(applicationId)
        .setGcmSenderId(senderId)
        .setApiKey(apiKey)
        .build()

    companion object {
        fun fromBuild() = PushConfig(
            BuildConfig.FIREBASE_PROJECT_ID,
            BuildConfig.FIREBASE_APPLICATION_ID,
            BuildConfig.FIREBASE_SENDER_ID,
            BuildConfig.FIREBASE_API_KEY,
        )
    }
}

/** Starting Firebase by hand (no google-services plugin) and asking whether push can work on this phone. */
object PushFirebase {
    /** Values in this build and Google Play services on the phone. Never starts Firebase. */
    fun isAvailable(context: Context, config: PushConfig = PushConfig.fromBuild()): Boolean {
        if (!config.isComplete) return false
        return try {
            GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context.applicationContext) == ConnectionResult.SUCCESS
        } catch (_: Throwable) {
            false
        }
    }

    /** Starts the default FirebaseApp once. False when push is unavailable or Firebase refused the values. */
    @Synchronized
    fun ensureInit(context: Context, config: PushConfig = PushConfig.fromBuild()): Boolean {
        if (!isAvailable(context, config)) return false
        val app = context.applicationContext
        return try {
            if (FirebaseApp.getApps(app).isEmpty()) FirebaseApp.initializeApp(app, config.toOptions())
            true
        } catch (_: Exception) {
            false
        }
    }
}
