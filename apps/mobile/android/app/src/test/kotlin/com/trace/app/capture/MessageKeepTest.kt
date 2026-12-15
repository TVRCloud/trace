package com.trace.app.capture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Review preview and the unmatched log: what text stays on the phone, for how long, and when it goes. */
class MessageKeepTest {
    private val creds = SecureCreds.Creds("https://money.example.com", "better-auth.session_token=" + "b".repeat(40) + ".sig", "better-auth.session_token=" + "b".repeat(40) + ".sig" + "; better-auth.session_data=cache")
    private val payment = "Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678"
    private val noFormat = "Dear customer your statement for card ending 1234 is ready, total due Rs 4,200 by 05 Oct"

    private fun upload(repo: OutboxRepository, clock: Clock, vararg answers: Any) =
        UploadRunner(repo, ScriptedHttp(*answers)) { clock.now }.run(creds, false)

    @Test fun aMessageTheServerBookedStraightAwayKeepsItsTextForReview() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val id = repo.captureSms("VM-HDFCBK", payment, clock.now)
        upload(repo, clock, ScriptedHttp.ok("created"))
        assertEquals(payment, repo.messageText(id))
        assertFalse(store.get(id)!!.unmatched)
        assertTrue("not an unmatched message", repo.unmatchedLog(10).isEmpty())
    }

    @Test fun forgettingABookedMessageWipesItAndKeepsTheLogRow() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val id = repo.captureSms("VM-HDFCBK", payment, clock.now)
        upload(repo, clock, ScriptedHttp.ok("created"))
        repo.forgetMessage(id)
        assertNull(repo.messageText(id))
        assertNull(store.get(id)!!.encryptedText)
        assertEquals(OutboxStatus.ACKED, store.get(id)!!.status)
    }

    @Test fun aBookedMessageIsGoneAfter30DaysEvenIfNeverOpened() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val id = repo.captureSms("VM-HDFCBK", payment, clock.now)
        upload(repo, clock, ScriptedHttp.ok("created"))
        clock.advance(OutboxRepository.REVIEW_TEXT_RETENTION_MS + 1)
        assertNull("reads as gone before any prune", repo.messageText(id))
        repo.prune()
        assertNull("prune removes the row and its text", store.get(id))
    }

    @Test fun anIgnoredMessageLosesItsText() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val id = repo.captureSms("VM-HDFCBK", payment, clock.now)
        repo.markSkipped(store.get(id)!!, "not_money")
        assertNull(store.get(id)!!.encryptedText)
    }

    @Test fun aMessageQueuedForReviewKeepsItsTextUntilItIsResolved() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val id = repo.captureSms("VM-HDFCBK", payment, clock.now)
        upload(repo, clock, ScriptedHttp.ok("queued", "no_matching_account", transactionId = null))
        assertEquals(payment, repo.messageText(id))
        assertFalse("a parsed payment is not an unmatched message", store.get(id)!!.unmatched)
        assertTrue(repo.unmatchedLog(10).isEmpty())

        repo.forgetMessage(id)
        assertNull(repo.messageText(id))
        assertEquals("the log row stays", OutboxStatus.ACKED, store.get(id)!!.status)
    }

    @Test fun aMessageNoFormatMatchedGoesToTheUnmatchedLogAndSurvivesResolve() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val id = repo.captureSms("VM-HDFCBK", noFormat, clock.now)
        upload(repo, clock, ScriptedHttp.ok("queued", "not_money", transactionId = null))
        assertTrue(store.get(id)!!.unmatched)
        assertEquals(noFormat, repo.messageText(id))

        repo.forgetMessage(id) // resolved in Review: the log keeps its own copy
        assertEquals(noFormat, repo.unmatchedLog(10).single().second)
    }

    @Test fun theUnmatchedLogIsNewestFirstAndClearsToNothing() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val a = repo.captureSms("VM-HDFCBK", noFormat + " one", clock.now)
        clock.advance(1000)
        val b = repo.captureSms("VM-ICICIT", noFormat + " two", clock.now)
        upload(repo, clock, ScriptedHttp.ok("queued", "not_money", transactionId = null))
        assertEquals(listOf(b, a), repo.unmatchedLog(10).map { it.first.id })

        assertEquals(2, repo.clearUnmatchedLog())
        assertTrue(repo.unmatchedLog(10).isEmpty())
        assertNull(repo.messageText(a))
        assertNotNull("the status log row stays", store.get(a))
    }

    @Test fun pruneKeepsUnmatchedFor90DaysAndAReviewMessageFor30() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val review = repo.captureSms("VM-HDFCBK", payment, clock.now)
        val lost = repo.captureSms("VM-ICICIT", noFormat, clock.now)
        upload(repo, clock, ScriptedHttp.ok("queued", "x", transactionId = null))

        clock.advance(OutboxRepository.LOG_RETENTION_MS + 1)
        repo.prune()
        assertNull("review row is gone after 30 days", store.get(review))
        assertNotNull("the unmatched row stays", store.get(lost))
        assertEquals(noFormat, repo.messageText(lost))

        clock.advance(OutboxRepository.UNMATCHED_RETENTION_MS)
        repo.prune()
        assertNull(store.get(lost))
    }

    @Test fun theUnmatchedLogHoldsAtMost200() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        repeat(OutboxRepository.UNMATCHED_MAX + 5) { i ->
            clock.advance(1000)
            repo.captureSms("VM-HDFCBK", "$noFormat #$i", clock.now)
        }
        val queued = { ScriptedHttp.ok("queued", "not_money", transactionId = null) }
        upload(repo, clock, queued(), queued(), queued(), queued(), queued(), queued())
        assertEquals(OutboxRepository.UNMATCHED_MAX + 5, store.rows.values.count { it.unmatched })
        val oldest = store.rows.values.sortedBy { it.receivedAt }.take(5).map { it.id }
        repo.prune()
        assertEquals(OutboxRepository.UNMATCHED_MAX, store.rows.values.count { it.unmatched && it.encryptedText != null })
        assertEquals(OutboxRepository.UNMATCHED_MAX, repo.unmatchedLog(500).size)
        oldest.forEach { assertNull("the oldest lost its text", repo.messageText(it)) }
    }

    @Test fun retentionHoldsEvenWhenNoPruneHasRun() {
        val clock = Clock()
        val (repo, _) = newRepo(clock)
        val review = repo.captureSms("VM-HDFCBK", payment, clock.now)
        val lost = repo.captureSms("VM-ICICIT", noFormat, clock.now)
        upload(repo, clock, ScriptedHttp.ok("queued", "x", transactionId = null))
        clock.advance(OutboxRepository.REVIEW_TEXT_RETENTION_MS + 1)
        assertNull("review text older than 30 days reads as gone", repo.messageText(review))
        assertNotNull("the unmatched text is still within 90 days", repo.messageText(lost))
        clock.advance(OutboxRepository.UNMATCHED_RETENTION_MS)
        assertNull(repo.messageText(lost))
        assertTrue(repo.unmatchedLog(10).isEmpty())
    }

    @Test fun aDuplicateTheServerAlreadyHasIsNotKept() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        val id = repo.captureSms("VM-HDFCBK", noFormat, clock.now)
        upload(repo, clock, ScriptedHttp.ok("duplicate", null, transactionId = null))
        assertFalse(store.get(id)!!.unmatched)
        assertNull(repo.messageText(id))
    }

    @Test fun clearAllAlsoRemovesKeptText() {
        val clock = Clock()
        val (repo, store) = newRepo(clock)
        repo.captureSms("VM-HDFCBK", noFormat, clock.now)
        upload(repo, clock, ScriptedHttp.ok("queued", "not_money", transactionId = null))
        repo.clearAll()
        assertTrue(store.rows.isEmpty())
        assertTrue(repo.unmatchedLog(10).isEmpty())
    }
}
