import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import type { Overview } from "@trace/shared/overview";
import { ArrowRight } from "lucide-react";
import { HeroSurface } from "@/components/brand/hero-surface";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { planHeroSummary } from "../utils/hero-text";
import { leftTodayText } from "../utils/left-today-text";
import { type MonthPace, monthPace } from "../utils/month-pace";
import { HeroCurve } from "./hero-curve";
import { MonthTrack } from "./month-track";

/** Home hero padding, shared with the no-plan hero and its skeleton. */
export const HERO_CLASS = "flex min-h-[16.25rem] flex-col gap-4 rounded-lg p-[clamp(1.25rem,2.5vw,1.875rem)]";

function PaceBadge({ state }: { state: MonthPace["state"] }) {
  if (state === "none") return null;
  const over = state === "over";
  return (
    <span className={cn("shrink-0 rounded-full px-2.5 py-1 text-caption ring-1 ring-hero-line", over ? "bg-warning text-on-warning" : "bg-hero-home-end text-hero-home-link")}>{over ? "Over pace" : "On pace"}</span>
  );
}

/**
 * Home's hero when a plan exists (ADR 0037, "Month pace"; direction B): "Left to spend today" with the big figure and
 * "of" the day's amount, a status pill (On pace or Over pace), the month as a track with today's tick, what is left this
 * month and the days to go, and an ember curve of the month's spending behind it. A daily amount of the person's own wins
 * over the plan's per-day figure. The drawing is hidden from screen readers; one sentence carries it. "How this is worked
 * out" opens the breakdown.
 */
export function LeftTodayHero({ overview, plan, onBreakdown }: { overview: Overview; plan: PlanSummary; onBreakdown: () => void }) {
  const { mask } = useHideBalance();
  const text = leftTodayText(overview, plan);
  const pace = monthPace(overview.today, overview.month.spent, plan.leftToSpend);

  return (
    <HeroSurface as="section" tone="home" aria-label="Left to spend" className={HERO_CLASS}>
      <p className="sr-only">{mask(planHeroSummary(text, pace, overview.week))}</p>
      <HeroCurve overview={overview} />
      <div aria-hidden="true" className="relative flex items-center justify-between gap-3">
        <span className="text-subhead text-hero-ink2">{text.label}</span>
        <PaceBadge state={pace.state} />
      </div>
      <p aria-hidden="true" className="relative flex flex-wrap items-baseline gap-x-3.5 gap-y-1">
        <span className="tabular font-display text-figure-lg">{mask(text.figure)}</span>
        {text.over ? <span className="font-display text-title3 font-medium">over</span> : null}
        {text.of ? <span className="tabular text-callout text-hero-ink2">{mask(text.of)}{text.today ? " today" : ""}</span> : null}
      </p>
      <div aria-hidden="true" className="relative max-w-[22rem]">
        <MonthTrack pace={pace} />
        <div className="mt-2.5 flex flex-wrap justify-between gap-x-3 text-footnote text-hero-ink2">
          {text.month ? (
            <span className="tabular">
              {mask(text.month.amount)} {text.month.rest}
            </span>
          ) : null}
          {text.daysToGo ? <span>{text.daysToGo}</span> : null}
        </div>
      </div>
      <button
        type="button"
        onClick={onBreakdown}
        className="relative mt-auto flex w-fit items-center gap-1.5 rounded-sm text-subhead text-hero-home-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40"
      >
        How this is worked out
        <ArrowRight className="size-4" aria-hidden="true" />
      </button>
    </HeroSurface>
  );
}
