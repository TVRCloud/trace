import { sql } from "drizzle-orm";
import { check, index, integer, sqliteTable, text, uniqueIndex } from "drizzle-orm/sqlite-core";
import { id, userId } from "./app";
import { session } from "./auth";

// Push delivery (ADR 0038, release 2), apart from notifications.ts to keep each file readable.

/**
 * A phone (or, later, a browser) that may be pushed to. Tied to the session it registered from: signing out or a
 * revoked or deleted session removes it (cascade). `token` is a credential for reaching the device: never returned by
 * the API and never logged. (kind, token) is unique, so a token that moves to another person or session is re-pointed,
 * never shared. `kind` is `fcm` only for now; `webpush` is reserved (p256dh and auth are its keys). `fail_count` counts
 * failed sends in a row (5 removes the endpoint); `summary_at` is when this device last got the "N new" summary.
 */
export const pushEndpoints = sqliteTable(
  "push_endpoints",
  {
    id: id(),
    userId: userId(),
    sessionId: text("session_id")
      .notNull()
      .references(() => session.id, { onDelete: "cascade" }),
    kind: text("kind", { enum: ["fcm", "webpush"] }).notNull(),
    token: text("token").notNull(),
    p256dh: text("p256dh"),
    auth: text("auth"),
    label: text("label"),
    createdAt: integer("created_at").notNull(),
    lastSeenAt: integer("last_seen_at").notNull(),
    failCount: integer("fail_count").notNull().default(0),
    summaryAt: integer("summary_at"),
  },
  (t) => [
    uniqueIndex("push_endpoints_kind_token_uq").on(t.kind, t.token),
    index("push_endpoints_user_idx").on(t.userId),
    index("push_endpoints_session_idx").on(t.sessionId),
    // The 30-day prune of devices not seen since.
    index("push_endpoints_seen_idx").on(t.lastSeenAt),
  ],
);

/**
 * One row (id 1): the cached FCM access token and when it expires (Unix ms), so a cron isolate that starts cold does
 * not sign and exchange a new one every run. A secret: never returned or logged.
 */
export const pushState = sqliteTable(
  "push_state",
  {
    id: integer("id").primaryKey(),
    accessToken: text("access_token").notNull(),
    expiresAt: integer("expires_at").notNull(),
  },
  () => [check("push_state_single_row", sql`id = 1`)],
);

/**
 * A message an admin sent to people (ADR 0038, release 2). Sending makes one `announcement` row in `notifications` per
 * recipient (dedupe key `announcement:<id>`); this table is the record of what was sent, to how many and by whom.
 * `created_by` has no foreign key on purpose: deleting the admin's account must not fail or erase the record.
 */
export const announcements = sqliteTable(
  "announcements",
  {
    id: id(),
    title: text("title").notNull(),
    body: text("body").notNull(),
    /** An app route from ANNOUNCEMENT_LINKS, or null (opens the inbox). */
    link: text("link"),
    audience: text("audience", { enum: ["all", "users"] }).notNull(),
    /** How many inbox rows it made (people whose announcement switch is off are not counted). */
    recipients: integer("recipients").notNull(),
    createdBy: text("created_by"),
    createdAt: integer("created_at").notNull(),
    /** Sent with `urgent`: the push ignored quiet hours (migration 0021; earlier sends read as not urgent). */
    urgent: integer("urgent", { mode: "boolean" }).notNull().default(false),
  },
  (t) => [index("announcements_created_idx").on(t.createdAt, t.id)],
);
