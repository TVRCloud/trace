import { type Account, type AccountType, defaultCountsAsSavings } from "@trace/shared/accounts";

// "Counts as savings" on the account form (ADR 0036): money moved into the account counts as saved in the plan.
// The form's value is undefined until touched (and in drafts from before it), meaning "as it is".

/** Accounts that can hold savings show the switch: bank, savings and investment. Not cash, wallets or cards. */
export function showsSavingsSwitch(type: AccountType): boolean {
  return type === "bank" || type === "savings" || type === "investment";
}

/** What the switch shows: the form's value, else the saved account's, else a new account's default for its type. */
export function savingsSwitchValue(value: boolean | undefined, type: AccountType, saved: Pick<Account, "countsAsSavings"> | null): boolean {
  if (value !== undefined) return value;
  // A new account left alone gets the API's default (investment accounts only).
  return saved ? saved.countsAsSavings === true : defaultCountsAsSavings(type);
}

/** The field to send: only when touched and, for an edit, different from what is saved; never for a type without the switch. */
export function savingsInput(value: boolean | undefined, type: AccountType, saved: Pick<Account, "countsAsSavings"> | null): { countsAsSavings: boolean } | null {
  if (value === undefined || !showsSavingsSwitch(type)) return null;
  if (saved && (saved.countsAsSavings === true) === value) return null;
  return { countsAsSavings: value };
}
