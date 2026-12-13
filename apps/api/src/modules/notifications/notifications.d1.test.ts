import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { raceBeforeWrite, startD1 } from "../../test/d1-harness";
import { getOverview } from "../overview/overview.service";
import {
  getNotificationSettings,
  hasUnread,
  listNotifications,
  markAllRead,
  markRead,
  removeNotification,
  updateNotificationSettings,
} from "./notifications.service";

// The inbox and its settings (ADR 0038) on a real local D1: user scope, keyset paging, read and delete rules, the
// settings conflict check, and hasUnread on the overview.

let DB: D1Database;
let dispose: () => Promise<void>;
const A = "n-a";
const B = "n-b";
const nid = (n: number) => `0195f3a0-0000-7000-8000-${String(n).padStart(12, "0")}`;

async function add(n: number, user: string, createdAt: number, over: { read?: number; deleted?: number; data?: string | null } = {}) {
  await DB.prepare(
    "insert into notifications (id, user_id, kind, dedupe_key, title, body, link, data, created_at, read_at, deleted_at) values (?, ?, 'review_digest', ?, ?, 'body', '/review', ?, ?, ?, ?)",
  )
    .bind(nid(n), user, `k${n}`, `Title ${n}`, over.data === undefined ? '{"count":2}' : over.data, createdAt, over.read ?? null, over.deleted ?? null)
    .run();
}

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(A, A, `${A}@example.com`),
    DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(B, B, `${B}@example.com`),
    DB.prepare("insert into user_settings (user_id, updated_at) values (?, 1)").bind(A),
    DB.prepare("insert into user_settings (user_id, updated_at) values (?, 1)").bind(B),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("the inbox list", () => {
  it("pages newest first by keyset, with no overlap, and leaves out deleted rows and other people's", async () => {
    // 35 rows for A: the last two share a timestamp (the id breaks the tie), one is deleted; one row for B.
    for (let i = 1; i <= 33; i++) await add(i, A, 1_000 + i);
    await add(34, A, 2_000);
    await add(35, A, 2_000);
    await add(36, A, 3_000, { deleted: 3_001 });
    await add(37, B, 9_000);

    const first = await listNotifications(DB, A);
    expect(first?.items).toHaveLength(30);
    expect(first?.items.map((i) => i.id).slice(0, 2)).toEqual([nid(35), nid(34)]);
    expect(first?.nextCursor).toBeTruthy();
    const second = await listNotifications(DB, A, first?.nextCursor ?? undefined);
    expect(second?.items).toHaveLength(5);
    expect(second?.nextCursor).toBeNull();
    const ids = [...(first?.items ?? []), ...(second?.items ?? [])].map((i) => i.id);
    expect(new Set(ids).size).toBe(33 + 2);
    expect(ids).not.toContain(nid(36));
    expect(ids).not.toContain(nid(37));
  });

  it("shapes a row: parsed data, readAt null while unread, and null data for text that is not an object", async () => {
    await add(40, B, 9_100, { data: "not json" });
    const page = await listNotifications(DB, B);
    expect(page?.items.find((i) => i.id === nid(40))).toEqual({
      id: nid(40), kind: "review_digest", title: "Title 40", body: "body", link: "/review", data: null, createdAt: 9_100, readAt: null,
    });
    expect(page?.items.find((i) => i.id === nid(37))?.data).toEqual({ count: 2 });
  });

  it("refuses a cursor that is not one of ours", async () => {
    expect(await listNotifications(DB, A, "garbage")).toBeNull();
  });
});

describe("read, read-all and delete", () => {
  it("marks one read, keeps the first read time on a repeat, and 404s for another person's id", async () => {
    const first = await markRead(DB, A, nid(1), 5_000);
    expect(first?.readAt).toBe(5_000);
    expect((await markRead(DB, A, nid(1), 6_000))?.readAt).toBe(5_000);
    expect(await markRead(DB, B, nid(2), 7_000)).toBeNull();
    expect(await markRead(DB, A, nid(36), 7_000)).toBeNull(); // deleted
    expect(await markRead(DB, A, nid(999), 7_000)).toBeNull();
    expect((await DB.prepare("select read_at from notifications where id = ?").bind(nid(2)).first<{ read_at: number | null }>())?.read_at).toBeNull();
  });

  it("hasUnread follows the unread rows, and read-all marks only your own, once", async () => {
    expect(await hasUnread(DB, A)).toBe(true);
    expect(await markAllRead(DB, A, 8_000)).toBe(34); // 35 live rows, one already read
    expect(await hasUnread(DB, A)).toBe(false);
    expect(await markAllRead(DB, A, 9_000)).toBe(0);
    expect(await hasUnread(DB, B)).toBe(true); // B's rows untouched
    expect((await DB.prepare("select count(*) n from notifications where user_id = ? and read_at is null").bind(B).first<{ n: number }>())?.n).toBe(2);
  });

  it("a deleted row leaves the list but keeps its dedupe key, and deleting again is a success", async () => {
    expect(await removeNotification(DB, A, nid(3), 10_000)).toBe(true);
    expect(await removeNotification(DB, A, nid(3), 11_000)).toBe(true);
    expect((await DB.prepare("select deleted_at d from notifications where id = ?").bind(nid(3)).first<{ d: number }>())?.d).toBe(10_000);
    const ids = (await listNotifications(DB, A))?.items.map((i) => i.id) ?? [];
    expect(ids).not.toContain(nid(3));
    expect((await DB.prepare("select count(*) n from notifications where user_id = ? and dedupe_key = 'k3'").bind(A).first<{ n: number }>())?.n).toBe(1);
  });

  it("refuses to delete another person's row", async () => {
    expect(await removeNotification(DB, A, nid(37))).toBe(false);
    expect((await DB.prepare("select deleted_at d from notifications where id = ?").bind(nid(37)).first<{ d: number | null }>())?.d).toBeNull();
  });
});

describe("notification settings", () => {
  it("are the defaults (updatedAt 0) until the first change, and a read writes nothing", async () => {
    const s = await getNotificationSettings(DB, A);
    expect(s).toEqual({
      enabled: { bill_due: true, budget_near: true, budget_over: true, review_digest: true, weekly_recap: true, announcement: true },
      quietStart: 1320, quietEnd: 480, showAmounts: false, updatedAt: 0,
    });
    expect((await DB.prepare("select count(*) n from notification_settings where user_id = ?").bind(A).first<{ n: number }>())?.n).toBe(0);
  });

  it("the first change makes the row from base 0 and changes only what was sent", async () => {
    const saved = await updateNotificationSettings(DB, A, { enabled: { bill_due: false }, showAmounts: true }, 0);
    expect(saved.ok).toBe(true);
    if (!saved.ok) throw new Error("unreachable");
    expect(saved.value.enabled).toEqual({ bill_due: false, budget_near: true, budget_over: true, review_digest: true, weekly_recap: true, announcement: true });
    expect(saved.value).toMatchObject({ showAmounts: true, quietStart: 1320 });
    expect(saved.value.updatedAt).toBeGreaterThan(0);
    expect(await getNotificationSettings(DB, A)).toEqual(saved.value);
  });

  it("answers CONFLICT with the current settings when the base is stale, and succeeds for a retry that already landed", async () => {
    const stale = await updateNotificationSettings(DB, A, { quietStart: 0 }, 0);
    expect(stale).toMatchObject({ ok: false, current: { showAmounts: true, quietStart: 1320 } });
    expect((await getNotificationSettings(DB, A)).quietStart).toBe(1320);
    const retry = await updateNotificationSettings(DB, A, { showAmounts: true, enabled: { bill_due: false } }, 0);
    expect(retry.ok).toBe(true);
  });

  it("without a base the edit is last-write-wins, and quiet hours save", async () => {
    const saved = await updateNotificationSettings(DB, A, { quietStart: 1380, quietEnd: 420, enabled: { weekly_recap: false } });
    expect(saved).toMatchObject({ ok: true, value: { quietStart: 1380, quietEnd: 420, enabled: { weekly_recap: false, bill_due: false } } });
  });

  it("catches another device's change landing between the read and the write", async () => {
    const base = (await getNotificationSettings(DB, A)).updatedAt;
    const racing = raceBeforeWrite(DB, () => updateNotificationSettings(DB, A, { quietEnd: 600 }));
    const result = await updateNotificationSettings(racing, A, { showAmounts: false }, base);
    expect(result).toMatchObject({ ok: false, current: { quietEnd: 600, showAmounts: true } });
  });

  it("are per person", async () => {
    expect((await getNotificationSettings(DB, B)).updatedAt).toBe(0);
  });
});

describe("the overview carries hasUnread", () => {
  it("is true with an unread row and false without", async () => {
    expect((await getOverview(DB, B)).hasUnread).toBe(true);
    await markAllRead(DB, B);
    expect((await getOverview(DB, B)).hasUnread).toBe(false);
  });
});
