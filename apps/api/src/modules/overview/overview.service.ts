import type { D1Database } from "@cloudflare/workers-types";
import { transactions } from "@trace/db";
import { monthTotals } from "@trace/shared/budgets";
import { planSummary } from "@trace/shared/money-plan";
import { billsDueSoon } from "@trace/shared/recurring";
import { type DailyTotal, type Overview, overviewStart, spendLimits, summarize, todayIn } from "@trace/shared/overview";
import { and, desc, eq, isNull, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { listAccounts } from "../accounts/accounts.reads";
import { unreadQuery } from "../notifications/notifications.service";
import { loadPlan } from "../plan/plan.service";
import { listRecurring } from "../recurring/recurring.service";
import { reviewCounts } from "../review/review.service";
import { getDaySettings } from "../settings/settings.service";
import { toTransaction } from "../transactions/transactions.service";

// Overview (issue #21): one request fills the screen. Two grouped reads, the
// latest rows, the accounts and bills Home shows, and the money plan's batch (ADR 0036, which also gives the
// month's budgets); the week, month and plan maths is shared code.

export async function getOverview(d1: D1Database, userId: string, now = Date.now()): Promise<Overview> {
  const settings = await getDaySettings(d1, userId);
  const today = todayIn(settings.timezone, new Date(now));
  const from = overviewStart(today, settings.weekStartsOn);
  const db = createDb(d1);
  const [daily, [recent, unread], loaded, review, accountList, series] = await Promise.all([
    db.all<DailyTotal>(sql`
      select local_date as date,
             sum(case when type = 'expense' then amount else 0 end) as spent,
             sum(case when type = 'income' then amount else 0 end) as income
        from ${transactions}
       where user_id = ${userId} and deleted_at is null and local_date >= ${from} and local_date <= ${today}
       group by local_date`),
    // The latest rows and the bell's unread flag are both query-builder reads: one D1 batch.
    db.batch([
      db
        .select()
        .from(transactions)
        .where(and(eq(transactions.userId, userId), isNull(transactions.deletedAt)))
        .orderBy(desc(transactions.localDate), desc(transactions.occurredAt), desc(transactions.id))
        .limit(3),
      unreadQuery(db, userId),
    ]),
    // The 3-month average only matters when no take-home pay is set.
    loadPlan(d1, userId, { month: today.slice(0, 7), now, settings, average: settings.monthlyIncome === null ? "always" : "never" }),
    reviewCounts(d1, userId),
    // Home's account strip and bills row ride along: parallel reads, so no extra round trip for the screen.
    listAccounts(d1, userId),
    listRecurring(d1, userId),
  ]);
  const list = loaded.plan.budgets.budgets;
  const { limit, spent } = monthTotals(list);
  const budgets = { count: list.length, limit, spent };
  const summary = summarize(daily, today, settings.weekStartsOn);
  return {
    ...summary,
    limits: spendLimits(summary.week, today, settings),
    // Spending by category comes from the plan's month read (no second scan of the month).
    byCategory: loaded.byCategory,
    recent: recent.map(toTransaction),
    budgets,
    reviewCount: review.needsReview + review.couldntMatch,
    plan: planSummary(loaded.plan, loaded.dailyLimit),
    accounts: accountList,
    billsDue: billsDueSoon(series, today),
    weekStartsOn: settings.weekStartsOn,
    hasUnread: unread.length > 0,
  };
}
