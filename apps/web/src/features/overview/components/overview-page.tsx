import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { netWorthOf } from "@trace/shared/net-worth";
import { formatMoney } from "@trace/shared/money";
import type { ReactNode } from "react";
import { ChartPie, ChevronRight, HandCoins, ListChecks, CalendarClock, CalendarDays, Target, Wallet } from "lucide-react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { SkeletonHero } from "@/components/feedback/skeleton-hero";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { useToday } from "@/hooks/use-today";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { overviewQuery } from "../api/overview-api";
import { AccountsStrip } from "./accounts-strip";
import { DueThisWeekCard } from "./due-this-week-card";
import { LatestTransactions } from "./latest-transactions";
import { OverviewHero } from "./overview-hero";
import { OverviewPlanCards } from "./overview-plan-cards";
import { SpendingCard } from "./spending-card";

/**
 * Overview (old Home): the spending hero, what needs review, your accounts,
 * your plan, the latest transactions and spending by category. Two columns
 * on wide windows. Each part shows what loaded: a failed request takes only
 * its own cards (with Retry), never the whole page (states.md section 3).
 */
export function OverviewPage() {
  const { user } = useShell();
  const overview = useQuery(overviewQuery);
  const deviceToday = useToday();
  const accounts = useQuery(accountsQuery);
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const live = (accounts.data ?? []).filter((a) => a.archivedAt === null);
  const firstName = user.name.split(" ")[0];
  const header = <PageHeader title={firstName ? `Hi, ${firstName}` : "Hi there"} subtitle="Here's where your money stands." />;
  const loading = useDelayedLoading(overview.isPending);

  if (accounts.isSuccess && !live.length) {
    return (
      <>
        {header}
        <EmptyState
          icon={Wallet}
          title="Start with an account"
          body="Add a bank account, cash or a card, then your first payments, and this page fills in."
          action={
            <Button asChild>
              <Link to="/accounts">Add an account</Link>
            </Button>
          }
        />
      </>
    );
  }

  const o = overview.data;
  const today = o?.today ?? deviceToday;
  const overviewFailed = !o && overview.isError;
  const retryOverview = () => void overview.refetch();
  // While the overview loads (after 300 ms) its cards are skeletons; when it failed, one in-card error stands for them.
  const overviewSlot = (skeleton: ReactNode) => (overviewFailed ? null : !o && loading ? skeleton : null);
  return (
    <>
      {header}
      <div className="grid grid-cols-1 items-start gap-4 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
        <div className="flex min-w-0 flex-col gap-4">
          {o ? (
            <OverviewHero overview={o} balance={accounts.data ? netWorthOf(accounts.data).total : null} />
          ) : overviewFailed ? (
            <CardError error={overview.error} what="load your spending" onRetry={retryOverview} retrying={overview.isFetching} />
          ) : (
            overviewSlot(<SkeletonHero label="Loading your spending" />)
          )}
          {o ? <OverviewPlanCards plan={o.plan ?? null} limits={o.limits} month={today.slice(0, 7)} /> : null}
          <DueThisWeekCard today={today} />
          {o?.reviewCount ? <DoorRow to="/review" icon={ListChecks} title={`${o.reviewCount} payments to review`} detail="Check what came in from your bank" /> : null}
          <DoorRow to="/weekly-review" icon={CalendarDays} title="Weekly review" detail="How this week went, and the one before" />
          {accounts.isError && !accounts.data ? (
            <CardError error={accounts.error} what="load your accounts" onRetry={() => void accounts.refetch()} retrying={accounts.isFetching} />
          ) : live.length ? (
            <AccountsStrip accounts={live} />
          ) : null}
          <section aria-labelledby="home-plan">
            <h2 id="home-plan" className="mb-2 text-headline">
              Your plan
            </h2>
            <div className="grid grid-cols-2 gap-3">
              <DoorRow to="/plan" icon={Target} title="Budgets" detail={o ? budgetDetail(o.budgets) : "Monthly limits by category"} />
              <DoorRow to="/plan" icon={HandCoins} title="Lent and borrowed" detail="Coming soon" />
              <DoorRow to="/plan" icon={ChartPie} title="Goals" detail="Coming soon" />
              <DoorRow to="/recurring" icon={CalendarClock} title="Bills and recurring" detail="What repeats, and what is due" />
              <DoorRow to="/plan" icon={ChevronRight} title="All of Plan" detail="Budgets, goals and bills" />
            </div>
          </section>
        </div>
        <div className="flex min-w-0 flex-col gap-4">
          <LatestTransactions overview={o} categories={categories}>
            {o ? undefined : overviewFailed ? (
              <CardError error={overview.error} what="load your latest transactions" onRetry={retryOverview} retrying={overview.isFetching} className="mt-3" />
            ) : (
              // Under 300 ms: an empty body, never "No transactions yet" before the answer.
              (overviewSlot(<SkeletonRows count={5} label="Loading your latest transactions" className="-mx-3 mt-2" />) ?? <span />)
            )}
          </LatestTransactions>
          {o ? <SpendingCard overview={o} categories={categories} /> : overviewSlot(<SkeletonCard label="Loading spending by category" lines={4} />)}
        </div>
      </div>
    </>
  );
}

/** The Budgets tile's line (old Plan tile): "₹X left", "₹X over" or an invitation. */
function budgetDetail(b: { count: number; limit: number; spent: number }): string {
  if (!b.count) return "Set a monthly budget";
  const left = b.limit - b.spent;
  return left >= 0 ? `${formatMoney(left, { whole: true })} left` : `${formatMoney(-left, { whole: true })} over`;
}

function DoorRow({ to, icon: Icon, title, detail }: { to: "/review" | "/plan" | "/weekly-review" | "/recurring"; icon: typeof Target; title: string; detail: string }) {
  return (
    <Link to={to} className="group flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
      <span className="grid size-10 shrink-0 place-items-center rounded-full bg-card2 text-link group-hover:bg-card" aria-hidden="true">
        <Icon className="size-5" />
      </span>
      <span className="min-w-0 flex-1">
        <span className="block truncate text-headline">{title}</span>
        <span className="block truncate text-footnote text-ink2">{detail}</span>
      </span>
    </Link>
  );
}
