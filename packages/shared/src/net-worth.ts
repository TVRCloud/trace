import { type Account, accountOwes, lineBalances } from "./accounts";
import { addDays } from "./dates";
import { type Paise, wholeOrSmall } from "./money";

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

/** Net worth from live (not archived) accounts, split for the hero's bar. Owed is positive. Sums of each account's shown figure. */
export function netWorthOf(accounts: readonly (Pick<Account, "type" | "balance" | "archivedAt"> & { id?: string; card?: Pick<NonNullable<Account["card"]>, "creditLineId"> | null })[]): NetWorth {
  const parts: Record<NetWorthPart, Paise> = { cash: 0, savings: 0, investments: 0, other: 0, owed: 0 };
  const live = accounts.filter((a) => a.archivedAt === null);
  // Owed follows the credit line (ADR 0028): cards on one limit net against each other, so a bill paid from one card
  // is not "owed" on the other and "in credit" on the first. A line owing counts as owed, in credit as other money.
  for (const balance of lineBalances(live).values()) {
    parts.owed += wholeOrSmall(Math.max(0, -balance));
    parts.other += wholeOrSmall(Math.max(0, balance));
  }
  for (const a of live) {
    // By type only; a bank account below zero just lowers its own part, so the figure still adds up to the sum of every balance.
    // Every figure is what its row shows (`wholeOrSmall`), so the legend and the total add up (Android `netWorthShown`).
    if (accountOwes(a)) continue;
    const shown = wholeOrSmall(a.balance);
    if (a.type === "bank" || a.type === "cash" || a.type === "wallet") parts.cash += shown;
    else if (a.type === "savings") parts.savings += shown;
    else if (a.type === "investment") parts.investments += shown;
    else parts.other += shown;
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
