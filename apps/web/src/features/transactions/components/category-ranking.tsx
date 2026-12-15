import { formatMoney } from "@trace/shared/money";
import { Meter } from "@/components/ui/meter";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import type { RankedCategory } from "../utils/month-aside";

/**
 * "Where it went": the month's top categories as a ranked list, each with a colour dot, its name, its amount and a
 * thin bar against the biggest. A live category is a button that sets the page's Category filter (pressed while it
 * is the filter); "N more" says what the rest add up to.
 */
export function CategoryRanking({
  top,
  more,
  moreSpent,
  selectedId,
  onPick,
}: {
  top: RankedCategory[];
  more: number;
  moreSpent: number;
  selectedId: string;
  onPick: (id: string) => void;
}) {
  const { mask } = useHideBalance();
  const max = top[0]?.spent ?? 0;
  return (
    <ul className="flex flex-col gap-0.5">
      {top.map((c) => {
        const body = (
          <>
            <span className="flex items-baseline justify-between gap-3">
              <span className="flex min-w-0 items-center gap-2 text-callout text-ink">
                <span aria-hidden="true" className="size-2 shrink-0 rounded-full" style={{ backgroundColor: `var(--t-row-${c.color})` }} />
                <span className="truncate">{c.name}</span>
              </span>
              <span className="tabular shrink-0 text-callout text-ink2">{mask(formatMoney(c.spent, { whole: true }))}</span>
            </span>
            <Meter label={`${c.name} against the biggest category`} value={c.spent} max={max} size="sm" color={`var(--t-row-${c.color})`} className="mt-1.5" valueText={mask(formatMoney(c.spent, { whole: true }))} />
          </>
        );
        const row = "block w-full rounded-md px-2 py-1.5 text-left";
        return (
          <li key={c.id}>
            {c.archived ? (
              <div className={row}>{body}</div>
            ) : (
              <button type="button" aria-pressed={c.id === selectedId} onClick={() => onPick(c.id === selectedId ? "" : c.id)} className={cn(row, "outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40", c.id === selectedId && "bg-card2")}>
                {body}
              </button>
            )}
          </li>
        );
      })}
      {more > 0 ? (
        <li className="flex items-baseline justify-between gap-3 px-2 pt-1 text-footnote text-ink2">
          <span>{more} more</span>
          <span className="tabular">{mask(formatMoney(moreSpent, { whole: true }))}</span>
        </li>
      ) : null}
    </ul>
  );
}
