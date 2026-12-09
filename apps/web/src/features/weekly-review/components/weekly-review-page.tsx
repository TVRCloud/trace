import { localDate } from "@trace/shared/accounts";
import { useQuery } from "@tanstack/react-query";
import { Link, useNavigate } from "@tanstack/react-router";
import { formatMoney } from "@trace/shared/money";
import { CalendarDays, ChevronLeft, ChevronRight } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { InlineMessage } from "@/components/feedback/inline-message";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { categoriesQuery } from "@/lib/categories";
import { weeklyReviewQuery } from "../api/weekly-review-api";
import { changeText, shiftWeek, weekRangeText } from "../utils/review-text";
import { BiggestPayments } from "./biggest-payments";
import { BudgetsNearLimit } from "./budgets-near-limit";
import { TopCategories } from "./top-categories";

/** Weekly review (issue #42): one week in plain numbers, with arrows to walk back through earlier weeks. */
export function WeeklyReviewPage({ week }: { week?: string }) {
  const navigate = useNavigate();
  const review = useQuery(weeklyReviewQuery(week));
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  // "Today" comes from Overview (the person's own time zone); the page works without it.
  const today = localDate();
  const go = (to: string) => void navigate({ to: "/weekly-review", search: { week: to } });
  const r = review.data;

  const arrows = (
    <div className="flex gap-1">
      <Button variant="secondary" size="icon" aria-label="Week before" disabled={!r} onClick={() => r && go(shiftWeek(r.from, -1))}>
        <ChevronLeft />
      </Button>
      <Button variant="secondary" size="icon" aria-label="Next week" disabled={!r || r.running} onClick={() => r && go(shiftWeek(r.from, 1))}>
        <ChevronRight />
      </Button>
    </div>
  );
  const header = <PageHeader title="Weekly review" subtitle={r ? weekRangeText(r.from, r.to, today || r.to) : undefined} actions={arrows} />;

  if (review.isPending) {
    return (
      <>
        {header}
        <div aria-busy="true" aria-label="Loading your weekly review" className="grid max-w-2xl gap-4">
          <Skeleton className="h-40 rounded-xl" />
          <Skeleton className="h-64 rounded-xl" />
        </div>
      </>
    );
  }
  if (review.isError) {
    return (
      <>
        {header}
        <div className="flex flex-col items-start gap-3">
          <InlineMessage warn message="Your weekly review didn't load. Check your connection and try again." />
          <Button variant="secondary" onClick={() => void review.refetch()}>
            Try again
          </Button>
        </div>
      </>
    );
  }

  const data = review.data;
  if (data.spent === 0 && data.income === 0) {
    return (
      <>
        {header}
        <EmptyState
          icon={CalendarDays}
          title={data.running ? "Nothing yet this week" : "Nothing this week"}
          body={data.running ? "Spending and income show up here as you add them." : "No spending or income was recorded in this week."}
          action={
            <Button asChild variant="secondary">
              <Link to="/transactions">See transactions</Link>
            </Button>
          }
        />
      </>
    );
  }

  return (
    <>
      {header}
      <div className="grid max-w-2xl gap-4">
        <section className="rounded-xl bg-card p-5 ring-1 ring-line2" aria-label="This week in total">
          <p className="text-caption text-ink2">{data.running ? "Spent so far" : "Spent"}</p>
          <p className="tabular font-display text-figure">{formatMoney(data.spent, { whole: true })}</p>
          <p className="mt-1 text-body-sm text-ink2">{changeText(data.spent, data.previousSpent, data.running)}</p>
          <p className="mt-3 text-body-sm">
            <span className="text-ink2">Income </span>
            <span className="tabular text-income">+{formatMoney(data.income, { whole: true })}</span>
          </p>
        </section>
        {data.daysOverLimit !== null ? (
          <section className="rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="days-over">
            <h2 id="days-over" className="text-headline">
              Days over your daily limit
            </h2>
            <p className="tabular font-display text-title1">{data.daysOverLimit}</p>
            <p className="text-footnote text-ink2">{data.daysOverLimit === 0 ? "You stayed within it every day." : "Days you spent more than the limit."}</p>
          </section>
        ) : null}
        <TopCategories items={data.topCategories} total={data.spent} categories={categories} />
        <BiggestPayments items={data.biggest} categories={categories} today={today || data.to} />
        <BudgetsNearLimit items={data.budgetsNearLimit} categories={categories} />
      </div>
    </>
  );
}
