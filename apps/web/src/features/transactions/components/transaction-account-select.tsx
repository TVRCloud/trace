import type { Account } from "@trace/shared/accounts";
import { AccountPicker } from "@/components/pickers/account-picker";

/** One account picker of the transaction form (Account, From or To), with its own error. Archived accounts stay hidden. */
export function TransactionAccountSelect({ label, accounts, value, onChange, error, exclude, className }: { label: string; accounts: Account[]; value: string; onChange: (id: string) => void; error?: string; exclude?: string; className?: string }) {
  const id = `tx-${label.toLowerCase()}`;
  return (
    <div>
      <label id={`${id}-label`} htmlFor={id} className="text-footnote text-ink2">
        {label}
      </label>
      <AccountPicker id={id} label={label} labelId={`${id}-label`} accounts={accounts} value={value} onChange={onChange} exclude={exclude} className={className} invalid={!!error} describedBy={error ? `${id}-error` : undefined} />
      {error ? (
        <p id={`${id}-error`} role="alert" className="mt-1 text-footnote text-expense">
          {error}
        </p>
      ) : null}
    </div>
  );
}
