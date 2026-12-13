import { type Account, accountOwes } from "./accounts";
import { addDays } from "./dates";
import type { Paise } from "./money";

// Net worth from the accounts (ADR 0005): the hero's total, its parts and its trend. Split from accounts.ts.

export type NetWorthPart = "cash" | "savings" | "investments" | "other" | "owed";
export const NET_WORTH_PART_LABELS: Record<NetWorthPart, string> = {
  cash: "Cash and bank",
  savings: "Savings",
  investments: "Investments",
  other: "Other assets",
  owed: "Owed",
};

export type NetWorth = { total: Paise; own: Paise; owed: Paise; parts: Record<NetWorthPart, Paise> };

/** Net worth from live (not archived) accounts, split for the hero's bar. Owed is positive. */
export function netWorthOf(accounts: readonly Pick<Account, "type" | "balance" | "archivedAt">[]): NetWorth {
  const parts: Record<NetWorthPart, Paise> = { cash: 0, savings: 0, investments: 0, other: 0, owed: 0 };
  for (const a of accounts) {
    if (a.archivedAt !== null) continue;
    // By type only: a card's debt is owed (a card in credit counts as other money); a bank account below zero just
    // lowers its own part, so the figure still adds up to the sum of every balance.
    if (accountOwes(a)) {
      parts.owed += Math.max(0, -a.balance);
      parts.other += Math.max(0, a.balance);
    } else if (a.type === "bank" || a.type === "cash" || a.type === "wallet") parts.cash += a.balance;
    else if (a.type === "savings") parts.savings += a.balance;
    else if (a.type === "investment") parts.investments += a.balance;
    else parts.other += a.balance;
  }
  const own = parts.cash + parts.savings + parts.investments + parts.other;
  return { total: own - parts.owed, own, owed: parts.owed, parts };
}

/** Net worth ranges for the hero's switch, and how many days each covers (null: all). */
export const NET_WORTH_RANGES = { "1M": 30, "3M": 91, "1Y": 365, All: null } as const;
export type NetWorthRange = keyof typeof NET_WORTH_RANGES;

/**
 * Net worth per day, oldest first, ending today. Built backwards from today's
 * total using each day's net change (the API returns only days with changes).
 * `from` and `to` are local dates (YYYY-MM-DD).
 */
export function netWorthSeries(
  current: Paise,
  deltas: readonly { date: string; delta: Paise }[],
  from: string,
  to: string,
): { date: string; value: Paise }[] {
  const byDate = new Map(deltas.map((d) => [d.date, d.delta]));
  const out: { date: string; value: Paise }[] = [];
  let value = current;
  for (let date = to; date >= from; date = addDays(date, -1)) {
    out.push({ date, value });
    value -= byDate.get(date) ?? 0;
  }
  return out.reverse();
}
