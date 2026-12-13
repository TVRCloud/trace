import { formatMoney } from "@trace/shared/money";
import type { Trends } from "../api/trends-api";

/** The five payees you paid most in the selected month: name, how many payments, the total. */
export function TopPayees({ payees, heading }: { payees: Trends["payees"]; heading: string }) {
  return (
    <section aria-labelledby="trends-payees" className="rounded-xl bg-card p-5 ring-1 ring-line2">
      <h2 id="trends-payees" className="text-headline">
        Top payees
      </h2>
      <p className="mt-0.5 text-footnote text-ink2">{heading}</p>
      {payees.length === 0 ? (
        <p className="mt-4 text-body-sm text-ink2">No payees in this month yet.</p>
      ) : (
        <ol className="mt-3 flex flex-col">
          {payees.map((p) => (
            <li key={p.name} className="flex items-center gap-3 border-t border-line2 py-3 first:border-t-0">
              <span className="min-w-0 flex-1">
                <span className="block truncate text-body-sm">{p.name}</span>
                <span className="block text-footnote text-ink2">{p.count === 1 ? "1 payment" : `${p.count} payments`}</span>
              </span>
              <span className="tabular text-body-sm">{formatMoney(p.amount, { whole: true })}</span>
            </li>
          ))}
        </ol>
      )}
    </section>
  );
}
