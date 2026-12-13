import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { addDays } from "@trace/shared/dates";
import { CalendarClock, CalendarDays, ListChecks, TriangleAlert } from "lucide-react";
import { dueThisWeek } from "@/lib/recurring-view";
import { recurringQuery } from "@/lib/recurring";
import { settingsQuery } from "@/lib/settings";

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

/** The weekday (0 Sunday) of a YYYY-MM-DD date. */
const weekday = (date: string) => new Date(`${date}T00:00:00Z`).getUTCDay();

/**
 * Home's "Needs you" list (ADR 0037): only rows that are true, hidden when there are none. Payments to review, bills
 * due today or in the next 3 days, and the weekly recap on the first day of the person's week. Finish setup and
 * reconnect have no web signal (the overview does not carry them), so they live on Android only. While a source
 * loads its row is simply absent; a failed bills read says so with Retry rather than hiding what may be due.
 */
export function NeedsYou({ today, reviewCount, billsDue, weekStartsOn }: { today: string; reviewCount: number; billsDue?: number; weekStartsOn?: number }) {
  // The overview carries both figures; the two reads below only run for an answer without them (older API).
  const recurring = useQuery({ ...recurringQuery, enabled: billsDue === undefined });
  const settings = useQuery({ ...settingsQuery, enabled: weekStartsOn === undefined });
  const bills = billsDue ?? dueThisWeek(recurring.data ?? [], today, 3, 20).length;
  const weekStart = weekStartsOn ?? settings.data?.weekStartsOn;
  const recapDay = weekStart !== undefined ? weekday(today) === weekStart : false;
  const billsFailed = billsDue === undefined && recurring.isError && !recurring.data;

  if (!reviewCount && !bills && !recapDay && !billsFailed) return null;
  return (
    <section aria-labelledby="home-needs" className="flex flex-col gap-2">
      <h2 id="home-needs" className="px-1 text-headline">
        Needs you
      </h2>
      <ul className="flex flex-col gap-2">
        {reviewCount ? (
          <li>
            <Link to="/review" className={ROW}>
              <RowBody icon={ListChecks} title={`${plural(reviewCount, "payment", "payments")} to review`} detail="Check what came in from your bank" />
            </Link>
          </li>
        ) : null}
        {bills ? (
          <li>
            <Link to="/recurring" className={ROW}>
              <RowBody icon={CalendarClock} title={`${plural(bills, "bill", "bills")} due soon`} detail="Today or in the next 3 days" />
            </Link>
          </li>
        ) : null}
        {billsFailed ? (
          <li role="alert" className="flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2">
            <TriangleAlert className="size-5 shrink-0 text-ink2" aria-hidden="true" />
            <span className="min-w-0 flex-1 text-footnote text-ink2">Couldn't check your bills.</span>
            <button type="button" onClick={() => void recurring.refetch()} disabled={recurring.isFetching} className="rounded-sm text-subhead text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40 disabled:opacity-50">
              Retry
            </button>
          </li>
        ) : null}
        {recapDay ? (
          <li>
            <Link to="/weekly-review" search={{ week: addDays(today, -7) }} className={ROW}>
              <RowBody icon={CalendarDays} title="Your week is ready" detail="See how last week went" />
            </Link>
          </li>
        ) : null}
      </ul>
    </section>
  );
}

const ROW = "group flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40";

function RowBody({ icon: Icon, title, detail }: { icon: typeof ListChecks; title: string; detail: string }) {
  return (
    <>
      <span className="grid size-10 shrink-0 place-items-center rounded-full bg-card2 text-link group-hover:bg-card" aria-hidden="true">
        <Icon className="size-5" />
      </span>
      <span className="min-w-0 flex-1">
        <span className="block truncate text-headline">{title}</span>
        <span className="block truncate text-footnote text-ink2">{detail}</span>
      </span>
    </>
  );
}
