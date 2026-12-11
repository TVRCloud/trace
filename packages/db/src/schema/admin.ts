import { index, integer, sqliteTable, text } from "drizzle-orm/sqlite-core";
import { id } from "./app";
import { user } from "./auth";

// Admin tables (ADR 0020, ADR 0021), apart from app.ts to keep each file readable.

/**
 * App controls set by an admin (ADR 0020): one row per control, value as
 * JSON. Global, not per user: the one table without user_id. Rows exist only
 * for controls that were changed; the rest use the defaults in
 * @trace/shared APP_CONTROLS.
 */
export const appConfig = sqliteTable("app_config", {
  key: text("key").primaryKey(),
  value: text("value").notNull(),
  updatedAt: integer("updated_at")
    .notNull()
    .$defaultFn(() => Date.now()),
  updatedBy: text("updated_by").references(() => user.id, { onDelete: "set null" }),
});

/**
 * The permanent admin activity log (ADR 0021): who did what, before and
 * after, and the request id that ties it to Workers Logs. Workers Logs keep
 * 7 days; this keeps everything. No emails or IP addresses.
 */
export const adminAudit = sqliteTable(
  "admin_audit",
  {
    id: id(),
    actorId: text("actor_id").references(() => user.id, { onDelete: "set null" }),
    action: text("action").notNull(),
    target: text("target"),
    before: text("before"),
    after: text("after"),
    requestId: text("request_id"),
    createdAt: integer("created_at")
      .notNull()
      .$defaultFn(() => Date.now()),
  },
  (t) => [index("admin_audit_created_idx").on(t.createdAt), index("admin_audit_actor_created_idx").on(t.actorId, t.createdAt)],
);
