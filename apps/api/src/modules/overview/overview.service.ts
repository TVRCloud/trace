import type { D1Database } from "@cloudflare/workers-types";
import { transactions } from "@trace/db";
import { planSummary } from "@trace/shared/money-plan";
import { type DailyTotal, type Overview, overviewStart, spendLimits, summarize, todayIn } from "@trace/shared/overview";
import { and, desc, eq, isNull, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { loadPlan } from "../plan/plan.service";
import { reviewCounts } from "../review/review.service";
import { getDaySettings } from "../settings/settings.service";
import { toTransaction } from "../transactions/transactions.service";

// Overview (issue #21): one request fills the screen. Two grouped reads, the
// latest rows and the money plan's batch (ADR 0036, which also gives the
// month's budgets); the week, month and plan maths is shared code.

export async function getOverview(d1: D1Database, userId: string, now = Date.now()): Promise<Overview> {
  const settings = await getDaySettings(d1, userId);
  const today = todayIn(settings.timezone, new Date(now));
  const from = overviewStart(today, settings.weekStartsOn);
  const db = createDb(d1);
  const [daily, recent, loaded, review] = await Promise.all([
    db.all<DailyTotal>(sql`
      select local_date as date,
             sum(case when type = 'expense' then amount else 0 end) as spent,
             sum(case when type = 'income' then amount else 0 end) as income
        from ${transactions}
       where user_id = ${userId} and deleted_at is null and local_date >= ${from} and local_date <= ${today}
       group by local_date`),
    db
      .select()
      .from(transactions)
      .where(and(eq(transactions.userId, userId), isNull(transactions.deletedAt)))
      .orderBy(desc(transactions.localDate), desc(transactions.occurredAt), desc(transactions.id))
      .limit(3),
    // The 3-month average only matters when no take-home pay is set.
    loadPlan(d1, userId, { month: today.slice(0, 7), now, average: settings.monthlyIncome === null ? "always" : "never" }),
    reviewCounts(d1, userId),
  ]);
  const list = loaded.plan.budgets.budgets;
  const active = list.filter((b) => b.active);
  const budgets = { count: list.length, limit: active.reduce((s, b) => s + b.limit, 0), spent: active.reduce((s, b) => s + b.spent, 0) };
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
  };
}
