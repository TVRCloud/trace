import { Link } from "@tanstack/react-router";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { CalendarDays } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { Button } from "@/components/ui/button";
import { weeklySplitText } from "@trace/shared/plan-text";
import { changeText } from "../utils/review-text";
import { BiggestPayments } from "./biggest-payments";
import { BudgetsNearLimit } from "./budgets-near-limit";
import { TopCategories } from "./top-categories";
import { WeeklyLimitCard } from "./weekly-limit-card";

/** One week's numbers: the total, the needs and wants line (with the split on), days over the daily limit, top categories, biggest payments and budgets near their limit. */
export function WeeklyReviewBody({ data, categories, today }: { data: WeeklyReview; categories: Map<string, Category>; today: string }) {
  if (data.spent === 0 && data.income === 0) {
    return (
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
    );
  }

  return (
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
      <WeeklyLimitCard spent={data.spent} current={data.running} />
      {data.split ? (
        <section className="rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="week-split">
          <h2 id="week-split" className="text-headline">
            Needs and wants
          </h2>
          <p className="tabular mt-1 text-body-sm text-ink">{weeklySplitText(data.split)}</p>
        </section>
      ) : null}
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
  );
}
