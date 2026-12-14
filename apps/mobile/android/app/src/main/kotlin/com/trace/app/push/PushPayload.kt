package com.trace.app.push

/** One FCM data message after checking: strings only, nothing logged. */
data class PushMessage(
    val id: String,
    val kind: String,
    val title: String,
    val body: String,
    val link: String,
    /** The server's `u`: a mark of the user the push is for (see [PushUserMark]). Empty when missing. */
    val mark: String = "",
)

/**
 * What the server sends (data-only): `id`, `kind`, `title`, `body`, `link`. Pure Kotlin, tested in `PushPayloadTest`.
 * The phone builds the notification itself so it controls the channel, the lock screen and Hide balance.
 */
object PushPayload {
    const val CHANNEL_BILLS = "bills"
    const val CHANNEL_BUDGETS = "budgets"
    const val CHANNEL_REVIEW = "review"
    const val CHANNEL_RECAP = "recap"
    /** Heads-up channel. The first one, "messages", was IMPORTANCE_DEFAULT and Android never raises importance, so it was replaced. */
    const val CHANNEL_MESSAGES = "messages_v2"
    const val CHANNEL_MESSAGES_OLD = "messages"
    const val CHANNEL_GENERAL = "general"

    const val DEFAULT_LINK = "/notifications"
    const val GENERIC_BODY = "Open Trace to see the details."
    private const val MAX_ID = 100
    private const val MAX_TITLE = 120
    private const val MAX_BODY = 400
    private const val MAX_LINK = 100

    /** Null for a message that cannot be shown (no id or no title). */
    fun parse(data: Map<String, String>): PushMessage? {
        val id = data["id"]?.trim().orEmpty()
        val title = data["title"]?.trim().orEmpty()
        if (id.isEmpty() || id.length > MAX_ID || title.isEmpty()) return null
        return PushMessage(
            id = id,
            kind = data["kind"]?.trim().orEmpty(),
            title = title.take(MAX_TITLE),
            body = data["body"]?.trim().orEmpty().take(MAX_BODY),
            link = safeLink(data["link"]),
            mark = data["u"]?.trim()?.lowercase().orEmpty(),
        )
    }

    /**
     * An app route the server names; anything else opens the inbox. The one query kept is `?week=YYYY-MM-DD` (a real
     * date) on /weekly-review (a recap opens the week it is about); on any other link the query is dropped.
     */
    fun safeLink(link: String?): String {
        val l = link?.trim().orEmpty()
        if (!(l.startsWith("/") && !l.startsWith("//") && l.length <= MAX_LINK && l.none { it.isISOControl() })) return DEFAULT_LINK
        if (WEEK_LINK.matches(l) && realDate(l.substringAfter("?week="))) return l
        return l.substringBefore('?')
    }

    private val WEEK_LINK = Regex("^/weekly-review\\?week=\\d{4}-\\d{2}-\\d{2}$")

    private fun realDate(d: String): Boolean = try {
        java.time.LocalDate.parse(d)
        true
    } catch (_: java.time.format.DateTimeParseException) {
        false
    }

    fun channelFor(kind: String): String = when (kind) {
        "bill_due" -> CHANNEL_BILLS
        "budget_near", "budget_over" -> CHANNEL_BUDGETS
        "review_digest" -> CHANNEL_REVIEW
        "weekly_recap" -> CHANNEL_RECAP
        "announcement" -> CHANNEL_MESSAGES
        else -> CHANNEL_GENERAL
    }

    /**
     * A stable positive notification id for a server id (FNV-1a, 31 bits): the same id always replaces the notification
     * already shown, so a redelivery never doubles it.
     */
    fun notificationId(id: String): Int {
        var h = 0x811c9dc5.toInt()
        for (b in id.toByteArray(Charsets.UTF_8)) {
            h = h xor (b.toInt() and 0xff)
            h *= 16777619
        }
        return h and 0x7fffffff
    }

    /** A push is shown only when its mark equals the mark of the signed-in user kept on the phone. */
    fun isForUser(message: PushMessage, storedMark: String?): Boolean =
        message.mark.isNotEmpty() && !storedMark.isNullOrEmpty() && message.mark == storedMark

    private val AMOUNT = Regex("""(?i)(₹|\brs\.?|\binr\b|\$|€|£)\s?\d|\d\s?(₹|\brs\b|\binr\b)""")

    fun hasAmount(text: String): Boolean = AMOUNT.containsMatchIn(text)

    /**
     * The text to show. Hide balance on, or not known yet ([hideBalance] null): a text with an amount in it is not shown
     * (the server only sends one when "Show amounts" is on, and the phone's own privacy choice wins).
     */
    fun shown(message: PushMessage, hideBalance: Boolean?): Pair<String, String> {
        if (hideBalance == false) return message.title to message.body
        val title = if (hasAmount(message.title)) "Trace" else message.title
        val body = if (hasAmount(message.body)) GENERIC_BODY else message.body
        return title to body
    }
}

/** The user mark the server puts in every push (`u`): the first 16 lowercase hex characters of SHA-256 of the user id. */
object PushUserMark {
    fun of(userId: String): String =
        java.security.MessageDigest.getInstance("SHA-256").digest(userId.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }.take(16)
}
