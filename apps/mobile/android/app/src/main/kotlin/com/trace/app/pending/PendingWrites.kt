package com.trace.app.pending

import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.trace.app.capture.CaptureGraph
import com.trace.app.capture.KeystoreTextCipher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.KeyStore
import java.util.Base64
import java.util.concurrent.TimeUnit
import javax.crypto.AEADBadTagException

/** The cipher the list file is sealed with, behind an interface so the file rules run in plain JVM tests. */
interface PendingCipher {
    /** True when the key the file was sealed with still exists. Must never make one. */
    fun hasKey(): Boolean
    fun encrypt(plain: String): ByteArray
    fun decrypt(blob: ByteArray): String
}

/** The Keystore key `pending_writes_key`: non-exportable AES-GCM ([KeystoreTextCipher]). */
class KeystorePendingCipher(private val alias: String = "pending_writes_key") : PendingCipher {
    private val cipher = KeystoreTextCipher(alias)
    override fun hasKey(): Boolean = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }.containsAlias(alias)
    override fun encrypt(plain: String): ByteArray = cipher.encrypt(plain)
    override fun decrypt(blob: ByteArray): String = cipher.decrypt(blob)
}

/**
 * The list file itself: base64 of IV + AES-GCM text, written through a temp file. Pure JVM (tested in
 * `PendingFileTest`). [load] deletes the file only when it can never be read again: its key is gone (the Keystore
 * was reset, the app data was restored elsewhere), the text is not base64 or too short, or the GCM tag fails on the
 * key that exists. Any other failure (an IO error, a Keystore that is busy or locked) throws and keeps the file, so
 * the caller tries again later and the waiting saves are not lost.
 */
class PendingFile(private val file: File, private val cipher: PendingCipher) {
    fun load(): String? {
        if (!file.exists()) return null
        val text = file.readText() // IOException: thrown, file kept
        val blob = try {
            Base64.getDecoder().decode(text.trim())
        } catch (_: IllegalArgumentException) {
            return damaged()
        }
        if (blob.size <= GCM_IV_BYTES) return damaged()
        // Checked first: decrypting with no key would make a new key and then fail the tag, which reads as damage.
        if (!cipher.hasKey()) return damaged()
        return try {
            cipher.decrypt(blob)
        } catch (e: Exception) {
            if (e.isBadTag()) damaged() else throw e
        }
    }

    fun save(json: String) {
        val tmp = File(file.parentFile, "${file.name}.tmp")
        tmp.writeText(Base64.getEncoder().encodeToString(cipher.encrypt(json)))
        if (!tmp.renameTo(file)) {
            tmp.delete()
            throw IOException("could not store")
        }
    }

    fun delete() {
        file.delete()
    }

    private fun damaged(): String? {
        file.delete()
        return null
    }

    private fun Throwable.isBadTag(): Boolean {
        var e: Throwable? = this
        while (e != null) {
            if (e is AEADBadTagException) return true
            e = e.cause
        }
        return false
    }

    private companion object {
        const val GCM_IV_BYTES = 12
    }
}

/**
 * The pending writes list (ticket 56): one file in no-backup app storage, AES-GCM with its own non-exportable
 * Keystore key, never plain text. Written by the app (`OfflineChannel`) and by [PendingWritesWorker]; the lease
 * keeps the two from sending at the same moment. A file that can never be read again (key gone, damaged) reads as
 * an empty list and is removed; any other read failure throws, so Dart and the job try again and keep the file.
 */
class PendingStore private constructor(context: Context) {
    private val list = PendingFile(File(context.noBackupFilesDir, "pending_writes.bin"), KeystorePendingCipher())
    private val meta = context.getSharedPreferences("pending_writes_meta", Context.MODE_PRIVATE)
    private val lock = Any()

    fun load(): String? = synchronized(lock) { list.load() }

    fun save(json: String) = synchronized(lock) { list.save(json) }

    fun clear() = synchronized(lock) {
        list.delete()
        meta.edit().clear().apply()
    }

    /** True when [owner] may send now: no one else holds a lease newer than [ttlMs]. */
    fun lease(owner: String, now: Long = System.currentTimeMillis(), ttlMs: Long = LEASE_MS): Boolean = synchronized(lock) {
        val holder = meta.getString("owner", null)
        val until = meta.getLong("until", 0L)
        if (holder != null && holder != owner && until > now) return false
        meta.edit().putString("owner", owner).putLong("until", now + ttlMs).commit()
        true
    }

    fun release(owner: String) = synchronized(lock) {
        if (meta.getString("owner", null) == owner) meta.edit().clear().commit()
    }

    companion object {
        const val LEASE_MS = 90_000L

        @Volatile private var instance: PendingStore? = null
        fun get(context: Context): PendingStore =
            instance ?: synchronized(this) { instance ?: PendingStore(context.applicationContext).also { instance = it } }
    }
}

/** A saved write over HttpURLConnection: 8 s to connect, 15 s for the answer (the app's own per-try limits). */
class UrlConnectionPendingHttp(private val clientVersion: String) : PendingHttp {
    override fun send(method: String, url: String, cookie: String, body: String?, headers: Map<String, String>): PendingHttpResult {
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.requestMethod = method
            conn.connectTimeout = 8_000
            conn.readTimeout = 15_000
            conn.instanceFollowRedirects = false
            conn.setRequestProperty("Accept", "application/json")
            conn.setRequestProperty("Cookie", cookie)
            conn.setRequestProperty("expo-origin", "trace://")
            conn.setRequestProperty("x-trace-client", "android/$clientVersion")
            headers.forEach { (k, v) -> conn.setRequestProperty(k, v) }
            if (body != null) {
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/json")
                conn.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            }
            val code = conn.responseCode
            val stream = if (code >= 400) conn.errorStream else conn.inputStream
            return PendingHttpResult(code, stream?.bufferedReader()?.use { it.readText() })
        } finally {
            conn.disconnect()
        }
    }
}

/** Sends the pending list in the background when there is a network (unique work, exponential backoff). */
class PendingWritesWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val store = PendingStore.get(applicationContext)
        val creds = CaptureGraph.get(applicationContext).creds
        val c = creds.get() ?: return@withContext Result.success() // signed out: the list was wiped with the key
        if (!store.lease(OWNER)) return@withContext Result.retry() // the app is sending it right now
        try {
            val json = store.load() ?: return@withContext Result.success()
            val run = PendingRunner(UrlConnectionPendingHttp(clientVersion(applicationContext))).run(json, c.baseUrl, creds.cookieHeader() ?: c.apiKey)
            if (run.json == null) store.clear() else store.save(run.json)
            if (run.outcome == PendingRunner.Outcome.RETRY) Result.retry() else Result.success()
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (_: Exception) {
            // Never log: a body holds amounts and names. WorkManager tries again.
            Result.retry()
        } finally {
            store.release(OWNER)
        }
    }

    companion object {
        const val OWNER = "job"
    }
}

object PendingScheduler {
    private const val WORK = "pending_writes"

    fun schedule(context: Context) {
        val request = OneTimeWorkRequestBuilder<PendingWritesWorker>()
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
            .build()
        WorkManager.getInstance(context).enqueueUniqueWork(WORK, ExistingWorkPolicy.KEEP, request)
    }

    fun cancel(context: Context) {
        WorkManager.getInstance(context).cancelUniqueWork(WORK)
    }
}

internal fun clientVersion(context: Context): String = try {
    context.packageManager.getPackageInfo(context.packageName, 0).versionName?.substringBefore('+').orEmpty().ifEmpty { "0" }
} catch (_: Exception) {
    "0"
}
