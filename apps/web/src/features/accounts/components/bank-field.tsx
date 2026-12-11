import type { AccountType } from "@trace/shared/accounts";
import type { InstitutionId } from "@trace/shared/institutions";
import { BankPicker } from "./bank-picker";

/**
 * "Bank" on the account form: optional, guessed from the name until the person picks one (or "None or other").
 * The bank shows beside the account in every picker and decides which cards can share a credit limit.
 */
export function BankField({ bank, picked, type, error, onPick }: { bank: InstitutionId | null; picked: boolean; type: AccountType; error?: string; onPick: (institution: InstitutionId | null) => void }) {
  const guessed = !picked && bank !== null;
  const hint = guessed
    ? "Guessed from the name. Change it if it's wrong."
    : type === "credit_card"
      ? "Optional. Shown next to the card, and only cards of one bank can share a limit."
      : "Optional. Shown next to the account so you can tell it apart.";
  const describedBy = error ? "account-bank-error" : "account-bank-hint";
  return (
    <div data-field="institution" className="flex flex-col gap-1.5">
      <span id="account-bank-label" className="text-subhead text-ink">
        Bank
      </span>
      <BankPicker id="account-bank" labelId="account-bank-label" value={bank} picked={picked} onChange={onPick} describedBy={describedBy} invalid={!!error} />
      {error ? (
        <p id="account-bank-error" role="alert" className="text-footnote text-expense">
          {error}
        </p>
      ) : (
        <p id="account-bank-hint" className="text-footnote text-ink2">
          {hint}
        </p>
      )}
    </div>
  );
}
