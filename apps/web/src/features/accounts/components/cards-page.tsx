import { Link } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { creditLines } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { CreditCard } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useToday } from "@/hooks/use-today";
import { accountsQuery } from "@/lib/accounts";
import { cn } from "@/lib/utils";
import { accountsFacts } from "../utils/accounts-summary";
import { dueIn } from "../utils/card-dates";
import { summaryColumns } from "../utils/summary-styles";
import { CardsSkeleton } from "./cards-skeleton";
import { CreditLineCard } from "./credit-line-card";
import { SummaryTile } from "./summary-tile";

const money = (p: number) => formatMoney(p, { whole: true });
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
  const lines = creditLines((query.data ?? []).filter((a) => a.archivedAt === null));
  const facts = accountsFacts(query.data ?? [], today);
  const owed = lines.reduce((sum, l) => sum + l.cards.reduce((s, c) => s + Math.max(0, -c.balance), 0), 0);
  const limited = lines.filter((l) => l.limit !== null);
  const limit = limited.reduce((sum, l) => sum + (l.limit ?? 0), 0);
  const available = limited.reduce((sum, l) => sum + l.available, 0);
  return (
    <>
      <PageHeader title="Credit cards" subtitle="What you owe on cards, and when it's due." back={{ to: "/accounts", label: "Back to Accounts" }} />
      <QueryState query={query} what="load your cards" skeleton={<CardsSkeleton />}>
        {() =>
          lines.length === 0 ? (
            <EmptyState icon={CreditCard} title="No credit cards yet" body="Add a card on the Accounts page to see what you owe and when it's due." action={<Button asChild><Link to="/accounts">Go to Accounts</Link></Button>} />
          ) : (
            <div className="flex flex-col gap-4.5">
              <div className={cn("grid gap-2 sm:gap-4.5", summaryColumns(limited.length ? 3 : 1))}>
                <SummaryTile label="Owed on cards" value={mask(money(owed))} tone={owed > 0 ? "text-expense" : "text-ink"} note={owed <= 0 ? "Nothing owed" : facts.nextDueInDays !== null ? dueIn(facts.nextDueInDays) : `On ${plural(facts.cards, "card", "cards")}`} />
                {limited.length ? <SummaryTile label="Credit available" value={mask(money(available))} note={facts.limitUsedPercent !== null ? `${facts.limitUsedPercent}% of limit used` : undefined} /> : null}
                {limited.length ? <SummaryTile label="Total limit" value={mask(money(limit))} note={`Across ${plural(limited.length, "limit", "limits")}`} /> : null}
              </div>
              {lines.map((l) => (
                <CreditLineCard key={l.id} line={l} today={today} />
              ))}
            </div>
          )
        }
      </QueryState>
    </>
  );
}
