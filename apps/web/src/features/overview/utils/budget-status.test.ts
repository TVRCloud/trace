import type { Budget } from "@trace/shared/budgets";
import { describe, expect, it } from "vitest";
import { budgetView, homeBudgets } from "./budget-status";

const budget = (over: Partial<Budget>): Budget => ({ id: "b", categoryId: "c", month: "2026-12", amount: 1000, alertPercent: 80, rollover: false, active: true, carried: 0, limit: 1000, spent: 0, ...over });
const money = (p: number) => `₹${p / 100}`;

describe("budgetView", () => {
  it("on track under the alert level", () => {
    const v = budgetView(budget({ spent: 500 }), money);
    expect(v.status).toEqual({ label: "On track", tone: "good" });
    expect(v.percent).toBe(50);
    expect(v.note).toBe("₹5 left this month");
  });
  it("almost there from the alert level", () => {
    const v = budgetView(budget({ spent: 900 }), money);
    expect(v.status.label).toBe("Almost there");
    expect(v.fill).toBe(90);
  });
  it("over past the limit, with the bar full and the overshoot said", () => {
    const v = budgetView(budget({ spent: 1070 }), money);
    expect(v.status).toEqual({ label: "Over", tone: "bad" });
    expect(v.percent).toBe(107);
    expect(v.fill).toBe(100);
    expect(v.note).toBe("₹0.7 over");
  });
  it("paused budgets say so, and a zero limit never divides by zero", () => {
    expect(budgetView(budget({ active: false }), money).note).toBe("Paused");
    expect(budgetView(budget({ limit: 0, spent: 0 }), money).percent).toBe(0);
  });
  it("exactly used is used up, not over", () => {
    expect(budgetView(budget({ spent: 1000 }), money).note).toBe("Used up");
  });
});

describe("homeBudgets", () => {
  it("lists over budgets first and counts all of them", () => {
    const list = [budget({ id: "a", spent: 100 }), budget({ id: "b", spent: 2000 }), budget({ id: "c", spent: 900 })];
    const { shown, total } = homeBudgets(list, 2);
    expect(shown.map((b) => b.id)).toEqual(["b", "c"]);
    expect(total).toBe(3);
  });
});
