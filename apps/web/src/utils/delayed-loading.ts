/** Wait before any loading indicator appears (states.md section 2). */
export const LOADING_DELAY_MS = 300;
/** Once shown, an indicator stays at least this long. */
export const LOADING_MIN_MS = 500;

/**
 * What the indicator does next: `show` after `waitMs`, or nothing to do when
 * `waitMs` is null. `shownAt` is when it appeared (null while hidden).
 */
export function nextLoadingState({
  loading,
  shownAt,
  now,
  delayMs = LOADING_DELAY_MS,
  minMs = LOADING_MIN_MS,
}: {
  loading: boolean;
  shownAt: number | null;
  now: number;
  delayMs?: number;
  minMs?: number;
}): { show: boolean; waitMs: number | null } {
  if (loading) return shownAt === null ? { show: true, waitMs: delayMs } : { show: true, waitMs: null };
  if (shownAt === null) return { show: false, waitMs: null };
  return { show: false, waitMs: Math.max(0, minMs - (now - shownAt)) };
}
