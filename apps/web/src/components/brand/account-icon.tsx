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

/** The round tinted icon at the start of an account row: white glyph on the account's colour. `sm` sits in pickers. */
export function AccountIcon({ account, size = "md", className }: { account: Pick<Account, "type" | "color">; size?: "md" | "sm"; className?: string }) {
  const Icon = ACCOUNT_ICONS[account.type];
  return (
    <span
      aria-hidden="true"
      className={cn("grid shrink-0 place-items-center rounded-full text-white", size === "md" ? "size-10" : "size-8", className)}
      style={{ backgroundColor: `var(--t-row-${accountColor(account)})` }}
    >
      <Icon className={size === "md" ? "size-5" : "size-4"} strokeWidth={2.2} />
    </span>
  );
}
