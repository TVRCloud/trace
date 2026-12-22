/**
 * How far Home's header has morphed from its large form into the compact bar, 0 (at rest) to 1 (pinned).
 * The header slides up one pixel per pixel scrolled until it sticks, so the morph runs over `distance`: the scroll
 * offset at which the sticky header reaches its pinned position. Bounce overscroll (negative) counts as 0; a missing
 * or zero distance counts as fully morphed.
 */
export function morphProgress(scrollY: number, distance: number): number {
  if (!(distance > 0)) return 1;
  return Math.min(1, Math.max(0, scrollY / distance));
}
