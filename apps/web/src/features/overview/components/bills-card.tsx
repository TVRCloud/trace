import { useQuery } from "@tanstack/react-query";
import type { Account } from "@trace/shared/accounts";
import { signedAmount } from "@trace/shared/money-display";
import { CalendarClock, Plus } from "lucide-react";
import { CardError } from "@/components/feedback/card-error";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { ListRow } from "@/components/layout/list-row";
import { RowIcon } from "@/components/layout/row-icon";
import { TextLink } from "@/components/ui/text-link";
import { recurringQuery } from "@/lib/recurring";
import { dueDayText, dueThisWeek } from "@/lib/recurring-view";

/** Rows drawn on wide windows (the card clips to what fits); a phone, where the card stacks, shows the first three. */
const SHOWN = 5;
const PHONE_SHOWN = 3;

/** Bill rows in their shape; the card clips what doesn't fit. */
function BillRowsSkeleton() {
  return <SkeletonRows count={PHONE_SHOWN} label="Loading your bills" className="-mx-3 gap-2.5" />;
}

/** A soft fade over the bottom edge, so a clipped row reads as "more below" and not as cut off. */
function BottomFade() {
  return <span aria-hidden="true" className="pointer-events-none absolute inset-x-0 bottom-0 h-8 bg-gradient-to-t from-card to-transparent" />;
}

/** The whole Bills card while Home's first answer is still on its way, so the right column holds its height. */
export function BillsCardSkeleton() {
  return (
    <Card className="relative min-h-0 flex-1 overflow-hidden">
      <CardHeader title="Bills, next 7 days" />
      <BillRowsSkeleton />
      <BottomFade />
    </Card>
  );
}

/**
 * "Bills, next 7 days": what is due today or this week, soonest first (clipped to what fits beside the hero), each with its day, account and
 * amount; "See all bills" opens Bills. With nothing due it says so and offers "Add a bill", so the card is never an empty block.
 */
export function BillsCard({ today, accounts }: { today: string; accounts: Map<string, Account> }) {
  const query = useQuery(recurringQuery);
  const due = dueThisWeek(query.data ?? [], today, 7, 20);
  return (
    <Card aria-labelledby="home-bills" className="relative min-h-0 flex-1 overflow-hidden">
      <CardHeader
        id="home-bills"
        title="Bills, next 7 days"
        count={due.length || undefined}
        action={due.length ? <TextLink to="/recurring">See all</TextLink> : undefined}
      />
      {query.isPending ? (
        <BillRowsSkeleton />
      ) : query.isError && !query.data ? (
        <CardError error={query.error} what="load your bills" onRetry={() => void query.refetch()} retrying={query.isFetching} />
      ) : due.length ? (
        <ul className="-mx-3 flex flex-col gap-2.5">
          {due.slice(0, SHOWN).map((s, i) => (
            <li key={s.id} className={i >= PHONE_SHOWN ? "hidden lg:list-item" : undefined}>
              <ListRow
                to="/recurring"
                leading={<RowIcon icon={CalendarClock} tone="sea" />}
                title={s.payee || "Bill"}
                subtitle={[s.nextDue ? dueDayText(s.nextDue, today) : null, accounts.get(s.accountId)?.name].filter(Boolean).join(" · ")}
                amount={{ text: signedAmount(s.type, s.amount), tone: s.type === "income" ? "income" : "ink" }}
              />
            </li>
          ))}
        </ul>
      ) : (
        <div className="flex flex-col items-start gap-2">
          <p className="text-body-sm text-ink2">{query.data?.length ? "Nothing is due in the next 7 days." : "Add what repeats, like rent or a subscription, and Trace reminds you before it is due."}</p>
          <TextLink to="/recurring" icon={<Plus aria-hidden="true" />}>
            Add a bill
          </TextLink>
        </div>
      )}
      {due.length ? <BottomFade /> : null}
    </Card>
  );
}
