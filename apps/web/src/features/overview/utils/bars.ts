import { shortMonth } from "@trace/shared/dates";
import type { Paise } from "@trace/shared/money";

const monthLabel = shortMonth;

/** What a month of the Total spent chart needs from a Trends period. */
export type BarPeriod = { key: string; income: Paise; spent: { needs: Paise; wants: Paise; unsorted: Paise } };

export type Bar = {
  key: string;
  spent: Paise;
  /** What was left of what came in (never below zero). */
  kept: Paise;
  /** The bar's height as a share of the tallest (0 to 100). */
  heightPercent: number;
  /** How much of the bar is the spent part (0 to 100). */
  spentShare: number;
};

export const spentOf = (p: BarPeriod): Paise => p.spent.needs + p.spent.wants + p.spent.unsorted;

const STEPS = [1, 1.2, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10];

/** A round number at or above `value`: 1, 1.2, 1.5, 2, 2.5, 3, 4, 5, 6, 8 times a power of ten. */
export function niceCeiling(value: Paise): Paise {
  if (value <= 0) return 100;
  const power = 10 ** Math.floor(Math.log10(value));
  return (STEPS.find((s) => s * power >= value) ?? 10) * power;
}

/**
 * The bars for the chart: each month's height is spent + kept (its larger of income and spent, so a month that spent
 * more than came in still shows its spending) against the axis top, which is a round number above the tallest month.
 */
export function chartBars(periods: readonly BarPeriod[]): { bars: Bar[]; top: Paise; ticks: Paise[] } {
  const rows = periods.map((p) => {
    const spent = spentOf(p);
    return { key: p.key, spent, kept: Math.max(0, p.income - spent) };
  });
  const top = niceCeiling(Math.max(0, ...rows.map((r) => r.spent + r.kept)));
  return {
    top,
    ticks: [top, (top * 3) / 4, top / 2, top / 4, 0],
    bars: rows.map((r) => {
      const total = r.spent + r.kept;
      return { ...r, heightPercent: total ? (total / top) * 100 : 0, spentShare: total ? (r.spent / total) * 100 : 0 };
    }),
  };
}

/** What was spent in each month from the first payment's month on: a month before it is not a month of nothing. */
export function trackedSpending(periods: readonly (BarPeriod & { end: string })[], firstDate: string | null): Paise[] {
  return periods.filter((p) => firstDate !== null && p.end >= firstDate).map(spentOf);
}

/** The average spent in a month over the months given (rounded to a paisa; 0 for none). */
export function averageSpent(spentByMonth: readonly Paise[]): Paise {
  return spentByMonth.length ? Math.round(spentByMonth.reduce((s, v) => s + v, 0) / spentByMonth.length) : 0;
}


/** "Dec 2026" from "2026-12". */
export const monthYear = (key: string): string => `${monthLabel(key)} ${key.slice(0, 4)}`;

/** "Jul to Dec 2026", or "Jul 2025 to Dec 2026" across a year boundary. */
export function rangeText(keys: readonly string[]): string {
  const first = keys[0];
  const last = keys.at(-1);
  if (!first || !last) return "";
  return first.slice(0, 4) === last.slice(0, 4) ? `${monthLabel(first)} to ${monthYear(last)}` : `${monthYear(first)} to ${monthYear(last)}`;
}

/** Where a bar's tooltip sits so it stays inside the panel: from the first bar's left edge, centred, or to the last bar's right edge. */
export function tooltipAnchor(index: number, count: number): "start" | "center" | "end" {
  if (count > 1 && index === 0) return "start";
  if (count > 1 && index === count - 1) return "end";
  return "center";
}
