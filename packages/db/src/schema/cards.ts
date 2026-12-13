import { CARD_NETWORKS } from "@trace/shared/accounts";
import { sql } from "drizzle-orm";
import { check, index, integer, primaryKey, sqliteTable, text } from "drizzle-orm/sqlite-core";
import { accounts, id, userId } from "./app";

// Credit cards and their credit lines (ADR 0028), and the balance rollup (ADR 0033), apart from app.ts to keep each
// file readable.

/**
 * Each account's transaction total, a cache for fast balances (ADR 0033). Kept
 * by SQLite triggers on `transactions` (migration 0013), in the same statement
 * as every insert, edit, delete and restore, so no app code writes it and no
 * write path can forget it. `delta` is what the live transactions add to the
 * opening balance; `n` counts them (incoming transfers too).
 */
export const accountBalances = sqliteTable(
  "account_balances",
  {
    accountId: text("account_id")
      .primaryKey()
      .references(() => accounts.id, { onDelete: "cascade" }),
    userId: userId(),
    delta: integer("delta").notNull().default(0),
    n: integer("n").notNull().default(0),
  },
  (t) => [index("account_balances_user_idx").on(t.userId)],
);

/**
 * Monthly totals of income and expenses by category and paying account (ADR 0036 v2), a cache for Trends and other
 * multi-month reads. Calendar months (`substr(local_date, 1, 7)`); a custom month start day is put together at read
 * time, so changing it rebuilds nothing. Kept by six triggers on `transactions` (migration 0018), like
 * `account_balances`; `transactions` stays the source of truth. No FK on category or account (never hard-deleted with
 * live rows); rows with `n = 0` are ignored. Created `WITHOUT ROWID` by the migration (drizzle cannot say so).
 */
export const categoryMonthTotals = sqliteTable(
  "category_month_totals",
  {
    userId: userId(),
    month: text("month").notNull(),
    categoryId: text("category_id").notNull(),
    accountId: text("account_id").notNull(),
    type: text("type", { enum: ["expense", "income"] }).notNull(),
    amount: integer("amount").notNull().default(0),
    n: integer("n").notNull().default(0),
  },
  (t) => [primaryKey({ columns: [t.userId, t.month, t.categoryId, t.accountId, t.type] })],
);

/** Monthly transfer totals per account pair (ADR 0036 v2), same triggers and rules as `categoryMonthTotals`. */
export const transferMonthTotals = sqliteTable(
  "transfer_month_totals",
  {
    userId: userId(),
    month: text("month").notNull(),
    accountId: text("account_id").notNull(),
    toAccountId: text("to_account_id").notNull(),
    amount: integer("amount").notNull().default(0),
    n: integer("n").notNull().default(0),
  },
  (t) => [primaryKey({ columns: [t.userId, t.month, t.accountId, t.toAccountId] })],
);

/**
 * A bank's credit limit (ADR 0028). Every credit card is on exactly one line:
 * cards that share a limit point at the same one, any other card has its own.
 * The line also holds the bill and due day for cards on one statement.
 */
export const creditLines = sqliteTable(
  "credit_lines",
  {
    id: id(),
    userId: userId(),
    /** Minor units, > 0. Null when the person has not entered it. */
    creditLimit: integer("credit_limit"),
    /** Used by the cards with `bill_together`. */
    billDay: integer("bill_day"),
    dueDay: integer("due_day"),
    createdAt: integer("created_at")
      .notNull()
      .$defaultFn(() => Date.now()),
    updatedAt: integer("updated_at")
      .notNull()
      .$defaultFn(() => Date.now())
      .$onUpdateFn(() => Date.now()),
  },
  (t) => [
    index("credit_lines_user_idx").on(t.userId),
    check("credit_lines_limit_check", sql`${t.creditLimit} is null or ${t.creditLimit} > 0`),
    check("credit_lines_bill_day_check", sql`${t.billDay} is null or ${t.billDay} between 1 and 31`),
    check("credit_lines_due_day_check", sql`${t.dueDay} is null or ${t.dueDay} between 1 and 31`),
  ],
);

/**
 * Card details for a credit card account, one row per card. The limit lives
 * on the card's credit line. A card with `bill_together` uses the line's bill
 * and due day; otherwise it keeps its own. Statements, dues and rewards come
 * in Phase 3 in their own tables.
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
    creditLineId: text("credit_line_id")
      .notNull()
      .references(() => creditLines.id),
    billTogether: integer("bill_together", { mode: "boolean" }).notNull().default(false),
    billDay: integer("bill_day"),
    dueDay: integer("due_day"),
    updatedAt: integer("updated_at")
      .notNull()
      .$defaultFn(() => Date.now())
      .$onUpdateFn(() => Date.now()),
  },
  (t) => [
    index("account_cards_user_idx").on(t.userId),
    index("account_cards_line_idx").on(t.creditLineId),
    check("account_cards_bill_day_check", sql`${t.billDay} is null or ${t.billDay} between 1 and 31`),
    check("account_cards_due_day_check", sql`${t.dueDay} is null or ${t.dueDay} between 1 and 31`),
    check("account_cards_last_four_check", sql`${t.lastFour} is null or ${t.lastFour} glob '[0-9][0-9][0-9][0-9]'`),
  ],
);
