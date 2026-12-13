import type { D1Database } from "@cloudflare/workers-types";
import { categories, transactions } from "@trace/db";
import { addDays } from "@trace/shared/accounts";
import { isNearLimit } from "@trace/shared/budgets";
import { daysBetween } from "@trace/shared/dates";
import type { MoneyPlan } from "@trace/shared/money-plan";
import type { Bucket, WeeklySplit } from "@trace/shared/money-plan-schemas";
import { todayIn } from "@trace/shared/overview";
import { WEEKLY_BIGGEST, WEEKLY_TOP_CATEGORIES, type WeeklyReview, weekEnd, weekStartOf } from "@trace/shared/weekly-review";
import { sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { loadPlan } from "../plan/plan.service";
import { getDaySettings } from "../settings/settings.service";

// Weekly review (issue #42, ADR 0029): one week in numbers, worked out from the
// transactions when asked. Small grouped reads in one round trip, then the
// money plan of the month the week ends in (its budgets and the split line, ADR 0036), read in parallel.

/** The review of the week `week` falls in (any day of it), or the running week when omitted. */
export async function getWeeklyReview(d1: D1Database, userId: string, week?: string, now = Date.now()): Promise<WeeklyReview | null> {
  const settings = await getDaySettings(d1, userId);
  const today = todayIn(settings.timezone, new Date(now));
  const from = weekStartOf(week ?? today, settings.weekStartsOn);
  // A week that has not started has nothing to review.
  if (from > today) return null;
  const last = weekEnd(from);
  const to = last < today ? last : today;
  const running = last >= today;
  const days = daysBetween(from, to) + 1;
  const prevFrom = addDays(from, -7);
  const prevTo = addDays(prevFrom, days - 1);
  const db = createDb(d1);
  const mine = sql`user_id = ${userId} and deleted_at is null`;
  const [totals, previous, byCategory, biggest, daily, byBucket, loaded] = await Promise.all([
    db.all<{ spent: number | null; income: number | null }>(sql`
      select sum(case when type = 'expense' then amount else 0 end) as spent,
             sum(case when type = 'income' then amount else 0 end) as income
        from ${transactions} where ${mine} and local_date >= ${from} and local_date <= ${to}`),
    db.all<{ spent: number | null }>(sql`
      select sum(amount) as spent from ${transactions}
       where ${mine} and type = 'expense' and local_date >= ${prevFrom} and local_date <= ${prevTo}`),
    db.all<{ categoryId: string | null; spent: number }>(sql`
      select category_id as categoryId, sum(amount) as spent from ${transactions}
       where ${mine} and type = 'expense' and local_date >= ${from} and local_date <= ${to}
       group by category_id order by spent desc limit ${WEEKLY_TOP_CATEGORIES}`),
    db.all<WeeklyReview["biggest"][number]>(sql`
      select id, payee, category_id as categoryId, amount, local_date as localDate from ${transactions}
       where ${mine} and type = 'expense' and local_date >= ${from} and local_date <= ${to}
       order by amount desc, id desc limit ${WEEKLY_BIGGEST}`),
    settings.dailyLimit === null
      ? Promise.resolve([] as { spent: number }[])
      : db.all<{ spent: number }>(sql`
          select sum(amount) as spent from ${transactions}
           where ${mine} and type = 'expense' and local_date >= ${from} and local_date <= ${to}
           group by local_date`),
    db.all<{ bucket: Bucket | null; spent: number }>(sql`
      select coalesce(c.bucket, p.bucket) as bucket, sum(t.amount) as spent from ${transactions} t
        left join ${categories} c on c.id = t.category_id
        left join ${categories} p on p.id = c.parent_id
       where t.user_id = ${userId} and t.deleted_at is null and t.type = 'expense' and t.local_date >= ${from} and t.local_date <= ${to}
       group by 1`),
    // Budgets are monthly: judge the month the week ends in (the month it is mostly part of for a running week).
    loadPlan(d1, userId, { month: to.slice(0, 7), now, settings, average: settings.monthlyIncome === null ? "always" : "never" }),
  ]);
  const { plan } = loaded;
  return {
    from,
    to,
    running,
    spent: totals[0]?.spent ?? 0,
    income: totals[0]?.income ?? 0,
    previousSpent: previous[0]?.spent ?? 0,
    topCategories: byCategory,
    biggest,
    daysOverLimit: settings.dailyLimit === null ? null : daily.filter((d) => d.spent > settings.dailyLimit!).length,
    budgetsNearLimit: plan.budgets.budgets
      .filter(isNearLimit)
      .map((b) => ({ categoryId: b.categoryId, spent: b.spent, limit: b.limit, over: b.spent > b.limit })),
    split: weeklySplit(plan, byBucket),
  };
}

/** "This week: ₹3,200 on needs, ₹1,900 on wants. Wants are at 22% of take-home this month (plan 30%)." Null without the split. */
export function weeklySplit(plan: MoneyPlan, byBucket: readonly { bucket: Bucket | null; spent: number }[]): WeeklySplit | null {
  if (!plan.split || !plan.income.plan) return null;
  const week = (bucket: Bucket) => byBucket.find((b) => b.bucket === bucket)?.spent ?? 0;
  return {
    needs: week("need"),
    wants: week("want"),
    wantsShare: Math.round((plan.spent.wants * 100) / plan.income.plan),
    planWants: plan.split.percent.wants,
  };
}
