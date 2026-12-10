import type { D1Database } from "@cloudflare/workers-types";
import { transactions } from "@trace/db";
import { addDays } from "@trace/shared/accounts";
import { daysBetween } from "@trace/shared/dates";
import { todayIn } from "@trace/shared/overview";
import { WEEKLY_BIGGEST, WEEKLY_TOP_CATEGORIES, type WeeklyReview, weekEnd, weekStartOf } from "@trace/shared/weekly-review";
import { sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { listBudgets } from "../budgets/budgets.service";
import { getDaySettings } from "../settings/settings.service";

// Weekly review (issue #42, ADR 0029): one week in numbers, worked out from the
// transactions when asked. Four small grouped reads in one round trip.

/** The review of the week `week` falls in (any day of it), or the running week when omitted. */
export async function getWeeklyReview(d1: D1Database, userId: string, week?: string): Promise<WeeklyReview | null> {
  const settings = await getDaySettings(d1, userId);
  const today = todayIn(settings.timezone);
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
  const [totals, previous, byCategory, biggest, daily] = await Promise.all([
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
  ]);
  // Budgets are monthly: judge the month the week ends in (the month it is mostly part of for a running week).
  const budgets = await listBudgets(d1, userId, to.slice(0, 7));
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
    budgetsNearLimit: budgets.budgets
      .filter((b) => b.active && b.limit > 0 && (b.spent * 100) / b.limit >= b.alertPercent)
      .map((b) => ({ categoryId: b.categoryId, spent: b.spent, limit: b.limit, over: b.spent > b.limit })),
  };
}
