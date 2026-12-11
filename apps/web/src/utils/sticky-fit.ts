/**
 * Where a sticky panel's top counts from when sizing it to the window: never above its sticky offset (it is stuck),
 * and never lower than half the window, so a panel pushed far down by a tall header still keeps a usable height.
 * The panel's height is then the window minus this and the same gap at the bottom, so its whole content can be
 * reached by its own scroll before the page has scrolled at all.
 */
export function stickyFitTop(rectTop: number, stickyTop: number, viewportHeight: number): number {
  return Math.round(Math.min(Math.max(rectTop, stickyTop), Math.max(stickyTop, viewportHeight / 2)));
}
