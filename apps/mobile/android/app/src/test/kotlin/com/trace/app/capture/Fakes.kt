package com.trace.app.capture

import java.io.IOException
import org.json.JSONObject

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
    override fun deleteFinishedBefore(before: Long, unmatchedBefore: Long): Int {
        val gone = rows.values.filter {
            it.status in listOf("acked", "merged_into_sms", "failed") && it.createdAt < (if (it.unmatched) unmatchedBefore else before)
        }
        gone.forEach { rows.remove(it.id) }
        return gone.size
    }
    override fun unmatchedWithText(limit: Int, since: Long) =
        rows.values.filter { it.unmatched && it.encryptedText != null && it.createdAt >= since }.sortedByDescending { it.receivedAt }.take(limit)
    override fun trimUnmatched(keep: Int): Int {
        val old = rows.values.filter { it.unmatched }.sortedByDescending { it.receivedAt }.drop(keep)
        old.forEach { rows[it.id] = it.copy(unmatched = false, encryptedText = null) }
        return old.size
    }
    override fun clearUnmatched(): Int {
        val hit = rows.values.filter { it.unmatched }
        hit.forEach { rows[it.id] = it.copy(unmatched = false, encryptedText = null) }
        return hit.size
    }
    override fun keptForReview() = rows.values
        .filter { it.status == "acked" && it.serverStatus == "queued" && it.captureId != null && it.encryptedText != null }
        .sortedWith(compareBy({ it.receivedAt }, { it.createdAt }))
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

/** Answers one request from the items it carries, so batches get one result per item. */
class Reply(val build: (JSONObject) -> HttpResult)

/** Records every request; answers from a queue of canned responses. */
class ScriptedHttp(vararg responses: Any) : CaptureHttp {
    private val queue = ArrayDeque(responses.toList())
    val calls = mutableListOf<Triple<String, String, String>>() // url, cookie, body
    val cookies get() = calls.map { it.second }

    /** Item ids of every request, in order. */
    val batches get() = calls.map { c ->
        val items = JSONObject(c.third).getJSONArray("items")
        (0 until items.length()).map { items.getJSONObject(it).getString("id") }
    }

    override fun post(url: String, cookie: String, json: String): HttpResult {
        calls += Triple(url, cookie, json)
        val next = queue.removeFirstOrNull() ?: ok("created")
        if (next is IOException) throw next
        if (next is Reply) return next.build(JSONObject(json))
        return next as HttpResult
    }

    companion object {
        fun ok(outcome: String, reason: String? = null, transactionId: String? = "tx1") = Reply { body ->
            val items = body.getJSONArray("items")
            val results = (0 until items.length()).joinToString(",") { i ->
                val id = items.getJSONObject(i).getString("id")
                """{"id":"$id","outcome":"$outcome","reason":${reason?.let { "\"$it\"" } ?: "null"},"transactionId":${transactionId?.let { "\"$it\"" } ?: "null"}}"""
            }
            HttpResult(200, """{"results":[$results]}""", null)
        }

        fun error(code: Int, errorCode: String, header: String? = null) = HttpResult(
            code,
            """{"code":"$errorCode","message":"x"}""",
            header,
        )
    }
}
