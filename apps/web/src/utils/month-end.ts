import { addMonths } from "@trace/shared/dates";

// The month-end card (research 3.4): early in a new month, ask once whether
// last month's money left over went to savings. Trace records money, it
// doesn't move it, so the action is "Record a transfer".

/** Days into a month the card may still show. */
export const MONTH_END_DAYS = 7;

/** The month to ask about (YYYY-MM), or null: only in the first week of a month, and not after "Not now" for it. */
export function monthEndToAsk(today: string, dismissed: string | null): string | null {
  if (Number(today.slice(8, 10)) > MONTH_END_DAYS) return null;
  const last = addMonths(today.slice(0, 7), -1);
  return dismissed === last ? null : last;
}
