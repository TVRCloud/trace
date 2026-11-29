package app.trace.money.capture

import java.io.IOException

/** Reversible stand-in for the Keystore cipher (the JVM has no AndroidKeyStore). */
class FakeCipher : TextCipher {
    override fun encrypt(plain: String): ByteArray = ("enc:" + plain).toByteArray(Charsets.UTF_8)
    override fun decrypt(blob: ByteArray): String = String(blob, Charsets.UTF_8).removePrefix("enc:")
}

class MemoryStore : OutboxStore {
    val rows = LinkedHashMap<String, OutboxRow>()
    override fun insert(row: OutboxRow) {
        require(row.id !in rows) { "duplicate id" }
        rows[row.id] = row
    }
    override fun update(row: OutboxRow) { rows[row.id] = row }
    override fun get(id: String) = rows[id]
    override fun byStatus(status: String) = rows.values.filter { it.status == status }.sortedWith(compareBy({ it.receivedAt }, { it.createdAt }))
    override fun recent(limit: Int) = rows.values.sortedByDescending { it.createdAt }.take(limit)
    override fun countByStatuses(statuses: List<String>) = rows.values.count { it.status in statuses }
    override fun existsSince(textHash: String, since: Long) = rows.values.any { it.textHash == textHash && it.receivedAt >= since }
    override fun deleteFinishedBefore(before: Long): Int {
        val gone = rows.values.filter { it.status in listOf("acked", "merged_into_sms", "failed") && it.createdAt < before }
        gone.forEach { rows.remove(it.id) }
        return gone.size
    }
    override fun deleteAll(): Int = rows.size.also { rows.clear() }
    override fun wipeFailedTextBefore(before: Long): Int {
        val hit = rows.values.filter { it.status == "failed" && it.encryptedText != null && it.createdAt < before }
        hit.forEach { rows[it.id] = it.copy(encryptedText = null) }
        return hit.size
    }
}

class Clock(var now: Long = 1_790_000_000_000L) {
    fun advance(ms: Long) { now += ms }
}

fun newRepo(clock: Clock, store: MemoryStore = MemoryStore()): Pair<OutboxRepository, MemoryStore> {
    var n = 0
    return OutboxRepository(store, FakeCipher(), { clock.now }, newId = { "row-${++n}" }) to store
}

/** Records every request; answers from a queue of canned responses. */
class ScriptedHttp(vararg responses: Any) : CaptureHttp {
    private val queue = ArrayDeque(responses.toList())
    val calls = mutableListOf<Triple<String, String, String>>() // url, idempotency key, body
    val auths = mutableListOf<String>()
    override fun post(url: String, authorization: String, idempotencyKey: String, json: String): HttpResult {
        calls += Triple(url, idempotencyKey, json)
        auths += authorization
        val next = queue.removeFirstOrNull() ?: ok("created")
        if (next is IOException) throw next
        return next as HttpResult
    }

    companion object {
        fun ok(status: String, code: Int = 201, reason: String? = null) = HttpResult(
            code,
            """{"success":true,"data":{"status":"$status","captureId":"cap1","transactionId":"tx1"${reason?.let { ",\"reason\":\"$it\"" } ?: ""}},"requestId":"r"}""",
            null,
        )
        fun error(code: Int, errorCode: String, retryAfterSeconds: Int? = null, header: String? = null) = HttpResult(
            code,
            """{"success":false,"error":{"code":"$errorCode","message":"x"${retryAfterSeconds?.let { ",\"retryAfterSeconds\":$it" } ?: ""}},"requestId":"r"}""",
            header,
        )
    }
}
