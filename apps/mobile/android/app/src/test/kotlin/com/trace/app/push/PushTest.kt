package com.trace.app.push

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PushPayloadTest {
    private fun data(vararg p: Pair<String, String>) = mapOf(*p)

    @Test fun parsesAFullMessage() {
        val m = PushPayload.parse(data("id" to "n1", "kind" to "bill_due", "title" to "Rent is due tomorrow", "body" to "Tap to add it.", "link" to "/recurring"))!!
        assertEquals("n1", m.id)
        assertEquals("bill_due", m.kind)
        assertEquals("Rent is due tomorrow", m.title)
        assertEquals("/recurring", m.link)
    }

    @Test fun noIdOrNoTitleIsNotShown() {
        assertNull(PushPayload.parse(data("title" to "x")))
        assertNull(PushPayload.parse(data("id" to "n1")))
        assertNull(PushPayload.parse(data("id" to "n1", "title" to "  ")))
        assertNull(PushPayload.parse(data("id" to "x".repeat(101), "title" to "t")))
    }

    @Test fun aMissingOrOddLinkOpensTheInbox() {
        assertEquals("/notifications", PushPayload.parse(data("id" to "a", "title" to "t"))!!.link)
        assertEquals("/notifications", PushPayload.safeLink("https://evil.example"))
        assertEquals("/notifications", PushPayload.safeLink("//evil.example"))
        assertEquals("/notifications", PushPayload.safeLink("/a\nb"))
        assertEquals("/plan", PushPayload.safeLink(" /plan "))
    }

    @Test fun onlyTheRecapsWeekQuerySurvives() {
        assertEquals("/weekly-review?week=2026-12-07", PushPayload.safeLink("/weekly-review?week=2026-12-07"))
        assertEquals("/weekly-review?week=2028-02-29", PushPayload.safeLink("/weekly-review?week=2028-02-29"))
        assertEquals("/weekly-review", PushPayload.safeLink("/weekly-review"))
        assertEquals("/weekly-review", PushPayload.safeLink("/weekly-review?week=2026-02-30"))
        assertEquals("/weekly-review", PushPayload.safeLink("/weekly-review?week=2026-12-7"))
        assertEquals("/weekly-review", PushPayload.safeLink("/weekly-review?week=2026-12-07&x=1"))
        assertEquals("/weekly-review", PushPayload.safeLink("/weekly-review?x=1&week=2026-12-07"))
        assertEquals("/weekly-review", PushPayload.safeLink("/weekly-review?week="))
        assertEquals("/plan", PushPayload.safeLink("/plan?week=2026-12-07"))
        assertEquals("/notifications", PushPayload.safeLink("/weekly-review?week=2026-12-07\u0001"))
        assertEquals("/notifications", PushPayload.safeLink("//weekly-review?week=2026-12-07"))
    }

    @Test fun kindsMapToChannels() {
        assertEquals("bills", PushPayload.channelFor("bill_due"))
        assertEquals("budgets", PushPayload.channelFor("budget_near"))
        assertEquals("budgets", PushPayload.channelFor("budget_over"))
        assertEquals("review", PushPayload.channelFor("review_digest"))
        assertEquals("recap", PushPayload.channelFor("weekly_recap"))
        assertEquals("messages_v2", PushPayload.channelFor("announcement"))
        assertEquals("general", PushPayload.channelFor("test"))
        assertEquals("general", PushPayload.channelFor("summary"))
        assertEquals("general", PushPayload.channelFor("something_new"))
    }

    @Test fun theNotificationIdIsStableAndPositive() {
        val a = PushPayload.notificationId("0190f3a2-7c1e-7000-8000-000000000001")
        assertEquals(a, PushPayload.notificationId("0190f3a2-7c1e-7000-8000-000000000001"))
        assertNotEquals(a, PushPayload.notificationId("0190f3a2-7c1e-7000-8000-000000000002"))
        for (s in listOf("", "n1", "a".repeat(100), "ü€")) assertTrue(PushPayload.notificationId(s) >= 0)
    }

    @Test fun hideBalanceDropsAnAmountFromTheShownText() {
        val m = PushMessage("n1", "bill_due", "Rent due", "₹15,000 is due tomorrow", "/recurring")
        assertEquals("Rent due" to PushPayload.GENERIC_BODY, PushPayload.shown(m, true))
        // Not known yet counts as hidden.
        assertEquals("Rent due" to PushPayload.GENERIC_BODY, PushPayload.shown(m, null))
        assertEquals("Rent due" to "₹15,000 is due tomorrow", PushPayload.shown(m, false))
    }

    @Test fun aTextWithoutAnAmountIsKeptWhenHidden() {
        val m = PushMessage("n1", "bill_due", "Rent due tomorrow", "Tap to add it or skip it.", "/recurring")
        assertEquals(m.title to m.body, PushPayload.shown(m, true))
        assertFalse(PushPayload.hasAmount("3 bills due"))
        assertTrue(PushPayload.hasAmount("Rs. 500 left"))
        assertTrue(PushPayload.hasAmount("500 INR"))
        assertTrue(PushPayload.hasAmount("You spent \$40"))
    }
}

class PushUserMarkTest {
    @Test fun markIsTheFirst16HexOfSha256() {
        // sha256("user-1") = 0a...; computed here the same way the server does (hex, lowercase, 16 characters).
        val m = PushUserMark.of("user-1")
        assertEquals(16, m.length)
        assertTrue(m.all { it in '0'..'9' || it in 'a'..'f' })
        assertEquals(m, PushUserMark.of("user-1"))
        assertNotEquals(m, PushUserMark.of("user-2"))
    }

    /** The shared golden (`packages/shared/src/push-user-mark-golden.json`): every `userId` -> `mark` pair must match. */
    @Test fun matchesTheServersGolden() {
        val file = generateSequence(java.io.File("").absoluteFile) { it.parentFile }
            .map { java.io.File(it, "packages/shared/src/push-user-mark-golden.json") }
            .firstOrNull { it.exists() }
        assertTrue("push-user-mark-golden.json not found from the test's working directory", file != null)
        val cases = JSONObject(file!!.readText()).getJSONArray("cases")
        assertTrue("the golden has cases", cases.length() >= 3)
        for (i in 0 until cases.length()) {
            val c = cases.getJSONObject(i)
            val id = c.getString("userId")
            assertEquals("mark of $id", c.getString("mark"), PushUserMark.of(id))
        }
    }

    @Test fun onlyAPushForTheSignedInUserIsShown() {
        val mine = PushUserMark.of("u1")
        fun msg(u: String?) = PushPayload.parse(mapOf("id" to "n", "title" to "t") + (if (u == null) emptyMap() else mapOf("u" to u)))!!
        assertTrue(PushPayload.isForUser(msg(mine), mine))
        assertTrue("compared in lowercase", PushPayload.isForUser(msg(mine.uppercase()), mine))
        assertFalse(PushPayload.isForUser(msg(PushUserMark.of("u2")), mine))
        assertFalse(PushPayload.isForUser(msg(null), mine))
        assertFalse(PushPayload.isForUser(msg(""), mine))
        assertFalse(PushPayload.isForUser(msg(mine), null))
        assertFalse(PushPayload.isForUser(msg(mine), ""))
    }
}

class PushLaunchTest {
    @Test fun onlyOurActionWithAnIdIsATap() {
        assertNull(PushLaunch.parse("android.intent.action.MAIN", "n1", "/plan"))
        assertNull(PushLaunch.parse(PushLaunch.ACTION_OPEN, null, "/plan"))
        assertNull(PushLaunch.parse(PushLaunch.ACTION_OPEN, "", "/plan"))
        val ok = PushLaunch.parse(PushLaunch.ACTION_OPEN, "n1", "/plan")!!
        assertEquals("n1", ok.id)
        assertEquals("/plan", ok.link)
        assertEquals("/notifications", PushLaunch.parse(PushLaunch.ACTION_OPEN, "n1", "http://x")!!.link)
    }
}

class PushRegistrationTest {
    @Test fun theLabelIsTheModelAtMostSixtyLong() {
        assertEquals("Pixel 8", PushRegistration.label(" Pixel 8 "))
        assertEquals("Android phone", PushRegistration.label(null))
        assertEquals("Android phone", PushRegistration.label("  "))
        assertEquals(60, PushRegistration.label("m".repeat(90)).length)
    }

    @Test fun theBodyHasKindTokenAndLabel() {
        val j = JSONObject(PushRegistration.body("tok", "Pixel 8"))
        assertEquals("fcm", j.getString("kind"))
        assertEquals("tok", j.getString("token"))
        assertEquals("Pixel 8", j.getString("label"))
    }

    @Test fun answersMapToWhatTheJobDoes() {
        assertEquals(PushRegistration.Outcome.DONE, PushRegistration.outcome(200))
        assertEquals(PushRegistration.Outcome.DONE, PushRegistration.outcome(204))
        assertEquals(PushRegistration.Outcome.RETRY, PushRegistration.outcome(429))
        assertEquals(PushRegistration.Outcome.RETRY, PushRegistration.outcome(408))
        assertEquals(PushRegistration.Outcome.RETRY, PushRegistration.outcome(503))
        assertEquals(PushRegistration.Outcome.STOP, PushRegistration.outcome(401))
        assertEquals(PushRegistration.Outcome.STOP, PushRegistration.outcome(403))
        assertEquals(PushRegistration.Outcome.STOP, PushRegistration.outcome(400))
    }
}

class PushPermissionTest {
    private fun s(sdk: Int, granted: Boolean, enabled: Boolean, asked: Boolean, again: Boolean) =
        PushPermissions.state(sdk, granted, enabled, asked, again)

    @Test fun belowAndroid13NeedsNoPrompt() {
        assertEquals(PushPermission.BELOW_ANDROID13, s(31, true, true, false, false))
        assertEquals(PushPermission.DENIED, s(31, false, false, false, false))
    }

    @Test fun android13() {
        assertEquals(PushPermission.GRANTED, s(34, true, true, true, false))
        assertEquals(PushPermission.DENIED, s(34, true, false, true, false)) // switched off in settings
        assertEquals(PushPermission.NOT_ASKED, s(34, false, false, false, false))
        assertEquals(PushPermission.NOT_ASKED, s(34, false, false, true, true)) // refused once
        assertEquals(PushPermission.DENIED, s(34, false, false, true, false)) // refused for good
    }
}

class PushConfigTest {
    @Test fun anyEmptyValueMeansNotSetUp() {
        assertFalse(PushConfig("", "", "", "").isComplete)
        assertFalse(PushConfig("p", "1:2:android:3", "2", "").isComplete)
        assertFalse(PushConfig("p", " ", "2", "k").isComplete)
        assertTrue(PushConfig("p", "1:2:android:3", "2", "k").isComplete)
    }
}
