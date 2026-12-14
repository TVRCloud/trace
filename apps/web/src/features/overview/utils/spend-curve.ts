export type Curve = { line: string; area: string; last: { x: number; y: number } };

/**
 * The month's spending so far as a drawn curve (cumulative, so it only rises): a smooth line and the area under it in a
 * `width` by `height` box, with the line's end point. Null with fewer than 3 days or nothing spent: a single day is not a curve.
 * Purely decoration (the hero's words carry the meaning).
 */
export function spendCurve(days: readonly { spent: number }[], width: number, height: number, pad = 0.12): Curve | null {
  if (days.length < 3) return null;
  let total = 0;
  const cumulative = days.map((d) => (total += Math.max(0, d.spent)));
  if (total <= 0) return null;
  const top = height * pad;
  const bottom = height * (1 - pad * 0.6);
  const points = cumulative.map((v, i) => ({ x: (i / (cumulative.length - 1)) * width, y: bottom - (v / total) * (bottom - top) }));
  // Smooth through the points with Catmull-Rom turned into cubic curves.
  let line = `M ${fix(points[0]!.x)} ${fix(points[0]!.y)}`;
  for (let i = 0; i < points.length - 1; i++) {
    const p0 = points[i - 1] ?? points[i]!;
    const p1 = points[i]!;
    const p2 = points[i + 1]!;
    const p3 = points[i + 2] ?? p2;
    line += ` C ${fix(p1.x + (p2.x - p0.x) / 6)} ${fix(p1.y + (p2.y - p0.y) / 6)} ${fix(p2.x - (p3.x - p1.x) / 6)} ${fix(p2.y - (p3.y - p1.y) / 6)} ${fix(p2.x)} ${fix(p2.y)}`;
  }
  const last = points[points.length - 1]!;
  return { line, area: `${line} L ${fix(last.x)} ${height} L ${fix(points[0]!.x)} ${height} Z`, last };
}

const fix = (n: number) => +n.toFixed(1);
