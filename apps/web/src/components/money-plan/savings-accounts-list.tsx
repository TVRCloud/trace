import { ACCOUNT_TYPE_LABELS, type Account } from "@trace/shared/accounts";
import { AccountIcon } from "@/components/brand/account-icon";
import { Switch } from "@/components/ui/switch";

/**
 * "Accounts that count as savings": each savings and investment account with a switch. Money moved into one counts
 * as saved. A salary account is often typed Savings in India, so the hint says when to turn one off.
 */
export function SavingsAccountsList({ accounts, values, onChange }: { accounts: readonly Account[]; values: ReadonlyMap<string, boolean>; onChange: (id: string, on: boolean) => void }) {
  const counted = accounts.filter((a) => values.get(a.id)).length;
  return (
    <section className="flex flex-col gap-2" aria-labelledby="plan-savings-accounts">
      <div className="flex items-baseline gap-2">
        <h3 id="plan-savings-accounts" className="flex-1 text-subhead">
          Accounts that count as savings
        </h3>
        <span className="tabular text-footnote text-ink2">{counted}</span>
      </div>
      <p id="plan-savings-hint" className="text-footnote text-ink2">
        Money you move into these counts as saved. Turn off the account your salary lands in: moving money there isn't saving.
      </p>
      {accounts.length ? (
        <ul className="flex flex-col divide-y divide-line2 rounded-lg bg-card2 px-3">
          {accounts.map((a) => (
            <li key={a.id} className="flex items-center gap-3 py-2.5">
              <AccountIcon account={a} size="sm" />
              <span className="min-w-0 flex-1">
                <span id={`plan-savings-${a.id}`} className="block truncate text-body-sm">
                  {a.name}
                </span>
                <span className="block text-caption text-ink2">{ACCOUNT_TYPE_LABELS[a.type]}</span>
              </span>
              <Switch checked={values.get(a.id) === true} onCheckedChange={(on) => onChange(a.id, on)} aria-labelledby={`plan-savings-${a.id}`} aria-describedby="plan-savings-hint" />
            </li>
          ))}
        </ul>
      ) : (
        <p className="rounded-lg bg-card2 p-3 text-footnote text-ink2">No savings or investment accounts yet. Add one on Accounts, and moving money into it counts as saved.</p>
      )}
    </section>
  );
}
