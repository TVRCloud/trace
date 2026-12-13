import type { D1Database } from "@cloudflare/workers-types";
import { notificationSettings, notifications } from "@trace/db";
import {
  DEFAULT_NOTIFICATION_SETTINGS,
  NOTIFICATION_PAGE_SIZE,
  NOTIFICATION_KINDS,
  type Notification,
  type NotificationKind,
  type NotificationPage,
  type NotificationSettings,
  type UpdateNotificationSettingsInput,
  decodeNotificationCursor,
  encodeNotificationCursor,
} from "@trace/shared/notifications";
import { and, desc, eq, isNull, lt, or, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { alreadyApplied } from "../../lib/saves";

// The inbox and its settings (ADR 0038). The rows are made by the cron (notifications.cron.ts); a request only reads,
// marks read, or deletes. Every query is scoped by user_id; another person's id is "not found".

type Row = typeof notifications.$inferSelect;

function parseData(text: string | null): Notification["data"] {
  if (!text) return null;
  try {
    const value: unknown = JSON.parse(text);
    return value && typeof value === "object" && !Array.isArray(value) ? (value as Notification["data"]) : null;
  } catch {
    return null;
  }
}

export function toNotification(r: Row): Notification {
  return { id: r.id, kind: r.kind, title: r.title, body: r.body, link: r.link, data: parseData(r.data), createdAt: r.createdAt, readAt: r.readAt };
}

/** The inbox, newest first, one page at a time by keyset (created_at, id). `null` for a cursor that is not one of ours. */
export async function listNotifications(d1: D1Database, userId: string, cursor?: string): Promise<NotificationPage | null> {
  const after = cursor ? decodeNotificationCursor(cursor) : null;
  if (cursor && !after) return null;
  const rows = await createDb(d1)
    .select()
    .from(notifications)
    .where(
      and(
        eq(notifications.userId, userId),
        isNull(notifications.deletedAt),
        after
          ? or(lt(notifications.createdAt, after.createdAt), and(eq(notifications.createdAt, after.createdAt), lt(notifications.id, after.id)))
          : undefined,
      ),
    )
    .orderBy(desc(notifications.createdAt), desc(notifications.id))
    .limit(NOTIFICATION_PAGE_SIZE + 1);
  const page = rows.slice(0, NOTIFICATION_PAGE_SIZE);
  const last = page.at(-1);
  return { items: page.map(toNotification), nextCursor: rows.length > NOTIFICATION_PAGE_SIZE && last ? encodeNotificationCursor(last) : null };
}

/** The unread check as a query builder, so a screen can send it in a batch with other reads: at most one row, from the partial index. */
export function unreadQuery(db: ReturnType<typeof createDb>, userId: string) {
  return db
    .select({ id: notifications.id })
    .from(notifications)
    .where(and(eq(notifications.userId, userId), isNull(notifications.readAt), isNull(notifications.deletedAt)))
    .limit(1);
}

/** Whether anything is unread: one row at most from the partial index, never a count (performance rule 4). */
export async function hasUnread(d1: D1Database, userId: string): Promise<boolean> {
  return (await unreadQuery(createDb(d1), userId)).length > 0;
}

/** Marks one read. Reading it again keeps the first time. Null when it is not yours or was deleted. */
export async function markRead(d1: D1Database, userId: string, id: string, now = Date.now()): Promise<Notification | null> {
  const [row] = await createDb(d1)
    .update(notifications)
    .set({ readAt: sql`coalesce(${notifications.readAt}, ${now})` })
    .where(and(eq(notifications.id, id), eq(notifications.userId, userId), isNull(notifications.deletedAt)))
    .returning();
  return row ? toNotification(row) : null;
}

/** Marks everything unread as read, in one statement. Returns how many changed. */
export async function markAllRead(d1: D1Database, userId: string, now = Date.now()): Promise<number> {
  const done = await createDb(d1)
    .update(notifications)
    .set({ readAt: now })
    .where(and(eq(notifications.userId, userId), isNull(notifications.readAt), isNull(notifications.deletedAt)))
    .run();
  return done.meta.changes ?? 0;
}

/**
 * Deletes one (soft: the row keeps its dedupe key, so the cron never makes it again). Deleting it again is a success.
 * False when it is not yours.
 */
export async function removeNotification(d1: D1Database, userId: string, id: string, now = Date.now()): Promise<boolean> {
  const [row] = await createDb(d1)
    .update(notifications)
    .set({ deletedAt: sql`coalesce(${notifications.deletedAt}, ${now})` })
    .where(and(eq(notifications.id, id), eq(notifications.userId, userId)))
    .returning({ id: notifications.id });
  return Boolean(row);
}

// ---------------------------------------------------------------- settings

type SettingsRow = typeof notificationSettings.$inferSelect;

const KIND_COLUMN: Record<NotificationKind, keyof SettingsRow> = {
  bill_due: "billDue",
  budget_near: "budgetNear",
  budget_over: "budgetOver",
  review_digest: "reviewDigest",
  weekly_recap: "weeklyRecap",
  announcement: "announcement",
};

function toSettings(row: SettingsRow): NotificationSettings {
  return {
    enabled: Object.fromEntries(NOTIFICATION_KINDS.map((k) => [k, row[KIND_COLUMN[k]] as boolean])) as NotificationSettings["enabled"],
    quietStart: row.quietStart,
    quietEnd: row.quietEnd,
    showAmounts: row.showAmounts,
    updatedAt: row.updatedAt,
  };
}

/** Your settings; the defaults (updatedAt 0) when you have never saved any. A read never writes. */
export async function getNotificationSettings(d1: D1Database, userId: string): Promise<NotificationSettings> {
  const row = await createDb(d1).select().from(notificationSettings).where(eq(notificationSettings.userId, userId)).get();
  return row ? toSettings(row) : DEFAULT_NOTIFICATION_SETTINGS;
}

/** The edit as flat fields, to compare with the stored settings the way `alreadyApplied` does. */
const flat = (s: UpdateNotificationSettingsInput): Record<string, unknown> => ({
  ...Object.fromEntries(Object.entries(s.enabled ?? {}).map(([k, v]) => [`enabled.${k}`, v])),
  quietStart: s.quietStart,
  quietEnd: s.quietEnd,
  showAmounts: s.showAmounts,
});

/**
 * Changes settings; the first change makes the row. With `base` (the updatedAt the edit was made from, 0 before the
 * first save) the check is part of the UPDATE (ADR 0032): settings changed since answer `CONFLICT` with the row as it is
 * now, unless it already holds every value the edit sends (a retry whose first try landed).
 */
export async function updateNotificationSettings(
  d1: D1Database,
  userId: string,
  input: UpdateNotificationSettingsInput,
  base?: number,
): Promise<{ ok: true; value: NotificationSettings } | { ok: false; current: NotificationSettings }> {
  const current = await getNotificationSettings(d1, userId);
  const same = (s: NotificationSettings) => alreadyApplied(flat(input), flat(s));
  if (base !== undefined && current.updatedAt !== base && same(current)) return { ok: true, value: current };
  const db = createDb(d1);
  const columns = Object.fromEntries(Object.entries(input.enabled ?? {}).map(([k, v]) => [KIND_COLUMN[k as NotificationKind], v]));
  const now = Math.max(Date.now(), current.updatedAt + 1);
  const [, updated] = await db.batch([
    db.insert(notificationSettings).values({ userId }).onConflictDoNothing(),
    db
      .update(notificationSettings)
      .set({
        ...columns,
        ...(input.quietStart === undefined ? {} : { quietStart: input.quietStart }),
        ...(input.quietEnd === undefined ? {} : { quietEnd: input.quietEnd }),
        ...(input.showAmounts === undefined ? {} : { showAmounts: input.showAmounts }),
        updatedAt: now,
      })
      .where(and(eq(notificationSettings.userId, userId), base === undefined ? undefined : eq(notificationSettings.updatedAt, base)))
      .returning(),
  ]);
  const row = updated[0];
  if (row) return { ok: true, value: toSettings(row) };
  // Changed between the read and the write (or since `base`): answer with the settings as they are now.
  const latest = await getNotificationSettings(d1, userId);
  return same(latest) ? { ok: true, value: latest } : { ok: false, current: latest };
}
