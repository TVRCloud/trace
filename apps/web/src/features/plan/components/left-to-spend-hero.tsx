import { Link } from "@tanstack/react-router";
import { ChevronRight } from "lucide-react";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { HeroSurface } from "@/components/brand/hero-surface";
import { basisText, confidenceLine, leftCaption, leftFigure, nextMonthText, perDayText } from "@trace/shared/plan-text";

/**
 * Plan's one bold thing (ADR 0036): Left to spend for the month, set large; the per-day line while the month runs;
 * why it's rough; and "How this is worked out". Over plan shows how much more than planned, in the same calm ink.
 * Only drawn from loaded data. `thisMonth` false (a past or future month) names the month instead.
 */
export function LeftToSpendHero({ plan, thisMonth, onBreakdown }: { plan: PlanMonth; thisMonth: boolean; onBreakdown: () => void }) {
  const left = plan.leftToSpend ?? 0;
  const figure = leftFigure(left);
  const caption = leftCaption(left, thisMonth ? null : plan.month);
  const perDay = thisMonth ? perDayText(plan.perDay, plan.period.daysLeft) : null;
  const rough = confidenceLine(plan.confidence, plan.period.partialFrom);
  const basis = basisText(plan.income.basis);
  return (
    <HeroSurface as="section" tone="plan" aria-labelledby="plan-left" className="flex flex-col gap-1 p-6">
      <h2 id="plan-left" className="sr-only">
        Left to spend
      </h2>
      {/* One sentence for a screen reader: "₹11,530, Left to spend this month". */}
      <p className="tabular font-display text-figure leading-none" aria-describedby="plan-left-caption">
        {figure.amount}
      </p>
      <p id="plan-left-caption" className="text-body text-hero-ink">
        {figure.over ? caption.charAt(0).toUpperCase() + caption.slice(1) : caption}
      </p>
      {perDay ? <p className="tabular text-body-sm text-hero-ink2">{perDay}</p> : figure.over && thisMonth ? <p className="text-body-sm text-hero-ink2">{nextMonthText(plan.period.daysLeft)}</p> : null}
      {basis && !rough ? <p className="text-footnote text-hero-ink2">{basis}</p> : null}
      {rough ? (
        rough.to ? (
          <Link to={rough.to} className="mt-2 flex items-center gap-1 self-start rounded-sm text-footnote text-hero-ink2 outline-none hover:text-hero-ink focus-visible:ring-3 focus-visible:ring-ring/40">
            {rough.text}
            <ChevronRight className="size-4 shrink-0" aria-hidden="true" />
          </Link>
        ) : (
          <p className="mt-2 text-footnote text-hero-ink2">{rough.text}</p>
        )
      ) : null}
      <button type="button" onClick={onBreakdown} className="mt-4 flex items-center gap-1 self-start rounded-sm text-subhead text-hero-plan-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
        How this is worked out
        <ChevronRight className="size-4" aria-hidden="true" />
      </button>
    </HeroSurface>
  );
}
