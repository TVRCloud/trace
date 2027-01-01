import type { FormErrors } from "@trace/shared/account-form";
import type { Account } from "@trace/shared/accounts";
import { type AccountFormState, shareQuestion } from "../utils/bank-fields";
import { FormField } from "./form-field";

/** The card's limit, beside what is owed. On a shared line it is the line's one limit (ShareLimitField sets it). */
export function CardLimitField({
  values,
  errors,
  set,
  accounts,
  selfId,
}: {
  values: AccountFormState;
  errors: FormErrors;
  set: <K extends keyof AccountFormState>(key: K, value: AccountFormState[K]) => void;
  accounts: readonly Account[];
  selfId: string | null;
}) {
  const question = shareQuestion(values, accounts, selfId);
  const sharing = values.sharesLimit && values.shareLimitWith !== "";
  const partner = question.partners.find((c) => c.id === values.shareLimitWith);
  return (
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
  );
}
