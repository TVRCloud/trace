package app.trace.money.update

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import java.io.File
import java.io.FileInputStream

/**
 * Installs an APK that Dart already downloaded and verified. The system
 * installer shows its own "Update this app?" confirmation; nothing installs
 * silently on first use. The APK must be signed with the same key as the
 * installed app, which Android enforces.
 */
object UpdateInstaller {
    private const val PREFS = "update_state"
    private const val KEY_ERROR = "install_error"

    fun dir(context: Context) = File(context.cacheDir, "updates")

    fun canInstall(context: Context) = context.packageManager.canRequestPackageInstalls()

    fun openPermissionSettings(context: Context) {
        val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${context.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }

    /** Removes everything under the update folder and returns how many files went. */
    fun clear(context: Context): Int {
        val files = dir(context).listFiles() ?: return 0
        return files.count { it.deleteRecursively() }
    }

    fun prepareFile(context: Context): String {
        clear(context)
        val d = dir(context)
        d.mkdirs()
        return File(d, "update.apk").path
    }

    /**
     * Copies the file into an install session and commits it. Only files
     * inside the update folder are accepted, so Dart can never point this at
     * another file.
     */
    fun install(context: Context, path: String) {
        val file = File(path).canonicalFile
        require(file.parentFile == dir(context).canonicalFile && file.isFile) { "Not an update file" }
        clearError(context)
        val installer = context.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(context.packageName)
            // Android 12+: an update of this app from this app needs no
            // second confirmation once the person has allowed installs.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            }
        }
        val id = installer.createSession(params)
        try {
            installer.openSession(id).use { session ->
                FileInputStream(file).use { input ->
                    session.openWrite("update.apk", 0, file.length()).use { out ->
                        input.copyTo(out)
                        session.fsync(out)
                    }
                }
                val intent = Intent(context, InstallResultReceiver::class.java).setPackage(context.packageName)
                // Mutable: the installer adds the status extras to it.
                val pending = PendingIntent.getBroadcast(
                    context,
                    id,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
                )
                session.commit(pending.intentSender)
            }
        } catch (e: Exception) {
            runCatching { installer.abandonSession(id) }
            throw e
        } finally {
            // The session holds its own copy now (or the attempt failed):
            // either way the downloaded file is no longer needed.
            file.delete()
        }
    }

    fun setError(context: Context, message: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY_ERROR, message).apply()
    }

    fun clearError(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(KEY_ERROR).apply()
    }

    fun takeError(context: Context): String? {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val message = prefs.getString(KEY_ERROR, null)
        if (message != null) prefs.edit().remove(KEY_ERROR).apply()
        return message
    }

    /** Words for a failed install, from the installer's status. */
    fun failureMessage(status: Int, detail: String?): String = when (status) {
        PackageInstaller.STATUS_FAILURE_CONFLICT, PackageInstaller.STATUS_FAILURE_INCOMPATIBLE ->
            "Android could not install this update over the current app. It may be signed with a different key. " +
                "Uninstall the app once and install the new version from the release page."
        PackageInstaller.STATUS_FAILURE_STORAGE -> "There is not enough storage to install the update."
        PackageInstaller.STATUS_FAILURE_BLOCKED, PackageInstaller.STATUS_FAILURE_ABORTED ->
            "The install was cancelled. Nothing changed."
        PackageInstaller.STATUS_FAILURE_INVALID -> "The downloaded file is not a valid update."
        else -> "The install failed${detail?.let { ": $it" } ?: ""}."
    }
}

/**
 * The installer's answer. It asks for the person's confirmation by sending
 * the confirm screen here, and reports a failure; success needs nothing
 * because Android restarts the app on the new version.
 */
class InstallResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                confirm?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)?.let { context.startActivity(it) }
            }
            PackageInstaller.STATUS_SUCCESS -> UpdateInstaller.clearError(context)
            else -> {
                UpdateInstaller.setError(
                    context,
                    UpdateInstaller.failureMessage(status, intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)),
                )
                UpdateInstaller.clear(context)
            }
        }
    }
}
