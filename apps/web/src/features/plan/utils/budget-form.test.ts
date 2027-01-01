import { describe, expect, it } from "vitest";
import { EMPTY_BUDGET_FORM, budgetFieldErrors, hasMoreOptions, moreOptionsNote, toCreateBudget, toUpdateBudget } from "./budget-form";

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

describe("More options", () => {
  it("is filled only away from the defaults", () => {
    expect(hasMoreOptions({ ...EMPTY_BUDGET_FORM, amount: "5000", categoryId: CAT })).toBe(false);
    expect(hasMoreOptions({ ...EMPTY_BUDGET_FORM, alert: 90 })).toBe(true);
    expect(hasMoreOptions({ ...EMPTY_BUDGET_FORM, rollover: true })).toBe(true);
    expect(hasMoreOptions({ ...EMPTY_BUDGET_FORM, active: false })).toBe(true);
  });

  it("says what applies while closed", () => {
    expect(moreOptionsNote(EMPTY_BUDGET_FORM)).toBe("Trace warns you at 80%");
    expect(moreOptionsNote({ ...EMPTY_BUDGET_FORM, alert: 90, rollover: true })).toBe("Trace warns you at 90%. Leftover carries over.");
    expect(moreOptionsNote({ ...EMPTY_BUDGET_FORM, active: false })).toBe("Alerts are off");
  });
});
