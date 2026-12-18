package com.trace.app

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class HapticsChannelTest {
    @Test
    fun touchFeedbackSettingZeroIsOff() {
        assertFalse(HapticsChannel.touchFeedbackOn(0))
        assertTrue(HapticsChannel.touchFeedbackOn(1))
    }
}
