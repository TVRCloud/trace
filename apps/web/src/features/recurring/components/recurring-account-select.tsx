import { type Account, accountOwes } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { NativeSelect } from "@/components/ui/native-select";

/** An account dropdown with balances, for the series form. */
export function RecurringAccountSelect({ id, label, accounts, value, onChange, error }: { id: string; label: string; accounts: Account[]; value: string; onChange: (id: string) => void; error?: string }) {
  return (
    <div>
      <label htmlFor={id} className="text-footnote text-ink2">
        {label}
      </label>
      <NativeSelect id={id} value={value} onChange={(e) => onChange(e.target.value)} aria-invalid={!!error}>
        <option value="" disabled>
          Choose account
        </option>
        {accounts.map((a) => (
          <option key={a.id} value={a.id}>
            {a.name} · {formatMoney(accountOwes(a) ? -a.balance : a.balance, { whole: true })}
          </option>
        ))}
      </NativeSelect>
      {error ? <p role="alert" className="mt-1 text-footnote text-expense">{error}</p> : null}
    </div>
  );
}
