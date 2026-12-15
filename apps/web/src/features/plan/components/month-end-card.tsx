import { PiggyBank } from "lucide-react";
import { Card } from "@/components/layout/card";
import { Button } from "@/components/ui/button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { monthEndText } from "@trace/shared/plan-text";

/**
 * The first week of a month, when last month ended with money left: did it go to savings? Trace records money, it
 * doesn't move it, so the action records a transfer (New entry, preset) and "Not now" hides it for that month.
 * One slim row across the page, not a card in a column.
 */
export function MonthEndCard({ month, left, onRecord, onDismiss }: { month: string; left: number; onRecord: () => void; onDismiss: () => void }) {
  const { mask } = useHideBalance();
  return (
    <Card className="flex-row flex-wrap items-center gap-x-4 gap-y-3" aria-labelledby="plan-month-end">
      <span className="grid size-10 shrink-0 place-items-center rounded-full bg-card2 text-link" aria-hidden="true">
        <PiggyBank className="size-5" />
      </span>
      <h2 id="plan-month-end" className="tabular min-w-0 flex-1 basis-60 text-title3">
        {mask(monthEndText(month, left))}
      </h2>
      <div className="flex flex-wrap gap-2">
        <Button onClick={onRecord}>Record a transfer</Button>
        <Button variant="ghost" onClick={onDismiss}>
          Not now
        </Button>
      </div>
    </Card>
  );
}
