import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { RecurringSeries } from "@trace/shared/recurring";
import { CategoryToken } from "@/components/brand/category-token";
import { Button } from "@/components/ui/button";
import { autoPostText, scheduleText } from "@/lib/recurring-view";
import { cn } from "@/lib/utils";

/** One series: token, who or what, the amount, when it repeats, and Add / Skip when it is due. */
export function RecurringRow({
  series,
  category,
  today,
  selected,
  busy,
  onOpen,
  onPost,
  onSkip,
}: {
  series: RecurringSeries;
  category: Category | undefined;
  today: string;
  selected: boolean;
  busy: boolean;
  onOpen: () => void;
  onPost?: () => void;
  onSkip?: () => void;
}) {
  const name = series.payee || (series.type === "transfer" ? "Transfer" : (category?.name ?? "Other"));
  const sign = series.type === "expense" ? "−" : series.type === "income" ? "+" : "";
  return (
    <li className={cn("rounded-lg px-3 py-2.5 hover:bg-card2", selected && "bg-card2")}>
      <div className="flex items-center gap-3">
        <CategoryToken category={category} transfer={series.type === "transfer"} className="size-10" />
        <button type="button" onClick={onOpen} aria-label={`Open ${name}`} className="min-w-0 flex-1 text-left outline-none focus-visible:underline">
          <span className="block truncate text-body">{name}</span>
          <span className="block truncate text-footnote text-ink2">{scheduleText(series, today)}</span>
          <span className="block truncate text-caption text-ink2">{autoPostText(series)}</span>
        </button>
        <span className={cn("tabular text-subhead", series.type === "income" ? "text-income" : "text-ink")}>
          {sign}
          {formatMoney(series.amount)}
        </span>
      </div>
      {onPost && onSkip ? (
        <div className="mt-2 flex justify-end gap-2">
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
