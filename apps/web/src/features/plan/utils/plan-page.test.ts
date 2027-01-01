import { describe, expect, it } from "vitest";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { billWhen, nothingRecorded, perDayParts, sumLines } from "./plan-page";

const plan = (over: Partial<Record<string, unknown>> = {}): PlanMonth =>
  ({
    month: "2027-01",
    income: { plan: 6_000_000, basis: "set", cameIn: 1_000_000, average: null },
    savings: { target: 1_200_000, saved: 0, scheduled: 0, setAside: 1_200_000 },
    spent: { needs: 2_000_000, wants: 770_000, savings: 0, unsorted: 0, today: 0 },
    bills: { total: 213_900, items: [{ seriesId: "s", payee: "Power", amount: 213_900, date: "2027-01-13", categoryId: null, bucket: null }] },
    keptForBudgets: {
      total: 510_000,
      items: [
        { categoryId: "g", amount: 340_000 },
        { categoryId: "e", amount: 100_000 },
        { categoryId: "t", amount: 70_000 },
      ],
    },
    budgets: { budgets: [] },
    leftToSpend: 1_306_100,
    ...over,
  }) as unknown as PlanMonth;
const name = (id: string | null) => ({ g: "Groceries", e: "EMI", t: "Transport" })[id ?? ""] ?? "Bill";

describe("sumLines", () => {
  it("words the sum plainly, with what was received under the pay line only", () => {
    const lines = sumLines(plan(), name);
    expect(lines.map((l) => l.label)).toEqual(["Your pay", "Put aside to save", "Spent so far", "Bills still to come", "Kept for groceries, EMI, +1", "Left to spend"]);
    expect(lines.map((l) => l.detail)).toEqual(["Received so far: ₹10,000", null, null, null, null, null]);
  });
  it("names an average and budgets-only income, and over plan", () => {
    expect(sumLines(plan({ income: { plan: 1, basis: "average", cameIn: 0, average: 1 } }), name)[0]?.label).toBe("Your average pay");
    const budgets = sumLines(plan({ income: { plan: null, basis: "budgets", cameIn: 0, average: null }, leftToSpend: -100 }), name);
    expect(budgets[0]).toMatchObject({ label: "Left in your budgets", detail: null });
    expect(budgets.at(-1)?.label).toBe("More than planned");
  });
});

describe("perDayParts", () => {
  it("says the figure and the days left in the month", () => {
    expect(perDayParts(65_300, 20, "2027-01")).toEqual({ figure: "₹653 a day", rest: "for the 20 days left in January." });
    expect(perDayParts(65_300, 1, "2027-01")).toEqual({ figure: "₹653", rest: "for today, the last day of January." });
    expect(perDayParts(null, 20, "2027-01")).toBeNull();
    expect(perDayParts(1, 0, "2027-01")).toBeNull();
  });
});

describe("nothingRecorded", () => {
  const empty = plan({ month: "2026-12", leftToSpend: null, spent: { needs: 0, wants: 0, savings: 0, unsorted: 0, today: 0 }, income: { plan: null, basis: "none", cameIn: 0, average: null } });
  it("is a past month with no figure and no money at all", () => {
    expect(nothingRecorded(empty, "2027-01-01")).toBe(true);
    expect(nothingRecorded(empty, "2026-12-15")).toBe(false);
    expect(nothingRecorded({ ...empty, income: { ...empty.income, cameIn: 100 } }, "2027-01-01")).toBe(false);
    expect(nothingRecorded({ ...empty, savings: { ...empty.savings, saved: 100 } }, "2027-01-01")).toBe(false);
    expect(nothingRecorded(plan({ month: "2026-12" }), "2027-01-01")).toBe(false);
  });
});

describe("billWhen", () => {
  it("marks overdue, today and tomorrow", () => {
    expect(billWhen("2027-01-03", "2027-01-12")).toEqual({ text: "Overdue, was due 3 Jan", tone: "overdue" });
    expect(billWhen("2027-01-12", "2027-01-12")).toEqual({ text: "Today, 12 Jan", tone: "soon" });
    expect(billWhen("2027-01-13", "2027-01-12")).toEqual({ text: "Tomorrow, 13 Jan", tone: "soon" });
    expect(billWhen("2027-01-20", "2027-01-12")).toEqual({ text: "20 Jan", tone: "later" });
  });
});
