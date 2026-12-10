package com.trace.app.capture

import com.trace.app.pending.PendingScheduler
import com.trace.app.pending.PendingStore
import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.util.Base64
import android.service.notification.NotificationListenerService
import com.trace.app.alerts.AlertsScheduler
import com.trace.app.widget.WidgetRefreshScheduler
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.URI

/**
 * Pigeon host API. Everything touching Room / encrypted prefs runs on IO.
 * Never logs the key, the URL's secrets or message text.
 */
class CaptureHostApiImpl(
    private val context: Context,
    private val activity: () -> Activity?,
) : CaptureHostApi {

    private val graph get() = CaptureGraph.get(context)
    private var permissionResult: CompletableDeferred<Boolean>? = null

    companion object {
        const val SMS_PERMISSION_REQUEST = 4301

        private val KNOWN_BANK_PACKAGES = listOf(
            "com.snapwork.hdfc", "com.hdfcbank.payzapp", "com.csam.icici.bank.imobile", "com.sbi.lotusintouch",
            "com.sbi.SBIFreedomPlus", "com.axis.mobile", "com.msf.kbank.mobile", "com.idfcfirstbank.optimus",
            "com.google.android.apps.nbu.paisa.user", "com.phonepe.app", "net.one97.paytm", "in.org.npci.upiapp",
            "com.naviapp", "com.dreamplug.androidapp", "com.bankofbaroda.mconnect", "com.infrasofttech.indianbank",
        )
    }

    fun onPermissionResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != SMS_PERMISSION_REQUEST) return false
        permissionResult?.complete(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
        permissionResult = null
        return true
    }

    private val isDebuggable: Boolean
        get() = context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0

    override suspend fun setCredentials(serverUrl: String, apiKey: String /* the session cookie */) = withContext(Dispatchers.IO) {
        val url = ServerUrl.normalize(serverUrl, allowEmulatorCleartext = isDebuggable)
        val key = apiKey.trim()
        require(ServerUrl.isValidSession(key)) { "That doesn't look like a Trace session" }
        // Unsent captures belong to the server they were captured for: never
        // hand them to a different one.
        graph.creds.get()?.let {
            if (!ServerUrl.sameServer(it.baseUrl, url)) graph.repo.clearAll()
            // Alerts belong to an account: any new key (or server) restarts the phone notifications from now.
            if (it.baseUrl != url || it.apiKey != key) AlertsScheduler.resetForNewCredentials(context, key)
        }
        graph.creds.set(url, key)
        graph.settings.reconnectNeeded = false
        // Widgets too, after the key is saved and the reconnect flag is down (the job reads both): numbers of another
        // account must not outlive the switch, and the widgets fill without the app.
        WidgetRefreshScheduler.onCredentialsSet(context, key)
        graph.repo.resetRetryTimers()
        UploadScheduler.kick(context)
    }

    override suspend fun clearCredentials() = withContext(Dispatchers.IO) {
        // No key, no alert check (first, so a failure below cannot leave it running).
        AlertsScheduler.disable(context)
        WidgetRefreshScheduler.cancel(context)
        graph.creds.clear()
        // After the key is gone: a refresh still in flight then fails its key check instead of writing figures back.
        WidgetRefreshScheduler.onDisconnect(context)
        graph.repo.clearAll()
        graph.settings.reconnectNeeded = false
        // Saves waiting for the connection belong to the session that ends (Dart wipes them too).
        PendingScheduler.cancel(context)
        PendingStore.get(context).clear()
    }

    override suspend fun credentialStatus(): CredentialStatus = withContext(Dispatchers.IO) {
        val c = graph.creds.get()
        CredentialStatus(
            connected = c != null,
            reconnectNeeded = graph.settings.reconnectNeeded,
            keyLast4 = c?.apiKey?.takeLast(4),
            host = c?.baseUrl?.let { runCatching { URI(it).host }.getOrNull() },
            serverUrl = c?.baseUrl,
        )
    }

    override suspend fun authHeader(): AuthHeader? = withContext(Dispatchers.IO) {
        // The token and, when kept, the session cache cookie (audit H3): one Cookie header value.
        graph.creds.get()?.let { AuthHeader(baseUrl = it.baseUrl, authorization = graph.creds.cookieHeader() ?: it.apiKey) }
    }

    private fun smsGranted() =
        context.checkSelfPermission(Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED

    private fun listenerGranted(): Boolean {
        val flat = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: return false
        val me = ComponentName(context, BankNotificationListener::class.java)
        return flat.split(':').mapNotNull { ComponentName.unflattenFromString(it) }.any { it == me }
    }

    override suspend fun captureStatus(): CaptureStatus = withContext(Dispatchers.IO) {
        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        CaptureStatus(
            sms = ChannelStatus(enabled = graph.settings.smsEnabled, permissionGranted = smsGranted()),
            notification = ChannelStatus(enabled = graph.settings.notificationEnabled, permissionGranted = listenerGranted()),
            pendingCount = graph.repo.pendingCount().toLong(),
            reconnectNeeded = graph.settings.reconnectNeeded,
            batteryOptimizationIgnored = pm.isIgnoringBatteryOptimizations(context.packageName),
            manufacturer = Build.MANUFACTURER.lowercase(),
            lastSyncMillis = graph.settings.lastSyncMillis,
            skippedNotPayment = graph.settings.skippedNotPayment.toLong(),
            skippedOtp = graph.settings.skippedOtp.toLong(),
            skippedSender = graph.settings.skippedSender.toLong(),
        )
    }

    override suspend fun outboxLog(limit: Long): List<OutboxEntry> = withContext(Dispatchers.IO) {
        val now = System.currentTimeMillis()
        graph.repo.recent(limit.toInt().coerceIn(1, 200)).map { r ->
            val local = if (r.status == OutboxStatus.HELD && (r.holdUntil ?: 0) <= now) OutboxStatus.READY else r.status
            OutboxEntry(
                id = r.id,
                channel = if (r.channel == "sms") CaptureChannel.SMS else CaptureChannel.NOTIFICATION,
                sender = r.sender,
                localStatus = local,
                receivedAtMillis = r.receivedAt,
                attempts = r.attempts.toLong(),
                amountPaise = r.amountPaise,
                direction = r.direction,
                serverStatus = r.serverStatus,
                serverReason = r.serverReason,
                transactionId = r.transactionId,
                captureId = r.captureId,
                ackedAtMillis = r.ackedAt,
            )
        }
    }

    override suspend fun messageText(captureId: String): String? = withContext(Dispatchers.IO) { graph.repo.messageText(captureId) }

    override suspend fun forgetMessage(captureId: String) = withContext(Dispatchers.IO) { graph.repo.forgetMessage(captureId) }

    override suspend fun unmatchedMessages(limit: Long): List<KeptMessage> = withContext(Dispatchers.IO) {
        graph.repo.prune() // retention also holds when no upload has run
        graph.repo.unmatchedLog(limit.toInt().coerceIn(1, OutboxRepository.UNMATCHED_MAX)).map { (r, text) ->
            KeptMessage(
                id = r.id,
                channel = if (r.channel == "sms") CaptureChannel.SMS else CaptureChannel.NOTIFICATION,
                sender = r.sender,
                receivedAtMillis = r.receivedAt,
                text = text,
                serverReason = r.serverReason,
            )
        }
    }

    override suspend fun clearUnmatchedMessages(): Long = withContext(Dispatchers.IO) { graph.repo.clearUnmatchedLog().toLong() }

    override suspend fun toggleChannel(channel: CaptureChannel, enabled: Boolean) = withContext(Dispatchers.IO) {
        val pm = context.packageManager
        val state = if (enabled) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        when (channel) {
            CaptureChannel.SMS -> {
                graph.settings.smsEnabled = enabled
                pm.setComponentEnabledSetting(ComponentName(context, SmsReceiver::class.java), state, PackageManager.DONT_KILL_APP)
            }
            CaptureChannel.NOTIFICATION -> {
                graph.settings.notificationEnabled = enabled
                val cn = ComponentName(context, BankNotificationListener::class.java)
                pm.setComponentEnabledSetting(cn, state, PackageManager.DONT_KILL_APP)
                if (enabled) runCatching { NotificationListenerService.requestRebind(cn) }
            }
        }
        CaptureEvents.notifyChanged()
    }

    override suspend fun requestSmsPermission(): Boolean {
        if (smsGranted()) return true
        val a = activity() ?: return false
        val deferred = CompletableDeferred<Boolean>()
        permissionResult?.complete(false)
        permissionResult = deferred
        a.requestPermissions(arrayOf(Manifest.permission.RECEIVE_SMS), SMS_PERMISSION_REQUEST)
        return deferred.await()
    }

    private fun start(intent: Intent) {
        val a = activity()
        if (a != null) a.startActivity(intent) else context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    override fun openNotificationListenerSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS).putExtra(
                Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                ComponentName(context, BankNotificationListener::class.java).flattenToString(),
            )
        } else {
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
        }
        runCatching { start(intent) }.onFailure { start(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)) }
    }

    override suspend fun listInstalledApps(): List<InstalledApp> = withContext(Dispatchers.IO) {
        val pm = context.packageManager
        val selected = graph.settings.bankApps
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        pm.queryIntentActivities(launcher, 0)
            .map { it.activityInfo.packageName }
            .distinct()
            .filter { it != context.packageName }
            .map { pkg ->
                val label = runCatching { pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString() }.getOrDefault(pkg)
                InstalledApp(packageName = pkg, label = label, selected = pkg in selected)
            }
            .sortedWith(
                compareByDescending<InstalledApp> { it.selected }
                    .thenByDescending { it.packageName in KNOWN_BANK_PACKAGES }
                    .thenBy { it.label.lowercase() },
            )
    }

    override suspend fun bankApps(): List<String> = withContext(Dispatchers.IO) { graph.settings.bankApps.sorted() }

    override suspend fun setBankApps(packageNames: List<String>) = withContext(Dispatchers.IO) {
        graph.settings.bankApps = packageNames.toSet()
    }

    override suspend fun senderAllowlist(): List<String> = withContext(Dispatchers.IO) { graph.settings.senderAllowlist.sorted() }

    override suspend fun setSenderAllowlist(senders: List<String>) = withContext(Dispatchers.IO) {
        graph.settings.senderAllowlist = senders.toSet()
    }

    override suspend fun senderGenericEnabled(): Boolean = withContext(Dispatchers.IO) { graph.settings.allowGenericSenders }

    override suspend fun setSenderGenericEnabled(enabled: Boolean) = withContext(Dispatchers.IO) {
        graph.settings.allowGenericSenders = enabled
    }

    private val cacheCipher by lazy { KeystoreTextCipher("home_cache_key") }

    override suspend fun encryptCache(plain: String): String = withContext(Dispatchers.IO) {
        Base64.encodeToString(cacheCipher.encrypt(plain), Base64.NO_WRAP)
    }

    override suspend fun decryptCache(blob: String): String = withContext(Dispatchers.IO) {
        cacheCipher.decrypt(Base64.decode(blob, Base64.NO_WRAP))
    }

    // The list-screen intent needs no permission. The direct "exempt this app"
    // dialog needs REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, which Google Play
    // restricts to a short list of app types, so it is not used.
    override fun openBatteryOptimizationSettings() {
        start(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
    }

    override fun syncNow() {
        UploadScheduler.kick(context, manual = true)
    }
}
