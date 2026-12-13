import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { Wallet } from "lucide-react";
import { Suspense, lazy, useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { useToday } from "@/hooks/use-today";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { overviewQuery } from "../api/overview-api";
import { AccountsStrip, AccountsStripSkeleton } from "./accounts-strip";
import { HomeHeroSkeleton } from "./home-hero-skeleton";
import { LatestTransactions } from "./latest-transactions";
import { LeftTodayHero } from "./left-today-hero";
import { NeedsYou } from "./needs-you";
import { OverviewHero } from "./overview-hero";

// Not visible at first paint: load on first use (design.md 7).
const PlanBreakdownDialog = lazy(() => import("@/components/money-plan/plan-breakdown-dialog").then((m) => ({ default: m.PlanBreakdownDialog })));
const PlanSetupDialog = lazy(() => import("@/components/money-plan/plan-setup-dialog").then((m) => ({ default: m.PlanSetupDialog })));

/**
 * Home (route /overview, ADR 0037): one hero ("Month pace": Left to spend today with the month's track, or this week with a "Plan your month" row when there is no plan), the swipeable accounts strip, "Needs you" (hidden when empty) and the latest 5 transactions. Two columns on wide
 * windows. A failed request takes only its own part, with Retry (states.md section 3).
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
  const [open, setOpen] = useState<"breakdown" | "setup" | null>(null);
  const firstName = user.name.split(" ")[0];
  const header = <PageHeader title={firstName ? `Hi, ${firstName}` : "Hi there"} subtitle="Here's where your money stands." />;
  const loading = useDelayedLoading(overview.isPending);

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
              <Link to="/accounts">Add an account</Link>
            </Button>
          }
        />
      </>
    );
  }

  const o = overview.data;
  const today = o?.today ?? deviceToday;
  const failed = !o && overview.isError;
  const retry = () => void overview.refetch();
  return (
    <>
      {header}
      <div className="grid grid-cols-1 items-start gap-4 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
        <div className="flex min-w-0 flex-col gap-4">
          {o ? (
            o.plan ? (
              <LeftTodayHero overview={o} plan={o.plan} onBreakdown={() => setOpen("breakdown")} />
            ) : (
              <OverviewHero overview={o} />
            )
          ) : failed ? (
            <CardError error={overview.error} what="load your spending" onRetry={retry} retrying={overview.isFetching} />
          ) : loading ? (
            <HomeHeroSkeleton label="Loading your spending" />
          ) : null}
          {accounts.isError && !accountList ? (
            <CardError error={accounts.error} what="load your accounts" onRetry={() => void accounts.refetch()} retrying={accounts.isFetching} />
          ) : live.length ? (
            <AccountsStrip accounts={live} />
          ) : !accountList ? (
            <AccountsStripSkeleton />
          ) : null}
          {o ? <NeedsYou today={today} reviewCount={o.reviewCount} billsDue={o.billsDue} weekStartsOn={o.weekStartsOn} /> : null}
        </div>
        <div className="flex min-w-0 flex-col gap-4">
          <LatestTransactions overview={o} categories={categories}>
            {o ? undefined : failed ? (
              <CardError error={overview.error} what="load your latest transactions" onRetry={retry} retrying={overview.isFetching} className="mt-3" />
            ) : loading ? (
              <SkeletonRows count={5} label="Loading your latest transactions" className="-mx-3 mt-2" />
            ) : (
              // Under 300 ms: an empty body, never "No transactions yet" before the answer.
              <span />
            )}
          </LatestTransactions>
        </div>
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
