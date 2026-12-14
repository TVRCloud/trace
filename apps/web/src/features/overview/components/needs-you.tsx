import { useQuery } from "@tanstack/react-query";
import { addDays } from "@trace/shared/dates";
import { CalendarClock, CalendarDays, CircleCheck, ListChecks, TriangleAlert } from "lucide-react";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { ListRow } from "@/components/layout/list-row";
import { RowIcon } from "@/components/layout/row-icon";
import { TextLink } from "@/components/ui/text-link";
import { dueThisWeek } from "@/lib/recurring-view";
import { recurringQuery } from "@/lib/recurring";
import { settingsQuery } from "@/lib/settings";
import { NeedsRow } from "./needs-row";

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

/** The weekday (0 Sunday) of a YYYY-MM-DD date. */
const weekday = (date: string) => new Date(`${date}T00:00:00Z`).getUTCDay();

/**
 * Home's "Needs you" card (ADR 0037): only rows that are true. Payments to review, bills due today or in the next 3
 * days, and the weekly recap on the first day of the person's week; with none, it says you're all caught up. Finish
 * setup and reconnect have no web signal (the overview does not carry them), so they live on Android only. A failed
 * bills read says so with Retry rather than hiding what may be due.
 */
export function NeedsYou({ today, reviewCount, billsDue, weekStartsOn }: { today: string; reviewCount: number; billsDue?: number; weekStartsOn?: number }) {
  // The overview carries both figures; the two reads below only run for an answer without them (older API).
  const recurring = useQuery({ ...recurringQuery, enabled: billsDue === undefined });
  const settings = useQuery({ ...settingsQuery, enabled: weekStartsOn === undefined });
  const bills = billsDue ?? dueThisWeek(recurring.data ?? [], today, 3, 20).length;
  const weekStart = weekStartsOn ?? settings.data?.weekStartsOn;
  const recapDay = weekStart !== undefined ? weekday(today) === weekStart : false;
  const billsFailed = billsDue === undefined && recurring.isError && !recurring.data;
  const count = (reviewCount ? 1 : 0) + (bills ? 1 : 0) + (recapDay ? 1 : 0);

  return (
    <Card aria-labelledby="home-needs">
      <CardHeader id="home-needs" title="Needs you" count={count || undefined} />
      <ul className="-mx-3 flex flex-col gap-2.5">
        {reviewCount ? <li><NeedsRow to="/review" icon={ListChecks} tone="ember" title={`${plural(reviewCount, "payment", "payments")} to review`} detail="Check what came in from your bank" /></li> : null}
        {bills ? <li><NeedsRow to="/recurring" icon={CalendarClock} tone="sea" title={`${plural(bills, "bill", "bills")} due soon`} detail="Today or in the next 3 days" /></li> : null}
        {billsFailed ? (
          <li role="alert">
            <ListRow
              as="static"
              leading={<RowIcon icon={TriangleAlert} />}
              title="Couldn't check your bills."
              trailing={
                <TextLink onClick={() => void recurring.refetch()} disabled={recurring.isFetching}>
                  Retry
                </TextLink>
              }
            />
          </li>
        ) : null}
        {recapDay ? <li><NeedsRow to="/weekly-review" search={{ week: addDays(today, -7) }} icon={CalendarDays} tone="neutral" title="Your week is ready" detail="See how last week went" /></li> : null}
        {!count && !billsFailed ? (
          <li>
            <ListRow as="static" leading={<RowIcon icon={CircleCheck} />} title="You're all caught up" subtitle="Nothing needs you right now." />
          </li>
        ) : null}
      </ul>
    </Card>
  );
}
