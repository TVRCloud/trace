import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";

/** The research's worked example (research 3.5): ₹88,000 take-home, 50/30/20, ₹11,530 left on 20 Dec. */
export function examplePlan(over: Partial<PlanMonth> = {}): PlanMonth {
  return {
    month: "2026-12",
    period: { start: "2026-12-01", end: "2026-12-31", today: "2026-12-20", daysLeft: 12, partialFrom: null },
    income: { plan: 8_800_000, basis: "set", cameIn: 8_800_000, average: 8_640_000 },
    savings: { target: 1_760_000, saved: 1_200_000, scheduled: 0, setAside: 1_760_000 },
    spent: { needs: 3_890_000, wants: 920_000, savings: 500_000, unsorted: 145_000, today: 38_000 },
    bills: {
      total: 432_000,
      items: [
        { seriesId: "s1", payee: "Netflix", amount: 64_900, date: "2026-12-15", categoryId: "subs", bucket: "want" },
        { seriesId: "s2", payee: "Airtel", amount: 99_900, date: "2026-12-20", categoryId: "bills", bucket: "need" },
        { seriesId: "s3", payee: null, amount: 100_000, date: "2026-12-24", categoryId: "rent", bucket: "need" },
        { seriesId: "s4", payee: "Gym", amount: 167_200, date: "2026-12-28", categoryId: "health", bucket: "want" },
      ],
    },
    keptForBudgets: { total: 500_000, items: [{ categoryId: "groceries", amount: 190_000 }, { categoryId: "fuel", amount: 310_000 }] },
    leftToSpend: 1_153_000,
    overBy: null,
    perDay: 99_250,
    leftToday: 61_250,
    split: {
      percent: { needs: 50, wants: 30, savings: 20 },
      needs: { target: 4_400_000, spent: 3_890_000, inBudgets: 4_000_000, billsDue: 0 },
      wants: { target: 2_640_000, spent: 920_000, inBudgets: 1_400_000, billsDue: 64_900, paceSpent: 1_703_200, ahead: null },
      savings: { target: 1_760_000, saved: 1_200_000, reached: false },
    },
    cards: [{ creditLineId: "l1", name: "HDFC", owed: 2_260_100, dueDate: "2027-01-05" }],
    confidence: { level: "rough", reasons: ["waiting", "unsorted"], waitingCount: 4, waitingAmount: 345_000, unsorted: 145_000 },
    budgets: { month: "2026-12", budgets: [] },
    ...over,
  };
}
