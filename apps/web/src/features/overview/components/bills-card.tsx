import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import type { Account } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { CalendarClock, Plus } from "lucide-react";
import { CardError } from "@/components/feedback/card-error";
import { Skeleton } from "@/components/ui/skeleton";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { recurringQuery } from "@/lib/recurring";
import { dueDayText, dueThisWeek } from "@/lib/recurring-view";

const SHOWN = 3;

/** Three bill rows and the link under them, in their shape (a row is 3.75rem: its 2.25rem tile and 0.75rem of padding each side). */
function BillRowsSkeleton() {
  return (
    <div aria-busy="true" className="flex flex-1 flex-col gap-2.5">
      <span className="sr-only" role="status">
        Loading your bills
      </span>
      {[0, 1, 2].map((i) => (
        <Skeleton key={i} aria-hidden="true" className="h-15 rounded-md" />
      ))}
      <Skeleton aria-hidden="true" className="mt-auto h-5 w-24" />
    </div>
  );
}

/** The whole Bills card while Home's first answer is still on its way, so the right column holds its height. */
export function BillsCardSkeleton() {
  return (
    <section className="flex flex-1 flex-col gap-3 rounded-lg bg-card p-5 ring-1 ring-line2">
      <h2 className="text-headline">Bills, next 7 days</h2>
      <BillRowsSkeleton />
    </section>
  );
}

/**
 * "Bills, next 7 days": what is due today or this week, soonest first (up to three), each with its day, account and
 * amount; "See all bills" opens Bills. With nothing due it says so and offers "Add a bill", so the card is never an empty block.
 */
export function BillsCard({ today, accounts }: { today: string; accounts: Map<string, Account> }) {
  const { mask } = useHideBalance();
  const query = useQuery(recurringQuery);
  const due = dueThisWeek(query.data ?? [], today, 7, 20);
  return (
    <section aria-labelledby="home-bills" className="flex flex-1 flex-col gap-3 rounded-lg bg-card p-5 ring-1 ring-line2">
      <div className="flex items-center justify-between gap-3">
        <h2 id="home-bills" className="text-headline">
          Bills, next 7 days
        </h2>
        {due.length ? <span className="tabular text-caption text-ink2">{due.length}</span> : null}
      </div>
      {query.isPending ? (
        <BillRowsSkeleton />
      ) : query.isError && !query.data ? (
        <CardError error={query.error} what="load your bills" onRetry={() => void query.refetch()} retrying={query.isFetching} />
      ) : due.length ? (
        <>
          <ul className="flex flex-col gap-2.5">
            {due.slice(0, SHOWN).map((s) => (
              <li key={s.id}>
                <Link to="/recurring" className="flex items-center gap-3 rounded-md bg-card2/70 p-3 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
                  <span aria-hidden="true" className="grid size-9 shrink-0 place-items-center rounded-sm bg-hero-plan-end text-hero-plan-link">
                    <CalendarClock className="size-[1.125rem]" strokeWidth={2} />
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-subhead">{s.payee || "Bill"}</span>
                    <span className="block truncate text-footnote text-ink2">{[s.nextDue ? dueDayText(s.nextDue, today) : null, accounts.get(s.accountId)?.name].filter(Boolean).join(" · ")}</span>
                  </span>
                  <span className="tabular text-subhead">{mask(formatMoney(s.amount, { whole: true }))}</span>
                </Link>
              </li>
            ))}
          </ul>
          <Link to="/recurring" className="mt-auto w-fit rounded-sm text-subhead text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
            {due.length > SHOWN ? `See all ${due.length} bills` : "See all bills"}
          </Link>
        </>
      ) : (
        <div className="flex flex-1 flex-col items-start justify-center gap-2">
          <p className="text-body-sm text-ink2">{query.data?.length ? "Nothing is due in the next 7 days." : "Add what repeats, like rent or a subscription, and Trace reminds you before it is due."}</p>
          <Link to="/recurring" className="flex items-center gap-1.5 rounded-sm text-subhead text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
            <Plus className="size-4" aria-hidden="true" />
            Add a bill
          </Link>
        </div>
      )}
    </section>
  );
}
