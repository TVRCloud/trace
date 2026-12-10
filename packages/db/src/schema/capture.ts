import { CAPTURE_CHANNELS, CAPTURE_REASONS } from "@trace/shared/captures";
import { index, integer, real, sqliteTable, text, uniqueIndex } from "drizzle-orm/sqlite-core";
import { accounts, categories, id, userId } from "./app";

// Capture tables (ADR 0025), apart from app.ts to keep each file readable.

/**
 * A captured bank message's parsed fields (ADR 0025): never the raw text.
 * Duplicates are dropped by content hash. A capture either made a
 * transaction or waits in Review ("Couldn't match") with a reason.
 */
export const captures = sqliteTable(
  "captures",
  {
    id: text("id").primaryKey(),
    userId: userId(),
    channel: text("channel", { enum: CAPTURE_CHANNELS }).notNull(),
    sender: text("sender"),
    packageName: text("package_name"),
    contentHash: text("content_hash").notNull(),
    receivedAt: integer("received_at").notNull(),
    localDate: text("local_date").notNull(),
    parserId: text("parser_id").notNull(),
    parserVersion: integer("parser_version").notNull(),
    confidence: real("confidence").notNull(),
    type: text("type", { enum: ["expense", "income"] }),
    amount: integer("amount"),
    currency: text("currency"),
    last4: text("last4"),
    instrument: text("instrument", { enum: ["card", "account"] }),
    merchant: text("merchant"),
    ref: text("ref"),
    bankName: text("bank_name"),
    balance: integer("balance"),
    reason: text("reason", { enum: CAPTURE_REASONS }),
    accountId: text("account_id").references(() => accounts.id),
    transactionId: text("transaction_id"),
    /** pending: waiting in Review; resolved: a transaction exists; discarded: the person removed it. */
    status: text("status", { enum: ["pending", "resolved", "discarded"] }).notNull(),
    createdAt: integer("created_at")
      .notNull()
      .$defaultFn(() => Date.now()),
    updatedAt: integer("updated_at")
      .notNull()
      .$defaultFn(() => Date.now())
      .$onUpdateFn(() => Date.now()),
  },
  (t) => [
    uniqueIndex("captures_user_hash_uq").on(t.userId, t.contentHash),
    index("captures_user_status_idx").on(t.userId, t.status, t.receivedAt),
  ],
);

/** "Always do this for {merchant}": a captured payment whose merchant matches gets this category. */
export const categoryRules = sqliteTable(
  "category_rules",
  {
    id: id(),
    userId: userId(),
    /** merchantKey(): lower case, single spaces. */
    match: text("match").notNull(),
    categoryId: text("category_id")
      .notNull()
      .references(() => categories.id),
    createdAt: integer("created_at")
      .notNull()
      .$defaultFn(() => Date.now()),
  },
  (t) => [uniqueIndex("category_rules_user_match_uq").on(t.userId, t.match)],
);

/**
 * What the parsers could not read (ADR 0030): an anonymised template of each
 * message shape that ended up in Review, counted. Deliberately NO user_id: it
 * cannot be traced to a person and stays when an account is deleted. The id is
 * sha-256 hex of "sender|format". Read it to write better parsers; capped at
 * 5000 rows (checked with max(rowid): one row read). No index on count: the
 * owner's occasional "order by count" read sorts 5000 rows at most.
 */
export const captureFormats = sqliteTable(
  "capture_formats",
  {
    id: text("id").primaryKey(),
    /** The bank's sender id, or the app package for a notification. */
    sender: text("sender").notNull(),
    channel: text("channel", { enum: CAPTURE_CHANNELS }).notNull(),
    parserId: text("parser_id").notNull(),
    parserVersion: integer("parser_version").notNull(),
    reason: text("reason", { enum: CAPTURE_REASONS }).notNull(),
    /** The masked template: words kept, digits as 9, amounts as {amt}. */
    format: text("format").notNull(),
    count: integer("count").notNull().default(1),
    firstSeenAt: integer("first_seen_at").notNull(),
    lastSeenAt: integer("last_seen_at").notNull(),
  },
);
