import { Link } from "@tanstack/react-router";
import { ChevronRight, SlidersHorizontal } from "lucide-react";
import type { Category } from "@trace/shared/categories";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { basisText, confidenceLine, leftCaption, leftFigure, nextMonthText } from "@trace/shared/plan-text";
import { HeroSurface } from "@/components/brand/hero-surface";
import { Button } from "@/components/ui/button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { PLAN_HERO_CLASS, PLAN_HERO_GRID } from "../utils/plan-hero";
import { perDayParts } from "../utils/plan-page";
import { PlanSum } from "./plan-sum";

/**
 * Plan's one bold thing (ADR 0036): what can still be spent, set large, with the per-day sentence, why it's rough and
 * "Change my plan"; beside it (below on a narrow page) "How we got there", always open. Over plan shows how much over,
 * in the same calm ink. Only drawn from loaded data. `thisMonth` false (a past or future month) names the month instead.
 */
export function LeftToSpendHero({
  plan,
  categories,
  thisMonth,
  label,
  onBreakdown,
  onSetUp,
}: {
  plan: PlanMonth;
  categories: ReadonlyMap<string, Category>;
  thisMonth: boolean;
  label: string;
  onBreakdown: () => void;
  onSetUp: () => void;
}) {
  const { mask } = useHideBalance();
  const left = plan.leftToSpend ?? 0;
  const figure = leftFigure(left);
  const words = leftCaption(left, thisMonth ? null : plan.month);
  const caption = figure.over ? words.charAt(0).toUpperCase() + words.slice(1) : thisMonth ? "You can still spend" : words;
  const perDay = thisMonth ? perDayParts(plan.perDay, plan.period.daysLeft, plan.month) : null;
  const rough = confidenceLine(plan.confidence, plan.period.partialFrom);
  const basis = basisText(plan.income.basis);
  const roughBody = rough ? (
    <>
      <span className="mt-1.5 size-1.5 shrink-0 self-start rounded-full bg-amber" aria-hidden="true" />
      <span className="sr-only">Estimate. </span>
      {rough.text}
    </>
  ) : null;
  return (
    <HeroSurface as="section" tone="plan" aria-labelledby="plan-left" className={PLAN_HERO_CLASS}>
      <h2 id="plan-left" className="sr-only">
        Left to spend, {label}
      </h2>
      <div className={PLAN_HERO_GRID}>
        <div className="flex min-w-0 flex-col items-start gap-2">
          {/* One sentence for a screen reader: "₹11,530, You can still spend". The caption sits above the figure on screen. */}
          <div className="flex flex-col-reverse gap-1">
            <p className="tabular font-display text-figure-lg" aria-describedby="plan-left-caption">
              {mask(figure.amount)}
            </p>
            <p id="plan-left-caption" className="text-subhead text-hero-ink">
              {caption}
            </p>
          </div>
          {perDay ? (
            <p className="tabular text-body text-hero-ink2">
              About <strong className="font-semibold text-hero-ink">{mask(perDay.figure)}</strong> {perDay.rest}
            </p>
          ) : figure.over && thisMonth ? (
            <p className="text-body-sm text-hero-ink2">{nextMonthText(plan.period.daysLeft)}</p>
          ) : null}
          {basis && !rough ? <p className="text-footnote text-hero-ink2">{basis}</p> : null}
          {rough ? (
            rough.to ? (
              <Link to={rough.to} className="flex min-h-11 items-center gap-2 rounded-sm text-footnote text-hero-ink2 outline-none hover:text-hero-ink focus-visible:ring-3 focus-visible:ring-ring/40">
                {roughBody}
                <ChevronRight className="size-4 shrink-0" aria-hidden="true" />
              </Link>
            ) : (
              <p className="flex items-center gap-2 text-footnote text-hero-ink2">{roughBody}</p>
            )
          ) : null}
          <div className="mt-auto pt-3">
            <Button variant="secondary" onClick={onSetUp}>
              <SlidersHorizontal aria-hidden="true" />
              Change my plan
            </Button>
          </div>
        </div>
        <PlanSum plan={plan} categories={categories} onMore={onBreakdown} />
      </div>
    </HeroSurface>
  );
}
