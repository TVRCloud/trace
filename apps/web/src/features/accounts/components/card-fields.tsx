import type { AccountFormValues, FormErrors } from "@trace/shared/account-form";
import { type Account, CARD_NETWORKS, CARD_NETWORK_LABELS } from "@trace/shared/accounts";
import { amountInputValue } from "@trace/shared/money";
import { useRef } from "react";
import { NativeSelect } from "@/components/ui/native-select";
import { cn } from "@/lib/utils";
import { FormField } from "./form-field";

type Props = {
  values: AccountFormValues;
  errors: FormErrors;
  set: <K extends keyof AccountFormValues>(key: K, value: AccountFormValues[K]) => void;
  /** The person's other live credit cards: the ones this card could share its limit with. */
  shareable: Account[];
};

const digitsOnly = (text: string, max: number) => text.replace(/\D/g, "").slice(0, max);

/** Credit card details (old sheet's "Card" group): network, name on card, last 4, limit, bill and due day. */
export function CardFields({ values, errors, set, shareable }: Props) {
  const sharing = values.shareLimitWith !== "";
  const partner = shareable.find((c) => c.id === values.shareLimitWith);
  // What the person typed for a limit of the card's own, so going back to "its own limit" restores it.
  const ownLimit = useRef(sharing ? "" : values.creditLimit);
  const choose = (id: string) => {
    if (!sharing) ownLimit.current = values.creditLimit;
    set("shareLimitWith", id);
    const target = shareable.find((c) => c.id === id);
    // Joining a limit shows that limit; going back brings the card's own back.
    if (target?.card?.creditLimit) set("creditLimit", amountInputValue(target.card.creditLimit));
    if (!id) {
      set("creditLimit", ownLimit.current);
      set("billTogether", false);
    }
  };
  // One bill with the other card: start from the bill and due day that card has.
  const chooseBill = (together: boolean) => {
    set("billTogether", together);
    const days = partner?.card;
    if (together && days) {
      if (!values.billDay && days.billDay) set("billDay", String(days.billDay));
      if (!values.dueDay && days.dueDay) set("dueDay", String(days.dueDay));
    }
  };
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
      {shareable.length ? (
        <div data-field="shareLimitWith" className="flex flex-col gap-1.5">
          <label htmlFor="account-card-share" className="text-footnote text-ink2">
            Credit limit
          </label>
          <NativeSelect
            id="account-card-share"
            value={values.shareLimitWith}
            onChange={(e) => choose(e.target.value)}
            aria-invalid={!!errors.shareLimitWith}
            aria-describedby={errors.shareLimitWith ? "account-card-share-error" : undefined}
          >
            <option value="">This card has its own limit</option>
            {shareable.map((c) => (
              <option key={c.id} value={c.id}>
                Same limit as {c.name}
              </option>
            ))}
          </NativeSelect>
          {errors.shareLimitWith ? (
            <p id="account-card-share-error" role="alert" className="text-footnote text-expense">
              {errors.shareLimitWith}
            </p>
          ) : null}
        </div>
      ) : null}
      <FormField
        id="account-card-limit"
        label={sharing ? "Shared credit limit" : shareable.length ? "Limit of this card" : "Credit limit"}
        inputMode="decimal"
        prefix="₹"
        placeholder="150000"
        value={values.creditLimit}
        onChange={(e) => set("creditLimit", e.target.value)}
        error={errors.creditLimit}
        hint={sharing ? `One limit for this card and ${partner?.name ?? "the card it shares with"}. Changing it here changes it for both.` : undefined}
      />
      {sharing ? (
        <div className="flex flex-col gap-1.5">
          <label htmlFor="account-card-bill" className="text-footnote text-ink2">
            Bill
          </label>
          <NativeSelect id="account-card-bill" value={values.billTogether ? "together" : "own"} onChange={(e) => chooseBill(e.target.value === "together")}>
            <option value="own">This card has its own bill</option>
            <option value="together">One bill with {partner?.name ?? "the other card"}</option>
          </NativeSelect>
        </div>
      ) : null}
      <div className="grid grid-cols-2 gap-3">
        <FormField
          id="account-card-bill-day"
          label={values.billTogether ? "Shared bill day" : "Bill day"}
          inputMode="numeric"
          placeholder="5"
          value={values.billDay}
          onChange={(e) => set("billDay", digitsOnly(e.target.value, 2))}
          error={errors.billDay}
        />
        <FormField
          id="account-card-due-day"
          label={values.billTogether ? "Shared due day" : "Due day"}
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
