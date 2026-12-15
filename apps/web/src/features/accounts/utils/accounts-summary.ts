import { type Account, creditLines, lineBalances } from "@trace/shared/accounts";
import { daysUntilDay } from "./card-dates";

export type AccountsFacts = {
  /** Live accounts that hold money (everything but cards). */
  moneyAccounts: number;
  /** Live credit cards. */
  cards: number;
  /** Days until the soonest due date among cards that owe something; null when none owes or no due day is set. */
  nextDueInDays: number | null;
  /** Whole percent of the credit limits in use, across lines that have a limit; null when no line has one. */
  limitUsedPercent: number | null;
};

/** The small facts the summary tiles state under their figures, from the accounts list already loaded. */
export function accountsFacts(accounts: readonly Account[], today: string): AccountsFacts {
  const live = accounts.filter((a) => a.archivedAt === null);
  const cards = live.filter((a) => a.type === "credit_card");
  // A card is due only when its line owes (owed follows the line, ADR 0028).
  const balances = lineBalances(cards);
  const dues = cards.filter((c) => (balances.get(c.card?.creditLineId ?? c.id) ?? 0) < 0 && c.card?.dueDay).map((c) => daysUntilDay(c.card!.dueDay!, today));
  const limited = creditLines(accounts).filter((l) => l.limit !== null);
  const limit = limited.reduce((sum, l) => sum + (l.limit ?? 0), 0);
  const used = limited.reduce((sum, l) => sum + l.used, 0);
  return {
    moneyAccounts: live.length - cards.length,
    cards: cards.length,
    nextDueInDays: dues.length ? Math.min(...dues) : null,
    limitUsedPercent: limit > 0 ? Math.round((used / limit) * 100) : null,
  };
}
