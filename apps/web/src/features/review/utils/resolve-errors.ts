import type { ErrorIssue } from "@/lib/api-error";

/** The fields of a Review resolve row that can carry their own error; anything else shows under the row. */
export type ResolveField = "amount" | "accountId" | "toAccountId" | "categoryId";
export type ResolveErrors = Partial<Record<ResolveField | "form", string>>;

const FIELDS: readonly string[] = ["amount", "accountId", "toAccountId", "categoryId"];

/** A 400's issues at their fields, one per field (the first wins); issues on other paths go to `form`. */
export function resolveErrors(issues: readonly ErrorIssue[]): ResolveErrors {
  const errors: ResolveErrors = {};
  for (const issue of issues) {
    const key = (FIELDS.includes(issue.path) ? issue.path : "form") as ResolveField | "form";
    errors[key] ??= issue.message;
  }
  return errors;
}

/**
 * The account a card bill was paid from: never a card (the API refuses one). The message's account when it is not a
 * card, else the first bank or savings account, else any other non-card account.
 */
export function billFromAccount(live: readonly { id: string; type: string }[], messageAccountId: string | null): string {
  const pool = live.filter((a) => a.type !== "credit_card");
  const isBank = (a: { type: string }) => a.type === "bank" || a.type === "savings";
  return (pool.find((a) => a.id === messageAccountId) ?? pool.find(isBank) ?? pool[0])?.id ?? "";
}

/**
 * The card a bill paid: the one the person picked, else the one the message's digits suggest (when it is a live
 * card), else none: never a silent first card, so a wrong card never gets the message's digits.
 */
export function billCard(cards: readonly { id: string }[], suggested: string | null, picked: string): string {
  if (picked) return picked;
  return cards.some((a) => a.id === suggested) ? suggested! : "";
}
