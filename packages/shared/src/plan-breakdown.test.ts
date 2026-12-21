import { describe, expect, it } from "vitest";
import { breakdownLines, cardDueLines, leftInBudgets, shortList } from "./plan-breakdown";
import { examplePlan } from "./plan-fixture.test-data";

const names: Record<string, string> = { groceries: "Groceries", fuel: "Fuel", rent: "Rent" };
const nameOf = (id: string | null) => (id ? (names[id] ?? "Category") : "Category");

describe("breakdownLines", () => {
  it("explains the figure line by line, ending with Left to spend", () => {
    const lines = breakdownLines(examplePlan(), nameOf);
    expect(lines.map((l) => [l.key, l.amount, l.minus])).toEqual([
      ["income", 8_800_000, false],
      ["savings", 1_760_000, true],
      ["spent", 4_955_000, true],
      ["bills", 432_000, true],
      ["kept", 500_000, true],
      ["left", 1_153_000, false],
    ]);
    expect(lines[0]).toMatchObject({ label: "Take-home pay (set by you)", detail: "Received so far: ₹88,000" });
    expect(lines[1]?.detail).toBe("Saved ₹12,000, ₹5,600 to go");
    expect(lines[2]?.detail).toBe("Needs ₹38,900, wants ₹9,200, not sorted ₹1,450");
    expect(lines[3]?.detail).toBe("Netflix 15 Dec, Airtel 20 Dec, +2");
    expect(lines[4]?.detail).toBe("Groceries ₹1,900, Fuel ₹3,100");
  });

  it("adds up: income less every taken line is what's left", () => {
    const lines = breakdownLines(examplePlan(), nameOf);
    const income = lines[0]?.amount ?? 0;
    const taken = lines.filter((l) => l.minus).reduce((s, l) => s + l.amount, 0);
    expect(income - taken).toBe(1_153_000);
  });

  it("labels the average and leaves out empty lines", () => {
    const plan = examplePlan({
      income: { plan: 8_640_000, basis: "average", cameIn: 0, average: 8_640_000 },
      bills: { total: 0, items: [] },
      keptForBudgets: { total: 0, items: [] },
    });
    const lines = breakdownLines(plan, nameOf);
    expect(lines[0]?.label).toBe("Average income, last 3 months");
    expect(lines.map((l) => l.key)).toEqual(["income", "savings", "spent", "left"]);
  });

  it("reads over plan as more than planned", () => {
    const last = breakdownLines(examplePlan({ leftToSpend: -230_000 }), nameOf).at(-1);
    expect(last).toMatchObject({ label: "More than planned", amount: 230_000 });
  });

  it("from budgets only: what's left in active budgets, less the bills outside them", () => {
    const budget = (categoryId: string, limit: number, spent: number, active = true) =>
      ({ id: categoryId, categoryId, month: "2026-12", amount: limit, alertPercent: 80, rollover: false, active, carried: 0, limit, spent }) as const;
    const plan = examplePlan({
      income: { plan: null, basis: "budgets", cameIn: 0, average: null },
      // Food ₹6,000 (₹2,000 spent), Rent ₹10,000 (₹10,000 spent); a paused budget doesn't count.
      budgets: { month: "2026-12", budgets: [budget("food", 600_000, 200_000), budget("rent", 1_000_000, 1_000_000), budget("fuel", 300_000, 0, false)] },
      // Every bill still due: Netflix (not budgeted, ₹649) and rent (inside its budget).
      bills: {
        total: 164_900,
        items: [
          { seriesId: "s1", payee: "Netflix", amount: 64_900, date: "2026-12-15", categoryId: "subs", bucket: "want" },
          { seriesId: "s2", payee: "Landlord", amount: 100_000, date: "2026-12-24", categoryId: "rent", bucket: "need" },
        ],
      },
      keptForBudgets: { total: 0, items: [] },
      leftToSpend: 335_100,
    });
    const lines = breakdownLines(plan, nameOf);
    expect(lines.map((l) => [l.key, l.amount])).toEqual([
      ["income", 400_000],
      ["bills", 64_900],
      ["left", 335_100],
    ]);
    expect(lines[0]?.label).toBe("Left in your budgets");
    expect(lines[1]).toMatchObject({ label: "Bills due outside your budgets", detail: "Netflix 15 Dec" });
    expect(leftInBudgets(plan)).toBe(400_000);
  });
});

describe("cardDueLines", () => {
  it("lists what each card owes and when, as information", () => {
    expect(cardDueLines(examplePlan().cards)).toEqual(["HDFC ₹22,601 on 5 Jan"]);
    expect(cardDueLines([{ creditLineId: "x", name: "IDFC", owed: 0, dueDate: null }])).toEqual([]);
  });
});

describe("shortList", () => {
  it("shows two and counts the rest", () => {
    expect(shortList(["a", "b", "c"])).toBe("a, b, +1");
    expect(shortList(["a"])).toBe("a");
    expect(shortList([])).toBeNull();
  });
});
