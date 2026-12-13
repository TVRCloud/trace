import { Link } from "@tanstack/react-router";
import { formatMoney } from "@trace/shared/money";
import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import { type Overview, comparisonText } from "@trace/shared/overview";
import { basisText, confidenceLine, nextMonthText, perDayText } from "@trace/shared/plan-text";
import { ChevronRight, TrendingDown, TrendingUp } from "lucide-react";
import { HeroSurface } from "@/components/brand/hero-surface";

const money = (p: number) => formatMoney(p, { whole: true });

/**
 * Home's one hero when a plan exists (ADR 0037): Left to spend today, the month's figure under it, and what was
 * spent this week against last. A daily amount of the person's own (Plan setup) wins over the plan's per-day figure.
 * Over plan reads "more than planned", never red. "How this is worked out" opens the breakdown.
 */
export function LeftTodayHero({ overview, plan, onBreakdown }: { overview: Overview; plan: PlanSummary; onBreakdown: () => void }) {
  const own = plan.usesDailyLimit ? overview.limits.daily : null;
  const leftToday = own ? own.left : plan.leftToday;
  const over = plan.overBy !== null && plan.overBy > 0;
  const rough = confidenceLine(plan.confidence);
  const basis = basisText(plan.basis);
  const week = overview.week;
  const less = week.spent < week.previousSpent;
  const caption = comparisonText(week, "week", money);
  const monthLine = over ? `${money(plan.overBy ?? 0)} more than planned this month. ${nextMonthText(plan.daysLeft)}` : `${money(plan.leftToSpend)} left this month${perDayText(plan.perDay, plan.daysLeft) ? ` · ${perDayText(plan.perDay, plan.daysLeft)?.toLowerCase()}` : ""}`;

  return (
    <HeroSurface as="section" aria-labelledby="home-left" className="flex flex-col gap-1 p-6">
      <h2 id="home-left" className="text-caption text-hero-ink2">
        {leftToday !== null ? "Left to spend today" : "Left to spend this month"}
      </h2>
      <p className="tabular font-display text-figure leading-none">
        {leftToday !== null ? (leftToday >= 0 ? money(leftToday) : `${money(-leftToday)} over`) : over ? money(plan.overBy ?? 0) : money(plan.leftToSpend)}
      </p>
      {leftToday !== null || over ? <p className="tabular mt-1 text-body-sm text-hero-ink2">{monthLine}</p> : null}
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
      <dl className="mt-5 border-t border-hero-line pt-4">
        <dt className="text-caption text-hero-ink2">Spent this week</dt>
        <dd className="tabular text-headline">{money(week.spent)}</dd>
        <dd className="mt-0.5 flex items-center gap-1.5 text-footnote text-hero-ink2">
          {week.spent !== week.previousSpent ? less ? <TrendingDown className="size-4 text-income" aria-hidden="true" /> : <TrendingUp className="size-4 text-expense" aria-hidden="true" /> : null}
          <span>{caption}</span>
        </dd>
      </dl>
      <button type="button" onClick={onBreakdown} className="mt-3 flex items-center gap-1 self-start rounded-sm text-subhead text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
        How this is worked out
        <ChevronRight className="size-4" aria-hidden="true" />
      </button>
    </HeroSurface>
  );
}
