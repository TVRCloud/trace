import { Link } from "@tanstack/react-router";
import type { Category } from "@trace/shared/categories";
import { weeklySplitText } from "@trace/shared/plan-text";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { CalendarDays } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { Button } from "@/components/ui/button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { BiggestPayments } from "./biggest-payments";
import { BudgetsNearLimit } from "./budgets-near-limit";
import { WeekHero } from "./week-hero";
import { WeeklyLimitCard } from "./weekly-limit-card";

/** A short fact as a tile: grows to share its row, wraps when narrow, so the last row stretches and leaves no gap. */
const TILE = "flex-1 basis-[min(100%,16rem)]";

/**
 * One week's numbers: the hero (total, against the week before, income, top categories), then the details in columns that
 * biggest payments and budgets near their limit side by side (one fills the row when the other is absent), then the
 * short facts (weekly amount, needs and wants with the split on, days over the daily limit) as a strip of tiles.
 */
export function WeeklyReviewBody({ data, categories, today }: { data: WeeklyReview; categories: Map<string, Category>; today: string }) {
  const { mask } = useHideBalance();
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
    <div className="flex flex-col gap-4.5">
      <WeekHero data={data} categories={categories} />
      {data.biggest.length || data.budgetsNearLimit.length ? (
        <div className={cn("grid grid-cols-1 gap-4.5", data.biggest.length && data.budgetsNearLimit.length ? "md:grid-cols-2" : null)}>
          <BiggestPayments items={data.biggest} categories={categories} today={today || data.to} />
          <BudgetsNearLimit items={data.budgetsNearLimit} categories={categories} />
        </div>
      ) : null}
      <div className="flex flex-wrap gap-4.5">
        <WeeklyLimitCard spent={data.spent} current={data.running} className={TILE} />
        {data.split ? (
          <Card className={TILE} aria-labelledby="week-split">
            <CardHeader id="week-split" title="Needs and wants" />
            <p className="tabular text-body-sm text-ink">{mask(weeklySplitText(data.split))}</p>
          </Card>
        ) : null}
        {data.daysOverLimit !== null ? (
          <Card className={TILE} aria-labelledby="days-over">
            <CardHeader id="days-over" title="Days over your daily limit" />
            <p className="tabular font-display text-title1">{data.daysOverLimit}</p>
            <p className="text-footnote text-ink2">{data.daysOverLimit === 0 ? "You stayed within it every day." : "Days you spent more than the limit."}</p>
          </Card>
        ) : null}
      </div>
    </div>
  );
}
