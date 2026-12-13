import { describe, expect, it } from "vitest";
import { assembleTrends, trendsMonths, type TrendsInput } from "./trends";
import { trendsSchema } from "./trends-schemas";

const FOOD = "food";
const RENT = "rent";
const FUN = "fun";
const SIP = "sip";
const LUNCH = "lunch";
const base: TrendsInput = {
  today: "2026-12-13",
  months: 6,
  selected: null,
  split: true,
  categoryRows: [
    { month: "2026-10", categoryId: FOOD, accountId: "bank", type: "expense", amount: 100 },
    { month: "2026-11", categoryId: FOOD, accountId: "bank", type: "expense", amount: 300 },
    { month: "2026-11", categoryId: LUNCH, accountId: "bank", type: "expense", amount: 50 },
    { month: "2026-12", categoryId: FOOD, accountId: "bank", type: "expense", amount: 200 },
    { month: "2026-12", categoryId: LUNCH, accountId: "bank", type: "expense", amount: 40 },
    { month: "2026-12", categoryId: RENT, accountId: "bank", type: "expense", amount: 1000 },
    { month: "2026-12", categoryId: FUN, accountId: "bank", type: "expense", amount: 70 },
    { month: "2026-12", categoryId: SIP, accountId: "bank", type: "expense", amount: 500 },
    { month: "2026-12", categoryId: SIP, accountId: "invest", type: "expense", amount: 999 },
    { month: "2026-12", categoryId: "pay", accountId: "bank", type: "income", amount: 5000 },
    { month: "2026-11", categoryId: "pay", accountId: "bank", type: "income", amount: 4000 },
    { month: "2025-01", categoryId: FOOD, accountId: "bank", type: "expense", amount: 1 },
  ],
  transferRows: [
    { month: "2026-12", accountId: "bank", toAccountId: "invest", amount: 800 },
    { month: "2026-12", accountId: "invest", toAccountId: "bank", amount: 100 },
    { month: "2026-12", accountId: "bank", toAccountId: "card", amount: 777 },
  ],
  categories: [
    { id: FOOD, parentId: null, bucket: "need" },
    { id: LUNCH, parentId: FOOD, bucket: null },
    { id: RENT, parentId: null, bucket: "need" },
    { id: FUN, parentId: null, bucket: "want" },
    { id: SIP, parentId: null, bucket: "savings" },
  ],
  accounts: [
    { id: "bank", countsAsSavings: false, isCard: false },
    { id: "invest", countsAsSavings: true, isCard: false },
    { id: "card", countsAsSavings: false, isCard: true },
  ],
  payees: [{ name: "Swiggy", count: 3, amount: 90 }],
  firstDate: "2026-10-02",
};

describe("trendsMonths", () => {
  it("ends with the month of today, oldest first, across a year", () => {
    expect(trendsMonths("2026-02-10", 6)).toEqual(["2025-09", "2025-10", "2025-11", "2025-12", "2026-01", "2026-02"]);
  });
});

describe("assembleTrends", () => {
  const t = assembleTrends(base);
  const last = t.periods[5]!;

  it("fits the response contract", () => {
    expect(trendsSchema.safeParse(t).success).toBe(true);
  });
  it("lists the periods oldest first with the current one last and partial", () => {
    expect(t.periods.map((p) => p.key)).toEqual(["2026-07", "2026-08", "2026-09", "2026-10", "2026-11", "2026-12"]);
    expect(last).toMatchObject({ start: "2026-12-01", end: "2026-12-31", current: true, daysLeft: 19, savingsRate: null, refunds: 0 });
    expect(t.periods[4]?.daysLeft).toBeUndefined();
  });
  it("splits spending by bucket (a subcategory inherits), counts savings spending apart and skips a savings-account shuffle", () => {
    expect(last.spent).toEqual({ needs: 1240, wants: 70, unsorted: 0 });
    expect(last.income).toBe(5000);
    // saved: transfer in 800, out 100, the card bill ignored, SIP from bank 500, SIP paid from the investment account skipped.
    expect(last.saved).toBe(1200);
    expect(t.periods[4]).toMatchObject({ spent: { needs: 350, wants: 0, unsorted: 0 }, income: 4000, saved: 0, savingsRate: 0 });
  });
  it("rolls subcategories into their parent and averages the full periods before the selected one from the first month", () => {
    const food = t.categories.find((c) => c.categoryId === FOOD)!;
    expect(food.history).toEqual([0, 0, 0, 100, 350, 240]);
    // Months before the first transaction (Jul to Sep) are not counted: (100 + 350) / 2.
    expect(food).toMatchObject({ bucket: "need", spent: 240, average: 225, change: 15 });
    expect(t.categories.map((c) => c.categoryId)).toEqual([RENT, FOOD, FUN]);
    expect(t.categories.find((c) => c.categoryId === SIP)).toBeUndefined();
    expect(t.categories.find((c) => c.categoryId === RENT)).toMatchObject({ average: 0, change: 1000 });
  });
  it("details another period when selected, and has no usual for the first one", () => {
    const o = assembleTrends({ ...base, selected: "2026-11" });
    expect(o.selected).toBe("2026-11");
    expect(o.categories[0]).toMatchObject({ categoryId: FOOD, spent: 350, average: 100, change: 250 });
    const first = assembleTrends({ ...base, selected: "2026-10" });
    expect(first.categories[0]).toMatchObject({ spent: 100, average: null, change: null });
  });
  it("puts all spending in unsorted when the split is off", () => {
    const p = assembleTrends({ ...base, split: false });
    expect(p.basis).toBe("plain");
    expect(p.periods[5]?.spent).toEqual({ needs: 0, wants: 0, unsorted: 1310 });
    expect(p.categories.every((c) => c.bucket === null)).toBe(true);
  });
  it("gives a savings rate for a full period, null without income", () => {
    const o = assembleTrends({ ...base, today: "2027-01-05", categoryRows: [...base.categoryRows] });
    expect(o.periods.find((p) => p.key === "2026-12")).toMatchObject({ current: false, savingsRate: 24 });
    expect(o.periods.find((p) => p.key === "2026-10")?.savingsRate).toBeNull();
  });
});
