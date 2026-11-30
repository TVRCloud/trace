package com.trace.smsparser

import java.util.regex.Matcher
import java.util.regex.Pattern

// Thin layer that makes java.util.regex behave like the JavaScript regexes the TypeScript parser uses, so the ported
// patterns read the same. Rules for porting a pattern (the golden test catches any slip):
//  - `$` becomes `\z` (Java's `$` also matches before a final newline);
//  - an unbounded lookbehind (`\s+`) becomes bounded (`\s{1,10}`): Java needs a known length;
//  - group names are alphanumeric only;
//  - case-insensitive means ASCII only (Pattern.CASE_INSENSITIVE, never UNICODE_CASE), like JavaScript's `i` flag
//    without `u`: Kotlin's RegexOption.IGNORE_CASE adds UNICODE_CASE, so it is not used.

/** One match: where it starts, the whole text and the groups (null when a group did not take part). */
class Match(val index: Int, val whole: String, private val groups: Array<String?>) {
    val end: Int get() = index + whole.length

    /** Group `n` (0 is the whole match), or null. Same as JavaScript's `m[n]`. */
    fun g(n: Int): String? = if (n == 0) whole else groups.getOrNull(n)
}

class Rx(private val pattern: Pattern) {
    private fun matcher(text: String): Matcher = pattern.matcher(text)

    private fun Matcher.toMatch(): Match {
        val groups = arrayOfNulls<String>(groupCount() + 1)
        for (i in 0..groupCount()) groups[i] = group(i)
        return Match(start(), group(), groups)
    }

    fun test(text: String): Boolean = matcher(text).find()

    fun find(text: String, from: Int = 0): Match? {
        val m = matcher(text)
        return if (from <= text.length && m.find(from)) m.toMatch() else null
    }

    /** JavaScript's `text.search(re)`: index of the first match, or -1. */
    fun search(text: String): Int = find(text)?.index ?: -1

    fun findAll(text: String): List<Match> {
        val out = ArrayList<Match>()
        val m = matcher(text)
        while (m.find()) out.add(m.toMatch())
        return out
    }

    /** Replaces every match; `$1`-style references in [replacement] work as in JavaScript. */
    fun replace(text: String, replacement: String): String = matcher(text).replaceAll(replacement)

    fun replaceFirst(text: String, replacement: String): String = matcher(text).replaceFirst(replacement)

    fun replace(text: String, transform: (Match) -> String): String {
        val m = matcher(text)
        val sb = StringBuilder()
        var last = 0
        while (m.find()) {
            sb.append(text, last, m.start())
            sb.append(transform(m.toMatch()))
            last = m.end()
        }
        sb.append(text, last, text.length)
        return sb.toString()
    }

    /** A match that starts exactly at [at] (JavaScript's sticky `y` flag). */
    internal fun lookingAt(text: String, at: Int): Int {
        val m = matcher(text)
        m.region(at, text.length)
        m.useTransparentBounds(true)
        m.useAnchoringBounds(false)
        return if (m.lookingAt()) m.end() else -1
    }

    val source: String get() = pattern.pattern()
}

/** Case-insensitive, like a JavaScript `/.../i`. */
fun ri(p: String): Rx = Rx(Pattern.compile(p, Pattern.CASE_INSENSITIVE))

/** Case-sensitive, like a JavaScript `/.../`. */
fun rx(p: String): Rx = Rx(Pattern.compile(p))

/** `text.replace(re, to)` with a regex, replacing the first match (the TypeScript code never uses the `g` flag on these). */
fun String.replaceFirst(re: Rx, to: String): String = re.replaceFirst(this, to)

/** JavaScript's `slice(start)`: from [start] to the end; [start] may exceed the length. */
fun String.slice(start: Int): String = if (start >= length) "" else substring(maxOf(0, start))

/** JavaScript's `slice(start, end)`: indices are clamped, an empty range gives "". */
fun String.slice(start: Int, end: Int): String {
    val s = maxOf(0, minOf(start, length))
    val e = maxOf(0, minOf(end, length))
    return if (s >= e) "" else substring(s, e)
}

/**
 * JavaScript's `text.split(re)`: a match of zero length, or one that ends where the last piece began, does not split
 * (so a lookahead/lookbehind separator keeps text whole). Capture groups are not added to the result: none of the
 * separators used here has one.
 */
fun jsSplit(text: String, re: Rx): List<String> {
    if (text.isEmpty()) return if (re.lingersEmpty("")) emptyList() else listOf(text)
    val out = ArrayList<String>()
    var p = 0
    var q = 0
    while (q < text.length) {
        val e = re.lookingAt(text, q)
        if (e < 0 || e == p) {
            q++
        } else {
            out.add(text.substring(p, q))
            p = e
            q = p
        }
    }
    out.add(text.substring(p))
    return out
}

private fun Rx.lingersEmpty(text: String): Boolean = lookingAt(text, 0) >= 0

/** `text.replace(re, to)` with a regex, replacing every match. */
fun String.replace(re: Rx, to: String): String = re.replace(this, to)
