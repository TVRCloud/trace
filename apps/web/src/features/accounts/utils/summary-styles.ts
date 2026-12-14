/** A summary tile: roomy from `sm`, compact on a phone where three sit in a row. */
export const SUMMARY_TILE = "flex min-w-0 flex-col justify-center gap-1 rounded-lg bg-card p-3 ring-1 ring-line2 sm:gap-1.5 sm:p-5";

/** Columns for a row of `count` tiles: side by side on every width (compact on a phone), never a tall stack. */
export function summaryColumns(count: number): string {
  return count >= 3 ? "grid-cols-3" : count === 2 ? "grid-cols-2" : "grid-cols-1";
}
