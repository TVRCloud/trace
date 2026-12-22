import type { Transaction } from "@trace/shared/transactions";

export const ACTIVITY_TABS = ["all", "confirmed", "review", "moved"] as const;
export type ActivityTab = (typeof ACTIVITY_TABS)[number];
export const ACTIVITY_TAB_LABELS: Record<ActivityTab, string> = { all: "All", confirmed: "Confirmed", review: "To review", moved: "Moved" };

export type ActivityStatus = "confirmed" | "review" | "moved";

/** A row's status chip: a captured payment not yet confirmed is To review; a transfer is Moved; everything else is Confirmed. */
export function activityStatus(t: Pick<Transaction, "type" | "reviewStatus">): ActivityStatus {
  if (t.reviewStatus === "unreviewed") return "review";
  return t.type === "transfer" ? "moved" : "confirmed";
}

export const STATUS_LABELS: Record<ActivityStatus, string> = { confirmed: "Confirmed", review: "To review", moved: "Moved" };

/** The rows of a tab that match the search text (the name, the category or the account, any case). `texts` gives a row's searchable words. */
export function filterActivity<T extends Pick<Transaction, "type" | "reviewStatus">>(rows: readonly T[], tab: ActivityTab, query: string, texts: (row: T) => readonly (string | null | undefined)[]): T[] {
  const q = query.trim().toLowerCase();
  return rows.filter((row) => {
    if (tab !== "all" && activityStatus(row) !== tab) return false;
    return !q || texts(row).some((t) => t?.toLowerCase().includes(q));
  });
}

/** "1:40 PM" in the person's time zone (the moment the payment happened); the device's zone when the saved one is unknown. */
export function timeText(occurredAt: number, timeZone?: string, locale = "en-IN"): string {
  const options: Intl.DateTimeFormatOptions = { hour: "numeric", minute: "2-digit", hour12: true };
  try {
    return new Intl.DateTimeFormat(locale, { ...options, timeZone }).format(new Date(occurredAt)).toUpperCase();
  } catch {
    // An unknown zone name throws a RangeError: the device's zone is the closest honest answer.
    return new Intl.DateTimeFormat(locale, options).format(new Date(occurredAt)).toUpperCase();
  }
}
