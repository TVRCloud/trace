import { AccountIcon } from "@/components/brand/account-icon";
import { type PickerAccount, accountMeta, pickerBalance } from "@/utils/account-picker";
import { cn } from "@/lib/utils";

/**
 * Who an account is, at a glance: its type icon in its colour, the name, "HDFC · •• 4321" under it, and the
 * balance on the right. The same in the picker's rows and its closed trigger, so the choice reads the same.
 */
export function AccountIdentity({ account, balance = true, compact = false }: { account: PickerAccount; balance?: boolean; compact?: boolean }) {
  const meta = accountMeta(account);
  return (
    <span className="flex min-w-0 flex-1 items-center gap-3">
      <AccountIcon account={account} size="sm" className={cn(compact && "size-6 [&_svg]:size-3.5")} />
      <span className="flex min-w-0 flex-1 flex-col">
        <span className={cn("truncate text-ink", compact ? "text-footnote font-semibold" : "text-body")}>{account.name}</span>
        {meta && !compact ? <span className="truncate text-footnote text-ink2 tabular">{meta}</span> : null}
      </span>
      {balance ? <span className="shrink-0 text-body-sm text-ink2 tabular">{pickerBalance(account)}</span> : null}
    </span>
  );
}
