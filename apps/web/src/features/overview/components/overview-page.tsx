import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { Wallet } from "lucide-react";
import { type ReactNode, Suspense, lazy, useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { Reserved } from "@/components/feedback/reserved";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { useToday } from "@/hooks/use-today";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { planQuery } from "@/lib/money-plan";
import { overviewQuery } from "@/lib/overview";
import { dateEyebrow, greeting } from "../utils/home-header";
import { BillsCard, BillsCardSkeleton } from "./bills-card";
import { AccountsCard, AccountsCardSkeleton } from "./accounts-card";
import { HideBalanceButton } from "./hide-balance-button";
import { HomeHeroSkeleton } from "./home-hero-skeleton";
import { LatestTransactions } from "./latest-transactions";
import { LeftTodayHero } from "./left-today-hero";
import { NeedsYou } from "./needs-you";
import { NeedsYouSkeleton } from "./needs-you-skeleton";
import { OverviewHero } from "./overview-hero";
import { PlanCard, PlanCardSkeleton } from "./plan-card";
import { StatTiles, StatTilesSkeleton } from "./stat-tiles";

// Not visible at first paint: load on first use (design.md 7).
const PlanBreakdownDialog = lazy(() => import("@/components/money-plan/plan-breakdown-dialog").then((m) => ({ default: m.PlanBreakdownDialog })));
const PlanSetupDialog = lazy(() => import("@/components/money-plan/plan-setup-dialog").then((m) => ({ default: m.PlanSetupDialog })));

/**
 * Home (route /overview, ADR 0037, direction B): the hero ("Left to spend today" with the month's track, or this week's
 * spending with a "Plan your month" link when there is no plan) beside "Needs you"; four figures of the month; your
 * cards and accounts beside the month's plan; and the latest payments. Wide windows lay the cards out in columns, narrow
 * ones stack them. A failed request takes only its own part, with Retry (states.md section 3); Hide balance masks every figure.
 */
export function OverviewPage() {
  const { user } = useShell();
  const overview = useQuery(overviewQuery);
  const deviceToday = useToday();
  // The overview carries the accounts with their balances; only an answer without them (older API, or the overview failed) falls back to the accounts list.
  const inline = overview.data?.accounts;
  const accounts = useQuery({ ...accountsQuery, enabled: !inline && !overview.isPending });
  const accountList = inline ?? accounts.data;
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const live = (accountList ?? []).filter((a) => a.archivedAt === null);
  const accountMap = new Map((accountList ?? []).map((a) => [a.id, a]));
  const [open, setOpen] = useState<"breakdown" | "setup" | null>(null);
  const o = overview.data;
  const today = o?.today ?? deviceToday;
  const month = today.slice(0, 7);
  // Home's Saved tile and plan card come from the month's plan, read once for both; they wait for the overview so the first paint isn't two requests deep.
  const plan = useQuery({ ...planQuery(month), enabled: Boolean(o) });
  const firstName = user.name.split(" ")[0];
  const hello = greeting(new Date().getHours());
  const header = (actions?: ReactNode) => <PageHeader eyebrow={dateEyebrow(today)} title={firstName ? `${hello}, ${firstName}` : hello} actions={actions} />;
  // Every region holds its final shape from the first paint; its skeleton is invisible for the first 300 ms (states.md section 2).
  // Once the overview has answered, a skeleton still waiting (the plan, the accounts) shows at once.
  const delayed = useDelayedLoading(overview.isPending);
  const showSkeleton = delayed || !overview.isPending;

  if (accountList && live.length === 0) {
    return (
      <>
        {header()}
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

  const failed = !o && overview.isError;
  const retry = () => void overview.refetch();
  return (
    <>
      {header(<HideBalanceButton />)}
      <div className="flex flex-col gap-4.5">
        {o && overview.isRefetchError ? (
          <p role="status" className="rounded-md bg-card2 px-3.5 py-2.5 text-body-sm text-ink">
            Couldn't refresh. Showing what was saved a moment ago.
          </p>
        ) : null}
        <div className="grid grid-cols-1 gap-4.5 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
          {o ? (
            o.plan ? (
              <LeftTodayHero overview={o} plan={o.plan} onBreakdown={() => setOpen("breakdown")} />
            ) : (
              <OverviewHero overview={o} />
            )
          ) : failed ? (
            <CardError error={overview.error} what="load your spending" onRetry={retry} retrying={overview.isFetching} className="self-start lg:col-span-2" />
          ) : (
            <Reserved visible={showSkeleton}>
              <HomeHeroSkeleton label="Loading your spending" />
            </Reserved>
          )}
          {o ? (
            <div className="flex min-w-0 flex-col gap-4.5">
              <NeedsYou today={today} reviewCount={o.reviewCount} billsDue={o.billsDue} weekStartsOn={o.weekStartsOn} />
              <BillsCard today={today} accounts={accountMap} />
            </div>
          ) : failed ? null : (
            <Reserved visible={showSkeleton}>
              {/* From 64rem the column fills the hero's row and clips, so it is never taller than the hero skeleton and the row does not shrink when the answer arrives. */}
              <div className="relative min-w-0">
                <div className="flex min-w-0 flex-col gap-4.5 overflow-hidden lg:absolute lg:inset-0">
                  <NeedsYouSkeleton />
                  <BillsCardSkeleton />
                </div>
              </div>
            </Reserved>
          )}
        </div>

        {o && accountList ? (
          <StatTiles overview={o} accounts={live} plan={plan} />
        ) : failed ? null : (
          <Reserved visible={showSkeleton}>
            <StatTilesSkeleton />
          </Reserved>
        )}

        <div className="grid grid-cols-1 gap-4.5 lg:grid-cols-[minmax(0,7fr)_minmax(0,5fr)]">
          {accounts.isError && !accountList ? (
            <CardError error={accounts.error} what="load your accounts" onRetry={() => void accounts.refetch()} retrying={accounts.isFetching} />
          ) : live.length ? (
            <AccountsCard accounts={live} />
          ) : !accountList ? (
            <Reserved visible={showSkeleton}>
              <AccountsCardSkeleton />
            </Reserved>
          ) : null}
          {plan.data ? (
            <PlanCard plan={plan.data} month={month} />
          ) : plan.isError ? (
            <CardError error={plan.error} what="load your plan" onRetry={() => void plan.refetch()} retrying={plan.isFetching} />
          ) : failed ? null : (
            <Reserved visible={showSkeleton}>
              <PlanCardSkeleton />
            </Reserved>
          )}
        </div>

        <LatestTransactions overview={o} categories={categories} accounts={accountMap}>
          {o ? undefined : failed ? (
            <CardError error={overview.error} what="load your latest transactions" onRetry={retry} retrying={overview.isFetching} />
          ) : (
            // Never "No transactions yet" before the answer: the rows hold their space, invisible for the first 300 ms.
            <Reserved visible={showSkeleton}>
              <SkeletonRows count={5} label="Loading your latest transactions" className="-mx-3" />
            </Reserved>
          )}
        </LatestTransactions>
      </div>
      {open ? (
        <Suspense fallback={null}>
          <PlanBreakdownDialog open={open === "breakdown"} month={today.slice(0, 7)} onClose={() => setOpen(null)} onEdit={() => setOpen("setup")} />
          <PlanSetupDialog open={open === "setup"} onClose={() => setOpen(null)} />
        </Suspense>
      ) : null}
    </>
  );
}
