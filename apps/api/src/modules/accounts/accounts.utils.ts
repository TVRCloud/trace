import type { accountCards, accountMatchDigits, accounts } from "@trace/db";
import type { Account } from "@trace/shared/accounts";

// Pure helpers for the accounts service: turning rows into the API shape.

export type BalanceRow = { id: string | null; delta: number | null; n: number };
type AccountRow = typeof accounts.$inferSelect;
type CardRow = typeof accountCards.$inferSelect;
type DigitsRow = typeof accountMatchDigits.$inferSelect;

/** One account in the API shape: opening balance plus its transactions, card and digits. */
export function toAccount(
  row: AccountRow,
  balances: readonly BalanceRow[],
  cards: readonly CardRow[],
  digits: readonly DigitsRow[],
): Account {
  let delta = 0;
  let used = 0;
  for (const b of balances) {
    if (b.id !== row.id) continue;
    delta += b.delta ?? 0;
    used += b.n;
  }
  const card = row.type === "credit_card" ? cards.find((c) => c.accountId === row.id) : undefined;
  return {
    id: row.id,
    name: row.name,
    type: row.type,
    openingBalance: row.openingBalance,
    balance: row.openingBalance + delta,
    color: row.color ?? null,
    sortOrder: row.sortOrder,
    archivedAt: row.archivedAt ?? null,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    hasTransactions: used > 0,
    card: card
      ? {
          network: card.network ?? null,
          nameOnCard: card.nameOnCard ?? null,
          lastFour: card.lastFour ?? null,
          creditLimit: card.creditLimit ?? null,
          billDay: card.billDay ?? null,
          dueDay: card.dueDay ?? null,
        }
      : null,
    matchDigits: digits
      .filter((d) => d.accountId === row.id)
      .map((d) => d.digits)
      .sort(),
  };
}
