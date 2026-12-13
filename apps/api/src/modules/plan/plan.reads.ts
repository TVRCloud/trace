import { accountBalances, accountCards, accounts, captures, categories, creditLines, recurringSeries, transactions, userSettings } from "@trace/db";
import { addMonths } from "@trace/shared/dates";
import type { Bucket } from "@trace/shared/money-plan-schemas";
import { and, asc, eq, gte, isNotNull, isNull, lt, lte, sql } from "drizzle-orm";
import { alias } from "drizzle-orm/sqlite-core";
import type { createDb } from "../../lib/db";
import { budgetRows, spentByCategory } from "../budgets/budgets.service";
import type { DaySettings } from "../settings/settings.service";

// The reads behind the money plan (ADR 0036): eleven named statements in one D1 batch, every one scoped by user_id and
// served by an index (transactions_user_date_idx, recurring_user_due_idx, budgets_user_month_idx,
// captures_user_status_idx, account_cards_user_idx); joins are by primary key. Query builder only: a raw
// statement with bound values can't go in a batch (docs/progress.md gotchas).

type Db = ReturnType<typeof createDb>;

const parent = alias(categories, "parent_category");
const fromAccount = alias(accounts, "from_account");
const toAccount = alias(accounts, "to_account");
/** A category's bucket, else its parent's (a subcategory inherits). */
const bucketOf = sql<Bucket | null>`coalesce(${categories.bucket}, ${parent.bucket})`;
const fromSavings = sql<number>`coalesce(${fromAccount.countsAsSavings}, 0)`;
const toSavings = sql<number>`coalesce(${toAccount.countsAsSavings}, 0)`;
const toCard = sql<number>`coalesce(${toAccount.type} = 'credit_card', 0)`;

/**
 * `average`: read the 3 months before (Plan always: the setup shows it), or skip it ("never": the caller knows
 * take-home pay is set, so the average is not used; the statement stays in the batch as `where 0` and reads nothing).
 */
export type PlanReadOptions = {
  average: "always" | "never";
  /** The person's settings when the caller already read them: the batch then reads no settings row. */
  settings?: DaySettings;
};

export function planReads(db: Db, userId: string, month: string, options: PlanReadOptions) {
  const start = `${month}-01`;
  const end = `${month}-31`;
  const live = and(eq(transactions.userId, userId), isNull(transactions.deletedAt));
  return {
    settings: db
      .select({
        timezone: userSettings.timezone,
        dailyLimit: userSettings.dailyLimit,
        monthlyIncome: userSettings.monthlyIncome,
        splitNeeds: userSettings.splitNeeds,
        splitWants: userSettings.splitWants,
        splitSavings: userSettings.splitSavings,
      })
      .from(userSettings)
      // A caller that already has the settings passes them in: the statement stays in the batch as `where 0`.
      .where(and(eq(userSettings.userId, userId), options.settings ? sql`0` : undefined)),
    // The month's transactions, grouped: per category for budgets, per bucket and account flags for the plan.
    rows: db
      .select({
        type: transactions.type,
        categoryId: transactions.categoryId,
        bucket: bucketOf,
        fromSavings,
        toSavings,
        toCard,
        date: transactions.localDate,
        amount: sql<number>`sum(${transactions.amount})`,
      })
      .from(transactions)
      .leftJoin(categories, eq(categories.id, transactions.categoryId))
      .leftJoin(parent, eq(parent.id, categories.parentId))
      // The paying account matters only for transfers and savings-bucket spending; the extra term is checked before
      // the lookup, so other rows read no account row.
      .leftJoin(fromAccount, and(eq(fromAccount.id, transactions.accountId), sql`(${transactions.type} = 'transfer' or ${bucketOf} = 'savings')`))
      .leftJoin(toAccount, eq(toAccount.id, transactions.toAccountId))
      .where(and(live, gte(transactions.localDate, start), lte(transactions.localDate, end)))
      .groupBy(sql`1, 2, 3, 4, 5, 6, 7`),
    // Income in each of the 3 full months before (the average).
    income: db
      .select({ month: sql<string>`substr(${transactions.localDate}, 1, 7)`, amount: sql<number>`sum(${transactions.amount})` })
      .from(transactions)
      .where(
        and(
          live,
          gte(transactions.localDate, `${addMonths(month, -3)}-01`),
          lt(transactions.localDate, start),
          eq(transactions.type, "income"),
          options.average === "always" ? undefined : sql`0`,
        ),
      )
      .groupBy(sql`1`),
    first: db.select({ date: transactions.localDate }).from(transactions).where(live).orderBy(asc(transactions.localDate)).limit(1),
    series: db
      .select({
        id: recurringSeries.id,
        type: recurringSeries.type,
        amount: recurringSeries.amount,
        payee: recurringSeries.payee,
        categoryId: recurringSeries.categoryId,
        bucket: bucketOf,
        fromSavings,
        toSavings,
        toCard,
        nextIndex: recurringSeries.nextIndex,
        nextDue: sql<string>`${recurringSeries.nextDue}`,
        every: recurringSeries.every,
        unit: recurringSeries.unit,
        startDate: recurringSeries.startDate,
        endDate: recurringSeries.endDate,
      })
      .from(recurringSeries)
      .leftJoin(categories, eq(categories.id, recurringSeries.categoryId))
      .leftJoin(parent, eq(parent.id, categories.parentId))
      .leftJoin(fromAccount, eq(fromAccount.id, recurringSeries.accountId))
      .leftJoin(toAccount, eq(toAccount.id, recurringSeries.toAccountId))
      .where(
        and(
          eq(recurringSeries.userId, userId),
          isNull(recurringSeries.deletedAt),
          isNotNull(recurringSeries.nextDue),
          lte(recurringSeries.nextDue, end),
          isNull(recurringSeries.pausedAt),
        ),
      ),
    budgets: budgetRows(db, userId, month),
    previousBudgets: budgetRows(db, userId, addMonths(month, -1)),
    previousSpent: spentByCategory(db, userId, addMonths(month, -1)),
    waiting: db
      .select({
        count: sql<number>`count(*)`,
        amount: sql<number>`coalesce(sum(case when ${captures.type} = 'expense' then ${captures.amount} else 0 end), 0)`,
      })
      .from(captures)
      .where(and(eq(captures.userId, userId), eq(captures.status, "pending"))),
    // Credit cards (archived too: what they owe is still owed) with their line and cached balance (ADR 0033).
    cards: db
      .select({
        name: accounts.name,
        archivedAt: accounts.archivedAt,
        sortOrder: accounts.sortOrder,
        balance: sql<number>`${accounts.openingBalance} + coalesce(${accountBalances.delta}, 0)`,
        creditLineId: accountCards.creditLineId,
        dueDay: sql<number | null>`case when ${accountCards.billTogether} then ${creditLines.dueDay} else ${accountCards.dueDay} end`,
      })
      .from(accountCards)
      .innerJoin(accounts, eq(accounts.id, accountCards.accountId))
      .innerJoin(creditLines, eq(creditLines.id, accountCards.creditLineId))
      .leftJoin(accountBalances, eq(accountBalances.accountId, accounts.id))
      .where(and(eq(accountCards.userId, userId), isNull(accounts.deletedAt)))
      .orderBy(asc(accounts.sortOrder), asc(accounts.createdAt)),
    // Every spending category's bucket (inherited from the parent), for the budgets (categories_user_order_idx).
    buckets: db
      .select({ id: categories.id, bucket: bucketOf })
      .from(categories)
      .leftJoin(parent, eq(parent.id, categories.parentId))
      .where(and(eq(categories.userId, userId), isNull(categories.deletedAt), eq(categories.kind, "expense"))),
  };
}

export type PlanReads = ReturnType<typeof planReads>;
/** What each read returned, by name. */
export type PlanData = { [K in keyof PlanReads]: Awaited<PlanReads[K]> };

/** Runs the reads in one D1 batch and hands the rows back by name, so reordering the statements breaks nothing. */
export async function readPlan(db: Db, userId: string, month: string, options: PlanReadOptions): Promise<PlanData> {
  const reads = planReads(db, userId, month, options);
  const names = Object.keys(reads) as (keyof PlanReads)[];
  const results = await db.batch(names.map((name) => reads[name]) as unknown as [PlanReads["settings"], ...PlanReads["settings"][]]);
  return Object.fromEntries(names.map((name, i) => [name, results[i]])) as unknown as PlanData;
}
