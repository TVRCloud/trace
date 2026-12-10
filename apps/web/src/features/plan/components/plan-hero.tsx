import { type BudgetMonth, dailyPace, monthTotals, sortBudgets } from "@trace/shared/budgets";
import { daysBetween, daysInMonth } from "@trace/shared/dates";
import { formatMoney } from "@trace/shared/money";
import { monthName } from "@trace/shared/transactions";
import { HeroSurface } from "@/components/brand/hero-surface";
import { BudgetRing } from "./budget-ring";

/** The month's ring: what's left (or over), spent of the total limit, and a daily pace for the running month. Only drawn from loaded data. */
export function PlanHero({ data, today }: { data: BudgetMonth; today: string }) {
  const totals = monthTotals(sortBudgets(data.budgets));
  const month = data.month;
  const m = Number(month.slice(5, 7));
  const thisMonth = month === today.slice(0, 7);
  const daysLeft = thisMonth ? daysBetween(today, `${month}-${String(daysInMonth(`${month}-01`)).padStart(2, "0")}`) : 0;
  const pace = thisMonth ? dailyPace(totals.left, daysLeft) : null;
  return (
    <HeroSurface as="section" aria-label="This month" className="p-6">
      <BudgetRing share={totals.limit ? totals.spent / totals.limit : 0} level={totals.level}>
        <div>
          <p className="tabular font-display text-title2">{formatMoney(Math.abs(totals.left), { whole: true })}</p>
          <p className="text-caption text-hero-ink2">{totals.left < 0 ? `Over ${thisMonth ? "this month" : "that month"}` : `Left ${thisMonth ? "this month" : "in " + monthName(m || 1)}`}</p>
        </div>
      </BudgetRing>
      <p className="mt-4 text-center text-footnote text-hero-ink2">
        {formatMoney(totals.spent, { whole: true })} spent of {formatMoney(totals.limit, { whole: true })}
      </p>
      {pace ? <p className="text-center text-footnote text-hero-ink">About {formatMoney(pace, { whole: true })} a day for {daysLeft} more {daysLeft === 1 ? "day" : "days"}</p> : null}
    </HeroSurface>
  );
}
