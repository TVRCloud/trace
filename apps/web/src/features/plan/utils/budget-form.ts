import { type Budget, type CreateBudgetInput, type UpdateBudgetInput } from "@trace/shared/budgets";
import { createBudgetSchema } from "@trace/shared/budgets-schemas";
import { amountInputValue, parseAmount } from "@trace/shared/money";

// The budget form's rules, pure so they're tested: values in and out, and
// which field each problem belongs to.

export type BudgetFormValues = { categoryId: string; amount: string; alert: number; rollover: boolean; active: boolean };
export type BudgetField = "categoryId" | "amount";
export type BudgetFieldErrors = Partial<Record<BudgetField, string>>;

export const EMPTY_BUDGET_FORM: BudgetFormValues = { categoryId: "", amount: "", alert: 80, rollover: false, active: true };

/** A new budget's "More options" holds something other than the defaults (a restored draft), so it opens. */
export function hasMoreOptions(v: BudgetFormValues): boolean {
  return v.alert !== EMPTY_BUDGET_FORM.alert || v.rollover !== EMPTY_BUDGET_FORM.rollover || v.active !== EMPTY_BUDGET_FORM.active;
}

/** What "More options" stands at while closed. */
export function moreOptionsNote(v: BudgetFormValues): string {
  const warn = v.active ? `Trace warns you at ${v.alert}%` : "Alerts are off";
  return v.rollover ? `${warn}. Leftover carries over.` : warn;
}

export function budgetFormFrom(b: Budget): BudgetFormValues {
  return { categoryId: b.categoryId, amount: amountInputValue(b.amount), alert: b.alertPercent, rollover: b.rollover, active: b.active };
}

/** Puts each problem at its field (by path); anything else is for the whole form. */
export function budgetFieldErrors(issues: { path: string | readonly PropertyKey[]; message: string }[]): { fields: BudgetFieldErrors; form?: string } {
  const fields: BudgetFieldErrors = {};
  let form: string | undefined;
  for (const issue of issues) {
    const path = typeof issue.path === "string" ? issue.path.split(".")[0] : String(issue.path[0] ?? "");
    if (path === "categoryId" || path === "amount") fields[path] ??= issue.message;
    else form ??= issue.message;
  }
  return { fields, form };
}

/** Checks the values and builds the create request, or says what to fix where. */
export function toCreateBudget(values: BudgetFormValues, id: string, month: string): { ok: true; input: CreateBudgetInput } | { ok: false; fields: BudgetFieldErrors; form?: string } {
  const input = { id, categoryId: values.categoryId, month, amount: parseAmount(values.amount) ?? 0, alertPercent: values.alert, rollover: values.rollover, active: values.active };
  const parsed = createBudgetSchema.safeParse(input);
  if (parsed.success) return { ok: true, input };
  return { ok: false, ...budgetFieldErrors(parsed.error.issues) };
}

/** The edit request: the fields an edit can change (the category and month stay). */
export function toUpdateBudget(values: BudgetFormValues): UpdateBudgetInput {
  return { amount: parseAmount(values.amount) ?? 0, alertPercent: values.alert, rollover: values.rollover, active: values.active };
}
