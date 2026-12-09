import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { netWorthOf } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { dayLabel } from "@trace/shared/transactions";
import { ChartPie, ChevronRight, HandCoins, ListChecks, CalendarClock, CalendarDays, Target, Wallet } from "lucide-react";
import { CategoryToken } from "@/components/brand/category-token";
import { EmptyState } from "@/components/feedback/empty-state";
import { InlineMessage } from "@/components/feedback/inline-message";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { overviewQuery } from "../api/overview-api";
import { AccountsStrip } from "./accounts-strip";
import { DueThisWeekCard } from "./due-this-week-card";
import { OverviewHero } from "./overview-hero";
import { SpendLimitCard } from "./spend-limit-card";
import { SpendingCard } from "./spending-card";

/**
 * Overview (old Home): the spending hero, what needs review, your accounts,
 * your plan, the latest transactions and spending by category. Two columns
 * on wide windows.
 */
export function OverviewPage() {
  const { user } = useShell();
  const overview = useQuery(overviewQuery);
  const accounts = useQuery(accountsQuery);
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const live = (accounts.data ?? []).filter((a) => a.archivedAt === null);
  const firstName = user.name.split(" ")[0];
  const header = <PageHeader title={firstName ? `Hi, ${firstName}` : "Hi there"} subtitle="Here's where your money stands." />;

  if (overview.isPending || accounts.isPending) {
    return (
      <>
        {header}
        <div aria-busy="true" aria-label="Loading your overview" className="grid grid-cols-1 gap-4 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
          <Skeleton className="h-[22rem] rounded-xl" />
          <Skeleton className="h-[22rem] rounded-xl" />
        </div>
      </>
    );
  }
  if (overview.isError || accounts.isError) {
    return (
      <>
        {header}
        <div className="flex flex-col items-start gap-3">
          <InlineMessage warn message="Your overview didn't load. Check your connection and try again." />
          <Button variant="secondary" onClick={() => void Promise.all([overview.refetch(), accounts.refetch()])}>
            Try again
          </Button>
        </div>
      </>
    );
  }
  if (!live.length) {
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
  const today = o.today;
  return (
    <>
      {header}
      <div className="grid grid-cols-1 items-start gap-4 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
        <div className="flex min-w-0 flex-col gap-4">
          <OverviewHero overview={o} balance={netWorthOf(accounts.data).total} />
          <SpendLimitCard limits={o.limits} />
          <DueThisWeekCard today={today} />
          {o.reviewCount ? (
            <DoorRow to="/review" icon={ListChecks} title={`${o.reviewCount} payments to review`} detail="Check what came in from your bank" />
          ) : null}
          <DoorRow to="/weekly-review" icon={CalendarDays} title="Weekly review" detail="How this week went, and the one before" />
          <AccountsStrip accounts={live} />
          <section aria-labelledby="home-plan">
            <h2 id="home-plan" className="mb-2 text-headline">
              Your plan
            </h2>
            <div className="grid grid-cols-2 gap-3">
              <DoorRow to="/plan" icon={Target} title="Budgets" detail={budgetDetail(o.budgets)} />
              <DoorRow to="/plan" icon={HandCoins} title="Lent and borrowed" detail="Coming soon" />
              <DoorRow to="/plan" icon={ChartPie} title="Goals" detail="Coming soon" />
              <DoorRow to="/recurring" icon={CalendarClock} title="Bills and recurring" detail="What repeats, and what is due" />
              <DoorRow to="/plan" icon={ChevronRight} title="All of Plan" detail="Budgets, goals and bills" />
            </div>
          </section>
        </div>
        <div className="flex min-w-0 flex-col gap-4">
          <section className="rounded-xl bg-card p-5 ring-1 ring-line2">
            <div className="flex items-baseline justify-between">
              <h2 className="text-headline">Latest transactions</h2>
              <Link to="/transactions" className="text-subhead text-link hover:underline">
                See all
              </Link>
            </div>
            {o.recent.length ? (
              <ul className="mt-2 divide-y divide-line2">
                {o.recent.map((t) => {
                  const category = categories.get(t.categoryId ?? "");
                  return (
                    <li key={t.id} className="flex items-center gap-3 py-2.5">
                      <CategoryToken category={category} transfer={t.type === "transfer"} className="size-9" />
                      <span className="min-w-0 flex-1">
                        <span className="block truncate text-body-sm">{t.payee || (t.type === "transfer" ? "Transfer" : (category?.name ?? "Other"))}</span>
                        <span className="block text-caption text-ink2">{dayLabel(t.localDate, today)}</span>
                      </span>
                      <span className={`tabular text-subhead ${t.type === "income" ? "text-income" : "text-ink"}`}>
                        {t.type === "expense" ? "−" : t.type === "income" ? "+" : ""}
                        {formatMoney(t.amount)}
                      </span>
                    </li>
                  );
                })}
              </ul>
            ) : (
              <p className="mt-2 text-body-sm text-ink2">No transactions yet.</p>
            )}
          </section>
          <SpendingCard overview={o} categories={categories} />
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
