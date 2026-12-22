/**
 * How far Home's header has morphed from its large form into the compact bar, 0 (at rest) to 1 (pinned).
 * The morph runs over `distance` px of scroll, a fixed length (`morphDistance`) that does not depend on the header's
 * spacer height. Bounce overscroll (negative) counts as 0; a missing
 * or zero distance counts as fully morphed.
 */
export function morphProgress(scrollY: number, distance: number): number {
  if (!(distance > 0)) return 1;
  return Math.min(1, Math.max(0, scrollY / distance));
}

/** The scroll length of the morph: 4.5rem, in px for the given root font size. */
export function morphDistance(rootFontPx: number): number {
  return 4.5 * rootFontPx;
}
