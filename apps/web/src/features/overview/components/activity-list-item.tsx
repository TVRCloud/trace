import { Link } from "@tanstack/react-router";
import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { shortDay } from "@trace/shared/dates";
import { signedAmount } from "@trace/shared/money-display";
import type { Transaction } from "@trace/shared/transactions";
import { ArrowLeftRight } from "lucide-react";
import { CATEGORY_ICON_COMPONENTS } from "@/components/brand/category-token";
import { IconTile } from "@/components/layout/panel";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { transactionTitle } from "@/utils/transaction-title";
import { type ActivityStatus, STATUS_LABELS, activityStatus } from "../utils/activity";

const DOT: Record<ActivityStatus, string> = { confirmed: "bg-income", review: "bg-amber", moved: "bg-ink3" };

/** One payment of Recent activity on a phone (the table starts at `sm`): icon, name with category and account, amount with date and a status dot. The whole row opens the payment. */
export function ActivityListItem({ t, category, accounts, today }: { t: Transaction; category?: Category; accounts: Map<string, Account>; today: string }) {
  const { mask } = useHideBalance();
  const status = activityStatus(t);
  const title = transactionTitle(t, category);
  const Icon = t.type === "transfer" ? ArrowLeftRight : CATEGORY_ICON_COMPONENTS[category?.icon ?? "tag"];
  const from = accounts.get(t.accountId);
  const to = t.toAccountId ? accounts.get(t.toAccountId) : undefined;
  const sub = t.type === "transfer" ? `${from?.name ?? "Account"} to ${to?.name ?? "account"}` : [category?.name, from?.name].filter(Boolean).join(" · ");
  return (
    <li className="border-b border-line2/60 last:border-0">
      <Link to="/transactions" search={{ open: t.id }} className={cn("flex items-center gap-3 rounded-control px-1 py-3 outline-none focus-visible:ring-3 focus-visible:ring-ring/40", status === "review" && "bg-well")}>
        <IconTile>
          <Icon strokeWidth={2} />
        </IconTile>
        <span className="min-w-0 flex-1">
          <span className="block truncate text-footnote font-bold text-ink">{title}</span>
          <span className="block truncate text-caption2 text-ink2">{sub}</span>
        </span>
        <span className="shrink-0 text-right">
          <span className={cn("tabular block font-display text-footnote font-extrabold", t.type === "income" ? "text-income" : "text-ink")}>{mask(signedAmount(t.type, t.amount))}</span>
          <span className="flex items-center justify-end gap-1.5 text-caption2 text-ink2">
            {shortDay(t.localDate, today, { year: false })}
            <span aria-hidden="true" className={cn("size-1.5 rounded-full", DOT[status])} />
            <span className="sr-only">{STATUS_LABELS[status]}</span>
          </span>
        </span>
      </Link>
    </li>
  );
}
