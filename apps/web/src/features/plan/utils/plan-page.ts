import { addDays, shortDay } from "@trace/shared/dates";
import { formatWhole } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { type BreakdownLine, breakdownLines, shortList } from "@trace/shared/plan-breakdown";
import { monthName } from "@trace/shared/transactions";

// The Plan page's own wording (the shared strings are also the Android app's, so they stay as they are).

/** The month's name, "January". */
export const monthOf = (month: string) => monthName(Number(month.slice(5, 7)) || 1);

/** A past month with no figure and no money in, out or saved: before the first payment, so there is nothing to set up. */
export function nothingRecorded(plan: PlanMonth, today: string): boolean {
  const { needs, wants, savings, unsorted } = plan.spent;
  return plan.month < today.slice(0, 7) && plan.leftToSpend === null && needs + wants + savings + unsorted === 0 && plan.income.cameIn === 0 && plan.savings.saved === 0;
}

/** "About [₹653 a day] for the 20 days left in January." in parts, so the figure can be set bold; null with no per-day figure. */
export function perDayParts(perDay: number | null, daysLeft: number, month: string): { figure: string; rest: string } | null {
  if (perDay === null || daysLeft < 1) return null;
  if (daysLeft === 1) return { figure: formatWhole(perDay), rest: `for today, the last day of ${monthOf(month)}.` };
  return { figure: `${formatWhole(perDay)} a day`, rest: `for the ${daysLeft} days left in ${monthOf(month)}.` };
}

/** "Groceries" reads "groceries" mid-sentence; "EMI" stays as it is. */
const midSentence = (name: string) => (/^\p{Lu}\p{Ll}/u.test(name) ? name.charAt(0).toLowerCase() + name.slice(1) : name);

/** "How we got there": the shared sum in the page's plain words. Only the pay line keeps a detail, what has been received. */
export function sumLines(plan: PlanMonth, categoryName: (id: string | null) => string): BreakdownLine[] {
  const basis = plan.income.basis;
  const kept = shortList(plan.keptForBudgets.items.map((k) => midSentence(categoryName(k.categoryId))));
  const labels = {
    income: basis === "set" ? "Your pay" : basis === "average" ? "Your average pay" : "Left in your budgets",
    savings: "Put aside to save",
    spent: "Spent so far",
    bills: "Bills still to come",
    kept: kept ? `Kept for ${kept}` : "Kept for budgets",
  };
  const received = basis !== "budgets" || plan.income.cameIn > 0 ? `Received so far: ${formatWhole(plan.income.cameIn)}` : null;
  return breakdownLines(plan, categoryName).map((l) => (l.key === "left" ? l : { ...l, label: labels[l.key], detail: l.key === "income" ? received : null }));
}

/** When a bill still due falls: overdue ones say so, today and tomorrow stand out. */
export function billWhen(date: string, today: string): { text: string; tone: "overdue" | "soon" | "later" } {
  const day = shortDay(date, today);
  if (date < today) return { text: `Overdue, was due ${day}`, tone: "overdue" };
  if (date === today) return { text: `Today, ${day}`, tone: "soon" };
  if (date === addDays(today, 1)) return { text: `Tomorrow, ${day}`, tone: "soon" };
  return { text: day, tone: "later" };
}
