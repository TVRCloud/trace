package com.trace.app.push

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import com.google.android.gms.tasks.Task
import com.google.firebase.messaging.FirebaseMessaging
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** Where the permission stands, from the facts; pure so it is tested in `PushPermissionTest`. */
object PushPermissions {
    fun state(sdk: Int, granted: Boolean, enabled: Boolean, asked: Boolean, canAskAgain: Boolean): PushPermission = when {
        sdk < 33 -> if (enabled) PushPermission.BELOW_ANDROID13 else PushPermission.DENIED
        granted && enabled -> PushPermission.GRANTED
        granted -> PushPermission.DENIED // switched off for Trace in Android settings
        !asked -> PushPermission.NOT_ASKED
        canAskAgain -> PushPermission.NOT_ASKED // refused once: the prompt may still show
        else -> PushPermission.DENIED
    }
}

/** Pigeon host for push. Never logs the token. */
class PushHostApiImpl(
    private val context: Context,
    private val activity: () -> Activity?,
) : PushHostApi {
    private val store get() = PushTokenStore.get(context)
    private var permissionResult: CompletableDeferred<Unit>? = null

    companion object {
        const val PERMISSION_REQUEST = 4302
    }

    fun onPermissionResult(requestCode: Int): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        permissionResult?.complete(Unit)
        permissionResult = null
        return true
    }

    override fun isAvailable(): Boolean = PushFirebase.isAvailable(context)

    override fun hasStoredToken(): Boolean = try {
        !store.token.isNullOrEmpty()
    } catch (_: Exception) {
        false
    }

    override fun deviceLabel(): String = PushRegistration.label(Build.MODEL)

    override fun permissionState(): PushPermission {
        val enabled = context.getSystemService(NotificationManager::class.java)?.areNotificationsEnabled() ?: false
        val sdk = Build.VERSION.SDK_INT
        if (sdk < 33) return PushPermissions.state(sdk, granted = enabled, enabled = enabled, asked = false, canAskAgain = false)
        val granted = context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        val canAskAgain = activity()?.shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS) ?: false
        return PushPermissions.state(sdk, granted, enabled, store.asked, canAskAgain)
    }

    override suspend fun requestPermission(): PushPermission {
        if (Build.VERSION.SDK_INT >= 33 && permissionState() != PushPermission.GRANTED) {
            val a = activity()
            if (a != null) {
                val deferred = CompletableDeferred<Unit>()
                permissionResult?.complete(Unit)
                permissionResult = deferred
                store.asked = true
                a.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION_REQUEST)
                deferred.await()
            }
        }
        return permissionState()
    }

    @Suppress("DEPRECATION")
    override suspend fun getToken(): String? {
        if (!PushFirebase.ensureInit(context)) return null
        val messaging = FirebaseMessaging.getInstance()
        messaging.isAutoInitEnabled = true
        val token = messaging.token.awaitResult()
        store.token = token
        return token
    }

    @Suppress("DEPRECATION")
    override suspend fun deleteToken() {
        PushScheduler.cancel(context)
        store.clear()
        if (!PushFirebase.ensureInit(context)) return
        val messaging = FirebaseMessaging.getInstance()
        try {
            messaging.deleteToken().awaitResult()
        } finally {
            messaging.isAutoInitEnabled = false
        }
    }

    override fun setUser(userId: String?) {
        store.userMark = userId?.takeIf { it.isNotBlank() }?.let { PushUserMark.of(it) }
    }

    override fun openSystemSettings() {
        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        val a = activity()
        if (a != null) a.startActivity(intent) else context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    override fun takeOpened(): PushOpened? = PushLaunch.take()
}

private suspend fun <T> Task<T>.awaitResult(): T = suspendCancellableCoroutine { cont ->
    addOnCompleteListener { t ->
        if (t.isSuccessful) cont.resume(t.result) else cont.resumeWithException(t.exception ?: IllegalStateException("push task failed"))
    }
}
