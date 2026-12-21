package com.trace.app.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test


class WidgetLaunchTest {
    @Test fun nothingWaitingMeansNull() {
        WidgetLaunch.take()
        assertNull(WidgetLaunch.take())
    }

    @Test fun noOtherIntentLeavesAnAction() {
        WidgetLaunch.take()
        WidgetLaunch.offer(null)
        assertNull(WidgetLaunch.take())
    }

    @Test fun actionConstantsAreStable() {
        // The manifest, the widget's PendingIntent and Dart's "add" all rely on these strings.
        assertEquals("com.trace.app.action.QUICK_ADD", WidgetLaunch.ACTION_QUICK_ADD)
        assertEquals("add", WidgetLaunch.ACTION_ADD)
        assertEquals("home", WidgetLaunch.launchFor(WidgetLaunch.ACTION_OPEN_HOME))
    }
}
