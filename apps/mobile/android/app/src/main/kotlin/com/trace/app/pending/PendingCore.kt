package com.trace.app.pending

import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException

/** One HTTP answer: the status and the body (both for success and for errors). */
data class PendingHttpResult(val code: Int, val body: String?)

fun interface PendingHttp {
    /**
     * Sends one saved write. [body] is JSON text or null; [headers] carries the Idempotency-Key and the edit's
     * `X-Base-Updated-At` when the write had them. Throws IOException on a network failure or a timeout.
     */
    fun send(method: String, url: String, cookie: String, body: String?, headers: Map<String, String>): PendingHttpResult
}

/**
 * Sends the pending writes list (ticket 56, ADR 0032) while the app is closed. Pure Kotlin, so it is unit-tested; the
 * Dart side (`lib/core/offline/pending_writes.dart`) owns the list's shape and runs the same rules in the app:
 * - entries go oldest first; one that names a row another waiting entry makes (`dependsOn`) waits for it;
 * - a failed entry is skipped, and so is anything that waits on it;
 * - 2xx, a DELETE answered 404 (already gone), and a 409 whose `current` already holds every sent field are done;
 * - a 409 with other values is "Changed on another device"; any other 4xx is "Couldn't save, tap to fix";
 * - network, 408, 429 and 5xx stop the run and ask WorkManager to retry later; 401 and 403 stop quietly (the app's
 *   re-auth sheet handles the session).
 */
class PendingRunner(private val http: PendingHttp) {
    enum class Outcome { DONE, RETRY, STOP }

    /** What a run came to, and the list to store (null when it is empty). */
    data class Run(val outcome: Outcome, val json: String?)

    fun run(json: String, baseUrl: String, cookie: String): Run {
        val root = try {
            JSONObject(json)
        } catch (_: Exception) {
            return Run(Outcome.STOP, null) // unreadable: nothing can be sent
        }
        val items = root.optJSONArray("items") ?: JSONArray()
        val list = (0 until items.length()).mapNotNull { items.optJSONObject(it) }.toMutableList()
        var outcome = Outcome.DONE
        var i = 0
        loop@ while (i < list.size) {
            val item = list[i]
            if (item.optString("status") == "failed") {
                i++
                continue
            }
            val waitsOn = item.optJSONArray("dependsOn")?.let { arr -> (0 until arr.length()).map { arr.optString(it) } } ?: emptyList()
            val blocked = waitsOn.any { dep -> list.any { it !== item && it.optString("entityId") == dep } }
            if (blocked) {
                i++
                continue
            }
            when (send(item, baseUrl, cookie)) {
                Step.DONE -> list.removeAt(i)
                Step.FAILED -> i++
                Step.RETRY -> {
                    outcome = Outcome.RETRY
                    break@loop
                }
                Step.STOP -> {
                    outcome = Outcome.STOP
                    break@loop
                }
            }
        }
        if (list.isEmpty()) return Run(outcome, null)
        root.put("items", JSONArray(list))
        return Run(outcome, root.toString())
    }

    private enum class Step { DONE, FAILED, RETRY, STOP }

    private fun send(item: JSONObject, baseUrl: String, cookie: String): Step {
        val writes = item.optJSONArray("writes") ?: JSONArray()
        var sent = item.optInt("sent", 0)
        while (sent < writes.length()) {
            val w = writes.optJSONObject(sent) ?: break
            val method = w.optString("method", "POST")
            val path = w.optString("path")
            if (!path.startsWith("/")) return fail(item, sent, FIX)
            val bodyValue = w.opt("body")
            val body = if (bodyValue == null || bodyValue == JSONObject.NULL) null else bodyValue.toString()
            val headers = mutableMapOf<String, String>()
            w.optString("idempotencyKey").takeIf { it.isNotEmpty() && !w.isNull("idempotencyKey") }?.let { headers["Idempotency-Key"] = it }
            w.optJSONObject("headers")?.let { h -> h.keys().forEach { k -> headers[k] = h.optString(k) } }
            val res = try {
                http.send(method, baseUrl + path, cookie, body, headers)
            } catch (_: IOException) {
                item.put("sent", sent)
                return Step.RETRY
            }
            val code = res.code
            when {
                code in 200..299 -> Unit
                method == "DELETE" && code == 404 -> Unit // already gone: a repeated delete is done
                code == 409 -> {
                    val current = parseCurrent(res.body)
                    if (current == null || !sentMatches(bodyValue, current)) {
                        if (current != null) item.put("current", current)
                        return fail(item, sent, CHANGED)
                    }
                }
                code == 401 || code == 403 -> {
                    item.put("sent", sent)
                    return Step.STOP
                }
                code == 408 || code == 429 || code >= 500 -> {
                    item.put("sent", sent)
                    return Step.RETRY
                }
                else -> return fail(item, sent, FIX)
            }
            sent++
        }
        return Step.DONE
    }

    private fun fail(item: JSONObject, sent: Int, message: String): Step {
        item.put("sent", sent)
        item.put("status", "failed")
        item.put("error", message)
        return Step.FAILED
    }

    private fun parseCurrent(body: String?): JSONObject? = try {
        body?.let { JSONObject(it).optJSONObject("current") }
    } catch (_: Exception) {
        null
    }

    companion object {
        const val FIX = "Couldn't save, tap to fix."
        const val CHANGED = "Changed on another device. Tap to see the latest values."

        /** Every field the write sent already has that value on the server: an earlier send landed. */
        fun sentMatches(sent: Any?, current: JSONObject): Boolean {
            if (sent !is JSONObject) return false
            for (k in sent.keys()) {
                if (!current.has(k)) return false
                if (!same(sent.opt(k), current.opt(k))) return false
            }
            return true
        }

        private fun same(a: Any?, b: Any?): Boolean {
            if (a is Number && b is Number) return a.toDouble() == b.toDouble()
            if (a is JSONObject && b is JSONObject) return a.keys().asSequence().all { b.has(it) && same(a.opt(it), b.opt(it)) }
            if (a is JSONArray && b is JSONArray) return a.length() == b.length() && (0 until a.length()).all { same(a.opt(it), b.opt(it)) }
            val an = a == null || a == JSONObject.NULL
            val bn = b == null || b == JSONObject.NULL
            if (an || bn) return an && bn
            return a == b
        }
    }
}
