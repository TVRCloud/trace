/** Unix ms of the first moment of the month `now` is in (local time). */
export function monthStart(now: number): number {
  const d = new Date(now);
  return new Date(d.getFullYear(), d.getMonth(), 1).getTime();
}

/**
 * Messages sent this month, from a newest-first page. When the page ends inside the month and more pages exist, the
 * count is a floor, so `atLeast` says to show "20+" rather than a wrong total.
 */
export function sentThisMonth(items: readonly { createdAt: number }[], now: number, hasMore: boolean): { count: number; atLeast: boolean } {
  const start = monthStart(now);
  const count = items.filter((i) => i.createdAt >= start).length;
  return { count, atLeast: hasMore && count === items.length };
}

/** Totals for the unmatched tile: how many shapes and how many messages they stand for. */
export function unmatchedTotals(formats: readonly { count: number }[]): { shapes: number; messages: number } {
  return { shapes: formats.length, messages: formats.reduce((sum, f) => sum + f.count, 0) };
}
