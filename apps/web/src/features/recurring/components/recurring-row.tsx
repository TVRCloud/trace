import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { RecurringSeries } from "@trace/shared/recurring";
import { CategoryToken } from "@/components/brand/category-token";
import { Button } from "@/components/ui/button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { autoPostText, scheduleText } from "@/lib/recurring-view";
import { cn } from "@/lib/utils";
import { blockedText } from "../utils/blocked-text";

/**
 * One series as a row of the Bills list: token, who or what and how it repeats (the one place the next date is said),
 * its account on a wide window, the amount always at the right, and Add / Skip when it is due (below on a phone).
 */
export function RecurringRow({
  series,
  category,
  account,
  today,
  selected,
  busy,
  sending = false,
  onOpen,
  onPost,
  onSkip,
}: {
  series: RecurringSeries;
  category: Category | undefined;
  account: Account | undefined;
  today: string;
  selected: boolean;
  busy: boolean;
  /** An edit waits for the connection (issue #56). */
  sending?: boolean;
  onOpen: () => void;
  onPost?: () => void;
  onSkip?: () => void;
}) {
  const { mask } = useHideBalance();
  const name = series.payee || (series.type === "transfer" ? "Transfer" : (category?.name ?? "Other"));
  const blocked = blockedText(series.blocked);
  const sign = series.type === "expense" ? "−" : series.type === "income" ? "+" : "";
  return (
    <li className={cn("flex flex-wrap items-center gap-x-3 gap-y-2 rounded-md px-3 py-2.5 hover:bg-card2", selected && "bg-card2")}>
      <div className="flex min-w-0 flex-1 basis-[min(100%,18rem)] items-center gap-3">
        <button type="button" onClick={onOpen} aria-label={`Open ${name}`} className="flex min-w-0 flex-1 items-center gap-3 rounded-sm text-left outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
          <CategoryToken category={category} transfer={series.type === "transfer"} className="size-10 shrink-0" />
          <span className="min-w-0 flex-1">
            <span className="block truncate text-subhead">{name}</span>
            <span className="block truncate text-footnote text-ink2">{scheduleText(series, today)}</span>
            <span className="block truncate text-caption text-ink2">{sending ? "Sending…" : (blocked ?? autoPostText(series))}</span>
          </span>
          <span className="hidden min-w-0 basis-36 truncate text-footnote text-ink2 md:block">{account?.name ?? ""}</span>
        </button>
        <span className={cn("tabular shrink-0 text-right text-subhead", series.type === "income" ? "text-income" : "text-ink")}>{mask(`${sign}${formatMoney(series.amount)}`)}</span>
      </div>
      {onPost && onSkip ? (
        <div className="flex shrink-0 gap-2">
          <Button variant="ghost" size="sm" disabled={busy} onClick={onSkip}>
            Skip
          </Button>
          <Button size="sm" disabled={busy} onClick={onPost}>
            Add
          </Button>
        </div>
      ) : null}
    </li>
  );
}
