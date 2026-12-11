import { type Paise, formatMoney } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { dayMonth } from "./plan-text";

// "How this is worked out" (research 3.4): the figure line by line, so a
// wrong input shows instead of hiding. income − savings − spent − bills due −
// kept for needs budgets = left to spend. Card dues are information only.

export type BreakdownLine = {
  key: "income" | "savings" | "spent" | "bills" | "kept" | "left";
  label: string;
  /** Shown without a sign; `minus` says the line is taken away. */
  amount: Paise;
  minus: boolean;
  detail: string | null;
};

const money = (p: Paise) => formatMoney(p, { whole: true });

/** A short list of names with "+N" for the rest: "Netflix 15 Dec, Airtel 20 Dec, +2". */
export function shortList(items: readonly string[], shown = 2): string | null {
  if (!items.length) return null;
  const head = items.slice(0, shown).join(", ");
  return items.length > shown ? `${head}, +${items.length - shown}` : head;
}

/** What is left in this month's active budgets: Σ(limit − spent). The figure with no income starts from it. */
export function leftInBudgets(plan: Pick<PlanMonth, "budgets">): Paise {
  return plan.budgets.budgets.filter((b) => b.active).reduce((sum, b) => sum + b.limit - b.spent, 0);
}

function incomeLine(plan: PlanMonth): BreakdownLine {
  const { basis, plan: income } = plan.income;
  if (basis === "budgets") {
    return { key: "income", label: "Left in your budgets", amount: leftInBudgets(plan), minus: false, detail: "Add your take-home pay for the full picture" };
  }
  return {
    key: "income",
    label: basis === "set" ? "Take-home pay (set by you)" : "Average income, last 3 months",
    amount: income ?? 0,
    minus: false,
    detail: `Came in so far: ${money(plan.income.cameIn)}`,
  };
}

/** The breakdown's lines, in order, ending with Left to spend. Empty lines (₹0 bills, nothing kept) are left out, except spent. */
export function breakdownLines(plan: PlanMonth, categoryName: (id: string | null) => string): BreakdownLine[] {
  const lines: BreakdownLine[] = [incomeLine(plan)];
  const budgetsOnly = plan.income.basis === "budgets";
  if (!budgetsOnly && plan.savings.setAside > 0) {
    const toGo = Math.max(0, plan.savings.setAside - plan.savings.saved);
    lines.push({
      key: "savings",
      label: "Savings set aside",
      amount: plan.savings.setAside,
      minus: true,
      detail: toGo > 0 ? `Saved ${money(plan.savings.saved)}, ${money(toGo)} to go` : `Saved ${money(plan.savings.saved)}`,
    });
  }
  if (!budgetsOnly) {
    const spent = plan.spent.needs + plan.spent.wants + plan.spent.unsorted;
    const parts = [
      plan.spent.needs ? `needs ${money(plan.spent.needs)}` : null,
      plan.spent.wants ? `wants ${money(plan.spent.wants)}` : null,
      plan.spent.unsorted ? `not sorted ${money(plan.spent.unsorted)}` : null,
    ].filter((x): x is string => x !== null);
    lines.push({ key: "spent", label: "Spent so far", amount: spent, minus: true, detail: parts.length ? capitalise(parts.join(", ")) : null });
  }
  const billName = (b: PlanMonth["bills"]["items"][number]) => `${b.payee ?? categoryName(b.categoryId)} ${dayMonth(b.date)}`;
  if (budgetsOnly) {
    // bills.total is every bill still due; a bill in a budgeted category is already inside its budget, so only the
    // rest comes off: what the plan took away is the budgets' left less the figure.
    const outside = leftInBudgets(plan) - (plan.leftToSpend ?? 0);
    const budgeted = new Set(plan.budgets.budgets.filter((b) => b.active).map((b) => b.categoryId));
    const names = plan.bills.items.filter((b) => !b.categoryId || !budgeted.has(b.categoryId)).map(billName);
    if (outside !== 0) lines.push({ key: "bills", label: "Bills due outside your budgets", amount: outside, minus: true, detail: shortList(names) });
  } else if (plan.bills.total > 0) {
    lines.push({ key: "bills", label: "Bills still due", amount: plan.bills.total, minus: true, detail: shortList(plan.bills.items.map(billName)) });
  }
  if (!budgetsOnly && plan.keptForBudgets.total > 0) {
    const names = plan.keptForBudgets.items.map((k) => `${categoryName(k.categoryId)} ${money(k.amount)}`);
    lines.push({ key: "kept", label: "Kept for needs budgets", amount: plan.keptForBudgets.total, minus: true, detail: shortList(names) });
  }
  const left = plan.leftToSpend ?? 0;
  lines.push({ key: "left", label: left < 0 ? "More than planned" : "Left to spend", amount: Math.abs(left), minus: false, detail: null });
  return lines;
}

/** Card bills as information: "HDFC ₹22,601 on 5 Jan". Already counted when spent, so never taken away. */
export function cardDueLines(cards: PlanMonth["cards"]): string[] {
  return cards.filter((c) => c.owed > 0).map((c) => `${c.name} ${money(c.owed)}${c.dueDate ? ` on ${dayMonth(c.dueDate)}` : ""}`);
}

function capitalise(text: string): string {
  return text.charAt(0).toUpperCase() + text.slice(1);
}
