/** How many days the net worth trend and the "vs last month" chip look back. */
export const NET_WORTH_DAYS = 30;

export type Sparkline = { line: string; last: { x: number; y: number } };

const fix = (n: number) => +n.toFixed(1);

/**
 * A smooth line through `values` (oldest first) in a `width` by `height` box, with its end point: the net worth trend.
 * Scaled between the lowest and highest value with `pad` of the height kept free top and bottom. Null with fewer than
 * 2 values; a flat series is a flat line in the middle. Decoration only: the words next to it carry the meaning.
 */
export function sparkline(values: readonly number[], width: number, height: number, pad = 0.15): Sparkline | null {
  if (values.length < 2) return null;
  const min = Math.min(...values);
  const max = Math.max(...values);
  const top = height * pad;
  const bottom = height * (1 - pad);
  const points = values.map((v, i) => ({ x: (i / (values.length - 1)) * width, y: max === min ? height / 2 : bottom - ((v - min) / (max - min)) * (bottom - top) }));
  let line = `M ${fix(points[0]!.x)} ${fix(points[0]!.y)}`;
  for (let i = 0; i < points.length - 1; i++) {
    const p0 = points[i - 1] ?? points[i]!;
    const p1 = points[i]!;
    const p2 = points[i + 1]!;
    const p3 = points[i + 2] ?? p2;
    line += ` C ${fix(p1.x + (p2.x - p0.x) / 6)} ${fix(p1.y + (p2.y - p0.y) / 6)} ${fix(p2.x - (p3.x - p1.x) / 6)} ${fix(p2.y - (p3.y - p1.y) / 6)} ${fix(p2.x)} ${fix(p2.y)}`;
  }
  return { line, last: points[points.length - 1]! };
}

/** How far net worth moved over the period: the sum of its daily changes, as a percent of where it started (null from nothing). */
export function netWorthMove(total: number, deltas: readonly { delta: number }[]): { change: number; percent: number | null; direction: "up" | "down" | "flat" } {
  const change = deltas.reduce((s, d) => s + d.delta, 0);
  const start = total - change;
  return { change, percent: start > 0 ? (change / start) * 100 : null, direction: change > 0 ? "up" : change < 0 ? "down" : "flat" };
}
