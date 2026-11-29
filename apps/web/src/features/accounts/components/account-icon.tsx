import { type Account, type AccountType, accountColor } from "@trace/shared/accounts";
import { Banknote, CreditCard, Landmark, type LucideIcon, PiggyBank, TrendingUp, Wallet } from "lucide-react";
import { cn } from "@/lib/utils";

/** One icon per account type (the old app's accountIcon). */
export const ACCOUNT_ICONS: Record<AccountType, LucideIcon> = {
  bank: Landmark,
  cash: Banknote,
  wallet: Wallet,
  savings: PiggyBank,
  investment: TrendingUp,
  credit_card: CreditCard,
};

/** The round tinted icon at the start of an account row: white glyph on the account's colour. */
export function AccountIcon({ account, className }: { account: Pick<Account, "type" | "color">; className?: string }) {
  const Icon = ACCOUNT_ICONS[account.type];
  return (
    <span
      aria-hidden="true"
      className={cn("grid size-10 shrink-0 place-items-center rounded-full text-white", className)}
      style={{ backgroundColor: `var(--t-row-${accountColor(account)})` }}
    >
      <Icon className="size-5" strokeWidth={2.2} />
    </span>
  );
}
