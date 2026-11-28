// Pure helpers for the tour's drawings. Marked as worklets so Reanimated can
// run them on the UI thread; they're plain functions everywhere else.

export function clamp01(x: number): number {
  "worklet";
  return Math.min(1, Math.max(0, x));
}

/** SVG path for a circular arc from `start` (radians) sweeping `sweep` radians clockwise. */
export function arcPath(cx: number, cy: number, r: number, start: number, sweep: number): string {
  "worklet";
  const x1 = cx + r * Math.cos(start);
  const y1 = cy + r * Math.sin(start);
  const x2 = cx + r * Math.cos(start + sweep);
  const y2 = cy + r * Math.sin(start + sweep);
  return `M ${x1} ${y1} A ${r} ${r} 0 ${sweep > Math.PI ? 1 : 0} 1 ${x2} ${y2}`;
}
