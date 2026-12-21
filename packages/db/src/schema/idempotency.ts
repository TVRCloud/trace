import { index, integer, primaryKey, sqliteTable, text } from "drizzle-orm/sqlite-core";
import { userId } from "./app";

/**
 * Answers to writes sent with an `Idempotency-Key` header (ADR 0032, amendment 2026-12-21), kept 24 hours so a retry of
 * the same action gets the same answer without running it again. Per person: (user_id, key) is the primary key, so two
 * people can never meet. A row is claimed (`status` null) before the handler runs and filled in after: a retry that
 * arrives meanwhile is told to wait. `request_hash` is SHA-256 over method, path, query, body and the two request
 * headers that change a write (X-Base-Updated-At, X-Occurrence): the same key with something else is refused.
 * `response_body` is the JSON text, at most 64 KB. Pruned by the cron; deleted with the account (cascade).
 */
export const idempotencyKeys = sqliteTable(
  "idempotency_keys",
  {
    userId: userId(),
    key: text("key").notNull(),
    method: text("method").notNull(),
    path: text("path").notNull(),
    requestHash: text("request_hash").notNull(),
    status: integer("status"),
    responseBody: text("response_body"),
    createdAt: integer("created_at").notNull(),
  },
  (t) => [primaryKey({ columns: [t.userId, t.key] }), index("idempotency_keys_created_idx").on(t.createdAt)],
);
