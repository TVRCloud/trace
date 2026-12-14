import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { signedAmount } from "@trace/shared/money-display";
import type { RecurringSeries } from "@trace/shared/recurring";
import { CategoryToken } from "@/components/brand/category-token";
import { ListRow } from "@/components/layout/list-row";
import { Button } from "@/components/ui/button";
import { autoPostText, scheduleText } from "@/lib/recurring-view";
import { transactionTitle } from "@/utils/transaction-title";
import { blockedText } from "../utils/blocked-text";

/**
 * One series as a `ListRow` of the Bills list: token, who or what and how it repeats (the one place the next date is said),
 * its account on a wide window, the amount at the right (paise), and Add / Skip when it is due (below on a phone).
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
  const blocked = blockedText(series.blocked);
  return (
    <li>
      <ListRow
        leading={<CategoryToken category={category} transfer={series.type === "transfer"} className="size-10" />}
        title={transactionTitle(series, category)}
        subtitle={scheduleText(series, today)}
        meta={account ? <span className="hidden md:inline">{account.name}</span> : undefined}
        amount={{ text: signedAmount(series.type, series.amount), tone: series.type === "income" ? "income" : "ink" }}
        selected={selected}
        onClick={onOpen}
        trailingWraps
        trailing={
          onPost && onSkip ? (
            <div className="flex shrink-0 gap-2">
              <Button variant="ghost" size="sm" disabled={busy} onClick={onSkip}>
                Skip
              </Button>
              <Button size="sm" disabled={busy} onClick={onPost}>
                Add
              </Button>
            </div>
          ) : undefined
        }
      >
        <span className="block truncate text-caption text-ink2">{sending ? "Sending…" : (blocked ?? autoPostText(series))}</span>
      </ListRow>
    </li>
  );
}
