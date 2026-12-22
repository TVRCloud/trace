import { Link } from "@tanstack/react-router";
import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { shortDay } from "@trace/shared/dates";
import { signedAmount } from "@trace/shared/money-display";
import type { Transaction } from "@trace/shared/transactions";
import { ArrowLeftRight, Check, Ellipsis } from "lucide-react";
import { CATEGORY_ICON_COMPONENTS } from "@/components/brand/category-token";
import { IconTile } from "@/components/layout/panel";
import { TableCell, TableRow } from "@/components/ui/table";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { transactionTitle } from "@/utils/transaction-title";
import { accountDigits } from "@/utils/account-picker";
import { type ActivityStatus, STATUS_LABELS, activityStatus, timeText } from "../utils/activity";

const CELL = "border-b border-line2/60 py-2.5 group-last/row:border-0";
const STATUS_CLASS: Record<ActivityStatus, string> = { confirmed: "bg-income/10 text-income", review: "bg-amber/10 text-amber", moved: "bg-card2 text-ink2" };

function accountText(a: Account | undefined): string {
  if (!a) return "";
  const digits = accountDigits(a);
  return digits ? `${a.name} •• ${digits}` : a.name;
}

/** One row of the Recent activity table: a checkbox, the payment (icon tile, title, category), its account, date and time, amount, a status chip and a link to its detail. The row waiting for review is highlighted. */
export function ActivityRow({ t, category, accounts, today, timeZone }: { t: Transaction; category?: Category; accounts: Map<string, Account>; today: string; timeZone?: string }) {
  const { mask } = useHideBalance();
  const status = activityStatus(t);
  const title = transactionTitle(t, category);
  const Icon = t.type === "transfer" ? ArrowLeftRight : CATEGORY_ICON_COMPONENTS[category?.icon ?? "tag"];
  const from = accounts.get(t.accountId);
  const to = t.toAccountId ? accounts.get(t.toAccountId) : undefined;
  const sub = t.type === "transfer" ? `${from?.name ?? "Account"} to ${to?.name ?? "account"}` : (category?.name ?? "");
  const rowLabel = `${title}, ${mask(signedAmount(t.type, t.amount, { whole: false }))}`;
  return (
    <TableRow className={cn("group/row border-0 hover:bg-transparent", status === "review" && "bg-well hover:bg-well")}>
      <TableCell className={cn(CELL, "rounded-l-control pl-3")}>
        <div className="flex items-center gap-3">
          <IconTile>
            <Icon strokeWidth={2} />
          </IconTile>
          <span className="min-w-0">
            <span className="block truncate font-bold text-ink">{title}</span>
            <span className="block truncate text-caption2 text-ink2">{sub}</span>
          </span>
        </div>
      </TableCell>
      <TableCell className={cn(CELL, "text-footnote font-semibold whitespace-nowrap text-ink2")}>{accountText(from)}</TableCell>
      <TableCell className={cn(CELL, "whitespace-nowrap")}>
        <span className="block text-footnote font-semibold text-ink">{shortDay(t.localDate, today, { year: true })}</span>
        <span className="block text-caption2 text-ink2">{timeText(t.occurredAt, timeZone)}</span>
      </TableCell>
      <TableCell className={cn(CELL, "tabular font-display font-extrabold whitespace-nowrap", t.type === "income" ? "text-income" : "text-ink")}>{mask(signedAmount(t.type, t.amount))}</TableCell>
      <TableCell className={CELL}>
        <span className={cn("inline-flex items-center gap-1 rounded-full px-2.5 py-1 text-caption2 font-bold whitespace-nowrap", STATUS_CLASS[status])}>
          {status === "confirmed" ? <Check className="size-3" strokeWidth={3} aria-hidden="true" /> : <span aria-hidden="true">•</span>}
          {STATUS_LABELS[status]}
        </span>
      </TableCell>
      <TableCell className={cn(CELL, "w-0 rounded-r-control pr-2 pl-0")}>
        <Link to="/transactions" search={{ open: t.id }} aria-label={`Open ${rowLabel}`} className="grid size-8 place-items-center rounded-sm text-ink3 outline-none hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40 pointer-coarse:size-11">
          <Ellipsis className="size-4" aria-hidden="true" />
        </Link>
      </TableCell>
    </TableRow>
  );
}
