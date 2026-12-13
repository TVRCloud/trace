import type { TrendsPeriod } from "../api/trends-api";

/** Chart units: each period gets a slot this wide and the chart is this tall; the SVG stretches to fit. */
export const SLOT = 100;
export const CHART_HEIGHT = 100;
const BAR_WIDTH = 56;

export type SegmentKind = "needs" | "wants" | "unsorted" | "saved" | "spent";
export type Segment = { kind: SegmentKind; y: number; height: number };
export type Bar = { key: string; x: number; width: number; segments: Segment[]; incomeY: number | null; total: number; top: number; height: number };

/** The segments of one bar from the bottom up: needs, wants, not sorted, then saved on top (spent as one when `plain`). */
function stack(p: TrendsPeriod, plain: boolean): { kind: SegmentKind; amount: number }[] {
  const { needs, wants, unsorted } = p.spent;
  const spent = plain ? [{ kind: "spent" as const, amount: needs + wants + unsorted }] : [{ kind: "needs" as const, amount: needs }, { kind: "wants" as const, amount: wants }, { kind: "unsorted" as const, amount: unsorted }];
  // A segment never draws below zero (a refund can make a bucket negative); the table still shows the real figure.
  return [...spent, { kind: "saved" as const, amount: p.saved }].map((s) => ({ ...s, amount: Math.max(0, s.amount) }));
}

/** The tallest bar or income in the set: what the full chart height stands for. Never 0, so an empty chart draws flat. */
export function chartMax(periods: readonly TrendsPeriod[], plain = false): number {
  let max = 0;
  for (const p of periods) {
    max = Math.max(max, p.income, stack(p, plain).reduce((sum, s) => sum + s.amount, 0));
  }
  return max || 1;
}

/** Bars in chart units: x and width in slots, y measured down from the top, with the income tick's height. */
export function layoutBars(periods: readonly TrendsPeriod[], plain = false): Bar[] {
  const max = chartMax(periods, plain);
  return periods.map((p, i) => {
    let top = CHART_HEIGHT;
    let total = 0;
    const segments = stack(p, plain)
      .filter((s) => s.amount > 0)
      .map((s) => {
        const height = (s.amount / max) * CHART_HEIGHT;
        top -= height;
        total += s.amount;
        return { kind: s.kind, y: top, height };
      });
    return {
      key: p.key,
      x: i * SLOT + (SLOT - BAR_WIDTH) / 2,
      width: BAR_WIDTH,
      segments,
      incomeY: p.income > 0 ? CHART_HEIGHT - (p.income / max) * CHART_HEIGHT : null,
      total,
      top,
      height: CHART_HEIGHT - top,
    };
  });
}
