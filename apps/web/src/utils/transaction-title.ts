import type { Category } from "@trace/shared/categories";
import type { Transaction } from "@trace/shared/transactions";

/** A transaction's title in every list (old LedgerRow): what it was for, else the category, else "Moved" ("Other" with neither). */
export function transactionTitle(t: Pick<Transaction, "payee" | "type">, category?: Pick<Category, "name">): string {
  return t.payee || (t.type === "transfer" ? "Moved" : (category?.name ?? "Other"));
}
