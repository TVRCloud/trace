import { Link } from "@tanstack/react-router";
import { ChevronRight, Info, Split } from "lucide-react";
import { formatMoney } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { BUCKET_COLORS } from "@trace/shared/plan-buckets";
import { splitLabel } from "@trace/shared/plan-split";
import { basisText, confidenceLine, leftCaption, leftFigure, nextMonthText, overTargetText, perDayText, savingsText, wantsPaceText } from "@trace/shared/plan-text";
import { HeroSurface } from "@/components/brand/hero-surface";
import { Button } from "@/components/ui/button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { PLAN_HERO_CLASS } from "../utils/plan-hero";
import { PlanFigures } from "./plan-figures";
import { SplitBarRow } from "./split-bar-row";

const money = (p: number) => formatMoney(p, { whole: true });

/**
 * Plan's one bold thing (ADR 0036, direction B): the month's Left to spend set large with its per-day line, why it's
 * rough and "How this is worked out"; beside it the needs, wants and savings split as bars against actual (a pace mark
 * on wants, money not sorted, the plan's own sentences); under it take-home, came in, spent and bills due. With the split
 * off, the right side offers it. Over plan shows how much more than planned, in the same calm ink. Only drawn from loaded
 * data. `thisMonth` false (a past or future month) names the month instead.
 */
export function LeftToSpendHero({ plan, thisMonth, label, onBreakdown, onSetUp }: { plan: PlanMonth; thisMonth: boolean; label: string; onBreakdown: () => void; onSetUp: () => void }) {
  const { mask } = useHideBalance();
  const left = plan.leftToSpend ?? 0;
  const figure = leftFigure(left);
  const caption = leftCaption(left, thisMonth ? null : plan.month);
  const perDay = thisMonth ? perDayText(plan.perDay, plan.period.daysLeft) : null;
  const rough = confidenceLine(plan.confidence, plan.period.partialFrom);
  const basis = basisText(plan.income.basis);
  const split = plan.split;
  const offerSplit = !split && (plan.income.basis === "set" || plan.income.basis === "average");
  const notes = split
    ? [overTargetText("needs", split.needs.inBudgets, split.needs.target, split.percent.needs), overTargetText("wants", split.wants.inBudgets, split.wants.target, split.percent.wants)].filter((x): x is string => x !== null)
    : [];
  return (
    <HeroSurface as="section" tone="plan" aria-labelledby="plan-left" className={PLAN_HERO_CLASS}>
      <h2 id="plan-left" className="sr-only">
        Left to spend, {label}
      </h2>
      <div className="grid grid-cols-1 gap-x-[clamp(1.5rem,4vw,3.5rem)] gap-y-6 lg:grid-cols-[minmax(0,5fr)_minmax(0,6fr)]">
        <div className="flex min-w-0 flex-col gap-1.5">
          <p className="text-subhead text-hero-ink2">{label}</p>
          {/* One sentence for a screen reader: "₹11,530, Left to spend this month". The caption sits above the figure on screen. */}
          <div className="flex flex-col-reverse gap-1">
            <p className="tabular font-display text-figure-lg" aria-describedby="plan-left-caption">
              {mask(figure.amount)}
            </p>
            <p id="plan-left-caption" className="text-body text-hero-ink">
              {figure.over ? caption.charAt(0).toUpperCase() + caption.slice(1) : caption}
            </p>
          </div>
          {perDay ? <p className="tabular text-body-sm text-hero-ink2">{mask(perDay)}</p> : figure.over && thisMonth ? <p className="text-body-sm text-hero-ink2">{nextMonthText(plan.period.daysLeft)}</p> : null}
          {basis && !rough ? <p className="text-footnote text-hero-ink2">{basis}</p> : null}
          {rough ? (
            rough.to ? (
              <Link to={rough.to} className="mt-1 flex items-center gap-1 self-start rounded-sm text-footnote text-hero-ink2 outline-none hover:text-hero-ink focus-visible:ring-3 focus-visible:ring-ring/40">
                {rough.text}
                <ChevronRight className="size-4 shrink-0" aria-hidden="true" />
              </Link>
            ) : (
              <p className="mt-1 text-footnote text-hero-ink2">{rough.text}</p>
            )
          ) : null}
          <button type="button" onClick={onBreakdown} className="mt-3 flex items-center gap-1 self-start rounded-sm text-subhead text-hero-plan-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
            How this is worked out
            <ChevronRight className="size-4" aria-hidden="true" />
          </button>
        </div>
        {split ? (
          <div className="flex min-w-0 flex-col justify-center gap-4">
            <div className="flex items-center gap-3">
              <h3 className="flex-1 text-headline">Needs, wants, savings</h3>
              <span className="tabular rounded-full bg-hero-line px-2.5 py-1 text-caption">{splitLabel(split.percent)}</span>
              <button type="button" onClick={onSetUp} aria-label="Change split" className="rounded-sm text-subhead text-hero-plan-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
                Change
              </button>
            </div>
            <SplitBarRow label="Needs" value={split.needs.spent} target={split.needs.target} color={BUCKET_COLORS.need} />
            <SplitBarRow label="Wants" value={split.wants.spent} target={split.wants.target} color={BUCKET_COLORS.want} pace={thisMonth ? split.wants.paceSpent : undefined} />
            <SplitBarRow label="Saved" value={split.savings.saved} target={split.savings.target} color={BUCKET_COLORS.savings} />
            {plan.spent.unsorted > 0 ? (
              <p className="flex flex-wrap items-center gap-x-2 text-footnote text-hero-ink2">
                <span className="size-2 rounded-full" style={{ backgroundColor: BUCKET_COLORS.unsorted }} aria-hidden="true" />
                <span className="tabular">Not sorted {mask(money(plan.spent.unsorted))}</span>
                <Link to="/categories" className="flex items-center rounded-sm text-hero-plan-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
                  Sort these
                  <ChevronRight className="size-4" aria-hidden="true" />
                </Link>
              </p>
            ) : null}
            <p className="tabular text-body-sm">{mask(`${thisMonth ? `${wantsPaceText(split.wants)} ` : ""}${savingsText(split.savings)}`)}</p>
            {notes.map((n) => (
              <p key={n} className="tabular flex items-start gap-2 text-footnote text-hero-ink2">
                <Info className="mt-0.5 size-4 shrink-0" aria-hidden="true" />
                <span>
                  {mask(n)} Change the split or a budget if this month needs it.
                </span>
              </p>
            ))}
          </div>
        ) : (
          <div className="flex min-w-0 flex-col items-start justify-center gap-3">
            <span className="grid size-11 place-items-center rounded-full bg-hero-line" aria-hidden="true">
              <Split className="size-5" />
            </span>
            <h3 className="text-headline">{offerSplit ? "Split your pay into needs, wants and savings" : "Add your take-home pay"}</h3>
            <p className="max-w-[44ch] text-body-sm text-hero-ink2">
              {offerSplit ? "See each part against what you've spent, and how much of this month's savings is still to go." : "Then Trace can set aside savings and show each part of your pay against what you've spent."}
            </p>
            <Button onClick={onSetUp}>{offerSplit ? "Set up the split" : "Open plan setup"}</Button>
          </div>
        )}
      </div>
      <PlanFigures plan={plan} />
    </HeroSurface>
  );
}
