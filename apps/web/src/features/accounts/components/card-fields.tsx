import type { AccountFormValues, FormErrors } from "@trace/shared/account-form";
import { CARD_NETWORKS, CARD_NETWORK_LABELS } from "@trace/shared/accounts";
import { cn } from "@/lib/utils";
import { FormField } from "./form-field";

type Props = {
  values: AccountFormValues;
  errors: FormErrors;
  set: <K extends keyof AccountFormValues>(key: K, value: AccountFormValues[K]) => void;
};

const digitsOnly = (text: string, max: number) => text.replace(/\D/g, "").slice(0, max);

/** Credit card details (old sheet's "Card" group): network, name on card, last 4, limit, bill and due day. */
export function CardFields({ values, errors, set }: Props) {
  return (
    <fieldset className="flex flex-col gap-4">
      <legend className="mb-2 text-subhead">Card</legend>
      <div role="radiogroup" aria-label="Network" className="flex flex-wrap gap-2">
        {CARD_NETWORKS.map((network) => {
          const selected = values.network === network;
          return (
            <button
              key={network}
              type="button"
              role="radio"
              aria-checked={selected}
              onClick={() => set("network", selected ? null : network)}
              className={cn(
                "h-9 rounded-full px-4 text-footnote font-semibold outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
                selected ? "bg-primary text-primary-foreground" : "bg-card2 text-ink hover:bg-line2",
              )}
            >
              {CARD_NETWORK_LABELS[network]}
            </button>
          );
        })}
      </div>
      <FormField
        id="account-card-name"
        label="Name on card"
        autoComplete="cc-name"
        value={values.nameOnCard}
        maxLength={60}
        onChange={(e) => set("nameOnCard", e.target.value)}
        error={errors.nameOnCard}
      />
      <FormField
        id="account-card-last-four"
        label="Last 4 digits"
        inputMode="numeric"
        autoComplete="off"
        placeholder="1234"
        value={values.lastFour}
        onChange={(e) => set("lastFour", digitsOnly(e.target.value, 4))}
        error={errors.lastFour}
        hint="Matches bank messages to this card."
      />
      <FormField
        id="account-card-limit"
        label="Credit limit"
        inputMode="decimal"
        prefix="₹"
        placeholder="150000"
        value={values.creditLimit}
        onChange={(e) => set("creditLimit", e.target.value)}
        error={errors.creditLimit}
      />
      <div className="grid grid-cols-2 gap-3">
        <FormField
          id="account-card-bill-day"
          label="Bill day"
          inputMode="numeric"
          placeholder="5"
          value={values.billDay}
          onChange={(e) => set("billDay", digitsOnly(e.target.value, 2))}
          error={errors.billDay}
        />
        <FormField
          id="account-card-due-day"
          label="Due day"
          inputMode="numeric"
          placeholder="25"
          value={values.dueDay}
          onChange={(e) => set("dueDay", digitsOnly(e.target.value, 2))}
          error={errors.dueDay}
        />
      </div>
    </fieldset>
  );
}
