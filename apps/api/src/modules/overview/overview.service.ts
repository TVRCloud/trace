import type { D1Database } from "@cloudflare/workers-types";
import { transactions } from "@trace/db";
import { type DailyTotal, type Overview, overviewStart, spendLimits, summarize, todayIn } from "@trace/shared/overview";
import { and, desc, eq, isNull, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { budgetSummary } from "../budgets/budgets.service";
import { reviewCounts } from "../review/review.service";
import { getDaySettings } from "../settings/settings.service";
import { toTransaction } from "../transactions/transactions.service";

// Overview (issue #21): one request fills the screen. Two grouped reads and
// the latest rows in one D1 batch; the week and month maths is shared code.

export async function getOverview(d1: D1Database, userId: string): Promise<Overview> {
  const settings = await getDaySettings(d1, userId);
  const today = todayIn(settings.timezone);
  const from = overviewStart(today, settings.weekStartsOn);
  const monthFrom = `${today.slice(0, 7)}-01`;
  const db = createDb(d1);
  const [daily, byCategory, recent] = await Promise.all([
    db.all<DailyTotal>(sql`
      select local_date as date,
             sum(case when type = 'expense' then amount else 0 end) as spent,
             sum(case when type = 'income' then amount else 0 end) as income
        from ${transactions}
       where user_id = ${userId} and deleted_at is null and local_date >= ${from} and local_date <= ${today}
       group by local_date`),
    db.all<{ categoryId: string; spent: number }>(sql`
      select category_id as categoryId, sum(amount) as spent
        from ${transactions}
       where user_id = ${userId} and deleted_at is null and type = 'expense' and local_date >= ${monthFrom} and local_date <= ${today}
       group by category_id
       order by spent desc`),
    db
      .select()
      .from(transactions)
      .where(and(eq(transactions.userId, userId), isNull(transactions.deletedAt)))
      .orderBy(desc(transactions.localDate), desc(transactions.occurredAt), desc(transactions.id))
      .limit(3),
  ]);
  const [budgets, review] = await Promise.all([budgetSummary(d1, userId, today.slice(0, 7)), reviewCounts(d1, userId)]);
  const summary = summarize(daily, today, settings.weekStartsOn);
  return {
    ...summary,
    limits: spendLimits(summary.week, today, settings),
    byCategory,
    recent: recent.map(toTransaction),
    budgets,
    reviewCount: review.needsReview + review.couldntMatch,
  };
}
