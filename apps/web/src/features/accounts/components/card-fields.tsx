import type { FormErrors } from "@trace/shared/account-form";
import { type Account, CARD_NETWORKS, CARD_NETWORK_LABELS, type CardNetwork } from "@trace/shared/accounts";
import { amountInputValue } from "@trace/shared/money";
import { RadioGroup as RadioGroupPrimitive } from "radix-ui";
import { useRef } from "react";
import { NativeSelect } from "@/components/ui/native-select";
import { cn } from "@/lib/utils";
import { type AccountFormState, shareQuestion } from "../utils/bank-fields";
import { FormField } from "./form-field";
import { ShareLimitField } from "./share-limit-field";

type Props = {
  values: AccountFormState;
  errors: FormErrors;
  set: <K extends keyof AccountFormState>(key: K, value: AccountFormState[K]) => void;
  /** Every account the person has: the cards this one may share a limit with come from it. */
  accounts: readonly Account[];
  /** The card being edited, null for a new one. */
  selfId: string | null;
};

const digitsOnly = (text: string, max: number) => text.replace(/\D/g, "").slice(0, max);

/** Credit card details (old sheet's "Card" group): network, name on card, last 4, limit, bill and due day. */
export function CardFields({ values, errors, set, accounts, selfId }: Props) {
  const question = shareQuestion(values, accounts, selfId);
  const sharing = values.sharesLimit && values.shareLimitWith !== "";
  const partner = question.partners.find((c) => c.id === values.shareLimitWith);
  // What the person typed for a limit of the card's own, so going back to "its own limit" restores it.
  const ownLimit = useRef(values.creditLimit);
  const choose = (id: string) => {
    if (!sharing) ownLimit.current = values.creditLimit;
    set("shareLimitWith", id);
    const target = question.partners.find((c) => c.id === id);
    // Joining a limit shows that limit; going back brings the card's own back.
    if (target?.card?.creditLimit) set("creditLimit", amountInputValue(target.card.creditLimit));
    if (!id) {
      // Back to a limit of its own: what it had before joining, else (a saved pair) the shared line's limit.
      set("creditLimit", ownLimit.current || values.creditLimit);
      set("billTogether", false);
    }
  };
  // A no goes back to the card's own limit; a yes with one card to pick picks it.
  const answer = (yes: boolean) => {
    set("sharesLimit", yes);
    if (!yes) {
      if (values.shareLimitWith) choose("");
    } else if (question.partners.length === 1) choose(question.partners[0]!.id);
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
      {/* Radix radio group: one tab stop, arrow keys and Home/End move and choose; a click on the chosen one clears it. */}
      <RadioGroupPrimitive.Root
        aria-label="Network"
        orientation="horizontal"
        value={values.network ?? ""}
        onValueChange={(next) => set("network", next as CardNetwork)}
        className="flex flex-wrap gap-2"
      >
        {CARD_NETWORKS.map((network) => {
          const selected = values.network === network;
          return (
            <RadioGroupPrimitive.Item
              key={network}
              value={network}
              onClick={() => {
                if (selected) set("network", null);
              }}
              className={cn(
                "h-9 rounded-full px-4 text-footnote font-semibold outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
                selected ? "bg-primary text-primary-foreground" : "bg-card2 text-ink hover:bg-line2",
              )}
            >
              {CARD_NETWORK_LABELS[network]}
            </RadioGroupPrimitive.Item>
          );
        })}
      </RadioGroupPrimitive.Root>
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
      {question.show ? (
        <ShareLimitField
          shares={values.sharesLimit}
          partnerId={values.shareLimitWith}
          partners={question.partners}
          bankHint={question.bankHint}
          error={errors.shareLimitWith}
          onAnswer={answer}
          onChoose={choose}
        />
      ) : null}
      <FormField
        id="account-card-limit"
        label={sharing ? "Shared credit limit" : question.show ? "Limit of this card" : "Credit limit"}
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
