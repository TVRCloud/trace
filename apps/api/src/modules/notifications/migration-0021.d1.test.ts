import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { applyMigrations, startD1 } from "../../test/d1-harness";

// Migration 0021 (admin dashboard) on data shaped like production before it: it must only add, so the old Worker keeps working
// (it knows neither push_note nor announcements.urgent) and what is already there reads the same.

let DB: D1Database;
let dispose: () => Promise<void>;
const OLD_NOTE = "insert into notifications (id, user_id, kind, dedupe_key, title, body, link, data, created_at, deliver_after, push_state) values (?, 'u1', 'review_digest', ?, 't', 'b', '/review', null, 5, 5, 'pending')";
const OLD_ANNOUNCEMENT = "insert into announcements (id, title, body, link, audience, recipients, created_by, created_at) values (?, 't', 'b', null, 'all', 1, null, 5)";

beforeAll(async () => {
  ({ DB, dispose } = await startD1({ migrate: false }));
  await applyMigrations(DB, (f) => f < "0021");
  await DB.prepare("insert into user (id, name, email) values ('u1', 'u1', 'u1@example.com')").run();
  await DB.prepare(OLD_NOTE).bind("old-1", "k1").run();
  await DB.prepare(OLD_ANNOUNCEMENT).bind("old-a").run();
  await applyMigrations(DB, (f) => f.startsWith("0021"));
}, 60_000);
afterAll(async () => {
  await dispose?.();
});

describe("migration 0021", () => {
  it("keeps every row, with no push_note and not urgent", async () => {
    expect(await DB.prepare("select push_state, push_note from notifications where id = 'old-1'").first()).toEqual({ push_state: "pending", push_note: null });
    expect(await DB.prepare("select urgent from announcements where id = 'old-a'").first()).toEqual({ urgent: 0 });
  });

  it("inserts from the old Worker (without the new columns) still work", async () => {
    await DB.prepare(OLD_NOTE).bind("old-2", "k2").run();
    await DB.prepare(OLD_ANNOUNCEMENT).bind("old-b").run();
    expect(await DB.prepare("select push_note from notifications where id = 'old-2'").first()).toEqual({ push_note: null });
    expect(await DB.prepare("select urgent from announcements where id = 'old-b'").first()).toEqual({ urgent: 0 });
  });

  it("makes the three read indexes, the first two on their own rows only (inbox-only is skipped and failed)", async () => {
    const sql = async (name: string) => (await DB.prepare("select sql from sqlite_master where name = ?").bind(name).first<{ sql: string }>())?.sql;
    expect(await sql("notifications_sent_idx")).toContain("push_state = 'sent'");
    expect(await sql("notifications_inbox_only_idx")).toContain("push_state in ('skipped', 'failed')");
    expect(await sql("user_created_idx")).toContain("created_at");
  });
});
