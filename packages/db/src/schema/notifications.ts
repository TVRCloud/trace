import { NOTIFICATION_KINDS, PUSH_NOTES, PUSH_STATES, QUIET_END_DEFAULT, QUIET_START_DEFAULT } from "@trace/shared/notifications";
import { sql } from "drizzle-orm";
import { index, integer, sqliteTable, text, uniqueIndex } from "drizzle-orm/sqlite-core";
import { id, userId } from "./app";
import { user } from "./auth";

// Notifications (ADR 0038, release 1: the inbox), apart from app.ts to keep each file readable.

/**
 * The inbox: one row per alert, made by the notifications cron (never by a request). `dedupe_key` is unique per
 * person, so two overlapping runs, or the same bill seen twice, make one row; a deleted row keeps its key (soft
 * delete), so a cleared alert never comes back. Title and body carry no amounts (they may reach a lock screen later);
 * `data` holds the numbers in minor units for the app to show. Rows older than 90 days are removed by the cron.
 */
export const notifications = sqliteTable(
  "notifications",
  {
    id: id(),
    userId: userId(),
    kind: text("kind", { enum: NOTIFICATION_KINDS }).notNull(),
    dedupeKey: text("dedupe_key").notNull(),
    title: text("title").notNull(),
    body: text("body").notNull(),
    /** An app route the tap opens, such as `/review`; clients map it to their own screen. */
    link: text("link").notNull(),
    /** JSON text: the facts behind the alert (amounts in paise, ids, dates). Shapes in packages/shared/src/notifications.ts. */
    data: text("data"),
    createdAt: integer("created_at")
      .notNull()
      .$defaultFn(() => Date.now()),
    readAt: integer("read_at"),
    deletedAt: integer("deleted_at"),
    /** Push (release 2): not before this Unix ms (the end of quiet hours moves it later); null on rows made before push. */
    deliverAfter: integer("deliver_after"),
    pushedAt: integer("pushed_at"),
    /** `pending` is the sender's queue. Rows made before push exist as `skipped`, so they are never pushed. */
    pushState: text("push_state", { enum: PUSH_STATES }).notNull().default("skipped"),
    /** Why the send step holds or skipped the row (migration 0021): `quiet_hours`, `daily_cap`, `retry`, `no_device`, `stale`; null otherwise and once sent. Read by the admin queue. */
    pushNote: text("push_note", { enum: PUSH_NOTES }),
  },
  (t) => [
    uniqueIndex("notifications_user_dedupe_uq").on(t.userId, t.dedupeKey),
    // The inbox (newest first, keyset) and the cron's per-person prune by age.
    index("notifications_user_created_idx").on(t.userId, t.createdAt, t.id),
    // "Is anything unread": an exists on this index, never a count.
    index("notifications_user_unread_idx").on(t.userId).where(sql`read_at is null and deleted_at is null`),
    // Reads of an admin announcement's progress (how many people read it) by its dedupe key.
    index("notifications_announcement_idx").on(t.dedupeKey).where(sql`kind = 'announcement'`),
    // The sender's queue: due and pending rows, oldest first.
    index("notifications_push_queue_idx").on(t.deliverAfter, t.id).where(sql`push_state = 'pending'`),
    // The admin dashboard's per-day series (migration 0021): pushes sent by day (and the last push), and inbox-only rows by day.
    index("notifications_sent_idx").on(t.pushedAt).where(sql`push_state = 'sent'`),
    index("notifications_inbox_only_idx").on(t.createdAt).where(sql`push_state in ('skipped', 'failed')`),
  ],
);

/**
 * One row per person, made on their first change (a person with no row has the defaults, in code). A switch per
 * kind, quiet hours as minutes after midnight in their time zone (used by push, release 2) and whether push may show
 * amounts. `updated_at` is 0 until the first save.
 */
export const notificationSettings = sqliteTable("notification_settings", {
  userId: text("user_id")
    .primaryKey()
    .references(() => user.id, { onDelete: "cascade" }),
  billDue: integer("bill_due", { mode: "boolean" }).notNull().default(true),
  budgetNear: integer("budget_near", { mode: "boolean" }).notNull().default(true),
  budgetOver: integer("budget_over", { mode: "boolean" }).notNull().default(true),
  reviewDigest: integer("review_digest", { mode: "boolean" }).notNull().default(true),
  weeklyRecap: integer("weekly_recap", { mode: "boolean" }).notNull().default(true),
  /** Messages from the Trace team (admin announcements). */
  announcement: integer("announcement", { mode: "boolean" }).notNull().default(true),
  quietStart: integer("quiet_start").notNull().default(QUIET_START_DEFAULT),
  quietEnd: integer("quiet_end").notNull().default(QUIET_END_DEFAULT),
  showAmounts: integer("show_amounts", { mode: "boolean" }).notNull().default(false),
  updatedAt: integer("updated_at").notNull().default(0),
});
