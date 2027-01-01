import { describe, expect, it } from "vitest";
import { nextDueDate, planSummary, savedBy, workOutPlan } from "./money-plan";
import golden from "./money-plan-golden.json";
import { type PlanInput, planCoreSchema, setBucketsSchema, splitSchema } from "./money-plan-schemas";

// The golden file is shared with the Android app (ADR 0036): both must work out the same plan.

describe("money-plan-golden.json", () => {
  it.each(golden.cases)("$name", ({ input, expected }) => {
    const plan = workOutPlan(input as PlanInput);
    expect(plan).toMatchObject(expected);
    // Every result fits the response contract.
    expect(planCoreSchema.safeParse(plan).success).toBe(true);
  });
});

describe("savedBy", () => {
  it("counts money into savings, subtracts money out to a spending account, and ignores the rest", () => {
    const t = { amount: 100, fromSavings: false, toSavings: false, toCard: false };
    expect(savedBy({ ...t, toSavings: true })).toBe(100);
    expect(savedBy({ ...t, fromSavings: true })).toBe(-100);
    expect(savedBy({ ...t, fromSavings: true, toCard: true })).toBe(0);
    expect(savedBy({ ...t, toSavings: true, toCard: true })).toBe(0);
    expect(savedBy({ ...t, fromSavings: true, toSavings: true })).toBe(0);
    expect(savedBy(t)).toBe(0);
  });
});

describe("planSummary", () => {
  const [first] = golden.cases;
  const plan = workOutPlan(first!.input as PlanInput);
  it("gives Overview the figure, per day, confidence and the wants line", () => {
    expect(planSummary(plan, null)).toMatchObject({ leftToSpend: 1730100, perDay: 147341, daysLeft: 12, basis: "set", wants: { target: 2640000, spent: 920000 }, usesDailyLimit: false });
  });
  it("says a daily limit wins when one is set", () => {
    expect(planSummary(plan, 50000)?.usesDailyLimit).toBe(true);
  });
  it("is null when there is no figure", () => {
    expect(planSummary({ ...plan, leftToSpend: null }, null)).toBeNull();
  });
  it("has nothing for a month that ended before the first payment, so nothing asks about money left over", () => {
    const past = workOutPlan({ ...(first!.input as PlanInput), month: "2026-11", today: "2026-12-05", firstDate: "2026-12-01", rows: [] });
    expect(past.leftToSpend).toBeNull();
    expect(planSummary(past, null)).toBeNull();
  });
});

describe("nextDueDate", () => {
  it("is this month's due day when still ahead, else next month's, clamped to short months", () => {
    expect(nextDueDate("2026-12-20", 25)).toBe("2026-12-25");
    expect(nextDueDate("2026-12-20", 20)).toBe("2026-12-20");
    expect(nextDueDate("2026-12-20", 5)).toBe("2027-01-05");
    expect(nextDueDate("2027-01-31", 30)).toBe("2027-02-28");
    expect(nextDueDate("2026-12-20", null)).toBeNull();
  });
});

describe("splitSchema", () => {
  it("takes whole percents adding up to 100", () => {
    expect(splitSchema.safeParse({ needs: 50, wants: 30, savings: 20 }).success).toBe(true);
    expect(splitSchema.safeParse({ needs: 50, wants: 30, savings: 10 }).success).toBe(false);
    expect(splitSchema.safeParse({ needs: 50.5, wants: 29.5, savings: 20 }).success).toBe(false);
    expect(splitSchema.safeParse({ needs: 110, wants: -30, savings: 20 }).success).toBe(false);
  });
});

describe("setBucketsSchema", () => {
  const id = "0195f3a0-0000-7000-8000-000000000001";
  it("needs a change and takes each category once", () => {
    expect(setBucketsSchema.safeParse({ items: [] }).success).toBe(false);
    expect(setBucketsSchema.safeParse({ items: [], addDefaults: ["emi"] }).success).toBe(true);
    expect(setBucketsSchema.safeParse({ items: [{ id, bucket: "need" }, { id, bucket: "want" }] }).success).toBe(false);
    expect(setBucketsSchema.safeParse({ items: [{ id, bucket: "luxury" }] }).success).toBe(false);
    expect(setBucketsSchema.safeParse({ items: [{ id, bucket: null }] }).success).toBe(true);
  });
});
