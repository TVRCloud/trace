import type { Account } from "@trace/shared/accounts";
import { AccountPicker } from "@/components/pickers/account-picker";

/** An account picker for the series form, with its own error. Archived accounts stay hidden. */
export function RecurringAccountSelect({ id, label, accounts, value, onChange, error, exclude }: { id: string; label: string; accounts: Account[]; value: string; onChange: (id: string) => void; error?: string; exclude?: string }) {
  return (
    <div>
      <label id={`${id}-label`} htmlFor={id} className="text-footnote text-ink2">
        {label}
      </label>
      <AccountPicker id={id} label={label} labelId={`${id}-label`} accounts={accounts} value={value} onChange={onChange} exclude={exclude} invalid={!!error} describedBy={error ? `${id}-error` : undefined} />
      {error ? (
        <p id={`${id}-error`} role="alert" className="mt-1 text-footnote text-expense">
          {error}
        </p>
      ) : null}
    </div>
  );
}
