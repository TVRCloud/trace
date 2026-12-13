import type { Account } from "@trace/shared/accounts";
import { amountInputValue } from "@trace/shared/money";
import { type TransactionFormValues, emptyTransactionForm } from "@trace/shared/transaction-form";
import type { TransactionType } from "@trace/shared/transactions";

/**
 * What a screen opened New entry for (the shell's NewEntryIntent): a type, the accounts on either side, an amount in
 * paise, and for "Add again" what it was for and its category.
 */
export type EntryPreset = { type?: TransactionType; accountId?: string; toAccountId?: string; amount?: number; categoryId?: string; payee?: string };

type Live = Pick<Account, "id" | "type">;

/**
 * The account money comes from when none is chosen: the one used last, else the first. When paying into an
 * account (`into`, a card's bill), never that account itself, and a bank or savings account before another card.
 */
export function defaultFromAccount(live: readonly Live[], lastId: string | null, into?: string): string {
  if (!into) return live.find((a) => a.id === lastId)?.id ?? live[0]?.id ?? "";
  const pool = live.filter((a) => a.id !== into);
  const isBank = (a: Live) => a.type === "bank" || a.type === "savings";
  const last = pool.find((a) => a.id === lastId);
  return (last && isBank(last) ? last : (pool.find(isBank) ?? last ?? pool[0]))?.id ?? "";
}

/** A blank entry with the preset applied. The from-account stays "" unless preset, so the default fills it once accounts load. */
export function presetEntry(preset: EntryPreset, fallback: string, today?: string): TransactionFormValues {
  const blank = emptyTransactionForm(preset.accountId ?? (preset.toAccountId ? "" : fallback), today);
  const amount = preset.amount !== undefined && preset.amount > 0 ? amountInputValue(preset.amount) : blank.amount;
  return {
    ...blank,
    type: preset.type ?? blank.type,
    toAccountId: preset.toAccountId ?? "",
    amount,
    categoryId: preset.categoryId ?? "",
    payee: preset.payee ?? "",
  };
}
