import type { D1Database } from "@cloudflare/workers-types";
import { accounts, categories, categoryMonthTotals, transactions, transferMonthTotals } from "@trace/db";
import { todayIn } from "@trace/shared/overview";
import { assembleTrends, TRENDS_TOP_PAYEES, trendsMonths } from "@trace/shared/trends";
import type { Trends } from "@trace/shared/trends";
import { and, asc, desc, eq, gte, isNull, lte, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { getDaySettings } from "../settings/settings.service";

// Trends (ADR 0036 v2): the history of months in one request. Reads the monthly rollup (category_month_totals,
// transfer_month_totals: primary-key prefix ranges, about 50 rows a month), not the transactions, plus the selected
// month's payees (raw, served by transactions_user_date_idx). Calendar months until the month start day lands (3b).
// The settings are one primary-key read first (today's month depends on the time zone), then one D1 batch.

/** The Trends response, or null when `period` is not one of the months shown. */
export async function getTrends(d1: D1Database, userId: string, months: number, period?: string, now = Date.now()): Promise<Trends | null> {
  const settings = await getDaySettings(d1, userId);
  const today = todayIn(settings.timezone, new Date(now));
  const keys = trendsMonths(today, months);
  const selected = period ?? keys[keys.length - 1]!;
  if (!keys.includes(selected)) return null;
  const first = keys[0]!;
  const last = keys[keys.length - 1]!;
  const db = createDb(d1);
  const live = and(eq(transactions.userId, userId), isNull(transactions.deletedAt));
  const [categoryRows, transferRows, categoryList, accountList, payees, firstRow] = await db.batch([
    db
      .select({
        month: categoryMonthTotals.month,
        categoryId: categoryMonthTotals.categoryId,
        accountId: categoryMonthTotals.accountId,
        type: categoryMonthTotals.type,
        amount: categoryMonthTotals.amount,
      })
      .from(categoryMonthTotals)
      .where(and(eq(categoryMonthTotals.userId, userId), gte(categoryMonthTotals.month, first), lte(categoryMonthTotals.month, last), sql`${categoryMonthTotals.n} <> 0`)),
    db
      .select({ month: transferMonthTotals.month, accountId: transferMonthTotals.accountId, toAccountId: transferMonthTotals.toAccountId, amount: transferMonthTotals.amount })
      .from(transferMonthTotals)
      .where(and(eq(transferMonthTotals.userId, userId), gte(transferMonthTotals.month, first), lte(transferMonthTotals.month, last), sql`${transferMonthTotals.n} <> 0`)),
    // Deleted categories too: old rows still point at them.
    db.select({ id: categories.id, parentId: categories.parentId, bucket: categories.bucket }).from(categories).where(eq(categories.userId, userId)),
    db.select({ id: accounts.id, countsAsSavings: accounts.countsAsSavings, type: accounts.type }).from(accounts).where(eq(accounts.userId, userId)),
    // The top payees of the selected month: names compared trimmed and lower-cased, the first spelling shown.
    db
      .select({
        name: sql<string>`min(trim(${transactions.payee}))`,
        count: sql<number>`count(*)`,
        amount: sql<number>`sum(${transactions.amount})`,
      })
      .from(transactions)
      .where(and(live, eq(transactions.type, "expense"), gte(transactions.localDate, `${selected}-01`), lte(transactions.localDate, `${selected}-31`), sql`trim(${transactions.payee}) <> ''`))
      .groupBy(sql`lower(trim(${transactions.payee}))`)
      .orderBy(desc(sql`sum(${transactions.amount})`), asc(sql`min(trim(${transactions.payee}))`))
      .limit(TRENDS_TOP_PAYEES),
    db.select({ date: transactions.localDate }).from(transactions).where(live).orderBy(asc(transactions.localDate)).limit(1),
  ]);
  return assembleTrends({
    today,
    months,
    selected,
    split: settings.split !== null,
    categoryRows,
    transferRows,
    categories: categoryList,
    accounts: accountList.map((a) => ({ id: a.id, countsAsSavings: !!a.countsAsSavings, isCard: a.type === "credit_card" })),
    payees,
    firstDate: firstRow[0]?.date ?? null,
  });
}
