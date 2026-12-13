import { formatMoney } from "@trace/shared/money";
import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import type { Overview } from "@trace/shared/overview";
import { ChevronRight } from "lucide-react";
import { HeroSurface } from "@/components/brand/hero-surface";
import { planHeroSummary, weekDirection, weekFooterText } from "../utils/hero-text";
import { leftTodayText } from "../utils/left-today-text";
import { monthPace } from "../utils/month-pace";
import { MonthTrack } from "./month-track";
import { WeekDirection } from "./week-direction";

/**
 * Home's hero when a plan exists (ADR 0037, "Month pace"): one figure for today with "of" the day's amount (or "over",
 * never red), the month as a track with the pace tick, the month's left and days to go, and the week as a footer line.
 * A daily amount of the person's own wins over the plan's per-day figure. The drawing is hidden from screen readers;
 * one sentence carries it. "How this is worked out" opens the breakdown.
 */
export function LeftTodayHero({ overview, plan, onBreakdown }: { overview: Overview; plan: PlanSummary; onBreakdown: () => void }) {
  const text = leftTodayText(overview, plan);
  const pace = monthPace(overview.today, overview.month.spent, plan.leftToSpend);
  const week = overview.week;

  return (
    <HeroSurface as="section" tone="home" aria-label="Left to spend" className="p-6">
      <p className="sr-only">{planHeroSummary(text, pace, week)}</p>
      <div aria-hidden="true">
        <p className="text-subhead text-hero-ink2">{text.label}</p>
        <p className="mt-1 flex items-baseline gap-2.5">
          <span className="tabular font-display text-figure leading-none">{text.figure}</span>
          {text.over ? <span className="font-display text-title3 font-medium">over</span> : null}
          {text.of ? <span className="tabular text-callout text-hero-ink2">{text.of}</span> : null}
        </p>
        <MonthTrack pace={pace} />
        <div className="mt-5 flex flex-wrap justify-between gap-x-3 text-subhead text-hero-ink2">
          {text.month ? (
            <span>
              <b className="tabular font-semibold text-hero-ink">{text.month.amount}</b> {text.month.rest}
            </span>
          ) : null}
          {text.daysToGo ? <span>{text.daysToGo}</span> : null}
        </div>
        <div className="mt-4 flex flex-wrap items-center justify-between gap-x-3 gap-y-1 border-t border-hero-line pt-3.5 text-subhead text-hero-ink2">
          <span>
            This week <b className="tabular font-semibold text-hero-ink">{formatMoney(week.spent, { whole: true })}</b>
          </span>
          <span className="flex items-center gap-1.5">
            <WeekDirection direction={weekDirection(week)} />
            {weekFooterText(week)}
          </span>
        </div>
      </div>
      <button type="button" onClick={onBreakdown} className="mt-3 flex items-center gap-1 rounded-sm text-subhead text-hero-home-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
        How this is worked out
        <ChevronRight className="size-4" aria-hidden="true" />
      </button>
    </HeroSurface>
  );
}
