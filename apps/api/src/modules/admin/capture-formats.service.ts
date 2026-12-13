import type { D1Database } from "@cloudflare/workers-types";
import { captureFormats } from "@trace/db";
import type { CaptureReason } from "@trace/shared/captures";
import { and, desc, eq, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";

// The unmatched-message outlines (ADR 0030) for the admin's Unmatched messages page. Outlines are already
// anonymised on the phone and again on the server; this only reads them.

export type CaptureFormatRow = {
  id: string;
  reason: string;
  sender: string;
  channel: string;
  parserId: string;
  parserVersion: number;
  format: string;
  count: number;
  firstSeenAt: number;
  lastSeenAt: number;
};

export const CSV_COLUMNS = ["id", "reason", "sender", "channel", "parserId", "parserVersion", "format", "count", "firstSeenAt", "lastSeenAt"] as const;

/** Most used first, then most recent. `sender` matches anywhere in the sender, ignoring case. */
export async function listCaptureFormats(
  d1: D1Database,
  options: { reason?: CaptureReason; sender?: string; limit: number },
): Promise<CaptureFormatRow[]> {
  const sender = options.sender?.trim();
  return createDb(d1)
    .select({
      id: captureFormats.id,
      reason: captureFormats.reason,
      sender: captureFormats.sender,
      channel: captureFormats.channel,
      parserId: captureFormats.parserId,
      parserVersion: captureFormats.parserVersion,
      format: captureFormats.format,
      count: captureFormats.count,
      firstSeenAt: captureFormats.firstSeenAt,
      lastSeenAt: captureFormats.lastSeenAt,
    })
    .from(captureFormats)
    .where(
      and(
        options.reason ? eq(captureFormats.reason, options.reason) : undefined,
        sender ? sql`instr(lower(${captureFormats.sender}), ${sender.toLowerCase()}) > 0` : undefined,
      ),
    )
    .orderBy(desc(captureFormats.count), desc(captureFormats.lastSeenAt))
    .limit(options.limit)
    .all();
}

/** One cell: quoted, quotes doubled, and a leading = + - @ (or tab/CR) neutralised so a spreadsheet never runs it as a formula. */
export function csvCell(value: string | number): string {
  let text = String(value);
  if (/^[=+\-@\t\r]/.test(text)) text = `'${text}`;
  return `"${text.replace(/"/g, '""')}"`;
}

export function toCsv(rows: readonly CaptureFormatRow[]): string {
  const lines = [CSV_COLUMNS.map(csvCell).join(",")];
  for (const row of rows) lines.push(CSV_COLUMNS.map((column) => csvCell(row[column])).join(","));
  return `${lines.join("\r\n")}\r\n`;
}
