import { addMonths, daysBetween, daysInMonth } from "./dates";
import { isSavingsShuffle, savedBy } from "./money-plan";
import type { Bucket } from "./money-plan-schemas";
import type { Trends, TrendsCategory, TrendsPayee, TrendsPeriod } from "./trends-schemas";

export type { Trends, TrendsCategory, TrendsPayee, TrendsPeriod } from "./trends-schemas";

// Trends (ADR 0036 v2): the arithmetic behind GET /api/insights/trends, pure. The API reads the monthly rollup rows
// and hands them here; the result is the response. No zod here (contract in trends-schemas.ts).

/** How many periods the chart shows. */
export const TRENDS_MONTHS = [6, 12] as const;
export const DEFAULT_TRENDS_MONTHS = 6;
/** Rows in the top payees list. */
export const TRENDS_TOP_PAYEES = 5;

export type TrendsCategoryRow = { month: string; categoryId: string; accountId: string; type: "expense" | "income"; amount: number };
export type TrendsTransferRow = { month: string; accountId: string; toAccountId: string; amount: number };
export type TrendsCategoryInfo = { id: string; parentId: string | null; bucket: Bucket | null };
export type TrendsAccountInfo = { id: string; countsAsSavings: boolean; isCard: boolean };

export type TrendsInput = {
  /** The person's today, YYYY-MM-DD. */
  today: string;
  months: number;
  /** The period to detail; null for the current one. */
  selected: string | null;
  /** The split is on: needs and wants are told apart. */
  split: boolean;
  categoryRows: readonly TrendsCategoryRow[];
  transferRows: readonly TrendsTransferRow[];
  /** Every category, deleted ones too (old rows still point at them). */
  categories: readonly TrendsCategoryInfo[];
  accounts: readonly TrendsAccountInfo[];
  payees: readonly TrendsPayee[];
  firstDate: string | null;
};

/** The period keys shown, oldest first, ending with the month of `today`. */
export function trendsMonths(today: string, months: number): string[] {
  const current = today.slice(0, 7);
  return Array.from({ length: months }, (_, i) => addMonths(current, i - (months - 1)));
}

const sum = (values: readonly number[]) => values.reduce((a, b) => a + b, 0);

/** The Trends response from the rollup rows. A period is a calendar month; every amount is paise. */
export function assembleTrends(input: TrendsInput): Trends {
  const keys = trendsMonths(input.today, input.months);
  const index = new Map(keys.map((k, i) => [k, i]));
  const current = keys[keys.length - 1]!;
  const selected = input.selected ?? current;
  const selectedIndex = index.get(selected) ?? keys.length - 1;
  const infoOf = new Map(input.categories.map((c) => [c.id, c]));
  const accountOf = new Map(input.accounts.map((a) => [a.id, a]));
  const top = (id: string) => infoOf.get(id)?.parentId ?? id;
  // A subcategory inherits its parent's bucket, as in the plan.
  const bucketOf = (id: string): Bucket | null => {
    const c = infoOf.get(id);
    return c?.bucket ?? (c?.parentId ? (infoOf.get(c.parentId)?.bucket ?? null) : null);
  };

  const income = keys.map(() => 0);
  const needs = keys.map(() => 0);
  const wants = keys.map(() => 0);
  const unsorted = keys.map(() => 0);
  const saved = keys.map(() => 0);
  const byCategory = new Map<string, number[]>();

  for (const r of input.categoryRows) {
    const i = index.get(r.month);
    if (i === undefined) continue;
    if (r.type === "income") {
      income[i]! += r.amount;
      continue;
    }
    const bucket = bucketOf(r.categoryId);
    if (bucket === "savings") {
      // Savings-bucket spending is saved, unless it came out of a savings account (already counted when moved in).
      if (!isSavingsShuffle({ bucket, fromSavings: accountOf.get(r.accountId)?.countsAsSavings ?? false })) saved[i]! += r.amount;
      continue;
    }
    if (!input.split) unsorted[i]! += r.amount;
    else if (bucket === "need") needs[i]! += r.amount;
    else if (bucket === "want") wants[i]! += r.amount;
    else unsorted[i]! += r.amount;
    const history = byCategory.get(top(r.categoryId)) ?? keys.map(() => 0);
    history[i]! += r.amount;
    byCategory.set(top(r.categoryId), history);
  }
  for (const r of input.transferRows) {
    const i = index.get(r.month);
    if (i === undefined) continue;
    const from = accountOf.get(r.accountId);
    const to = accountOf.get(r.toAccountId);
    saved[i]! += savedBy({ amount: r.amount, fromSavings: from?.countsAsSavings ?? false, toSavings: to?.countsAsSavings ?? false, toCard: to?.isCard ?? false });
  }

  const periods: TrendsPeriod[] = keys.map((key, i) => {
    const start = `${key}-01`;
    const end = `${key}-${String(daysInMonth(start)).padStart(2, "0")}`;
    const isCurrent = key === current;
    const period: TrendsPeriod = {
      key,
      start,
      end,
      current: isCurrent,
      income: income[i]!,
      refunds: 0,
      spent: { needs: needs[i]!, wants: wants[i]!, unsorted: unsorted[i]! },
      saved: saved[i]!,
      savingsRate: isCurrent || income[i]! <= 0 ? null : Math.round((saved[i]! * 100) / income[i]!),
    };
    if (isCurrent) period.daysLeft = daysBetween(input.today, end);
    return period;
  });

  // The usual: full periods before the selected one, from the month of the first transaction on, none counted as 0.
  const firstMonth = input.firstDate?.slice(0, 7) ?? null;
  const usual: number[] = [];
  for (let i = 0; i < selectedIndex; i++) if (firstMonth !== null && keys[i]! >= firstMonth) usual.push(i);
  const categories: TrendsCategory[] = [...byCategory]
    .map(([categoryId, history]): TrendsCategory => {
      const spent = history[selectedIndex]!;
      const average = usual.length ? Math.round(sum(usual.map((i) => history[i]!)) / usual.length) : null;
      return { categoryId, bucket: input.split ? bucketOf(categoryId) : null, spent, average, change: average === null ? null : spent - average, history };
    })
    .filter((c) => c.history.some((h) => h !== 0))
    .sort((a, b) => b.spent - a.spent || (b.average ?? 0) - (a.average ?? 0) || a.categoryId.localeCompare(b.categoryId));

  return {
    monthStartsOn: 1,
    basis: input.split ? "split" : "plain",
    periods,
    selected: keys[selectedIndex]!,
    categories,
    payees: input.payees.slice(0, TRENDS_TOP_PAYEES).map((p) => ({ name: p.name, count: p.count, amount: p.amount })),
    firstDate: input.firstDate,
    calendarNote: null,
  };
}
