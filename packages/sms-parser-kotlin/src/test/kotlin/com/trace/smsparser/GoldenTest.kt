package com.trace.smsparser

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.fail
import org.junit.Test
import java.io.File

// Every message the TypeScript parser's tests use, with the TypeScript answer (packages/sms-parser/golden/parse-golden.json,
// made by `pnpm --filter @trace/sms-parser golden`). The Kotlin parser must give the same answer for every one.
// GOLDEN_ONLY=<parserId> checks only the cases whose expected parser is that id (a quick loop while porting a bank).

private fun JSONObject.putIf(key: String, value: Any?) { if (value != null) put(key, value) }

/** The parse as the TypeScript golden shape: `kind`, then only the fields that are set. */
internal fun CaptureParse.toJson(): JSONObject {
    val o = JSONObject()
    when (this) {
        is MoneyParse -> {
            o.put("kind", "money").put("parserId", parserId).put("confidence", confidence).put("type", type)
                .put("amountMinor", amountMinor).put("currency", currency)
            o.putIf("last4", last4); o.putIf("instrument", instrument); o.putIf("merchant", merchant); o.putIf("ref", ref)
            o.putIf("bankName", bankName); o.putIf("date", date); o.put("hasTime", hasTime)
            if (atm) o.put("atm", true)
            if (cardPayment) o.put("cardPayment", true)
            o.putIf("balanceMinor", balanceMinor); o.putIf("availableLimitMinor", availableLimitMinor)
        }
        is LoanEmiParse -> {
            o.put("kind", "loan_emi_payment").put("parserId", parserId).put("confidence", confidence)
                .put("amountMinor", amountMinor).put("currency", currency).put("lenderName", lenderName)
                .put("externalLoanId", externalLoanId)
            o.putIf("period", period)
        }
        is MandateParse -> {
            o.put("kind", "mandate").put("parserId", parserId).put("confidence", confidence).put("event", event)
            o.putIf("merchant", merchant); o.putIf("maxAmountMinor", maxAmountMinor); o.putIf("frequency", frequency)
            o.putIf("bankName", bankName); o.putIf("last4", last4); o.putIf("startDate", startDate); o.putIf("validUntil", validUntil)
        }
        is InvestmentParse -> {
            o.put("kind", "investment").put("parserId", parserId).put("confidence", confidence).put("event", event)
            o.putIf("fundName", fundName); o.putIf("amountMinor", amountMinor); o.putIf("units", units); o.putIf("nav", nav)
            o.putIf("folioLast4", folioLast4); o.putIf("date", date)
        }
        is IgnoredParse -> o.put("kind", "ignored").put("parserId", parserId).put("confidence", 1).put("reason", reason)
        UnknownParse -> o.put("kind", "unknown").put("parserId", parserId).put("confidence", 0)
    }
    return o
}

private fun same(a: Any?, b: Any?): Boolean = when {
    a is JSONObject && b is JSONObject -> a.keySet() == b.keySet() && a.keySet().all { same(a.get(it), b.get(it)) }
    a is JSONArray && b is JSONArray -> a.length() == b.length() && (0 until a.length()).all { same(a.get(it), b.get(it)) }
    a is Number && b is Number -> a.toDouble() == b.toDouble()
    else -> a == b
}

class GoldenTest {
    @Test
    fun matchesTypeScript() {
        val root = JSONObject(File(System.getProperty("golden.file")).readText())
        val cases = root.getJSONArray("cases")
        val only = System.getenv("GOLDEN_ONLY")
        val failures = ArrayList<String>()
        var checked = 0
        for (i in 0 until cases.length()) {
            val c = cases.getJSONObject(i)
            val expect = c.getJSONObject("expect")
            if (only != null && expect.getString("parserId") != only) continue
            checked++
            val source = MessageSource(c.optString("sender").takeIf { !c.isNull("sender") }, c.optString("packageName").takeIf { !c.isNull("packageName") })
            val parser = if (c.getString("registry") == "all") CaptureParser(BANK_PARSERS) else CaptureParser(emptyList())
            val got = try {
                parser.parse(c.getString("text"), c.getLong("receivedAt"), if (source.sender == null && source.packageName == null) null else source).toJson()
            } catch (e: Throwable) {
                JSONObject().put("crash", e.toString())
            }
            if (!same(expect, got)) {
                failures.add("[${expect.getString("parserId")}] ${c.getString("text").take(160)}\n   sender=${c.opt("sender")} pkg=${c.opt("packageName")}\n   want ${expect}\n   got  $got")
            }
        }
        File("build/golden-failures.txt").writeText(failures.joinToString("\n"))
        if (failures.isNotEmpty()) {
            val byParser = failures.groupingBy { it.substringAfter("[").substringBefore("]") }.eachCount()
            val shown = (System.getenv("GOLDEN_SHOW") ?: "15").toInt()
            fail("${failures.size} of $checked golden cases differ. By expected parser: $byParser\n" + failures.take(shown).joinToString("\n"))
        }
        println("golden: $checked cases match")
    }
}
