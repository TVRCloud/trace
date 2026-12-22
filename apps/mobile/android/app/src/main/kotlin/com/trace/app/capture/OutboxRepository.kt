package com.trace.app.capture

import java.security.MessageDigest
import java.util.UUID
import kotlin.math.abs

/**
 * Outbox state machine. All device-side rules live here so they run the same
 * in JVM tests (in-memory store, fake cipher) and on the phone (Room,
 * Keystore).
 *
 *   SMS           -> READY (upload now)
 *   notification  -> HELD for [holdMs]; if a matching SMS lands in that
 *                    window the notification becomes MERGED_INTO_SMS (never
 *                    uploaded) and the SMS carries alsoSeenIn=["notification"].
 *   HELD past holdUntil -> uploaded like READY.
 *   upload 2xx    -> ACKED (text wiped, unless the server queued or booked it (it waits in Review) or no parser
 *                    format matched it: then the text stays on the phone, see [REVIEW_TEXT_RETENTION_MS] and [UNMATCHED_RETENTION_MS])
 *   upload 4xx    -> FAILED (kept, not retried; text wiped after 7 days)
 *
 * Callers must not run these on the main thread (Room).
 */
class OutboxRepository(
    private val store: OutboxStore,
    private val cipher: TextCipher,
    private val clock: () -> Long = System::currentTimeMillis,
    val holdMs: Long = NOTIFICATION_HOLD_MS,
    private val newId: () -> String = { UUID.randomUUID().toString() },
) {
    companion object {
        const val NOTIFICATION_HOLD_MS = 5 * 60 * 1000L
        const val LOG_RETENTION_MS = 30L * 24 * 60 * 60 * 1000

        /** A message waiting in Review keeps its text this long at most (the log row goes with it). */
        const val REVIEW_TEXT_RETENTION_MS = LOG_RETENTION_MS

        /** The unmatched log keeps a message this long, at most [UNMATCHED_MAX] of them. */
        const val UNMATCHED_RETENTION_MS = 90L * 24 * 60 * 60 * 1000
        const val UNMATCHED_MAX = 200
        const val FAILED_TEXT_RETENTION_MS = 7L * 24 * 60 * 60 * 1000
        const val MAX_TEXT = 2000

        fun textHash(text: String): String {
            val normalized = text.replace(Regex("\\s+"), " ").trim().lowercase()
            val digest = MessageDigest.getInstance("SHA-256").digest(normalized.toByteArray(Charsets.UTF_8))
            return digest.joinToString("") { "%02x".format(it) }
        }
    }

    private val lock = Any()

    /** Returns the new row id. */
    fun captureSms(sender: String, text: String, receivedAt: Long): String = synchronized(lock) {
        val parsed = DeviceMatcher.parse(text)
        val id = newId()
        val merged = findHeldMatch(parsed, receivedAt)
        if (merged != null) {
            store.update(
                merged.copy(
                    status = OutboxStatus.MERGED_INTO_SMS,
                    encryptedText = null,
                    mergedInto = id,
                    holdUntil = null,
                ),
            )
        }
        store.insert(
            newRow(
                id = id,
                channel = "sms",
                sender = sender,
                packageName = null,
                text = text,
                receivedAt = receivedAt,
                parsed = parsed,
                status = OutboxStatus.READY,
                holdUntil = null,
                alsoSeenIn = if (merged != null) "notification" else null,
            ),
        )
        id
    }

    /**
     * Returns the new row id, or null when the same notification text was
     * already captured inside the hold window (apps re-post/update the same
     * notification).
     */
    fun captureNotification(packageName: String, appLabel: String, text: String, receivedAt: Long): String? =
        synchronized(lock) {
            val hash = textHash(text)
            if (store.existsSince(hash, receivedAt - holdMs)) return null
            val id = newId()
            store.insert(
                newRow(
                    id = id,
                    channel = "notification",
                    sender = appLabel,
                    packageName = packageName,
                    text = text,
                    receivedAt = receivedAt,
                    parsed = DeviceMatcher.parse(text),
                    status = OutboxStatus.HELD,
                    holdUntil = clock() + holdMs,
                    alsoSeenIn = null,
                    hash = hash,
                ),
            )
            id
        }

    private fun findHeldMatch(sms: DeviceMatcher.Parsed, smsReceivedAt: Long): OutboxRow? =
        store.byStatus(OutboxStatus.HELD)
            .filter { abs(smsReceivedAt - it.receivedAt) <= holdMs }
            .filter { DeviceMatcher.sameEvent(sms, DeviceMatcher.Parsed(it.amountPaise, it.last4, it.direction)) }
            .minByOrNull { it.receivedAt }

    private fun newRow(
        id: String,
        channel: String,
        sender: String,
        packageName: String?,
        text: String,
        receivedAt: Long,
        parsed: DeviceMatcher.Parsed,
        status: String,
        holdUntil: Long?,
        alsoSeenIn: String?,
        hash: String = textHash(text),
    ) = OutboxRow(
        id = id,
        channel = channel,
        sender = sender.take(64),
        packageName = packageName,
        encryptedText = cipher.encrypt(text.take(MAX_TEXT)),
        textHash = hash,
        receivedAt = receivedAt,
        holdUntil = holdUntil,
        amountPaise = parsed.amountPaise,
        last4 = parsed.last4,
        direction = parsed.direction,
        alsoSeenIn = alsoSeenIn,
        status = status,
        serverStatus = null,
        serverReason = null,
        transactionId = null,
        captureId = null,
        attempts = 0,
        nextAttemptAt = null,
        ackedAt = null,
        mergedInto = null,
        createdAt = clock(),
    )

    /** Rows to upload now, oldest first. Uploads are sequential. */
    fun dueForUpload(now: Long = clock()): List<OutboxRow> {
        val ready = store.byStatus(OutboxStatus.READY)
        val heldDone = store.byStatus(OutboxStatus.HELD).filter { (it.holdUntil ?: 0L) <= now }
        return (ready + heldDone)
            .filter { (it.nextAttemptAt ?: 0L) <= now }
            .sortedWith(compareBy<OutboxRow> { it.receivedAt }.thenBy { it.createdAt })
    }

    /**
     * While any pending row is waiting out a Retry-After / backoff, the whole
     * queue waits (uploads stay strictly oldest-first and a 429 is not
     * hammered by the next row). Returns when the wait ends, or null.
     */
    fun blockedUntil(now: Long = clock()): Long? =
        (store.byStatus(OutboxStatus.READY) + store.byStatus(OutboxStatus.HELD))
            .mapNotNull { it.nextAttemptAt }
            .filter { it > now }
            .maxOrNull()

    /** Earliest time a held notification becomes due, for scheduling. */
    fun nextHoldExpiry(): Long? = store.byStatus(OutboxStatus.HELD).mapNotNull { it.holdUntil }.minOrNull()

    fun plainText(row: OutboxRow): String? = row.encryptedText?.let { runCatching { cipher.decrypt(it) }.getOrNull() }

    /**
     * [unmatched]: the parser found no format for this message. Its text, and the text of anything the server queued
     * or booked straight away (both wait in Review), is kept (encrypted, on the phone only) so the person can see it; everything else is wiped.
     */
    fun markAcked(row: OutboxRow, ack: UploadPolicy.Decision.Ack, unmatched: Boolean = false) = synchronized(lock) {
        val current = store.get(row.id) ?: return
        // created: the server booked it but the payment still waits in Review for a check, which shows the message.
        val keepText = unmatched || ack.status == "queued" || ack.status == "created"
        store.update(
            current.copy(
                status = OutboxStatus.ACKED,
                encryptedText = if (keepText) current.encryptedText else null,
                unmatched = unmatched,
                holdUntil = null,
                serverStatus = ack.status,
                serverReason = ack.reason,
                transactionId = ack.transactionId,
                captureId = ack.captureId,
                attempts = current.attempts + 1,
                nextAttemptAt = null,
                ackedAt = clock(),
            ),
        )
    }

    /** Messages waiting in Review whose text the phone still keeps: what a parser update can read again. */
    fun keptForReview(): List<OutboxRow> = store.keptForReview()

    /**
     * The server's answer to a re-read with a newer parser (`POST /api/captures/reread`). The parser now reads the
     * message, so it is no longer unmatched. created: booked, the text stays like any created upload (the booked
     * payment waits in Review for a check). queued: still in Review with a new reason, the text stays. Attempts and the ack time are the upload's, left as they are.
     */
    fun markReread(row: OutboxRow, created: Boolean, reason: String?, transactionId: String?) = synchronized(lock) {
        val current = store.get(row.id) ?: return
        store.update(
            if (created) {
                current.copy(unmatched = false, serverStatus = "created", serverReason = reason, transactionId = transactionId)
            } else {
                current.copy(unmatched = false, serverReason = reason)
            },
        )
    }

    /**
     * The server's re-read answer `duplicate`: the same payment already kept from the other channel. Marked as an
     * upload's `duplicate` ack: no longer unmatched, the text wiped (it no longer waits in Review).
     */
    fun markRereadDuplicate(row: OutboxRow, transactionId: String?) = synchronized(lock) {
        val current = store.get(row.id) ?: return
        store.update(current.copy(unmatched = false, encryptedText = null, serverStatus = "duplicate", serverReason = null, transactionId = transactionId))
    }

    fun markFailed(row: OutboxRow, httpCode: Int, errorCode: String?) = synchronized(lock) {
        val current = store.get(row.id) ?: return
        store.update(
            current.copy(
                status = OutboxStatus.FAILED,
                holdUntil = null,
                serverStatus = null,
                serverReason = errorCode ?: "http_$httpCode",
                attempts = current.attempts + 1,
                nextAttemptAt = null,
            ),
        )
    }

    /** The parser says it is not a payment: nothing is sent, the text is wiped, the log shows it as ignored. */
    fun markSkipped(row: OutboxRow, reason: String) = synchronized(lock) {
        val current = store.get(row.id) ?: return
        store.update(
            current.copy(
                status = OutboxStatus.ACKED,
                encryptedText = null,
                holdUntil = null,
                serverStatus = "ignored",
                serverReason = reason,
                attempts = current.attempts + 1,
                nextAttemptAt = null,
                ackedAt = clock(),
            ),
        )
    }

    /** A decrypt failure (Keystore key lost) can never succeed: fail the row. */
    fun markUnreadable(row: OutboxRow) = synchronized(lock) {
        val current = store.get(row.id) ?: return
        store.update(current.copy(status = OutboxStatus.FAILED, encryptedText = null, serverReason = "unreadable"))
    }

    fun markRetry(row: OutboxRow, delayMs: Long) = synchronized(lock) {
        val current = store.get(row.id) ?: return
        store.update(current.copy(attempts = current.attempts + 1, nextAttemptAt = clock() + delayMs))
    }

    fun markRetryAll(rows: List<OutboxRow>, delayMs: Long) = rows.forEach { markRetry(it, delayMs) }

    fun pendingCount(): Int = store.countByStatuses(listOf(OutboxStatus.HELD, OutboxStatus.READY))

    fun recent(limit: Int): List<OutboxRow> = store.recent(limit)

    fun get(id: String): OutboxRow? = store.get(id)

    /** The message behind a Review item or a log entry, decrypted: null once it has been wiped or cannot be read. */
    fun messageText(id: String, now: Long = clock()): String? {
        val row = store.get(id) ?: return null
        // Retention holds even if no prune has run (it only runs with an upload): too old reads as gone.
        val limit = if (row.unmatched) UNMATCHED_RETENTION_MS else REVIEW_TEXT_RETENTION_MS
        return if (row.createdAt < now - limit) null else plainText(row)
    }

    /** The person resolved or discarded the Review item: its text is no longer needed (the unmatched log keeps its own copy). */
    fun forgetMessage(id: String) = synchronized(lock) {
        val current = store.get(id) ?: return
        if (!current.unmatched && current.encryptedText != null) store.update(current.copy(encryptedText = null))
    }

    /** Messages no parser format matched, newest first, each with its text. Rows whose text cannot be read are left out. */
    fun unmatchedLog(limit: Int, now: Long = clock()): List<Pair<OutboxRow, String>> =
        store.unmatchedWithText(limit, now - UNMATCHED_RETENTION_MS).mapNotNull { row -> plainText(row)?.let { row to it } }

    /** Empties the unmatched log. Returns how many messages were removed. */
    fun clearUnmatchedLog(): Int = synchronized(lock) { store.clearUnmatched() }

    fun prune(now: Long = clock()) {
        store.deleteFinishedBefore(now - LOG_RETENTION_MS, now - UNMATCHED_RETENTION_MS)
        store.trimUnmatched(UNMATCHED_MAX)
        store.wipeFailedTextBefore(now - FAILED_TEXT_RETENTION_MS)
    }

    /** Removes every row, text included. Used when the phone is disconnected or pointed at another server. */
    fun clearAll(): Int = synchronized(lock) { store.deleteAll() }

    /** Clear per-row retry timers, e.g. after the user reconnects. */
    fun resetRetryTimers() = synchronized(lock) {
        (store.byStatus(OutboxStatus.READY) + store.byStatus(OutboxStatus.HELD))
            .filter { it.nextAttemptAt != null }
            .forEach { store.update(it.copy(nextAttemptAt = null)) }
    }
}
