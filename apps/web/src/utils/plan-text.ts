import { type Paise, formatMoney } from "@trace/shared/money";
import { monthName } from "@trace/shared/transactions";
import type { PlanBasis, PlanCore, WeeklySplit } from "@trace/shared/money-plan-schemas";

// The money plan's words (ADR 0036, research 3.4): the same on Overview, Plan
// and the weekly review. Over plan reads "₹X more than planned", never red,
// never blame.

const money = (p: Paise) => formatMoney(p, { whole: true });
const plural = (n: number, one: string, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;

/** The big figure's words: "₹11,530" left, or "₹2,300 more than planned" when below zero. */
export function leftFigure(left: Paise): { amount: string; over: boolean } {
  return { amount: money(Math.abs(left)), over: left < 0 };
}

/** "Left to spend this month", "Left to spend in November", or the over-plan sentence. */
export function leftCaption(left: Paise, month: string | null): string {
  const when = month ? `in ${monthName(Number(month.slice(5, 7)) || 1)}` : "this month";
  return left < 0 ? `more than planned ${when}` : `Left to spend ${when}`;
}

/** "About ₹990 a day for 12 days", "About ₹990 for today" on the last day; null with no per-day figure. */
export function perDayText(perDay: Paise | null, daysLeft: number): string | null {
  if (perDay === null || daysLeft < 1) return null;
  return daysLeft === 1 ? `About ${money(perDay)} for today, the last day of the month` : `About ${money(perDay)} a day for ${daysLeft} days`;
}

/** Over plan, instead of a per-day figure: "Next month starts in 6 days." */
export function nextMonthText(daysLeft: number): string {
  return daysLeft <= 1 ? "Next month starts tomorrow." : `Next month starts in ${daysLeft} days.`;
}

/** Where the figure comes from, when it isn't the person's own take-home: null for "set". */
export function basisText(basis: PlanBasis): string | null {
  if (basis === "average") return "Based on your average income over the last 3 months";
  if (basis === "budgets") return "From your budgets";
  return null;
}

export type ConfidenceLine = { text: string; to: "/review" | "/categories" | null };

/**
 * Why the figure is rough, the most useful reason first: payments waiting in Review, money not sorted, an average or
 * no income, a first partial month. Null when it is good.
 */
export function confidenceLine(c: PlanCore["confidence"], partialFrom: string | null = null): ConfidenceLine | null {
  if (c.level === "good") return null;
  const has = (r: PlanCore["confidence"]["reasons"][number]) => c.reasons.includes(r);
  if (has("waiting") && c.waitingCount > 0) {
    const what = c.waitingAmount > 0 ? ` (${money(c.waitingAmount)})` : "";
    return { text: `Rough: ${plural(c.waitingCount, "payment")} waiting in Review${what} ${c.waitingCount === 1 ? "isn't" : "aren't"} counted yet`, to: "/review" };
  }
  if (has("unsorted") && c.unsorted > 0) return { text: `Rough: ${money(c.unsorted)} isn't sorted into needs, wants or savings`, to: "/categories" };
  if (has("average")) return { text: "Rough: based on your average income. Set your take-home pay for a firmer figure", to: null };
  if (has("noIncome")) return { text: "Rough: from your budgets only. Add your take-home pay for the full picture", to: null };
  if (has("partial") && partialFrom) return { text: `Rough: counted since you started on ${dayMonth(partialFrom)}`, to: null };
  if (has("partial")) return { text: "Rough: this is your first month, so part of it isn't counted", to: null };
  return { text: "Rough: some of this month's money isn't counted yet", to: null };
}

/** "Wants: ₹17,200 left of ₹26,400", or "Wants: ₹1,200 more than the ₹26,400 planned". */
export function wantsLine(wants: { target: Paise; spent: Paise }): string {
  const left = wants.target - wants.spent;
  return left >= 0 ? `Wants: ${money(left)} left of ${money(wants.target)}` : `Wants: ${money(-left)} more than the ${money(wants.target)} planned`;
}

/** Wants pace: `ahead` is set by the plan only past 10% of the target. No needs warnings, ever. */
export function wantsPaceText(wants: { ahead: Paise | null }): string {
  return wants.ahead !== null && wants.ahead > 0 ? `Wants are ${money(wants.ahead)} ahead of pace.` : "Wants are on pace.";
}

/** "₹5,600 still to save." or "Savings target reached." */
export function savingsText(savings: { target: Paise; saved: Paise; reached: boolean }): string {
  const toGo = savings.target - savings.saved;
  return savings.reached || toGo <= 0 ? "Savings target reached." : `${money(toGo)} still to save.`;
}

/** The soft line when a bucket's budgets add up to more than its target; null when they fit. */
export function overTargetText(bucket: "needs" | "wants", inBudgets: Paise, target: Paise, percent: number): string | null {
  if (inBudgets <= target) return null;
  return `Budgets in ${bucket} add up to ${money(inBudgets)}, ${money(inBudgets - target)} more than your ${percent}%.`;
}

/** The weekly review's line: "This week: ₹3,200 on needs, ₹1,900 on wants. Wants are at 22% of take-home this month (plan 30%)." */
export function weeklySplitText(s: WeeklySplit): string {
  return `This week: ${money(s.needs)} on needs, ${money(s.wants)} on wants. Wants are at ${s.wantsShare}% of take-home this month (plan ${s.planWants}%).`;
}

/** The month-end card: "November ended with ₹6,200 left. Did you move it to savings?" */
export function monthEndText(month: string, left: Paise): string {
  return `${monthName(Number(month.slice(5, 7)) || 1)} ended with ${money(left)} left. Did you move it to savings?`;
}

const SHORT_MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

/** "2026-12-15" → "15 Dec" (day first). */
export function dayMonth(date: string): string {
  return `${Number(date.slice(8, 10))} ${SHORT_MONTHS[Number(date.slice(5, 7)) - 1] ?? ""}`;
}
