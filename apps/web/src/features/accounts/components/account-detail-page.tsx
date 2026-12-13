import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { ACCOUNT_TYPE_LABELS, CARD_NETWORK_LABELS, type Account, accountOwes, creditLines, ordinalDay } from "@trace/shared/accounts";
import { netWorthOf } from "@trace/shared/net-worth";
import { formatMoney } from "@trace/shared/money";
import { cardFigure, cardFigureText } from "@trace/shared/money-display";
import { ArrowLeftRight, ChevronLeft, Banknote, CreditCard, Pencil, RotateCcw } from "lucide-react";
import { toast } from "sonner";
import { NotFound } from "@/components/feedback/not-found";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { accountsQuery } from "@/lib/accounts";
import { useAccountControls } from "../hooks/use-account-controls";
import { AccountDialog } from "./account-dialog";
import { CardFace } from "./card-face";
import { CardUsageBar } from "./card-usage-bar";
import { ConfirmDialog } from "./confirm-dialog";
import { RecentTransactions } from "./recent-transactions";

/**
 * One account (old web detail page and the mobile wallet's detail panel):
 * the card, balance, credit used or share of your money, bill day, actions,
 * details, and its recent transactions (filled in once Transactions ships).
 */
export function AccountDetailPage({ accountId }: { accountId: string }) {
  const query = useQuery(accountsQuery);
  const all = query.data ?? [];
  const controls = useAccountControls(all);
  const account = all.find((a) => a.id === accountId);

  return (
    <>
      <div className="pt-[max(env(safe-area-inset-top),1rem)] pb-4 lg:pt-8">
        <Link to="/accounts" className="inline-flex items-center gap-1 rounded-sm text-subhead text-link outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
          <ChevronLeft className="size-4" aria-hidden="true" /> Accounts
        </Link>
      </div>

      <QueryState query={query} what="load this account" skeleton={<DetailSkeleton />}>
        {() =>
          account ? (
            <AccountDetail account={account} all={all} controls={controls} />
          ) : (
            <NotFound
              title="This account isn't here"
              body="It may have been deleted on another device. Your other accounts are on the Accounts page."
              action={
                <Button asChild size="lg">
                  <Link to="/accounts">Back to accounts</Link>
                </Button>
              }
            />
          )
        }
      </QueryState>

      <AccountDialog state={controls.dialog} onClose={controls.closeDialog} onArchive={controls.askArchive} onDelete={controls.askDelete} gate={controls.gate} />
      <ConfirmDialog confirm={controls.confirm} onClose={controls.closeConfirm} />
    </>
  );
}

/** The detail page's shape while loading: the card panel, then recent rows. */
function DetailSkeleton() {
  return (
    <div className="grid grid-cols-1 items-start gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,3fr)]">
      <SkeletonCard label="Loading the account" lines={6} />
      <section className="rounded-xl bg-card p-2 ring-1 ring-line2">
        <SkeletonRows count={4} label="Loading recent transactions" />
      </section>
    </div>
  );
}

function AccountDetail({ account, all, controls }: { account: Account; all: Account[]; controls: ReturnType<typeof useAccountControls> }) {
  const { openNewEntry } = useShell();
  const owes = accountOwes(account);
  const isCard = account.type === "credit_card";
  const headline = balanceHeadline(account);
  const archived = account.archivedAt !== null;
  const limit = account.type === "credit_card" ? account.card?.creditLimit : null;
  const line = creditLines(all).find((l) => l.id === account.card?.creditLineId);
  const others = line?.shared ? line.cards.filter((c) => c.id !== account.id) : [];
  const own = netWorthOf(all).own;
  const share = !owes && own > 0 ? Math.round((account.balance / own) * 100) : null;
  const live = all.filter((a) => a.archivedAt === null);
  const details: [string, string][] = [
    ["Type", ACCOUNT_TYPE_LABELS[account.type]],
    ["Starting balance", account.type === "credit_card" ? cardFigureText(account.openingBalance) : formatMoney(account.openingBalance)],
    ...(account.card?.network ? [["Network", CARD_NETWORK_LABELS[account.card.network]] as [string, string]] : []),
    ...(account.card?.nameOnCard ? [["Name on card", account.card.nameOnCard] as [string, string]] : []),
    ...(account.card?.lastFour ? [["Card ending", account.card.lastFour] as [string, string]] : []),
    ...(account.card?.billDay ? [[account.card.billTogether ? "Shared bill day" : "Bill day", ordinalDay(account.card.billDay)] as [string, string]] : []),
    ...(account.matchDigits.length ? [["Bank message digits", account.matchDigits.join(", ")] as [string, string]] : []),
  ];

  return (
    <div className="grid grid-cols-1 items-start gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,3fr)]">
      <section className="flex flex-col gap-4 rounded-xl bg-card p-5 ring-1 ring-line2">
        <div className="mx-auto w-[min(100%,24rem)]">
          <CardFace account={account} />
        </div>
        <div>
          <h1 className="text-title2">{account.name}</h1>
          <p className="text-footnote text-ink2">{archived ? "Archived" : ACCOUNT_TYPE_LABELS[account.type]}</p>
        </div>
        <div>
          <p className="text-footnote text-ink2">{headline.label}</p>
          <p className="tabular font-display text-title1">{headline.amount}</p>
        </div>
        {limit ? <CardUsageBar balance={line ? -line.used : account.balance} limit={limit} across={line?.shared ? line.cards.length : 1} /> : null}
        {others.length ? <p className="text-footnote text-ink2">Shares its limit with {others.map((c) => c.name).join(", ")}</p> : null}
        {share !== null ? <p className="text-footnote text-ink2">{share}% of the money you hold</p> : null}
        {account.card?.dueDay ? <p className="text-footnote text-ink2">Bill due on the {ordinalDay(account.card.dueDay)}</p> : null}
        <div className="flex flex-wrap gap-2">
          {archived ? (
            <Button onClick={() => controls.rowActions.restore(account)}>
              <RotateCcw /> Restore account
            </Button>
          ) : (
            <>
              {live.length > 1 ? (
                // A card's transfer is paying its bill: money moves from another account into the card.
                <Button
                  variant="secondary"
                  onClick={() => openNewEntry(isCard ? { type: "transfer", toAccountId: account.id } : { type: "transfer", accountId: account.id })}
                >
                  {isCard ? (
                    <>
                      <CreditCard /> Pay bill
                    </>
                  ) : (
                    <>
                      <ArrowLeftRight /> Transfer
                    </>
                  )}
                </Button>
              ) : null}
              {account.type === "cash" ? (
                <Button variant="secondary" onClick={() => toast("Cash details are coming soon.")}>
                  <Banknote /> Cash details
                </Button>
              ) : null}
              <Button variant="secondary" onClick={() => controls.edit(account)}>
                <Pencil /> Edit
              </Button>
              <Button variant="ghost" onClick={() => controls.askArchive(account)}>
                Archive
              </Button>
            </>
          )}
        </div>
      </section>

      <div className="flex flex-col gap-4">
        <RecentTransactions accountId={account.id} />
        <section className="rounded-xl bg-card p-5 ring-1 ring-line2">
          <h2 className="text-headline">Details</h2>
          <dl className="mt-3 divide-y divide-line2">
            {details.map(([label, value]) => (
              <div key={label} className="flex justify-between gap-4 py-2.5 text-body-sm">
                <dt className="text-ink2">{label}</dt>
                <dd className="tabular text-right text-ink">{value}</dd>
              </div>
            ))}
          </dl>
        </section>
      </div>
    </div>
  );
}

/** The big figure: a card says "You owe", "In credit" or "Nothing owed" over an unsigned amount; others their balance. */
function balanceHeadline(account: Account): { label: string; amount: string } {
  if (account.type === "credit_card") {
    const figure = cardFigure(account.balance);
    const label = { owed: "You owe", in_credit: "In credit", settled: "Nothing owed" }[figure.state];
    return { label, amount: figure.amount };
  }
  if (accountOwes(account)) return { label: "You owe", amount: formatMoney(Math.max(0, -account.balance)) };
  return { label: "Balance", amount: formatMoney(account.balance) };
}
