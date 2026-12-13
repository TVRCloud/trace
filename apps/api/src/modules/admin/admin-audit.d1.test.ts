import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { startD1 } from "../../test/d1-harness";
import { listUsers } from "./admin-users.service";
import { USERS_VIEW_WINDOW_MS, listAudit, recordUsersView } from "./admin.service";

// The activity log's filters, its (time, id) paging, the once-per-10-minutes "viewed the user list" row, and the
// user list's paging with people who joined in the same millisecond: against a real local D1.

let DB: D1Database;
let dispose: () => Promise<void>;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await DB.batch([
    ...["a1", "a2"].map((u) => DB.prepare("insert into user (id, name, email, role, created_at) values (?, ?, ?, 'admin', 5000)").bind(u, `Admin ${u}`, `${u}@example.com`)),
    ...["u1", "u2", "u3"].map((u) => DB.prepare("insert into user (id, name, email, role, created_at) values (?, ?, ?, 'user', 9000)").bind(u, `User ${u}`, `${u}@example.com`)),
  ]);
  const log = DB.prepare("insert into admin_audit (id, actor_id, action, target, created_at) values (?, ?, ?, ?, ?)");
  await DB.batch([
    log.bind("e1", "a1", "config.change", "auth_look", 1000),
    log.bind("e2", "a2", "announcement.send", "m1", 2000),
    log.bind("e3", "a1", "config.change", "screenshots_allowed", 3000),
    log.bind("e4", null, "config.change", "auth_look", 3000),
    log.bind("e5", "a1", "users.view", null, 4000),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("listAudit", () => {
  it("filters by action and by actor", async () => {
    expect((await listAudit(DB, { limit: 50, action: "config.change" })).entries.map((e) => e.id)).toEqual(["e4", "e3", "e1"]);
    expect((await listAudit(DB, { limit: 50, actor: "a2" })).entries.map((e) => e.id)).toEqual(["e2"]);
    expect((await listAudit(DB, { limit: 50, actor: "none" })).entries.map((e) => e.id)).toEqual(["e4"]);
    expect((await listAudit(DB, { limit: 50, action: "config.change", actor: "a1" })).entries.map((e) => e.id)).toEqual(["e3", "e1"]);
  });

  it("pages by (time, id): entries with the same time are neither skipped nor repeated", async () => {
    const seen: string[] = [];
    let cursor: { before?: number; beforeId?: string } = {};
    for (let i = 0; i < 10; i++) {
      const page = await listAudit(DB, { limit: 2, ...cursor });
      seen.push(...page.entries.map((e) => e.id));
      if (page.nextBefore === null) break;
      cursor = { before: page.nextBefore, beforeId: page.nextBeforeId ?? undefined };
    }
    expect(seen).toEqual(["e5", "e4", "e3", "e2", "e1"]);
  });
});

describe("recordUsersView", () => {
  const views = async (actor: string) => (await DB.prepare("select count(*) n from admin_audit where action = 'users.view' and actor_id = ?").bind(actor).first<{ n: number }>())?.n;

  it("writes one row per admin per 10 minutes", async () => {
    const t = 10_000_000;
    expect(await recordUsersView(DB, { actorId: "a2", after: { searched: false, page: "first" }, requestId: null }, t)).toBe(true);
    expect(await recordUsersView(DB, { actorId: "a2", after: { searched: true, page: "first" }, requestId: null }, t + 1000)).toBe(false);
    expect(await recordUsersView(DB, { actorId: "a2", after: { searched: true, page: "more" }, requestId: null }, t + USERS_VIEW_WINDOW_MS - 1)).toBe(false);
    expect(await views("a2")).toBe(1);
    // Another admin has their own window; after the window the same admin is logged again.
    expect(await recordUsersView(DB, { actorId: "a1", after: {}, requestId: null }, t + 5)).toBe(true);
    expect(await recordUsersView(DB, { actorId: "a2", after: {}, requestId: null }, t + USERS_VIEW_WINDOW_MS + 1)).toBe(true);
    expect(await views("a2")).toBe(2);
  });
});

describe("listUsers paging", () => {
  it("does not skip or repeat people who joined at the same time", async () => {
    const seen: string[] = [];
    let cursor: { before?: number; beforeId?: string } = {};
    for (let i = 0; i < 10; i++) {
      const page = await listUsers(DB, { limit: 2, ...cursor });
      seen.push(...page.users.map((u) => u.id));
      if (page.nextBefore === null) break;
      cursor = { before: page.nextBefore, beforeId: page.nextBeforeId ?? undefined };
    }
    expect(seen).toEqual(["u3", "u2", "u1", "a2", "a1"]);
  });
});
