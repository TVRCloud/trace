import { PiggyBank } from "lucide-react";
import { Button } from "@/components/ui/button";
import { monthEndText } from "@trace/shared/plan-text";

/**
 * The first week of a month, when last month ended with money left: did it go to savings? Trace records money, it
 * doesn't move it, so the action records a transfer (New entry, preset) and "Not now" hides it for that month.
 */
export function MonthEndCard({ month, left, onRecord, onDismiss }: { month: string; left: number; onRecord: () => void; onDismiss: () => void }) {
  return (
    <section className="flex flex-col gap-3 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="plan-month-end">
      <div className="flex items-start gap-3">
        <span className="grid size-10 shrink-0 place-items-center rounded-full bg-card2 text-link" aria-hidden="true">
          <PiggyBank className="size-5" />
        </span>
        <h2 id="plan-month-end" className="tabular text-body">
          {monthEndText(month, left)}
        </h2>
      </div>
      <div className="flex flex-wrap gap-2">
        <Button onClick={onRecord}>Record a transfer</Button>
        <Button variant="ghost" onClick={onDismiss}>
          Not now
        </Button>
      </div>
    </section>
  );
}
