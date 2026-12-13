import type { D1Database } from "@cloudflare/workers-types";
import { captureFormats } from "@trace/db";
import type { CaptureItem, CaptureReason } from "@trace/shared/captures";
import { eq, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { log } from "../../lib/telemetry/log";
import { FORMATS_PER_REQUEST, FORMAT_ROWS_MAX, formatId, sanitizeFormat, sanitizeSender } from "./capture-format";

/**
 * The anonymised template of each message that went to Review (ADR 0030): one
 * log line and one counted row in capture_formats, with no user id and no
 * amount. Best effort: the person's captures are already saved, so a failure
 * here is logged and never fails the sync.
 */
export async function recordFormats(d1: D1Database, unmatched: { item: CaptureItem; reason: CaptureReason }[]) {
  const seen = new Map<string, typeof captureFormats.$inferInsert & { hits: number }>();
  // Day precision, so a row's times cannot be matched to one person's request in the logs.
  const today = Math.floor(Date.now() / 86_400_000) * 86_400_000;
  // Only a message no parser could read carries an outline (ADR 0030); one that was read as money never does.
  for (const { item, reason } of unmatched.filter((u) => u.item.parse.kind === "unknown").slice(0, FORMATS_PER_REQUEST)) {
    const format = sanitizeFormat(item.format);
    if (!format) continue;
    const sender = sanitizeSender(item.sender, item.packageName);
    const { parserId, parserVersion } = item.parse;
    // The outline itself stays out of the logs (Workers Logs keep more than we need); it is read from capture_formats.
    log("info", "capture.unmatched", { reason, sender, parserId, parserVersion }, { anonymous: true });
    const id = await formatId(sender, format);
    const row = seen.get(id);
    if (row) row.hits += 1;
    else {
      seen.set(id, { id, sender, channel: item.channel, parserId, parserVersion, reason, format, firstSeenAt: today, lastSeenAt: today, hits: 1 });
    }
  }
  if (!seen.size) return;
  try {
    const db = createDb(d1);
    const rows = [...seen.values()];
    // The cap check reads one row: rows are only added, so the largest rowid is at least the row count (a manual
    // delete can only make it stricter). A count(*) here read all 5000 rows on every sync.
    const top = (await db.get<{ n: number | null }>(sql`select max(rowid) as n from ${captureFormats}`))?.n ?? 0;
    // Under the cap: new formats are added. At it: only formats already known are counted.
    const writes = rows.map(({ hits, ...row }) =>
      top < FORMAT_ROWS_MAX
        ? db
            .insert(captureFormats)
            .values({ ...row, count: hits })
            .onConflictDoUpdate({
              target: captureFormats.id,
              set: { count: sql`${captureFormats.count} + ${hits}`, lastSeenAt: row.lastSeenAt, reason: row.reason },
            })
        : db
            .update(captureFormats)
            .set({ count: sql`${captureFormats.count} + ${hits}`, lastSeenAt: row.lastSeenAt, reason: row.reason })
            .where(eq(captureFormats.id, row.id)),
    );
    const [head, ...tail] = writes;
    if (head) await db.batch([head, ...tail]);
  } catch (error) {
    log("warn", "capture.format_failed", { error: error instanceof Error ? error.message : "unknown" });
  }
}
