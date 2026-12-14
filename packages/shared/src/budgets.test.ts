import { describe, expect, it } from "vitest";
import { type Budget, budgetLevel, isNearLimit, carriedOver, dailyPace, isCurrentMonthSomewhere, monthTotals, sortBudgets } from "./budgets";

const b = (over: Partial<Budget>): Budget => ({
  id: "x", categoryId: "c", month: "2026-11", amount: 1000, alertPercent: 80, rollover: false, active: true, carried: 0, limit: 1000, spent: 0, ...over,
});

describe("budgets", () => {
  it("carries over only what was left, and only with rollover", () => {
    expect(carriedOver({ amount: 1000, spent: 300 }, true)).toBe(700);
    expect(carriedOver({ amount: 1000, spent: 1300 }, true)).toBe(0);
    expect(carriedOver({ amount: 1000, spent: 300 }, false)).toBe(0);
    expect(carriedOver(undefined, true)).toBe(0);
  });

  it("grades a budget", () => {
    expect(budgetLevel(b({ spent: 100 }))).toBe("ok");
    expect(budgetLevel(b({ spent: 800 }))).toBe("near");
    expect(budgetLevel(b({ spent: 1001 }))).toBe("over");
    expect(budgetLevel(b({ spent: 5000, active: false }))).toBe("paused");
  });

  it("sorts over, then near, then on track, then paused; a level by share used", () => {
    const list = [b({ id: "p", active: false, spent: 999 }), b({ id: "low", spent: 100 }), b({ id: "mid", spent: 300 }), b({ id: "near", spent: 850 }), b({ id: "over", spent: 1200 })];
    expect(sortBudgets(list).map((x) => x.id)).toEqual(["over", "near", "mid", "low", "p"]);
    expect(list[0]?.id).toBe("p");
  });

  it("totals the month from active budgets", () => {
    expect(monthTotals([b({ spent: 500 }), b({ spent: 400 }), b({ active: false, spent: 9999 })])).toEqual({ limit: 2000, spent: 900, left: 1100, level: "ok" });
    expect(monthTotals([b({ spent: 850 })]).level).toBe("near");
  });

  it("spreads what's left over the remaining days", () => {
    expect(dailyPace(1000, 3)).toBe(333);
    expect(dailyPace(0, 3)).toBeNull();
  });
});

describe("isCurrentMonthSomewhere", () => {
  it("covers UTC-12 to UTC+14, never a past or future month", () => {
    const now = Date.parse("2026-12-31T11:00:00Z");
    expect(isCurrentMonthSomewhere("2026-12", now)).toBe(true);
    expect(isCurrentMonthSomewhere("2027-01", now)).toBe(true);
    expect(isCurrentMonthSomewhere("2026-11", now)).toBe(false);
    expect(isCurrentMonthSomewhere("2027-02", now)).toBe(false);
    expect(isCurrentMonthSomewhere("2027-01", Date.parse("2026-12-15T00:00:00Z"))).toBe(false);
  });
});

describe("isNearLimit", () => {
  it("uses each budget's own alert percent, and counts over and paused correctly", () => {
    expect(isNearLimit(b({ spent: 600, alertPercent: 50 }))).toBe(true);
    expect(isNearLimit(b({ spent: 600, alertPercent: 80 }))).toBe(false);
    expect(isNearLimit(b({ spent: 1001, alertPercent: 100 }))).toBe(true);
    expect(isNearLimit(b({ spent: 900, active: false }))).toBe(false);
  });
});
