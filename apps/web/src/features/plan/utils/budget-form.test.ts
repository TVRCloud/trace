import { describe, expect, it } from "vitest";
import { EMPTY_BUDGET_FORM, budgetFieldErrors, toCreateBudget, toUpdateBudget } from "./budget-form";

const ID = "0190a0b0-0000-7000-8000-000000000001";
const CAT = "0190a0b0-0000-7000-8000-000000000002";

describe("toCreateBudget", () => {
  it("puts each problem at its own field", () => {
    const result = toCreateBudget(EMPTY_BUDGET_FORM, ID, "2026-12");
    expect(result.ok).toBe(false);
    if (result.ok) return;
    expect(result.fields.categoryId).toBe("Pick or type a category.");
    expect(result.fields.amount).toMatch(/Enter an amount/);
  });

  it("builds the request in paise", () => {
    const result = toCreateBudget({ ...EMPTY_BUDGET_FORM, categoryId: CAT, amount: "5000" }, ID, "2026-12");
    expect(result).toEqual({ ok: true, input: { id: ID, categoryId: CAT, month: "2026-12", amount: 500000, alertPercent: 80, rollover: false, active: true } });
  });
});

describe("toUpdateBudget", () => {
  it("sends only what an edit can change", () => {
    expect(toUpdateBudget({ ...EMPTY_BUDGET_FORM, categoryId: CAT, amount: "12.5" })).toEqual({ amount: 1250, alertPercent: 80, rollover: false, active: true });
  });
});

describe("budgetFieldErrors", () => {
  it("maps API issues by path and keeps the rest for the form", () => {
    expect(budgetFieldErrors([{ path: "amount", message: "Too big" }, { path: "month", message: "Pick a month." }])).toEqual({ fields: { amount: "Too big" }, form: "Pick a month." });
  });
});
