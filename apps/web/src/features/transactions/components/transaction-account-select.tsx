import { type Account, accountOwes } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { NativeSelect } from "@/components/ui/native-select";

/** One account picker of the transaction form (Account, From or To), with each balance and its own error. */
export function TransactionAccountSelect({ label, accounts, value, onChange, error }: { label: string; accounts: Account[]; value: string; onChange: (id: string) => void; error?: string }) {
  const id = `tx-${label.toLowerCase()}`;
  return (
    <div>
      <label htmlFor={id} className="text-footnote text-ink2">
        {label}
      </label>
      <NativeSelect id={id} value={value} onChange={(e) => onChange(e.target.value)} aria-invalid={!!error} aria-describedby={error ? `${id}-error` : undefined}>
        <option value="" disabled>
          Choose account
        </option>
        {accounts.map((a) => (
          <option key={a.id} value={a.id}>
            {a.name} · {formatMoney(accountOwes(a) ? -a.balance : a.balance, { whole: true })}
          </option>
        ))}
      </NativeSelect>
      {error ? (
        <p id={`${id}-error`} role="alert" className="mt-1 text-footnote text-expense">
          {error}
        </p>
      ) : null}
    </div>
  );
}
