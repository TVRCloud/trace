import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { ChevronRight, Wallet } from "lucide-react";
import { Suspense, lazy, useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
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
import { AccountsStrip, AccountsStripSkeleton } from "./accounts-strip";
import { LatestTransactions } from "./latest-transactions";
import { LeftTodayHero } from "./left-today-hero";
import { NeedsYou } from "./needs-you";
import { OverviewHero } from "./overview-hero";

// Not visible at first paint: load on first use (design.md 7).
const PlanBreakdownDialog = lazy(() => import("@/components/money-plan/plan-breakdown-dialog").then((m) => ({ default: m.PlanBreakdownDialog })));
const PlanSetupDialog = lazy(() => import("@/components/money-plan/plan-setup-dialog").then((m) => ({ default: m.PlanSetupDialog })));

/**
 * Home (route /overview, ADR 0037): one hero (Left to spend today, or the spending hero with a "Plan your month"
 * link when there is no plan), the swipeable accounts strip, "Needs you" (hidden when empty) and the latest 5 transactions. Two columns on wide
 * windows. A failed request takes only its own part, with Retry (states.md section 3).
 */
export function OverviewPage() {
  const { user } = useShell();
  const overview = useQuery(overviewQuery);
  const deviceToday = useToday();
  const accounts = useQuery(accountsQuery);
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const live = (accounts.data ?? []).filter((a) => a.archivedAt === null);
  const [open, setOpen] = useState<"breakdown" | "setup" | null>(null);
  const firstName = user.name.split(" ")[0];
  const header = <PageHeader title={firstName ? `Hi, ${firstName}` : "Hi there"} subtitle="Here's where your money stands." />;
  const loading = useDelayedLoading(overview.isPending);

  if (accounts.isSuccess && !accounts.data.some((a) => a.archivedAt === null)) {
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
              <>
                <OverviewHero overview={o} />
                <Link to="/plan" className="group flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
                  <span className="min-w-0 flex-1">
                    <span className="block text-headline">Plan your month</span>
                    <span className="block text-footnote text-ink2">Tell Trace what you take home to see what's left to spend each day.</span>
                  </span>
                  <ChevronRight className="size-5 text-ink3" aria-hidden="true" />
                </Link>
              </>
            )
          ) : failed ? (
            <CardError error={overview.error} what="load your spending" onRetry={retry} retrying={overview.isFetching} />
          ) : loading ? (
            <SkeletonHero label="Loading your spending" />
          ) : null}
          {accounts.isError && !accounts.data ? (
            <CardError error={accounts.error} what="load your accounts" onRetry={() => void accounts.refetch()} retrying={accounts.isFetching} />
          ) : live.length ? (
            <AccountsStrip accounts={live} />
          ) : accounts.isPending ? (
            <AccountsStripSkeleton />
          ) : null}
          {o ? <NeedsYou today={today} reviewCount={o.reviewCount} /> : null}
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
