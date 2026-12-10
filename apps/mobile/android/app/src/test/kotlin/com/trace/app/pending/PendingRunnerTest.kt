package com.trace.app.pending

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException

class PendingRunnerTest {
    private class FakeHttp(val answer: (method: String, url: String) -> PendingHttpResult) : PendingHttp {
        val calls = mutableListOf<String>()
        val headersSeen = mutableListOf<Map<String, String>>()
        override fun send(method: String, url: String, cookie: String, body: String?, headers: Map<String, String>): PendingHttpResult {
            calls += "$method $url"
            headersSeen += headers
            return answer(method, url)
        }
    }

    private fun item(id: String, method: String, path: String, body: JSONObject? = null, entity: String? = null, dependsOn: List<String> = emptyList(), status: String = "waiting", key: String? = null, headers: JSONObject? = null) =
        JSONObject().apply {
            put("id", id)
            put("kind", "transaction")
            put("label", id)
            put("writes", JSONArray().put(JSONObject().apply {
                put("method", method)
                put("path", path)
                put("body", body ?: JSONObject.NULL)
                put("idempotencyKey", key ?: JSONObject.NULL)
                put("headers", headers ?: JSONObject.NULL)
            }))
            put("sent", 0)
            put("entityId", entity ?: JSONObject.NULL)
            put("dependsOn", JSONArray(dependsOn))
            put("status", status)
        }

    private fun list(vararg items: JSONObject) = JSONObject().put("v", 1).put("items", JSONArray(items.toList())).toString()

    @Test
    fun sendsInOrderAndEmptiesTheList() {
        val http = FakeHttp { _, _ -> PendingHttpResult(201, "{}") }
        val run = PendingRunner(http).run(
            list(item("a", "POST", "/api/accounts", JSONObject().put("id", "acc"), entity = "acc"), item("t", "POST", "/api/transactions", JSONObject().put("accountId", "acc"), dependsOn = listOf("acc"))),
            "https://x", "c=1",
        )
        assertEquals(PendingRunner.Outcome.DONE, run.outcome)
        assertNull(run.json)
        assertEquals(listOf("POST https://x/api/accounts", "POST https://x/api/transactions"), http.calls)
    }

    @Test
    fun aWriteWaitsWhileItsAccountCannotBeSent() {
        val http = FakeHttp { _, url -> if (url.endsWith("accounts")) PendingHttpResult(400, "{}") else PendingHttpResult(201, "{}") }
        val run = PendingRunner(http).run(
            list(item("a", "POST", "/api/accounts", JSONObject().put("id", "acc"), entity = "acc"), item("t", "POST", "/api/transactions", dependsOn = listOf("acc"))),
            "https://x", "c=1",
        )
        assertEquals(listOf("POST https://x/api/accounts"), http.calls)
        val items = JSONObject(run.json!!).getJSONArray("items")
        assertEquals(2, items.length())
        assertEquals("failed", items.getJSONObject(0).getString("status"))
        assertEquals(PendingRunner.FIX, items.getJSONObject(0).getString("error"))
        assertEquals("waiting", items.getJSONObject(1).getString("status"))
    }

    @Test
    fun networkErrorStopsAndAsksForRetry() {
        val http = FakeHttp { _, _ -> throw IOException("down") }
        val run = PendingRunner(http).run(list(item("a", "POST", "/api/transactions"), item("b", "POST", "/api/transactions")), "https://x", "c")
        assertEquals(PendingRunner.Outcome.RETRY, run.outcome)
        assertEquals(1, http.calls.size)
        assertEquals(2, JSONObject(run.json!!).getJSONArray("items").length())
    }

    @Test
    fun repeatedDeleteNotFoundCountsAsDone() {
        val http = FakeHttp { _, _ -> PendingHttpResult(404, "{\"code\":\"NOT_FOUND\"}") }
        val run = PendingRunner(http).run(list(item("d", "DELETE", "/api/transactions/1")), "https://x", "c")
        assertNull(run.json)
    }

    @Test
    fun conflictWithTheSentValuesIsDoneOtherwiseFailedWithCurrent() {
        val body = JSONObject().put("amount", 500)
        val same = FakeHttp { _, _ -> PendingHttpResult(409, "{\"code\":\"CONFLICT\",\"current\":{\"amount\":500,\"note\":\"x\"}}") }
        assertNull(PendingRunner(same).run(list(item("e", "PATCH", "/api/transactions/1", body)), "https://x", "c").json)
        val other = FakeHttp { _, _ -> PendingHttpResult(409, "{\"code\":\"CONFLICT\",\"current\":{\"amount\":900}}") }
        val run = PendingRunner(other).run(list(item("e", "PATCH", "/api/transactions/1", body)), "https://x", "c")
        val failed = JSONObject(run.json!!).getJSONArray("items").getJSONObject(0)
        assertEquals(PendingRunner.CHANGED, failed.getString("error"))
        assertEquals(900, failed.getJSONObject("current").getInt("amount"))
    }

    @Test
    fun unauthorizedStopsQuietlyAndKeepsTheList() {
        val http = FakeHttp { _, _ -> PendingHttpResult(401, "{}") }
        val run = PendingRunner(http).run(list(item("a", "POST", "/api/transactions")), "https://x", "c")
        assertEquals(PendingRunner.Outcome.STOP, run.outcome)
        assertEquals("waiting", JSONObject(run.json!!).getJSONArray("items").getJSONObject(0).getString("status"))
    }

    @Test
    fun sendsTheSameKeyAndBaseHeader() {
        val http = FakeHttp { _, _ -> PendingHttpResult(200, "{}") }
        PendingRunner(http).run(list(item("a", "PATCH", "/api/accounts/1", JSONObject().put("name", "n"), key = "mob-1", headers = JSONObject().put("X-Base-Updated-At", "5"))), "https://x", "c")
        assertEquals("mob-1", http.headersSeen[0]["Idempotency-Key"])
        assertEquals("5", http.headersSeen[0]["X-Base-Updated-At"])
    }

    @Test
    fun failedEntriesAreSkippedAndBadJsonStops() {
        val http = FakeHttp { _, _ -> PendingHttpResult(200, "{}") }
        val run = PendingRunner(http).run(list(item("f", "POST", "/api/transactions", status = "failed")), "https://x", "c")
        assertTrue(http.calls.isEmpty())
        assertEquals(1, JSONObject(run.json!!).getJSONArray("items").length())
        assertEquals(PendingRunner.Outcome.STOP, PendingRunner(http).run("not json", "https://x", "c").outcome)
    }
}
