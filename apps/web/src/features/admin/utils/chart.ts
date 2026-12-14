/** One day in a chart: its date (YYYY-MM-DD) and one value per series (bottom to top when stacked). */
export type DayPoint = { date: string; values: readonly number[] };

/** The slot each day takes in the chart's viewBox, and its height. The SVG stretches to fill its box. */
export const SLOT = 10;
export const HEIGHT = 100;

/** Round up to a tidy ceiling (1, 2, 5 times a power of ten), so the tallest bar never touches the top edge. At least 1. */
export function niceCeil(value: number): number {
  if (!(value > 0)) return 1;
  const power = 10 ** Math.floor(Math.log10(value));
  const lead = value / power;
  const step = lead <= 1 ? 1 : lead <= 2 ? 2 : lead <= 5 ? 5 : 10;
  return step * power;
}

export type BarSegment = { series: number; y: number; height: number; value: number };
export type Bar = { date: string; x: number; width: number; total: number; segments: BarSegment[] };

/** Position every day's (stacked) bar in the viewBox: x by slot, heights scaled to the nice ceiling of the tallest day. */
export function layoutDays(points: readonly DayPoint[], height = HEIGHT): { bars: Bar[]; ceiling: number } {
  const totals = points.map((p) => p.values.reduce((a, b) => a + b, 0));
  const ceiling = niceCeil(Math.max(0, ...totals));
  const bars = points.map((p, i) => {
    let top = height;
    const segments = p.values.map((value, series) => {
      const h = (value / ceiling) * height;
      top -= h;
      return { series, y: top, height: h, value };
    });
    return { date: p.date, x: i * SLOT + SLOT * 0.15, width: SLOT * 0.7, total: totals[i] ?? 0, segments };
  });
  return { bars, ceiling };
}

/** "14 Dec" for a YYYY-MM-DD date (read as a calendar day, never shifted by the time zone). */
export function dayLabel(date: string): string {
  const [y, m, d] = date.split("-").map(Number);
  if (!y || !m || !d) return date;
  return new Intl.DateTimeFormat("en-IN", { day: "numeric", month: "short" }).format(new Date(y, m - 1, d));
}

/** The sum of every value of one series (or of all when `series` is left out). */
export function sumDays(points: readonly DayPoint[], series?: number): number {
  return points.reduce((sum, p) => sum + (series === undefined ? p.values.reduce((a, b) => a + b, 0) : (p.values[series] ?? 0)), 0);
}

/** One sentence that says what the chart shows, for screen readers: the period, the total and the busiest day. */
export function chartSummary(points: readonly DayPoint[], noun: string): string {
  if (points.length === 0) return `No ${noun} in this period.`;
  const totals = points.map((p) => p.values.reduce((a, b) => a + b, 0));
  const total = totals.reduce((a, b) => a + b, 0);
  if (total === 0) return `No ${noun} from ${dayLabel(points[0]!.date)} to ${dayLabel(points.at(-1)!.date)}.`;
  const peak = totals.indexOf(Math.max(...totals));
  return `${total.toLocaleString("en-IN")} ${noun} from ${dayLabel(points[0]!.date)} to ${dayLabel(points.at(-1)!.date)}; the most was ${totals[peak]!.toLocaleString("en-IN")} on ${dayLabel(points[peak]!.date)}.`;
}
