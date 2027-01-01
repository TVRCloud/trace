import type { Account } from "@trace/shared/accounts";

/** An account's balance in words: a card that owes reads "₹262 owed", never a minus. `format` takes paise. */
export function accountFigure(account: Pick<Account, "type" | "balance">, format: (paise: number) => string): string {
  return account.type === "credit_card" && account.balance < 0 ? `${format(-account.balance)} owed` : format(account.balance);
}
