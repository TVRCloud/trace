import { type Account, creditLines } from "@trace/shared/accounts";
import type { Paise } from "@trace/shared/money";
import { netWorthOf } from "@trace/shared/net-worth";

export type AccountsSummary = { own: Paise; owed: Paise; available: Paise | null };

/** The line under the cards: money you have, owed on cards, and credit still available (null when no card has a limit; per limit, not per card). */
export function accountsSummary(accounts: readonly Account[]): AccountsSummary {
  const live = accounts.filter((a) => a.archivedAt === null);
  const worth = netWorthOf(live);
  const lines = creditLines(live).filter((l) => l.limit !== null);
  return { own: worth.own, owed: worth.owed, available: lines.length ? lines.reduce((sum, l) => sum + l.available, 0) : null };
}
