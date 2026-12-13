import { Link } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { type Account, type CreditLine, creditLines, ordinalDay } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { cardFigure, cardNote } from "@trace/shared/money-display";
import { ChevronLeft, CreditCard } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { PageHeader } from "@/components/layout/page-header";
import { AccountIcon } from "@/components/brand/account-icon";
import { Button } from "@/components/ui/button";
import { accountsQuery } from "@/lib/accounts";
import { AccountsSkeleton } from "./accounts-skeleton";
import { CardUsageBar } from "./card-usage-bar";

/** "Due on the 5th", or a nudge when the due day is not set. */
function dueText(account: Account): string {
  const day = account.card?.dueDay;
  return day ? `Due on the ${ordinalDay(day)}` : "No due day set";
}

function CardRow({ account }: { account: Account }) {
  const figure = cardFigure(account.balance);
  const note = cardNote(figure.state);
  return (
    <li>
      <Link
        to="/accounts/$accountId"
        params={{ accountId: account.id }}
        className="flex min-h-15 items-center gap-3 rounded-lg px-3 py-2.5 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
      >
        <AccountIcon account={account} />
        <span className="min-w-0 flex-1">
          <span className="block truncate text-body font-medium">{account.name}</span>
          <span className="block truncate text-footnote text-ink2">{dueText(account)}</span>
        </span>
        <span className="flex shrink-0 flex-col items-end">
          <span className="tabular text-headline">{figure.amount}</span>
          {note ? <span className="text-caption text-ink2">{note}</span> : null}
        </span>
      </Link>
    </li>
  );
}

/** One credit limit: its cards, and the limit's use once (cards that share a limit are not counted twice). */
function LineCard({ line }: { line: CreditLine }) {
  return (
    <section className="rounded-xl bg-card p-2 ring-1 ring-line2">
      <ul className="flex flex-col">
        {line.cards.map((c) => (
          <CardRow key={c.id} account={c} />
        ))}
      </ul>
      <div className="px-3 pt-1 pb-3">
        {line.limit ? (
          <CardUsageBar balance={-line.used} limit={line.limit} across={line.shared ? line.cards.length : 1} />
        ) : (
          <p className="text-footnote text-link">Add the limit on the account to see how much is used.</p>
        )}
      </div>
    </section>
  );
}

/**
 * Credit cards, inside Accounts (ADR 0036 amendment, wave 2.7): what is owed across cards, then each credit line with
 * its cards, their due days and how much of the limit is used. Read from the accounts list; edit a card on its account.
 */
export function CardsPage() {
  const query = useQuery(accountsQuery);
  const lines = creditLines((query.data ?? []).filter((a) => a.archivedAt === null));
  const owed = lines.reduce((sum, l) => sum + l.cards.reduce((s, c) => s + Math.max(0, -c.balance), 0), 0);
  return (
    <>
      <PageHeader
        title="Credit cards"
        subtitle="What you owe on cards, and when it's due."
        actions={
          <Button asChild variant="secondary">
            <Link to="/accounts">
              <ChevronLeft /> <span className="max-sm:sr-only">Accounts</span>
            </Link>
          </Button>
        }
      />
      <QueryState query={query} what="load your cards" skeleton={<AccountsSkeleton />}>
        {() =>
          lines.length === 0 ? (
            <EmptyState icon={CreditCard} title="No credit cards yet" body="Add a card on the Accounts page to see what you owe and when it's due." action={<Button asChild><Link to="/accounts">Go to Accounts</Link></Button>} />
          ) : (
            <div className="flex flex-col gap-4">
              <div className="rounded-lg bg-card p-4 ring-1 ring-line2">
                <p className="text-footnote text-ink2">Owed on cards</p>
                <p className={`tabular mt-1 font-display text-title3 ${owed > 0 ? "text-expense" : "text-ink"}`}>{formatMoney(owed, { whole: true })}</p>
              </div>
              {lines.map((l) => (
                <LineCard key={l.id} line={l} />
              ))}
            </div>
          )
        }
      </QueryState>
    </>
  );
}
