import { Link } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { creditLines } from "@trace/shared/accounts";
import { formatWhole } from "@trace/shared/money";
import { CreditCard } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { PageHeader } from "@/components/layout/page-header";
import { StatStrip } from "@/components/layout/stat-strip";
import { StatTile } from "@/components/layout/stat-tile";
import { Button } from "@/components/ui/button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useToday } from "@/hooks/use-today";
import { accountsQuery } from "@/lib/accounts";
import { accountsFacts } from "../utils/accounts-summary";
import { dueIn } from "../utils/card-dates";
import { CardsSkeleton } from "./cards-skeleton";
import { CreditLineCard } from "./credit-line-card";

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

/**
 * Credit cards, inside Accounts (ADR 0036 amendment, wave 2.7): what is owed, the limit and what is left, then each
 * credit line with its cards drawn as bank cards, their bill and due days and where each stands. Read from the
 * accounts list; edit a card on its account.
 */
export function CardsPage() {
  const query = useQuery(accountsQuery);
  const { mask } = useHideBalance();
  const today = useToday();
  const live = (query.data ?? []).filter((a) => a.archivedAt === null);
  // A bill is paid from another account, so there must be one (as on the account's page).
  const liveCount = live.length;
  const lines = creditLines(live);
  const facts = accountsFacts(query.data ?? [], today);
  const owed = lines.reduce((sum, l) => sum + Math.max(0, -l.balance), 0);
  const limited = lines.filter((l) => l.limit !== null);
  const limit = limited.reduce((sum, l) => sum + (l.limit ?? 0), 0);
  const available = limited.reduce((sum, l) => sum + l.available, 0);
  return (
    <>
      <PageHeader money title="Credit cards" subtitle="What you owe on cards, and when it's due." back={{ to: "/accounts", label: "Back to Accounts" }} />
      <QueryState query={query} what="load your cards" skeleton={<CardsSkeleton />}>
        {() =>
          lines.length === 0 ? (
            <EmptyState icon={CreditCard} title="No credit cards yet" body="Add one to see what you owe and when it's due." action={<Button asChild><Link to="/accounts" search={{ add: "credit_card" }}>Add a credit card</Link></Button>} />
          ) : (
            <div className="flex flex-col gap-4.5">
              <StatStrip phoneCols={limited.length ? 3 : undefined}>
                <StatTile density="compact" label="Owed on cards" value={mask(formatWhole(owed))} tone={owed > 0 ? "expense" : "ink"} note={owed <= 0 ? "Nothing owed" : facts.nextDueInDays !== null ? dueIn(facts.nextDueInDays) : `On ${plural(facts.cards, "card", "cards")}`} />
                {limited.length ? <StatTile density="compact" label="Credit available" value={mask(formatWhole(available))} note={facts.limitUsedPercent !== null ? `${facts.limitUsedPercent}% of limit used` : "Of your card limits"} /> : null}
                {limited.length ? <StatTile density="compact" label="Total limit" value={mask(formatWhole(limit))} note={`Across ${plural(limited.length, "limit", "limits")}`} /> : null}
              </StatStrip>
              {lines.map((l) => (
                <CreditLineCard key={l.id} line={l} today={today} canPay={liveCount > 1} />
              ))}
            </div>
          )
        }
      </QueryState>
    </>
  );
}
