import type { Account, AccountType } from "@trace/shared/accounts";
import { Switch } from "@/components/ui/switch";
import { savingsSwitchValue } from "../utils/counts-as-savings";

/**
 * "Counts as savings" (ADR 0036): money moved into this account counts as saved in your plan. The hint says when to
 * turn it off, since in India the salary account is usually typed Savings.
 */
export function CountsAsSavingsField({ value, type, saved, onChange }: { value: boolean | undefined; type: AccountType; saved: Account | null; onChange: (on: boolean) => void }) {
  const on = savingsSwitchValue(value, type, saved);
  return (
    <div className="flex items-start gap-3 rounded-lg bg-card2 p-4">
      <div className="min-w-0 flex-1">
        <span id="account-savings-label" className="block text-body">
          Counts as savings
        </span>
        <p id="account-savings-hint" className="text-footnote text-ink2">
          {on ? "Money you move in counts as saved in your plan." : "Off: moving money in isn't counted as saving."} Turn it off for the account your salary lands in.
        </p>
      </div>
      <Switch checked={on} onCheckedChange={onChange} aria-labelledby="account-savings-label" aria-describedby="account-savings-hint" />
    </div>
  );
}
