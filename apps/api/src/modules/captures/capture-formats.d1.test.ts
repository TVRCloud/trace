/// <reference types="node" />
import { mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { D1Database } from "@cloudflare/workers-types";
import { type CaptureItem, SYNC_BATCH_MAX, captureItemSchema } from "@trace/shared/captures";
import { getPlatformProxy } from "wrangler";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { FORMAT_ROWS_MAX, formatId } from "./capture-format";
import { syncCaptures } from "./captures.service";

// capture_formats (ADR 0030) against a real local D1: the migrations as shipped, then the sync.

const DRIZZLE = join(import.meta.dirname, "../../../drizzle");

let dir: string;
let dispose: () => Promise<void>;
let DB: D1Database;

beforeAll(async () => {
  dir = mkdtempSync(join(tmpdir(), "trace-d1-"));
  const proxy = await getPlatformProxy<{ DB: D1Database }>({ configPath: join(DRIZZLE, "../wrangler.jsonc"), persist: { path: dir } });
  DB = proxy.env.DB;
  dispose = proxy.dispose;
  for (const file of readdirSync(DRIZZLE).filter((f) => f.endsWith(".sql")).sort()) {
    for (const sql of readFileSync(join(DRIZZLE, file), "utf8").split("--> statement-breakpoint")) if (sql.trim()) await DB.prepare(sql).run();
  }
  await DB.prepare("insert into user (id, name, email) values ('u1', 'u1', 'u1@example.com')").run();
}, 60_000);

afterAll(async () => {
  await dispose?.();
  rmSync(dir, { recursive: true, force: true });
});

let n = 0;
const item = (over: { sender?: string; format?: string | null; kind?: "money" | "unknown" } = {}): CaptureItem => {
  n += 1;
  return captureItemSchema.parse({
    id: crypto.randomUUID(),
    channel: "sms",
    sender: over.sender ?? "HDFCBK",
    packageName: null,
    contentHash: n.toString(16).padStart(64, "0"),
    receivedAt: Date.now(),
    localDate: "2026-12-10",
    parse: { kind: over.kind ?? "unknown", parserId: "generic", parserVersion: 6, confidence: 0.2, type: null, amount: null, currency: null, last4: null, instrument: null, merchant: null, ref: null, bankName: null, occurredAt: null, atm: false, cardPayment: false, balance: null },
    ...("format" in over ? { format: over.format } : { format: "Dear customer your bill is 9 due" }),
  });
};
const rows = async () => (await DB.prepare("select * from capture_formats order by id").all<{ id: string; count: number; reason: string; sender: string; format: string }>()).results;

describe("capture sync", () => {
  it("stores a full batch (one insert per capture: D1 allows 100 bound values per statement)", async () => {
    const batch = Array.from({ length: SYNC_BATCH_MAX }, () => item({ format: null }));
    const results = await syncCaptures(DB, "u1", batch);
    expect(results.every((r) => r.outcome === "queued")).toBe(true);
    const stored = await DB.prepare("select count(*) as n from captures where user_id = 'u1'").first<{ n: number }>();
    expect(stored?.n).toBeGreaterThanOrEqual(SYNC_BATCH_MAX);
  });
});

describe("capture_formats", () => {
  it("counts a format once per queued capture, with no user column", async () => {
    await syncCaptures(DB, "u1", [item(), item()]);
    await syncCaptures(DB, "u1", [item()]);
    const all = await rows();
    expect(all).toHaveLength(1);
    expect(all[0]).toMatchObject({ count: 3, reason: "not_money", sender: "HDFCBK", format: "Dear customer your bill is 9 due" });
    expect(all[0]!.id).toBe(await formatId("HDFCBK", "Dear customer your bill is 9 due"));
    const cols = (await DB.prepare("pragma table_info('capture_formats')").all<{ name: string }>()).results.map((c) => c.name);
    expect(cols).not.toContain("user_id");
  });

  it("masks again on the server and keeps senders apart", async () => {
    await syncCaptures(DB, "u1", [item({ sender: "ICICIB", format: "Call 9876543210 or mail a@b.com about 1234" })]);
    const row = (await rows()).find((r) => r.sender === "ICICIB");
    expect(row?.format).toBe("Call {phone} or mail {email} about 9");
  });

  it("stores nothing for a capture without a format", async () => {
    const before = (await rows()).length;
    await syncCaptures(DB, "u1", [item({ format: null }), item({ format: undefined as unknown as null })]);
    expect((await rows()).length).toBe(before);
  });

  it("ignores an outline on a message that was read as money", async () => {
    const before = (await rows()).length;
    await syncCaptures(DB, "u1", [item({ kind: "money", format: "Money shape the phone should not send 9" })]);
    expect((await rows()).length).toBe(before);
  });

  it("stops adding new formats at the cap but still counts known ones", async () => {
    await DB.prepare(
      `with recursive s(i) as (select 1 union all select i + 1 from s where i < ?)
       insert into capture_formats (id, sender, channel, parser_id, parser_version, reason, format, count, first_seen_at, last_seen_at)
       select 'filler' || i, 'X', 'sms', 'p', 1, 'not_money', 'f' || i, 1, 0, 0 from s`,
    ).bind(FORMAT_ROWS_MAX).run();
    const before = (await rows()).length;
    await syncCaptures(DB, "u1", [item({ format: "A brand new shape 9" }), item()]);
    const after = await rows();
    expect(after.length).toBe(before);
    expect(after.find((r) => r.format === "A brand new shape 9")).toBeUndefined();
    expect(after.find((r) => r.format === "Dear customer your bill is 9 due")?.count).toBe(4);
  });
});
