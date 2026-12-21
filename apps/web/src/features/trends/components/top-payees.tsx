import { formatMoney } from "@trace/shared/money";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { useHideBalance } from "@/hooks/use-hide-balance";
import type { Trends } from "../api/trends-api";

/** The five payees you paid most in the selected month: name, how many payments, the total. The rows share the card's height, so it matches the chart beside it. */
export function TopPayees({ payees, heading }: { payees: Trends["payees"]; heading: string }) {
  const { mask } = useHideBalance();
  return (
    <Card aria-labelledby="trends-payees" className="flex-1">
      <CardHeader id="trends-payees" title="Top places you paid" meta={heading} />
      {payees.length === 0 ? (
        <p className="my-auto py-6 text-center text-body-sm text-ink2">No payments in this period.</p>
      ) : (
        <ol className="flex flex-1 flex-col">
          {payees.map((p, i) => (
            <li key={p.name} className="flex min-h-14 flex-1 items-center gap-3 border-t border-line2 first:border-t-0">
              <span aria-hidden="true" className="tabular grid size-7 shrink-0 place-items-center rounded-full bg-card2 text-footnote text-ink2">
                {i + 1}
              </span>
              <span className="min-w-0 flex-1">
                <span className="block truncate text-subhead">{p.name}</span>
                <span className="block text-footnote text-ink2">{p.count === 1 ? "1 payment" : `${p.count} payments`}</span>
              </span>
              <span className="tabular text-subhead">{mask(formatMoney(p.amount, { whole: true }))}</span>
            </li>
          ))}
        </ol>
      )}
    </Card>
  );
}
