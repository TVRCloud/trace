import type { Account } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";

/**
 * What a card in the strip shows. A credit card shows what is owed as a plain figure with "owed" (never a minus
 * sign, and never "−₹0" for a paid-off card), or "in credit" when paid beyond the bill. Other accounts show their
 * balance, with a minus only when it really is below zero.
 */
export function stripBalance(a: Pick<Account, "type" | "balance">): { amount: string; note: string | null } {
  if (a.type !== "credit_card") return { amount: formatMoney(a.balance, { whole: true }), note: null };
  const amount = formatMoney(Math.abs(a.balance), { whole: true });
  if (Math.round(a.balance / 100) === 0) return { amount: formatMoney(0, { whole: true }), note: null };
  return { amount, note: a.balance < 0 ? "owed" : "in credit" };
}
