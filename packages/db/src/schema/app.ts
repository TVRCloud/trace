import { newId } from "@trace/shared";
import { ACCOUNT_COLORS, ACCOUNT_TYPES } from "@trace/shared/accounts";
import { CATEGORY_ICONS, CATEGORY_KINDS } from "@trace/shared/categories";
import { INSTITUTION_IDS } from "@trace/shared/institutions";
import { RECURRING_BLOCKED, RECURRING_UNITS } from "@trace/shared/recurring";
import { TRANSACTION_TYPES } from "@trace/shared/transactions";
import { sql } from "drizzle-orm";
import {
  type AnySQLiteColumn,
  check,
  index,
  integer,
  primaryKey,
  sqliteTable,
  text,
  uniqueIndex,
} from "drizzle-orm/sqlite-core";
import { user } from "./auth";

// App tables. Rules for every table are in docs/database.md: UUIDv7 text ids,
// money in integer minor units, Unix ms timestamps, soft delete via deleted_at.

export const id = () =>
  text("id")
    .primaryKey()
    .$defaultFn(() => newId());

export const userId = () =>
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
  // Optional spend limits in minor units (issue #42); null means none.
  dailyLimit: integer("daily_limit"),
  weeklyLimit: integer("weekly_limit"),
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
    /**
     * The bank or provider behind it (an INSTITUTION_IDS id), null when not known. No CHECK, so adding a bank to the
     * list needs no migration. A credit card shares a limit only with a card of the same institution (ADR 0028).
     */
    institution: text("institution", { enum: INSTITUTION_IDS }),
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
    /** The recurring series this row was posted from, and which occurrence (ADR 0029). Both null for other rows. */
    recurringId: text("recurring_id"),
    recurringDate: text("recurring_date"),
    ...timestamps,
  },
  (t) => [
    // One row per occurrence: a retry or a second cron run cannot post the same bill twice.
    uniqueIndex("transactions_recurring_uq").on(t.recurringId, t.recurringDate).where(sql`recurring_id is not null`),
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

export const recurringSeries = sqliteTable(
  "recurring_series",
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
    payee: text("payee"),
    note: text("note"),
    /** Every `every` days, weeks, months or years, counted from `start_date` (ADR 0029). */
    every: integer("every").notNull().default(1),
    unit: text("unit", { enum: RECURRING_UNITS }).notNull(),
    startDate: text("start_date").notNull(),
    endDate: text("end_date"),
    /** Which occurrence is next (0 is `start_date`) and its date; null once the series has ended. */
    nextIndex: integer("next_index").notNull().default(0),
    nextDue: text("next_due"),
    /** Post it by itself when due; off means it waits as "Due" for a tap. */
    autoPost: integer("auto_post", { mode: "boolean" }).notNull().default(false),
    pausedAt: integer("paused_at"),
    /**
     * Why the cron stopped posting it by itself (RECURRING_BLOCKED): its account or category is gone, or a post failed.
     * Null when fine. Cleared when the series is edited, posted by a tap, or its account is restored.
     */
    blockedReason: text("blocked_reason", { enum: RECURRING_BLOCKED }),
    /** Cron posts that failed in a row; the third blocks it as `failed`. A post, an edit or a tap resets it (ADR 0029). */
    failCount: integer("fail_count").notNull().default(0),
    ...timestamps,
  },
  (t) => [
    index("recurring_user_due_idx").on(t.userId, t.deletedAt, t.nextDue),
    // The cron's queue: due date order, blocked series left out until fixed.
    index("recurring_auto_due_idx")
      .on(t.nextDue, t.id)
      .where(sql`auto_post = 1 and paused_at is null and deleted_at is null and blocked_reason is null`),
    check("recurring_amount_check", sql`${t.amount} > 0`),
    check("recurring_every_check", sql`${t.every} between 1 and 365`),
    check("recurring_next_due_check", sql`${t.nextDue} is null or ${t.nextDue} glob '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'`),
    check(
      "recurring_shape_check",
      sql`(${t.type} = 'transfer' and ${t.toAccountId} is not null and ${t.toAccountId} <> ${t.accountId} and ${t.categoryId} is null)
        or (${t.type} <> 'transfer' and ${t.toAccountId} is null and ${t.categoryId} is not null)`,
    ),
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
