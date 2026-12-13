import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { applyMigrations, startD1 } from "../../test/d1-harness";

// Migration 0020 (ADR 0038, release 2) on data shaped like production before it: rows made before push must never be
// pushed, and the old Worker (which does not know the new columns) must keep working while the new one is not live yet.

let DB: D1Database;
let dispose: () => Promise<void>;
const OLD_INSERT = "insert into notifications (id, user_id, kind, dedupe_key, title, body, link, data, created_at) values (?, 'u1', 'review_digest', ?, 't', 'b', '/review', null, 5)";

beforeAll(async () => {
  ({ DB, dispose } = await startD1({ migrate: false }));
  await applyMigrations(DB, (f) => f < "0020");
  await DB.prepare("insert into user (id, name, email) values ('u1', 'u1', 'u1@example.com')").run();
  await DB.prepare(OLD_INSERT).bind("old-1", "k1").run();
  await applyMigrations(DB, (f) => f.startsWith("0020"));
}, 60_000);
afterAll(async () => {
  await dispose?.();
});

describe("migration 0020", () => {
  it("leaves rows made before it skipped, never pending, with nothing to deliver", async () => {
    expect(await DB.prepare("select push_state, deliver_after, pushed_at from notifications where id = 'old-1'").first()).toEqual({ push_state: "skipped", deliver_after: null, pushed_at: null });
  });

  it("an insert from the old Worker (no push columns) is skipped too, so it is never pushed", async () => {
    await DB.prepare(OLD_INSERT).bind("old-2", "k2").run();
    expect((await DB.prepare("select push_state from notifications where id = 'old-2'").first<{ push_state: string }>())?.push_state).toBe("skipped");
  });

  it("makes the sender's queue index on pending rows only, and keeps push_state to one row", async () => {
    const index = await DB.prepare("select sql from sqlite_master where name = 'notifications_push_queue_idx'").first<{ sql: string }>();
    expect(index?.sql).toContain("push_state = 'pending'");
    await DB.prepare("insert into push_state (id, access_token, expires_at) values (1, 'a', 1)").run();
    await expect(DB.prepare("insert into push_state (id, access_token, expires_at) values (2, 'a', 1)").run()).rejects.toThrow();
  });

  it("makes (kind, token) unique on push_endpoints", async () => {
    await DB.prepare("insert into session (id, expires_at, token, user_id, created_at, updated_at) values ('s1', 9999999999999, 't1', 'u1', 1, 1)").run();
    const add = () => DB.prepare("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values (?, 'u1', 's1', 'fcm', 'same', 1, 1)").bind(crypto.randomUUID()).run();
    await add();
    await expect(add()).rejects.toThrow();
  });
});
