import { formatMoney } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { Link } from "@tanstack/react-router";
import { ChevronRight } from "lucide-react";
import { HeroSurface } from "@/components/brand/hero-surface";
import { todayLimitLine } from "../utils/left-today-text";
import { weekCompareText, weekDirection, weekHeroSummary } from "../utils/hero-text";
import { WeekBars } from "./week-bars";
import { WeekDirection } from "./week-direction";

/**
 * Home's hero when there is no plan (ADR 0037, "Month pace"): this week's spending, how it compares with by now last
 * week, the week's bars (today in ember) and an inset "Plan your month" row that says what it gives. Same layout as the
 * plan hero. The drawing is hidden from screen readers; one sentence carries it. The balance lives on Accounts.
 */
export function OverviewHero({ overview }: { overview: Overview }) {
  const week = overview.week;
  const todayLine = todayLimitLine(overview.limits.daily);

  return (
    <HeroSurface as="section" tone="home" aria-label="Spending" className="p-6">
      <p className="sr-only">{weekHeroSummary(week, todayLine)}</p>
      <div aria-hidden="true">
        <p className="text-subhead text-hero-ink2">Spent this week</p>
        <p className="tabular mt-1 font-display text-figure leading-none">{formatMoney(week.spent, { whole: true })}</p>
        <p className="mt-2 flex items-center gap-1.5 text-subhead text-hero-ink2">
          <WeekDirection direction={weekDirection(week)} />
          <span>{weekCompareText(week)}</span>
        </p>
        {todayLine ? <p className="tabular mt-1 text-footnote text-hero-ink2">{todayLine}</p> : null}
        <WeekBars days={week.days} today={overview.today} />
      </div>
      <Link to="/plan" className="mt-4 flex items-center justify-between gap-3 rounded-sm border-t border-hero-line pt-3.5 outline-none hover:opacity-80 focus-visible:ring-3 focus-visible:ring-ring/40">
        <span className="min-w-0">
          <span className="block text-callout font-semibold text-hero-home-link">Plan your month</span>
          <span className="block text-footnote text-hero-ink2">See what you can spend each day</span>
        </span>
        <ChevronRight className="size-4 shrink-0 text-hero-home-link" aria-hidden="true" />
      </Link>
    </HeroSurface>
  );
}
