import type { Paise } from "@trace/shared/money";

export type DonutInput = { id: string; name: string; value: Paise };
export type DonutSlice = { key: string; name: string; value: Paise; percent: number; color: string; other: boolean };

/** Slice colours in order: ember, light ember, ink, the Wants violet; "Other" is the quiet chart grey. All tokens. */
export const DONUT_COLORS = ["var(--t-hero)", "var(--t-ember-start)", "var(--t-ink)", "var(--t-want)"] as const;
export const DONUT_OTHER_COLOR = "var(--t-chart-other)";

/**
 * The biggest `max` categories and one "Other" for the rest, biggest first, with whole percents that add up to 100
 * (largest remainder). Empty and zero rows are dropped; nothing spent gives no slices.
 */
export function donutSlices(items: readonly DonutInput[], max = DONUT_COLORS.length, otherName = "Other"): DonutSlice[] {
  const rows = items.filter((i) => i.value > 0).sort((a, b) => b.value - a.value);
  const total = rows.reduce((s, r) => s + r.value, 0);
  if (total === 0) return [];
  const head = rows.length > max + 1 ? rows.slice(0, max) : rows.slice(0, max + (rows.length === max + 1 ? 1 : 0));
  const rest = rows.slice(head.length);
  const parts = [...head.map((r) => ({ key: r.id, name: r.name, value: r.value, other: false })), ...(rest.length ? [{ key: "other", name: otherName, value: rest.reduce((s, r) => s + r.value, 0), other: true }] : [])];
  const exact = parts.map((p) => (p.value / total) * 100);
  const percents = exact.map(Math.floor);
  let left = 100 - percents.reduce((s, p) => s + p, 0);
  [...exact.keys()]
    .sort((a, b) => exact[b]! - Math.floor(exact[b]!) - (exact[a]! - Math.floor(exact[a]!)))
    .forEach((i) => {
      if (left > 0) {
        percents[i]! += 1;
        left -= 1;
      }
    });
  return parts.map((p, i) => ({ ...p, percent: percents[i]!, color: p.other || i >= DONUT_COLORS.length ? DONUT_OTHER_COLOR : DONUT_COLORS[i]! }));
}

export type DonutArc = { key: string; dash: number; gap: number; offset: number };

/** Stroke arcs for a ring of circumference `circumference`: each slice's dash, the rest as gap, and its offset; `gapSize` of space between slices (not for a single slice). */
export function donutArcs(slices: readonly Pick<DonutSlice, "key" | "value">[], circumference: number, gapSize = 3): DonutArc[] {
  const total = slices.reduce((s, x) => s + x.value, 0);
  if (total === 0) return [];
  const gap = slices.length > 1 ? gapSize : 0;
  let used = 0;
  return slices.map((s) => {
    const length = (s.value / total) * circumference;
    const arc = { key: s.key, dash: Math.max(0, length - gap), gap: circumference - Math.max(0, length - gap), offset: -used };
    used += length;
    return arc;
  });
}

/** The chart's words for a screen reader: "Rent 33%, Groceries 18%, Other 49%". */
export function donutLabel(slices: readonly DonutSlice[]): string {
  return slices.map((s) => `${s.name} ${s.percent}%`).join(", ");
}
