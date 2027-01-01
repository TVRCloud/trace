import type { FormErrors } from "@trace/shared/account-form";
import { ACCOUNT_NAME_MAX, ACCOUNT_TYPE_LABELS, type Account } from "@trace/shared/accounts";
import type { InstitutionId } from "@trace/shared/institutions";
import { Disclosure } from "@/components/ui/disclosure";
import { type AccountFormState, bankOf, hasBank } from "../utils/bank-fields";
import { showsSavingsSwitch } from "../utils/counts-as-savings";
import { bankNote, hasHiddenError } from "../utils/more-details";
import { BankField } from "./bank-field";
import { CardFields } from "./card-fields";
import { CardLimitField } from "./card-limit-field";
import { CardStartField } from "./card-start-field";
import { ColorPicker } from "./color-picker";
import { CountsAsSavingsField } from "./counts-as-savings-field";
import { FormField } from "./form-field";
import { TypePicker } from "./type-picker";

type Props = {
  values: AccountFormState;
  errors: FormErrors;
  set: <K extends keyof AccountFormState>(key: K, value: AccountFormState[K]) => void;
  /** A new name, which also guesses the bank until one is picked. */
  rename: (name: string) => void;
  pickBank: (institution: InstitutionId | null) => void;
  editing: boolean;
  /** Every account the person has: the cards this one may share a limit with come from it. */
  accounts: readonly Account[];
  /** The account being edited, null for a new one. */
  selfId: string | null;
  /** The account being edited already has entries (a card's starting figure is then its opening balance). */
  hasTransactions?: boolean;
  /** "More details" starts open: an account being edited, or a draft that filled something in it. */
  moreOpen: boolean;
};

/**
 * The account form's fields: type, name and balance (a card also its limit), then the rest under "More details".
 * Each sits in a `data-field` box so errors can focus it.
 */
export function AccountFormFields({ values, errors, set, rename, pickBank, editing, accounts, selfId, hasTransactions = false, moreOpen }: Props) {
  const isCard = values.type === "credit_card";
  const self = accounts.find((a) => a.id === selfId);
  return (
    <div className="flex flex-col gap-6">
      {editing ? (
        <div>
          <p className="text-subhead">Type</p>
          <p className="mt-1 text-body text-ink">{ACCOUNT_TYPE_LABELS[values.type]}</p>
          <p className="text-footnote text-ink2">The type is fixed once an account is created.</p>
        </div>
      ) : (
        <TypePicker value={values.type} onChange={(type) => set("type", type)} error={errors.type} />
      )}

      <div data-field="name">
        <FormField
          id="account-name"
          label="Name"
          autoCapitalize="words"
          autoComplete="off"
          placeholder={isCard ? "HDFC Regalia" : "SBI savings"}
          maxLength={ACCOUNT_NAME_MAX}
          value={values.name}
          onChange={(e) => rename(e.target.value)}
          error={errors.name}
          autoFocus={!editing}
        />
      </div>

      <div data-field="balance">
        {isCard ? (
          <CardStartField values={values} errors={errors} set={set} hasTransactions={hasTransactions} />
        ) : (
          <FormField
            id="account-balance"
            label="Starting balance"
            inputMode="decimal"
            prefix="₹"
            placeholder="0"
            value={values.balance}
            onChange={(e) => set("balance", e.target.value)}
            error={errors.balance}
            hint="What's in it before the transactions you'll add here. Your balance updates from them."
          />
        )}
      </div>

      {isCard ? (
        <div data-field="creditLimit">
          <CardLimitField values={values} errors={errors} set={set} accounts={accounts} selfId={selfId} />
        </div>
      ) : null}

      <Disclosure label="More details" note={bankNote(values)} defaultOpen={moreOpen} forceOpen={hasHiddenError(errors)}>
        {hasBank(values.type) ? <BankField bank={bankOf(values, self)} picked={values.institutionPicked} type={values.type} error={errors.institution} onPick={pickBank} /> : null}

        <ColorPicker value={values.color} type={values.type} onChange={(color) => set("color", color)} error={errors.color} />

        {isCard ? (
          <div data-field="lastFour">
            <CardFields values={values} errors={errors} set={set} accounts={accounts} selfId={selfId} />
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
              hint="Optional. Bank messages with these digits go to this account. Separate several with commas."
            />
          </div>
        )}

        {showsSavingsSwitch(values.type) ? <CountsAsSavingsField value={values.countsAsSavings} type={values.type} saved={self ?? null} onChange={(on) => set("countsAsSavings", on)} /> : null}
      </Disclosure>
    </div>
  );
}
