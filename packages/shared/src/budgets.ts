import { z } from "zod";
import { AMOUNT_MAX } from "./accounts";
import type { Paise } from "./money";
import { todayIn } from "./overview";

// Budgets (issue #22): a monthly limit per spending category, a warning
// level, rollover of what's left, and a pause switch (old Active toggle).

export const ALERT_MIN = 50;
export const ALERT_MAX = 100;

const month = z.string().regex(/^\d{4}-\d{2}$/, "Pick a month.");
const amount = z.number({ message: "Enter an amount greater than 0, like 5000." }).int().positive("Enter an amount greater than 0, like 5000.").max(AMOUNT_MAX);
const alertPercent = z.number().int().min(ALERT_MIN).max(ALERT_MAX);

export const createBudgetSchema = z.object({
  id: z.uuid(),
  categoryId: z.uuid("Pick or type a category."),
  month,
  amount,
  alertPercent: alertPercent.default(80),
  rollover: z.boolean().default(false),
  active: z.boolean().default(true),
});
export type CreateBudgetInput = z.input<typeof createBudgetSchema>;

export const updateBudgetSchema = z
  .object({ amount, alertPercent, rollover: z.boolean(), active: z.boolean() })
  .partial()
  .refine((v) => Object.keys(v).length > 0, "Send at least one change.");
export type UpdateBudgetInput = z.infer<typeof updateBudgetSchema>;

export type BudgetLevel = "ok" | "near" | "over" | "paused";

export type Budget = {
  id: string;
  categoryId: string;
  month: string;
  amount: Paise;
  alertPercent: number;
  rollover: boolean;
  active: boolean;
  /** Left over from last month's budget for this category, when rollover is on. */
  carried: Paise;
  /** amount + carried. */
  limit: Paise;
  spent: Paise;
  /** Last change (Unix ms): send it back as `X-Base-Updated-At` to catch edits from another device (ADR 0032). */
  updatedAt?: number;
};

export type BudgetMonth = { month: string; budgets: Budget[] };

const HOUR_MS = 60 * 60 * 1000;

/** The month it is now in a time zone, as YYYY-MM. */
export function currentMonthIn(timeZone: string, nowMs: number): string {
  return todayIn(timeZone, new Date(nowMs)).slice(0, 7);
}

/**
 * Whether `month` is the current month somewhere on Earth (UTC-12 to UTC+14): a cheap check before reading the
 * person's time zone. Budgets carry only into the person's current month (ADR 0035).
 */
export function isCurrentMonthSomewhere(month: string, nowMs: number): boolean {
  const utcMonth = (offsetHours: number) => new Date(nowMs + offsetHours * HOUR_MS).toISOString().slice(0, 7);
  return month >= utcMonth(-12) && month <= utcMonth(14);
}

/** Last month's leftover that rolls into this month (old rule: never below zero). */
export function carriedOver(previous: { amount: Paise; spent: Paise } | undefined, rollover: boolean): Paise {
  if (!rollover || !previous) return 0;
  return Math.max(previous.amount - previous.spent, 0);
}

export function budgetLevel(b: Pick<Budget, "spent" | "limit" | "alertPercent" | "active">): BudgetLevel {
  if (!b.active) return "paused";
  if (b.spent > b.limit) return "over";
  return b.limit > 0 && (b.spent / b.limit) * 100 >= b.alertPercent ? "near" : "ok";
}

/** Active budgets first, then by share used, highest first (old budgets list). */
export function sortBudgets(budgets: readonly Budget[]): Budget[] {
  const used = (b: Budget) => (b.limit > 0 ? b.spent / b.limit : 0);
  return [...budgets].sort((a, b) => Number(b.active) - Number(a.active) || used(b) - used(a));
}

/** The month as a whole (active budgets only), for the ring hero. Near from 80%. */
export function monthTotals(budgets: readonly Budget[]): { limit: Paise; spent: Paise; left: Paise; level: BudgetLevel } {
  const active = budgets.filter((b) => b.active);
  const limit = active.reduce((s, b) => s + b.limit, 0);
  const spent = active.reduce((s, b) => s + b.spent, 0);
  const level: BudgetLevel = !active.length ? "paused" : spent > limit ? "over" : spent >= limit * 0.8 ? "near" : "ok";
  return { limit, spent, left: limit - spent, level };
}

/** "About ₹X a day for N more days": what's left spread over the rest of the month (today included). */
export function dailyPace(left: Paise, daysLeft: number): Paise | null {
  if (left <= 0 || daysLeft <= 0) return null;
  return Math.floor(left / daysLeft);
}
