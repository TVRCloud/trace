package app.trace.money.alerts

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationManagerCompat
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Pigeon host API for alert notifications. Never logs alert text, the key or the URL. */
class AlertsHostApiImpl(
    private val context: Context,
    private val activity: () -> Activity?,
) : AlertsHostApi {
    private var permissionResult: CompletableDeferred<Boolean>? = null

    companion object {
        const val NOTIFICATION_PERMISSION_REQUEST = 4302
    }

    fun onPermissionResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != NOTIFICATION_PERMISSION_REQUEST) return false
        permissionResult?.complete(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
        permissionResult = null
        return true
    }

    private fun allowed() = NotificationManagerCompat.from(context).areNotificationsEnabled()

    override fun isEnabled(): Boolean = PrefsAlertsStore(context).enabled && allowed()

    override suspend fun setEnabled(on: Boolean): Boolean = change(on)

    private suspend fun change(on: Boolean): Boolean {
        if (!on) {
            withContext(Dispatchers.IO) { AlertsScheduler.disable(context) }
            return false
        }
        if (!allowed() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            val a = activity() ?: return false
            val deferred = CompletableDeferred<Boolean>()
            permissionResult?.complete(false)
            permissionResult = deferred
            a.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_PERMISSION_REQUEST)
            deferred.await()
        }
        if (!allowed()) return false
        withContext(Dispatchers.IO) { AlertsScheduler.enable(context) }
        return true
    }

    override fun takeLaunchAction(): String? = AlertsLaunch.take()
}
