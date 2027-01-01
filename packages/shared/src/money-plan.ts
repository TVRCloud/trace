import type { BudgetMonth } from "./budgets";
import { addMonths, daysBetween, daysInMonth } from "./dates";
import type { Paise } from "./money";
import type { Bucket, PlanBasis, PlanCore, PlanInput, PlanRow, PlanSeries, PlanSummary, RoughReason } from "./money-plan-schemas";
import { dueAt, firstIndexOnOrAfter } from "./recurring";

// The money plan (ADR 0036): one pure function works out a month's Left to spend, per day, the split and
// the breakdown from the facts the API reads in one batch. Overview, Plan and the weekly review all use it,
// so no two screens disagree. Pinned by money-plan-golden.json (shared with the Android app).
//
// Left to spend = plan income − savings set aside − spent (needs, wants, not sorted) − bills still due
//                 − what is left of needs budgets (after their own bills).
// Card dues are never subtracted: card spends count when swiped and bill payments are transfers.

/** The Plan screen's one response: the plan plus that month's budgets (the same shape as GET /api/budgets). */
export type MoneyPlan = PlanCore & { budgets: BudgetMonth };

/** Most occurrences one series adds to a month (a daily series), so the CPU cost stays flat. */
export const MAX_PLAN_OCCURRENCES = 31;

type Spent = PlanCore["spent"];
const SPENT_KEY: Record<Bucket, "needs" | "wants" | "savings"> = { need: "needs", want: "wants", savings: "savings" };

/**
 * What one transfer adds to saved: in from a spending account, out to a spending account, else nothing. A credit
 * card never counts as savings (the API refuses it); money to or from one is a card bill, ignored either way.
 */
export function savedBy(row: Pick<PlanRow, "fromSavings" | "toSavings" | "toCard" | "amount">): Paise {
  if (row.toCard) return 0;
  if (row.toSavings && !row.fromSavings) return row.amount;
  if (row.fromSavings && !row.toSavings) return -row.amount;
  return 0;
}

/**
 * A savings-bucket expense paid from an account that already counts as savings (an SIP debited from the investment
 * account the money was moved into): the move in was counted, so it is neither spent nor saved again.
 */
export function isSavingsShuffle(row: { bucket: Bucket | null; fromSavings: boolean }): boolean {
  return row.bucket === "savings" && row.fromSavings;
}

/** A series' role in the plan: a bill still due, money set aside for savings, or neither (income, own transfers, card bills). */
function seriesRole(s: PlanSeries): "bill" | "saving" | null {
  if (s.type === "expense") return isSavingsShuffle(s) ? null : s.bucket === "savings" ? "saving" : "bill";
  if (s.type === "transfer" && s.toSavings && !s.fromSavings && !s.toCard) return "saving";
  return null;
}

/** A series' dates from its next one (or, for a later month, from `from`) up to `end`, at most MAX_PLAN_OCCURRENCES. */
function occurrences(s: PlanSeries, from: string | null, end: string): string[] {
  const rule = { startDate: s.startDate, every: s.every, unit: s.unit };
  let index = from === null ? s.nextIndex : Math.max(s.nextIndex, firstIndexOnOrAfter(rule, from));
  const out: string[] = [];
  while (out.length < MAX_PLAN_OCCURRENCES) {
    const date = dueAt(rule, s.endDate, index);
    if (date === null || date > end) break;
    out.push(date);
    index++;
  }
  return out;
}

const sum = (values: readonly number[]) => values.reduce((a, b) => a + b, 0);

/** The month's money plan. `input.today` is the person's day; a past month is worked out as of its last day. */
export function workOutPlan(input: PlanInput): PlanCore {
  const start = `${input.month}-01`;
  const monthDays = daysInMonth(start);
  const end = `${input.month}-${String(monthDays).padStart(2, "0")}`;
  const when = input.today < start ? "future" : input.today > end ? "past" : "current";
  const today = when === "current" ? input.today : when === "past" ? end : start;
  const partialFrom = when !== "future" && input.firstDate !== null && input.firstDate > start && input.firstDate <= today ? input.firstDate : null;
  const from = partialFrom ?? start;
  const periodDays = daysBetween(from, end);
  const daysLeft = when === "past" ? 0 : daysBetween(today, end);

  // This month's money: came in, spent by bucket, saved by transfers.
  const spent: Spent = { needs: 0, wants: 0, savings: 0, unsorted: 0, today: 0 };
  let cameIn = 0;
  let savedTransfers = 0;
  for (const r of input.rows) {
    if (r.date < start || r.date > end) continue;
    if (r.type === "income") cameIn += r.amount;
    else if (r.type === "transfer") savedTransfers += savedBy(r);
    else if (!isSavingsShuffle(r)) {
      spent[r.bucket ? SPENT_KEY[r.bucket] : "unsorted"] += r.amount;
      if (when === "current" && r.date === today && r.bucket !== "savings") spent.today += r.amount;
    }
  }

  // Plan income: set (prorated in a first partial month) → 3-month average → budgets only → none.
  const hasHistory = input.firstDate !== null && input.firstDate <= `${addMonths(input.month, -3)}-01` && input.incomeByMonth.length === 3;
  const average = hasHistory ? Math.round(sum(input.incomeByMonth) / 3) : null;
  const active = input.budgets.filter((b) => b.active);
  let basis: PlanBasis = "none";
  let planIncome: Paise | null = null;
  // A month that ended before the first payment (or with none ever) was never tracked: no plan, no "left".
  const untracked = when === "past" && (input.firstDate === null || input.firstDate > end);
  if (untracked) basis = "none";
  else if (input.monthlyIncome !== null) {
    basis = "set";
    planIncome = partialFrom ? Math.round((input.monthlyIncome * periodDays) / monthDays) : input.monthlyIncome;
  } else if (average !== null && average > 0) {
    basis = "average";
    planIncome = average;
  } else if (active.length) basis = "budgets";

  // Bills still due (overdue ones included) and savings still scheduled; none for a past month.
  const bills: PlanCore["bills"]["items"] = [];
  let scheduled = 0;
  if (when !== "past") {
    for (const s of input.series) {
      const role = seriesRole(s);
      if (!role) continue;
      for (const date of occurrences(s, when === "future" ? start : null, end)) {
        if (role === "saving") scheduled += s.amount;
        else bills.push({ seriesId: s.id, payee: s.payee, amount: s.amount, date, categoryId: s.categoryId, bucket: s.bucket });
      }
    }
  }
  bills.sort((a, b) => a.date.localeCompare(b.date) || a.seriesId.localeCompare(b.seriesId));
  const billsTotal = sum(bills.map((b) => b.amount));
  const billsIn = (categoryId: string) => sum(bills.filter((b) => b.categoryId === categoryId).map((b) => b.amount));

  // Needs budgets are held back (after their own bills); wants budgets are ceilings and are not.
  const incomeBased = basis === "set" || basis === "average";
  const kept =
    incomeBased && when !== "past"
      ? active
          .filter((b) => b.bucket === "need")
          .map((b) => ({ categoryId: b.categoryId, amount: Math.max(0, b.limit - b.spent - billsIn(b.categoryId)) }))
          .filter((k) => k.amount > 0)
      : [];
  const keptTotal = sum(kept.map((k) => k.amount));

  const saved = savedTransfers + spent.savings;
  const target = planIncome !== null && input.split ? Math.round((planIncome * input.split.savings) / 100) : null;
  const setAside = Math.max(0, target !== null ? Math.max(target, saved + scheduled) : saved + scheduled);
  const spentCounted = spent.needs + spent.wants + spent.unsorted;

  let leftToSpend: Paise | null = null;
  if (planIncome !== null) leftToSpend = planIncome - setAside - spentCounted - billsTotal - keptTotal;
  else if (basis === "budgets") {
    // "From your budgets": what is left of them, less bills in categories without a budget.
    const budgeted = new Set(active.map((b) => b.categoryId));
    const outside = sum(bills.filter((b) => b.categoryId === null || !budgeted.has(b.categoryId)).map((b) => b.amount));
    leftToSpend = sum(active.map((b) => b.limit - b.spent)) - outside;
  }
  const perDay = when === "current" && leftToSpend !== null && leftToSpend >= 0 ? Math.floor((leftToSpend + spent.today) / daysLeft) : null;

  const reasons: RoughReason[] = [];
  if (input.waiting.count > 0) reasons.push("waiting");
  if (basis === "average") reasons.push("average");
  if (!incomeBased) reasons.push("noIncome");
  if (spent.unsorted > 0) reasons.push("unsorted");
  if (partialFrom) reasons.push("partial");

  return {
    month: input.month,
    period: { start, end, today, daysLeft, partialFrom },
    income: { plan: planIncome, basis, cameIn, average },
    savings: { target, saved, scheduled, setAside },
    spent,
    bills: { total: billsTotal, items: bills },
    keptForBudgets: { total: keptTotal, items: kept },
    leftToSpend,
    overBy: leftToSpend !== null && leftToSpend < 0 ? -leftToSpend : null,
    perDay,
    leftToday: perDay === null ? null : perDay - spent.today,
    split: workOutSplit(input, planIncome, { when, from, today, end, periodDays }, spent, bills, saved, target),
    cards: input.cards,
    confidence: {
      level: reasons.length ? "rough" : "good",
      reasons,
      waitingCount: input.waiting.count,
      waitingAmount: input.waiting.amount,
      unsorted: spent.unsorted,
    },
  };
}

type Period = { when: "past" | "current" | "future"; from: string; today: string; end: string; periodDays: number };

/** The needs / wants / savings card: targets from plan income, spent, budgets and bills per bucket, the wants pace. */
function workOutSplit(
  input: PlanInput,
  planIncome: Paise | null,
  period: Period,
  spent: Spent,
  bills: PlanCore["bills"]["items"],
  saved: Paise,
  savingsTarget: Paise | null,
): PlanCore["split"] {
  if (!input.split || planIncome === null || savingsTarget === null) return null;
  const active = input.budgets.filter((b) => b.active);
  const line = (bucket: Bucket, percent: number, spentIn: Paise) => ({
    target: Math.round((planIncome * percent) / 100),
    spent: spentIn,
    inBudgets: sum(active.filter((b) => b.bucket === bucket).map((b) => b.limit)),
    billsDue: sum(bills.filter((b) => b.bucket === bucket).map((b) => b.amount)),
  });
  const wants = line("want", input.split.wants, spent.wants);
  const elapsed = period.when === "past" ? period.periodDays : period.when === "future" ? 0 : daysBetween(period.from, period.today);
  const paceSpent = Math.floor((wants.target * elapsed) / period.periodDays);
  const ahead = spent.wants - paceSpent;
  return {
    percent: input.split,
    needs: line("need", input.split.needs, spent.needs),
    wants: { ...wants, paceSpent, ahead: ahead * 10 > wants.target ? ahead : null },
    savings: { target: savingsTarget, saved, reached: saved >= savingsTarget },
  };
}

/** Overview's `plan`: the figure, per day, confidence and the wants line; null when there is no figure (basis none). */
export function planSummary(plan: PlanCore, dailyLimit: Paise | null): PlanSummary | null {
  if (plan.leftToSpend === null) return null;
  return {
    leftToSpend: plan.leftToSpend,
    overBy: plan.overBy,
    perDay: plan.perDay,
    leftToday: plan.leftToday,
    daysLeft: plan.period.daysLeft,
    basis: plan.income.basis,
    confidence: plan.confidence,
    wants: plan.split ? { target: plan.split.wants.target, spent: plan.split.wants.spent } : null,
    usesDailyLimit: dailyLimit !== null,
  };
}

/** The next date on or after `today` that falls on a card's due day (clamped to short months), or null without one. */
export function nextDueDate(today: string, dueDay: number | null): string | null {
  if (dueDay === null) return null;
  for (const month of [today.slice(0, 7), addMonths(today.slice(0, 7), 1)]) {
    const day = Math.min(dueDay, daysInMonth(`${month}-01`));
    const date = `${month}-${String(day).padStart(2, "0")}`;
    if (date >= today) return date;
  }
  return null;
}
