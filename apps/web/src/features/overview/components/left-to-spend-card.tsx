import { Link } from "@tanstack/react-router";
import { ChevronRight } from "lucide-react";
import { formatMoney } from "@trace/shared/money";
import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import { cn } from "@/lib/utils";
import { barPercent } from "@trace/shared/plan-split";
import { basisText, confidenceLine, nextMonthText, perDayText, wantsLine } from "@trace/shared/plan-text";

const money = (p: number) => formatMoney(p, { whole: true });

/**
 * Overview's Left to spend card (ADR 0036), in place of the daily limit card when a plan exists: what's left today
 * and this month, today's spending against the day's figure, the per-day line, and why it's rough. Tapping the
 * figures opens the breakdown; the rough line goes where it can be fixed. Over plan reads "more than planned".
 */
export function LeftToSpendCard({ plan, onOpen }: { plan: PlanSummary; onOpen: () => void }) {
  const over = plan.overBy !== null && plan.overBy > 0;
  const spentToday = plan.perDay !== null && plan.leftToday !== null ? plan.perDay - plan.leftToday : null;
  const rough = confidenceLine(plan.confidence);
  const basis = basisText(plan.basis);
  return (
    <section className="flex flex-col rounded-xl bg-card ring-1 ring-line2" aria-labelledby="home-left">
      <h2 id="home-left" className="px-5 pt-5 text-headline">
        Left to spend
      </h2>
      <button type="button" onClick={onOpen} className="mx-2 mt-1 mb-2 flex flex-col gap-3 rounded-lg px-3 py-3 text-left outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
        {over ? (
          <span>
            <span className="tabular block font-display text-title2">{money(plan.overBy ?? 0)} more than planned</span>
            <span className="block text-body-sm text-ink2">This month. {nextMonthText(plan.daysLeft)}</span>
          </span>
        ) : (
          <>
            <span className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1">
              {plan.leftToday !== null ? (
                <span className="tabular font-display text-title2">
                  {plan.leftToday >= 0 ? `${money(plan.leftToday)} left today` : `${money(-plan.leftToday)} past today's ${money(plan.perDay ?? 0)}`}
                </span>
              ) : null}
              <span className={cn("tabular", plan.leftToday !== null ? "text-subhead text-ink2" : "font-display text-title2")}>{money(plan.leftToSpend)} this month</span>
            </span>
            {spentToday !== null && plan.perDay ? (
              <span className="flex items-center gap-3">
                <span className="h-1.5 flex-1 overflow-hidden rounded-full bg-card2" aria-hidden="true">
                  <span className="block h-full rounded-full bg-link" style={{ width: `${barPercent(spentToday, plan.perDay)}%` }} />
                </span>
                <span className="tabular text-caption text-ink2">{money(Math.max(0, spentToday))} spent today</span>
              </span>
            ) : null}
            {perDayText(plan.perDay, plan.daysLeft) ? <span className="text-body-sm text-ink">{perDayText(plan.perDay, plan.daysLeft)}</span> : null}
          </>
        )}
        {plan.wants ? <span className="tabular text-footnote text-ink2">{wantsLine(plan.wants)}</span> : null}
        {basis && !rough ? <span className="text-footnote text-ink2">{basis}</span> : null}
        <span className="flex items-center gap-0.5 text-footnote text-link">
          How this is worked out
          <ChevronRight className="size-4" aria-hidden="true" />
        </span>
      </button>
      {rough ? (
        rough.to ? (
          <Link to={rough.to} className="flex items-center gap-2 border-t border-line2 px-5 py-3 text-footnote text-ink2 outline-none hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40">
            <span className="flex-1">{rough.text}</span>
            <ChevronRight className="size-4" aria-hidden="true" />
          </Link>
        ) : (
          <p className="border-t border-line2 px-5 py-3 text-footnote text-ink2">{rough.text}</p>
        )
      ) : null}
    </section>
  );
}
