import type { Overview } from "@trace/shared/overview";
import { formatMoney } from "@trace/shared/money";
import { ArrowRight } from "lucide-react";
import { HeroSurface } from "@/components/brand/hero-surface";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { todayLimitLine } from "../utils/left-today-text";
import { weekCompareText, weekDirection, weekHeroSummary } from "../utils/hero-text";
import { HERO_CLASS } from "./left-today-hero";
import { WeekBars } from "./week-bars";
import { WeekDirection } from "./week-direction";

/**
 * Home's hero when there is no plan (ADR 0037, "Month pace"): the same card as the plan hero, with this week's spending,
 * how it compares with this time last week, the week's bars (today in ember) and a "Plan your month" link that says what it
 * gives. The drawing is hidden from screen readers; one sentence carries it. The balance lives on Accounts.
 */
export function OverviewHero({ overview }: { overview: Overview }) {
  const { mask } = useHideBalance();
  const week = overview.week;
  const todayLine = todayLimitLine(overview.limits.daily);

  return (
    <HeroSurface as="section" tone="home" aria-label="Spending" className={HERO_CLASS}>
      <p className="sr-only">{mask(weekHeroSummary(week, todayLine))}</p>
      <div aria-hidden="true" className="relative grid flex-1 gap-x-8 gap-y-4 md:grid-cols-[minmax(0,2fr)_minmax(0,3fr)] md:items-end">
        <div className="flex flex-col gap-3">
          <p className="text-subhead text-hero-ink2">Spent this week</p>
          <p className="tabular font-display text-figure-lg">{mask(formatMoney(week.spent, { whole: true }))}</p>
          <p className="flex items-center gap-1.5 text-subhead text-hero-ink2">
            <WeekDirection direction={weekDirection(week)} />
            <span>{mask(weekCompareText(week))}</span>
          </p>
          {todayLine ? <p className="tabular text-footnote text-hero-ink2">{mask(todayLine)}</p> : null}
        </div>
        <WeekBars days={week.days} today={overview.today} className="h-28 gap-2.5 md:h-40" />
      </div>
      <TextLink to="/plan" tone="home" className="relative mt-auto">
        <span>
          Plan your month<span className="font-normal text-hero-ink2"> and see what you can spend each day</span>
        </span>
        <ArrowRight aria-hidden="true" />
      </TextLink>
    </HeroSurface>
  );
}
