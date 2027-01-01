import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { Wallet } from "lucide-react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { Reserved } from "@/components/feedback/reserved";
import { DashboardHeader } from "@/components/layout/dashboard-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { FALLBACK_SETTINGS, settingsQuery } from "@/lib/settings";
import { trendsQuery } from "@/lib/trends";
import { useHomeQueries } from "../hooks/use-home-queries";
import { shortDay } from "@trace/shared/dates";
import { homeSummary } from "../utils/header-summary";
import { greeting, hourIn } from "../utils/home-header";
import { AccountsCarousel } from "./accounts-carousel";
import { ActivityCard } from "./activity-card";
import { BudgetsCard } from "./budgets-card";
import { CategoryDonutCard } from "./category-donut-card";
import { QuickAddCard } from "./quick-add-card";
import { SpentMonthCard } from "./spent-month-card";
import { SpentMonthSkeleton } from "./spent-month-skeleton";
import { StatGrid, StatGridSkeleton } from "./stat-grid";
import { TotalSpentCard } from "./total-spent-card";
import { WeeklyLimitCard } from "./weekly-limit-card";

/**
 * Home (route /overview, Home redesign): the greeting row, then three rows of panels. Row 1: Spent this month with the
 * month drawn against the plan, the four tiles (Left today in ember), and Total spent by month. Row 2: spending by category,
 * budgets and Quick add. Row 3: Recent activity beside the stacked accounts and the weekly limit. The panels sit in a
 * container, so 3 columns become 2 and then 1 by the room the page has (the sidebar counts), not by the window.
 * A failed request takes only its own panel, with Retry (states.md section 3); Hide balance masks every figure.
 */
export function OverviewPage() {
  const { user, reviewCount } = useShell();
  const { mask } = useHideBalance();
  const zone = useQuery(settingsQuery).data?.timezone ?? FALLBACK_SETTINGS.timezone;
  const { overview, accounts, categories, plan, today, accountList } = useHomeQueries();
  const o = overview.data;
  // The same request as Total spent: the date of the first payment, so no week is compared with one before it.
  const firstDate = useQuery(trendsQuery(6)).data?.firstDate;
  const live = (accountList ?? []).filter((a) => a.archivedAt === null);
  const categoryMap = new Map((categories.data ?? []).map((c) => [c.id, c]));
  const accountMap = new Map((accountList ?? []).map((a) => [a.id, a]));
  const dueDates = new Map((plan.data?.cards ?? []).flatMap((c) => (c.dueDate ? [[c.creditLineId, c.dueDate] as const] : [])));
  // Every region holds its final shape from the first paint; its skeleton is invisible for the first 300 ms (states.md section 2).
  const delayed = useDelayedLoading(overview.isPending);
  const showSkeleton = delayed || !overview.isPending;
  const firstName = user.name.split(" ")[0];
  const hello = greeting(hourIn(zone, FALLBACK_SETTINGS.timezone));
  const summary = o ? homeSummary({ overview: o, reviewCount: o.reviewCount || reviewCount, mask }) : "Loading your money…";
  const header = <DashboardHeader title={firstName ? `${hello}, ${firstName}` : hello} summary={summary} dateText={shortDay(today, today, { year: true })} />;

  if (accountList && live.length === 0) {
    return (
      <>
        {header}
        <EmptyState
          icon={Wallet}
          title="Start with an account"
          body="Add a bank account, cash or a card, then your first payments, and this page fills in."
          action={
            <Button asChild>
              <Link to="/accounts" search={{ add: "bank" }}>
                Add an account
              </Link>
            </Button>
          }
        />
      </>
    );
  }

  const failed = !o && overview.isError;
  const accountsFailed = !accountList && accounts.isError;
  return (
    <>
      {header}
      <div className="@container flex flex-col gap-4">
        {o && overview.isRefetchError ? (
          <p role="status" className="rounded-md bg-card2 px-3.5 py-2.5 text-body-sm text-ink">
            Couldn't refresh. Showing what was saved a moment ago.
          </p>
        ) : null}
        <div className="grid grid-cols-1 gap-4 @3xl:grid-cols-2 @min-[60rem]:grid-cols-[minmax(0,1.8fr)_minmax(0,1.3fr)_minmax(0,1fr)]">
          {o && accountList ? (
            <>
              <SpentMonthCard overview={o} />
              <StatGrid overview={o} plan={plan} firstDate={firstDate} />
            </>
          ) : failed || accountsFailed ? (
            <CardError error={overview.error ?? accounts.error} what="load your money" onRetry={() => void (failed ? overview : accounts).refetch()} retrying={overview.isFetching || accounts.isFetching} className="self-start @3xl:col-span-2 @min-[60rem]:col-span-3" />
          ) : (
            <Reserved visible={showSkeleton}>
              <SpentMonthSkeleton />
              <StatGridSkeleton />
            </Reserved>
          )}
          <TotalSpentCard />
        </div>

        <div className="grid grid-cols-1 gap-4 @3xl:grid-cols-2 @min-[60rem]:grid-cols-3">
          <CategoryDonutCard categories={categoryMap} today={today} />
          <BudgetsCard plan={plan} categories={categoryMap} />
          {live.length ? <QuickAddCard categories={categories} accounts={live} /> : null}
        </div>

        <div className="grid grid-cols-1 gap-4 @5xl:grid-cols-[minmax(0,2.2fr)_minmax(0,1fr)]">
          <ActivityCard categories={categoryMap} accounts={accountMap} today={today} />
          <div className="flex min-w-0 flex-col gap-4">
            {live.length ? <AccountsCarousel accounts={live} dueDates={dueDates} today={today} /> : null}
            {o ? <WeeklyLimitCard overview={o} /> : null}
          </div>
        </div>
      </div>
    </>
  );
}
