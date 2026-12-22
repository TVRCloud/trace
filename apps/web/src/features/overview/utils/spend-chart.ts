export type SpendChart = {
  /** The cumulative line through every day so far (smooth); empty when there is a single day. */
  line: string;
  /** The same line closed down to the baseline, for the fill. */
  area: string;
  /** Today's point. */
  last: { x: number; y: number };
  /** The plan as a straight line from day 1 to the last day; null without a plan total. */
  plan: { x1: number; y1: number; x2: number; y2: number } | null;
  /** The day labels under the chart (1, 8, 15, 22 and the last day) at their x. */
  ticks: { day: number; x: number }[];
};

const fix = (n: number) => +n.toFixed(1);

/**
 * The month's spending as a drawn chart in a `width` by `height` box. `spent` is each day's spending from the 1st to today;
 * the x axis runs over all `days` of the month, so today sits partway along. The line is cumulative (it only rises), and the
 * plan is the even pace: `planTotal` spread over the month (the same rule as `monthPace`), so the two are comparable at
 * today. Both share one scale, from nothing to whichever is higher. Decoration with a label: the words beside it carry the meaning.
 */
export function spendChart(spent: readonly number[], days: number, planTotal: number | null, width: number, height: number, pad = 0.12): SpendChart | null {
  if (spent.length < 1 || days < 2) return null;
  let sum = 0;
  const cumulative = spent.map((v) => (sum += Math.max(0, v)));
  const plan = planTotal !== null && planTotal > 0 ? planTotal : null;
  const max = Math.max(sum, plan ?? 0, 1);
  const top = height * pad;
  const bottom = height;
  const xOf = (day: number) => ((day - 1) / (days - 1)) * width;
  const yOf = (v: number) => bottom - (v / max) * (bottom - top);
  const points = cumulative.map((v, i) => ({ x: xOf(i + 1), y: yOf(v) }));
  let line = "";
  if (points.length > 1) {
    line = `M ${fix(points[0]!.x)} ${fix(points[0]!.y)}`;
    for (let i = 0; i < points.length - 1; i++) {
      const p0 = points[i - 1] ?? points[i]!;
      const p1 = points[i]!;
      const p2 = points[i + 1]!;
      const p3 = points[i + 2] ?? p2;
      // Catmull-Rom turned into cubic curves; clamped so a flat stretch never dips below the baseline or above the line.
      const c1y = Math.min(bottom, Math.max(top, p1.y + (p2.y - p0.y) / 6));
      const c2y = Math.min(bottom, Math.max(top, p2.y - (p3.y - p1.y) / 6));
      line += ` C ${fix(p1.x + (p2.x - p0.x) / 6)} ${fix(c1y)} ${fix(p2.x - (p3.x - p1.x) / 6)} ${fix(c2y)} ${fix(p2.x)} ${fix(p2.y)}`;
    }
  }
  const first = points[0]!;
  const last = points[points.length - 1]!;
  const area = line ? `${line} L ${fix(last.x)} ${height} L ${fix(first.x)} ${height} Z` : "";
  const ticks = [1, 8, 15, 22, days].filter((d, i, all) => d <= days && all.indexOf(d) === i && (d === days || days - d >= 3)).map((day) => ({ day, x: xOf(day) }));
  return {
    line,
    area,
    last,
    plan: plan ? { x1: 0, y1: fix(yOf(plan / days)), x2: width, y2: fix(yOf(plan)) } : null,
    ticks,
  };
}
