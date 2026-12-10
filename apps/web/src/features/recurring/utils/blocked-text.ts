import type { RecurringBlocked } from "@trace/shared/recurring";

const REASON: Record<RecurringBlocked, string> = {
  account: "its account is archived",
  category: "its category was deleted",
  failed: "the last try failed",
};

/** Why a series stopped adding itself (the cron's `blocked`), or null when it is fine. Tapping Add still works. */
export function blockedText(blocked: RecurringBlocked | null | undefined): string | null {
  return blocked ? `Stopped adding itself: ${REASON[blocked]}` : null;
}
