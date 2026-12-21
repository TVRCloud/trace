package com.trace.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class UpgradeCleanupTest {
    private class Recorder(private val failOn: String? = null) : CleanupOps {
        val calls = mutableListOf<String>()
        private fun log(call: String) {
            calls += call
            if (call == failOn) throw IllegalStateException(call)
        }
        override fun cancelWork(name: String) = log("work:$name")
        override fun deletePrefs(name: String) = log("prefs:$name")
        override fun deleteKeyAlias(alias: String) = log("key:$alias")
        override fun deleteChannel(id: String) = log("channel:$id")
    }

    @Test
    fun removesEveryLeftover() {
        val ops = Recorder()
        assertTrue(UpgradeCleanup.clean(ops))
        assertEquals(
            listOf(
                "work:widget_refresh", "work:widget_refresh_now", "work:widget_refresh_midnight", "work:alerts_poll",
                "prefs:widget_month", "prefs:alerts_state", "prefs:widget_snapshot", "key:widget_month_key", "key:widget_snapshot_key", "channel:alerts",
            ),
            ops.calls,
        )
    }

    @Test
    fun oneFailingStepDoesNotStopTheOthers() {
        val ops = Recorder(failOn = "work:widget_refresh_now")
        assertFalse(UpgradeCleanup.clean(ops))
        assertEquals(10, ops.calls.size)
    }
}
