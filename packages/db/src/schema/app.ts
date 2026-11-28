import { newId } from "@trace/shared";
import { ACCOUNT_COLORS, ACCOUNT_TYPES, CARD_NETWORKS } from "@trace/shared/accounts";
import { CATEGORY_ICONS, CATEGORY_KINDS } from "@trace/shared/categories";
import { TRANSACTION_TYPES } from "@trace/shared/transactions";
import { CAPTURE_CHANNELS, CAPTURE_REASONS } from "@trace/shared/captures";
import { sql } from "drizzle-orm";
import {
  type AnySQLiteColumn,
  check,
  index,
  integer,
  primaryKey,
  real,
  sqliteTable,
  text,
  uniqueIndex,
} from "drizzle-orm/sqlite-core";
import { user } from "./auth";

// App tables. Rules for every table are in docs/database.md: UUIDv7 text ids,
// money in integer minor units, Unix ms timestamps, soft delete via deleted_at.

const id = () =>
  text("id")
    .primaryKey()
    .$defaultFn(() => newId());

const userId = () =>
  text("user_id")
    .notNull()
    .references(() => user.id, { onDelete: "cascade" });

const timestamps = {
  createdAt: integer("created_at")
    .notNull()
    .$defaultFn(() => Date.now()),
  updatedAt: integer("updated_at")
    .notNull()
    .$defaultFn(() => Date.now())
    .$onUpdateFn(() => Date.now()),
  deletedAt: integer("deleted_at"),
};

const live = sql`deleted_at is null`;

export const TRANSACTION_SOURCES = ["manual", "sms", "notification"] as const;
export const REVIEW_STATUSES = ["unreviewed", "confirmed"] as const;

export const userSettings = sqliteTable("user_settings", {
  userId: text("user_id")
    .primaryKey()
    .references(() => user.id, { onDelete: "cascade" }),
  baseCurrency: text("base_currency").notNull().default("INR"),
  timezone: text("timezone").notNull().default("Asia/Kolkata"),
  weekStartsOn: integer("week_starts_on").notNull().default(1),
  updatedAt: integer("updated_at")
    .notNull()
    .$defaultFn(() => Date.now())
    .$onUpdateFn(() => Date.now()),
});

export const accounts = sqliteTable(
  "accounts",
  {
    id: id(),
    userId: userId(),
    name: text("name").notNull(),
    type: text("type", { enum: ACCOUNT_TYPES }).notNull(),
    openingBalance: integer("opening_balance").notNull().default(0),
    /** A rowColors token key (ACCOUNT_COLORS), never a hex value. */
    color: text("color", { enum: ACCOUNT_COLORS }),
    icon: text("icon"),
    sortOrder: integer("sort_order").notNull().default(0),
    archivedAt: integer("archived_at"),
    ...timestamps,
  },
  (t) => [
    index("accounts_user_order_idx").on(t.userId, t.deletedAt, t.sortOrder),
    index("accounts_user_updated_idx").on(t.userId, t.updatedAt),
    check(
      "accounts_type_check",
      sql`${t.type} in ('bank', 'cash', 'wallet', 'savings', 'investment', 'credit_card')`,
    ),
  ],
);

/**
 * Card details for a credit card account, one row per card. Statements, dues
 * and rewards come in Phase 3 in their own tables.
 */
export const accountCards = sqliteTable(
  "account_cards",
  {
    accountId: text("account_id")
      .primaryKey()
      .references(() => accounts.id, { onDelete: "cascade" }),
    userId: userId(),
    network: text("network", { enum: CARD_NETWORKS }),
    nameOnCard: text("name_on_card"),
    lastFour: text("last_four"),
    creditLimit: integer("credit_limit"),
    billDay: integer("bill_day"),
    dueDay: integer("due_day"),
    updatedAt: integer("updated_at")
      .notNull()
      .$defaultFn(() => Date.now())
      .$onUpdateFn(() => Date.now()),
  },
  (t) => [
    index("account_cards_user_idx").on(t.userId),
    check("account_cards_limit_check", sql`${t.creditLimit} is null or ${t.creditLimit} > 0`),
    check("account_cards_bill_day_check", sql`${t.billDay} is null or ${t.billDay} between 1 and 31`),
    check("account_cards_due_day_check", sql`${t.dueDay} is null or ${t.dueDay} between 1 and 31`),
    check("account_cards_last_four_check", sql`${t.lastFour} is null or ${t.lastFour} glob '[0-9][0-9][0-9][0-9]'`),
  ],
);

/**
 * Last 4 digits that bank messages use for an account (Phase 2 SMS capture
 * matches on these). Up to MATCH_DIGITS_MAX per account; the same digits may
 * belong to two accounts at different banks.
 */
export const accountMatchDigits = sqliteTable(
  "account_match_digits",
  {
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    userId: userId(),
    digits: text("digits").notNull(),
  },
  (t) => [
    primaryKey({ columns: [t.accountId, t.digits] }),
    index("account_match_digits_user_idx").on(t.userId, t.digits),
    check("account_match_digits_check", sql`${t.digits} glob '[0-9][0-9][0-9][0-9]'`),
  ],
);

export const categories = sqliteTable(
  "categories",
  {
    id: id(),
    userId: userId(),
    kind: text("kind", { enum: CATEGORY_KINDS }).notNull(),
    name: text("name").notNull(),
    parentId: text("parent_id").references((): AnySQLiteColumn => categories.id),
    icon: text("icon", { enum: CATEGORY_ICONS }),
    /** A rowColors token key, like accounts. */
    color: text("color", { enum: ACCOUNT_COLORS }),
    sortOrder: integer("sort_order").notNull().default(0),
    archivedAt: integer("archived_at"),
    ...timestamps,
  },
  (t) => [
    // Two indexes because SQLite treats NULL parent ids as distinct values.
    uniqueIndex("categories_top_name_uq")
      .on(t.userId, t.kind, t.name)
      .where(sql`parent_id is null and deleted_at is null`),
    uniqueIndex("categories_sub_name_uq")
      .on(t.userId, t.parentId, t.name)
      .where(sql`parent_id is not null and deleted_at is null`),
    index("categories_user_order_idx").on(t.userId, t.deletedAt, t.kind, t.sortOrder),
    index("categories_user_updated_idx").on(t.userId, t.updatedAt),
    check("categories_kind_check", sql`${t.kind} in ('expense', 'income')`),
  ],
);

export const transactions = sqliteTable(
  "transactions",
  {
    id: id(),
    userId: userId(),
    type: text("type", { enum: TRANSACTION_TYPES }).notNull(),
    amount: integer("amount").notNull(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id),
    toAccountId: text("to_account_id").references(() => accounts.id),
    categoryId: text("category_id").references(() => categories.id),
    occurredAt: integer("occurred_at").notNull(),
    localDate: text("local_date").notNull(),
    payee: text("payee"),
    note: text("note"),
    source: text("source", { enum: TRANSACTION_SOURCES }).notNull().default("manual"),
    /** Captured rows start unreviewed until confirmed in Review; manual rows are null (ADR 0025). */
    reviewStatus: text("review_status", { enum: REVIEW_STATUSES }),
    /** The capture this row came from. */
    captureId: text("capture_id"),
    ...timestamps,
  },
  (t) => [
    // Lists page by keyset on (local_date, occurred_at, id), newest first: no OFFSET, no total count.
    index("transactions_user_date_idx").on(t.userId, t.deletedAt, t.localDate, t.occurredAt, t.id),
    index("transactions_user_account_idx").on(t.userId, t.accountId, t.localDate),
    index("transactions_user_to_account_idx").on(t.userId, t.toAccountId),
    index("transactions_user_category_idx").on(t.userId, t.categoryId, t.localDate),
    index("transactions_user_updated_idx").on(t.userId, t.updatedAt),
    index("transactions_user_review_idx").on(t.userId, t.reviewStatus).where(sql`review_status is not null and deleted_at is null`),
    check("transactions_amount_check", sql`${t.amount} > 0`),
    check("transactions_type_check", sql`${t.type} in ('expense', 'income', 'transfer')`),
    check(
      "transactions_shape_check",
      sql`(${t.type} = 'transfer' and ${t.toAccountId} is not null and ${t.toAccountId} <> ${t.accountId} and ${t.categoryId} is null)
        or (${t.type} <> 'transfer' and ${t.toAccountId} is null and ${t.categoryId} is not null)`,
    ),
    check("transactions_local_date_check", sql`${t.localDate} glob '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'`),
  ],
);

export const budgets = sqliteTable(
  "budgets",
  {
    id: id(),
    userId: userId(),
    categoryId: text("category_id")
      .notNull()
      .references(() => categories.id),
    month: text("month").notNull(),
    amount: integer("amount").notNull(),
    alertPercent: integer("alert_percent").notNull().default(80),
    rollover: integer("rollover", { mode: "boolean" }).notNull().default(false),
    /** Off pauses the budget: no warnings, left out of the month's totals. */
    active: integer("active", { mode: "boolean" }).notNull().default(true),
    ...timestamps,
  },
  (t) => [
    uniqueIndex("budgets_user_category_month_uq").on(t.userId, t.categoryId, t.month).where(live),
    index("budgets_user_month_idx").on(t.userId, t.deletedAt, t.month),
    index("budgets_user_updated_idx").on(t.userId, t.updatedAt),
    check("budgets_amount_check", sql`${t.amount} > 0`),
    check("budgets_alert_check", sql`${t.alertPercent} between 1 and 100`),
    check("budgets_month_check", sql`${t.month} glob '[0-9][0-9][0-9][0-9]-[0-9][0-9]'`),
  ],
);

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
