import type { AccountFormValues, FormErrors } from "@trace/shared/account-form";
import { ACCOUNT_NAME_MAX, ACCOUNT_TYPE_LABELS, type Account } from "@trace/shared/accounts";
import { CardFields } from "./card-fields";
import { ColorPicker } from "./color-picker";
import { FormField } from "./form-field";
import { TypePicker } from "./type-picker";

type Props = {
  values: AccountFormValues;
  errors: FormErrors;
  set: <K extends keyof AccountFormValues>(key: K, value: AccountFormValues[K]) => void;
  editing: boolean;
  /** Other live credit cards, for "same limit as". */
  shareable?: Account[];
};

/** The account form's fields, in the old sheet's order. Each sits in a `data-field` box so errors can focus it. */
export function AccountFormFields({ values, errors, set, editing, shareable = [] }: Props) {
  const isCard = values.type === "credit_card";
  return (
    <div className="flex flex-col gap-6">
      <div data-field="name">
        <FormField
          id="account-name"
          label="Name"
          autoCapitalize="words"
          autoComplete="off"
          placeholder={isCard ? "HDFC Regalia" : "SBI savings"}
          maxLength={ACCOUNT_NAME_MAX}
          value={values.name}
          onChange={(e) => set("name", e.target.value)}
          error={errors.name}
          autoFocus={!editing}
        />
      </div>

      {editing ? (
        <div>
          <p className="text-subhead">Type</p>
          <p className="mt-1 text-body text-ink">{ACCOUNT_TYPE_LABELS[values.type]}</p>
          <p className="text-footnote text-ink2">The type is fixed once an account is created.</p>
        </div>
      ) : (
        <TypePicker value={values.type} onChange={(type) => set("type", type)} />
      )}

      <ColorPicker value={values.color} onChange={(color) => set("color", color)} />

      <div data-field="balance">
        <FormField
          id="account-balance"
          label={isCard ? "Amount owed at the start" : "Starting balance"}
          inputMode="decimal"
          prefix="₹"
          placeholder="0"
          value={values.balance}
          onChange={(e) => set("balance", e.target.value)}
          error={errors.balance}
          hint={
            isCard
              ? "What you owe on the card before the transactions you'll add here."
              : "What's in it before the transactions you'll add here. Your balance updates from them."
          }
        />
      </div>

      {isCard ? (
        <div data-field="lastFour">
          <CardFields values={values} errors={errors} set={set} shareable={shareable} />
        </div>
      ) : (
        <div data-field="matchDigits">
          <FormField
            id="account-match-digits"
            label="Last 4 digits in bank messages"
            inputMode="numeric"
            autoComplete="off"
            placeholder="1234"
            value={values.matchDigits}
            onChange={(e) => set("matchDigits", e.target.value.replace(/[^\d,\s]/g, ""))}
            error={errors.matchDigits}
            hint="Optional. Matches captured messages to this account. Separate several with commas."
          />
        </div>
      )}
    </div>
  );
}
