import type { FormErrors } from "@trace/shared/account-form";
import { institutionById } from "@trace/shared/institutions";
import { type AccountFormState, bankOf, hasBank } from "./bank-fields";

// What sits under "More details" on the account form, and when it has to be open.

const HIDDEN_ERRORS = ["institution", "color", "matchDigits", "network", "nameOnCard", "lastFour", "billDay", "dueDay", "shareLimitWith"] as const;

/** A field under "More details" has an error, so it has to be in view. */
export const hasHiddenError = (errors: FormErrors) => HIDDEN_ERRORS.some((field) => errors[field]);

/** A restored draft holds something the person put under "More details" (a bank guessed from the name is not that). */
export function hiddenFieldsFilled(state: AccountFormState, blank: AccountFormState): boolean {
  return (
    (state.institutionPicked && !blank.institutionPicked) ||
    state.color !== blank.color ||
    state.countsAsSavings !== blank.countsAsSavings ||
    state.network !== blank.network ||
    state.sharesLimit !== blank.sharesLimit ||
    (["matchDigits", "nameOnCard", "lastFour", "billDay", "dueDay"] as const).some((field) => state[field] !== blank[field])
  );
}

/** The closed line: which bank the account will have, and that the name gave it. */
export function bankNote(state: AccountFormState): string | undefined {
  const bank = hasBank(state.type) ? institutionById(bankOf(state, null)) : undefined;
  if (!bank) return undefined;
  return `Bank: ${bank.short}${state.institutionPicked ? "" : ", from the name"}`;
}
