import { type FormErrors, cardStartOwed, switchBalanceMode, typesAvailable } from "@trace/shared/account-form";
import { type AccountFormState, toFormValues } from "../utils/bank-fields";
import { cardStartPreview } from "../utils/card-start-preview";
import { FormField } from "./form-field";

type Props = {
  values: AccountFormState;
  errors: FormErrors;
  set: <K extends keyof AccountFormState>(key: K, value: AccountFormState[K]) => void;
  /** The card already has entries: the field is its opening balance then, not what it owes today. */
  hasTransactions: boolean;
};

/**
 * A credit card's starting figure: what is owed today (stored below zero), or, behind a switch, the available
 * credit, from which owed = limit − available. A live line under it says what will be saved: "₹0 owed · ₹30,000
 * available". The switch is off on a shared limit (the line's other cards use it too) and once the card has entries.
 */
export function CardStartField({ values, errors, set, hasTransactions }: Props) {
  const sharing = values.sharesLimit && values.shareLimitWith !== "";
  const available = typesAvailable(values);
  const start = cardStartOwed(toFormValues(values));
  const typed = values.balance.trim() || values.creditLimit.trim();
  const preview = "error" in start || !typed ? null : cardStartPreview(start.owed, sharing ? null : start.limit);
  const canSwitch = !hasTransactions;

  const switchTo = (toAvailable: boolean) => {
    const next = switchBalanceMode(values, toAvailable ? "available" : "owed");
    set("balanceMode", next.balanceMode);
    set("balance", next.balance);
  };

  return (
    <div className="flex flex-col gap-2">
      <FormField
        id="account-balance"
        label={hasTransactions ? "Amount owed at the start" : available ? "Available to spend now" : "Amount you owe now"}
        inputMode="decimal"
        prefix="₹"
        placeholder="0"
        value={values.balance}
        onChange={(e) => set("balance", e.target.value)}
        error={errors.balance}
        hint={
          hasTransactions
            ? "What you owed on the card before the entries here. What you owe now updates from them."
            : available
              ? "What the card says you can still spend. You owe the limit less this."
              : "What's on your card today, not your limit or available credit."
        }
      />
      {preview ? (
        <p className="tabular text-footnote text-ink2" aria-live="polite">
          {preview}
        </p>
      ) : null}
      {canSwitch ? (
        <label className="flex cursor-pointer items-center justify-between gap-3 has-disabled:cursor-not-allowed">
          <span>
            <span className="block text-body-sm">I know my available credit instead</span>
            {sharing ? <span className="block text-caption text-ink2">Not on a shared limit: the other cards use it too, so enter what you owe on this card.</span> : null}
          </span>
          <input
            type="checkbox"
            role="switch"
            checked={available}
            disabled={sharing && !available}
            onChange={(e) => switchTo(e.target.checked)}
            className="size-5 shrink-0 accent-[var(--t-link)] disabled:opacity-50"
          />
        </label>
      ) : null}
    </div>
  );
}

