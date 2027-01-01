import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { Plus, Wallet } from "lucide-react";
import { Suspense, lazy, useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { Reserved } from "@/components/feedback/reserved";
import { DashboardHeader } from "@/components/layout/dashboard-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { EMBER_BUTTON } from "@/components/ui/ember-button";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { FALLBACK_SETTINGS, settingsQuery } from "@/lib/settings";
import { useFirstSteps } from "../hooks/use-first-steps";
import { useOneColumn } from "../hooks/use-one-column";
import { useHomeQueries } from "../hooks/use-home-queries";
import { shortDay } from "@trace/shared/dates";
import { homeSummary } from "../utils/header-summary";
import { greeting, hourIn } from "../utils/home-header";
import { AccountsCarousel } from "./accounts-carousel";
import { ActivityCard } from "./activity-card";
import { BudgetsCard } from "./budgets-card";
import { CategoryDonutCard } from "./category-donut-card";
import { FirstStepsCard } from "./first-steps-card";
import { QuickAddCard } from "./quick-add-card";
import { SpentMonthCard } from "./spent-month-card";
import { SpentMonthSkeleton } from "./spent-month-skeleton";
import { StatGrid, StatGridSkeleton } from "./stat-grid";
import { TotalSpentCard } from "./total-spent-card";
import { WeeklyLimitCard } from "./weekly-limit-card";
import { WhatIsWhere } from "./what-is-where";

// The setup sheet loads when "Add my pay" is first pressed, not with Home.
const PlanSetupDialog = lazy(() => import("@/components/money-plan/plan-setup-dialog").then((m) => ({ default: m.PlanSetupDialog })));

/**
 * Home (route /overview, Home redesign): the greeting row, then three rows of panels. Row 1: Spent this month with the
 * month drawn against the plan, the four tiles (Left today in ember), and Total spent by month. Row 2: spending by category,
 * budgets and Quick add. Row 3: Recent activity beside the stacked accounts and the weekly limit. The panels sit in a
 * container, so 3 columns become 2 and then 1 by the room the page has (the sidebar counts), not by the window.
 * A failed request takes only its own panel, with Retry (states.md section 3); Hide balance masks every figure.
 * Someone new gets the first steps: with "What is where" in place of the panels until there is a payment, above them after.
 * In one column Recent activity moves up under the tiles (in the DOM too, so the keyboard order matches).
 */
export function OverviewPage({ userId }: { userId: string }) {
  const { user, reviewCount, openNewEntry } = useShell();
  const { mask } = useHideBalance();
  const zone = useQuery(settingsQuery).data?.timezone ?? FALLBACK_SETTINGS.timezone;
  const { overview, accounts, categories, plan, today, accountList } = useHomeQueries();
  const o = overview.data;
  const live = (accountList ?? []).filter((a) => a.archivedAt === null);
  const categoryMap = new Map((categories.data ?? []).map((c) => [c.id, c]));
  const accountMap = new Map((accountList ?? []).map((a) => [a.id, a]));
  const dueDates = new Map((plan.data?.cards ?? []).flatMap((c) => (c.dueDate ? [[c.creditLineId, c.dueDate] as const] : [])));
  // Every region holds its final shape from the first paint; its skeleton is invisible for the first 300 ms (states.md section 2).
  const delayed = useDelayedLoading(overview.isPending);
  const accountsComing = !accountList && !overview.isError && !accounts.isError && overview.failureCount === 0 && accounts.failureCount === 0 && overview.fetchStatus !== "paused" && accounts.fetchStatus !== "paused";
  const steps = useFirstSteps({ userId, hasAccount: accountList ? live.length > 0 : undefined, accountsComing, today });
  // Nothing of the panels shows until it is known whether the steps come first, so nothing jumps.
  const deciding = steps.state === "pending";
  const starting = steps.state === "start";
  const showSteps = starting || steps.state === "above";
  const [pay, setPay] = useState({ loaded: false, open: false });
  const { ref, oneColumn } = useOneColumn();
  const showSkeleton = delayed || !overview.isPending;
  const firstName = user.name.split(" ")[0];
  const hello = greeting(hourIn(zone, FALLBACK_SETTINGS.timezone));
  const summary = starting ? "Welcome to Trace." : o ? homeSummary({ overview: o, reviewCount: o.reviewCount || reviewCount, mask }) : "Loading your money…";
  const header = (
    <DashboardHeader
      title={firstName ? `${hello}, ${firstName}` : hello}
      summary={summary}
      dateText={shortDay(today, today, { year: true })}
      action={
        // The panels carry New entry; without them the header does.
        starting ? (
          <Button variant="ghost" className={EMBER_BUTTON} onClick={() => openNewEntry()}>
            <Plus strokeWidth={2.6} aria-hidden="true" />
            New entry
          </Button>
        ) : null
      }
    />
  );

  if (accountList && live.length === 0 && steps.state === "none") {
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
  const activity = <ActivityCard categories={categoryMap} accounts={accountMap} today={today} />;
  return (
    <>
      {header}
      <div ref={ref} className="@container flex flex-col gap-4">
        {o && overview.isRefetchError ? (
          <p role="status" className="rounded-md bg-card2 px-3.5 py-2.5 text-body-sm text-ink">
            Couldn't refresh. Showing what was saved a moment ago.
          </p>
        ) : null}
        {showSteps ? <FirstStepsCard account={live[0]} hasPay={steps.hasPay} hasPayment={steps.firstDate !== null} onAddPay={() => setPay({ loaded: true, open: true })} onHide={steps.hide} /> : null}
        {starting ? (
          <WhatIsWhere />
        ) : (
          <>
            <div className="grid grid-cols-1 gap-4 @3xl:grid-cols-2 @min-[60rem]:grid-cols-[minmax(0,1.8fr)_minmax(0,1.3fr)_minmax(0,1fr)]">
              {o && accountList && !deciding ? (
                <>
                  <SpentMonthCard overview={o} />
                  <StatGrid overview={o} plan={plan} firstDate={steps.firstDate} />
                </>
              ) : failed || accountsFailed ? (
                <CardError error={overview.error ?? accounts.error} what="load your money" onRetry={() => void (failed ? overview : accounts).refetch()} retrying={overview.isFetching || accounts.isFetching} className="self-start @3xl:col-span-2 @min-[60rem]:col-span-3" />
              ) : (
                <Reserved visible={showSkeleton}>
                  <SpentMonthSkeleton />
                  <StatGridSkeleton />
                </Reserved>
              )}
              {deciding ? null : (
                <>
                  {oneColumn ? activity : null}
                  <TotalSpentCard />
                </>
              )}
            </div>

            {deciding ? null : (
              <>
                <div className="grid grid-cols-1 gap-4 @3xl:grid-cols-2 @min-[60rem]:grid-cols-3">
                  <CategoryDonutCard categories={categoryMap} today={today} />
                  <BudgetsCard plan={plan} categories={categoryMap} />
                  {live.length ? <QuickAddCard categories={categories} accounts={live} /> : null}
                </div>

                <div className="grid grid-cols-1 gap-4 @5xl:grid-cols-[minmax(0,2.2fr)_minmax(0,1fr)]">
                  {oneColumn ? null : activity}
                  <div className="flex min-w-0 flex-col gap-4">
                    {live.length ? <AccountsCarousel accounts={live} dueDates={dueDates} today={today} /> : null}
                    {o ? <WeeklyLimitCard overview={o} /> : null}
                  </div>
                </div>
              </>
            )}
          </>
        )}
      </div>
      {pay.loaded ? (
        <Suspense fallback={null}>
          <PlanSetupDialog open={pay.open} onClose={() => setPay({ loaded: true, open: false })} />
        </Suspense>
      ) : null}
    </>
  );
}
