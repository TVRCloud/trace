// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { afterEach, describe, expect, it, vi } from "vitest";
import { BillsCard } from "./bills-card";
import { LeftToSpendHero } from "./left-to-spend-hero";
import { PayCard } from "./pay-card";
import { PlanSummary } from "./plan-summary";

const state = { hidden: false };
vi.mock("@tanstack/react-router", () => ({ Link: ({ children, to, search }: { children: React.ReactNode; to: string; search?: Record<string, string> }) => <a href={search ? `${to}?${new URLSearchParams(search)}` : to}>{children}</a> }));
vi.mock("@tanstack/react-query", () => ({ useQuery: () => ({ data: undefined }), queryOptions: (o: unknown) => o }));
vi.mock("@/components/layout/shell-context", () => ({ useShell: () => ({ openNewEntry: vi.fn() }) }));
vi.mock("@/hooks/use-hide-balance", () => ({
  useHideBalance: () => ({ hidden: state.hidden, mask: (t: string) => (state.hidden ? t.replace(/\d[\d,]*/g, "••") : t) }),
}));
vi.mock("@/lib/accounts", () => ({ accountsQuery: {} }));
vi.mock("../hooks/use-month-end", () => ({ useMonthEnd: () => ({ month: null, left: null }) }));

afterEach(() => {
  cleanup();
  state.hidden = false;
});

const bill = (n: number) => ({ seriesId: `s${n}`, payee: n === 2 ? null : `Bill ${n}`, amount: 29_900, date: `2027-01-${String(12 + n).padStart(2, "0")}`, categoryId: n === 2 ? "c" : null, bucket: null });
const plan = (over: Record<string, unknown> = {}): PlanMonth =>
  ({
    month: "2027-01",
    period: { daysLeft: 20, partialFrom: null },
    income: { plan: 6_000_000, basis: "set", cameIn: 0, average: null },
    savings: { target: 1_200_000, saved: 500_000, scheduled: 0, setAside: 1_200_000 },
    spent: { needs: 2_000_000, wants: 770_000, savings: 0, unsorted: 10_000, today: 0 },
    bills: { total: 0, items: [] },
    keptForBudgets: { total: 0, items: [] },
    budgets: { budgets: [] },
    leftToSpend: 1_306_100,
    perDay: 65_300,
    split: {
      percent: { needs: 50, wants: 30, savings: 20 },
      needs: { target: 3_000_000, spent: 2_140_000, inBudgets: 0, billsDue: 0 },
      wants: { target: 1_800_000, spent: 630_000, inBudgets: 0, billsDue: 0, paceSpent: 600_000, ahead: null },
      savings: { target: 1_200_000, saved: 500_000, reached: false },
    },
    cards: [],
    confidence: { level: "good", reasons: [], waitingCount: 0, waitingAmount: 0, unsorted: 0 },
    ...over,
  }) as unknown as PlanMonth;
const categories = new Map([["c", { id: "c", name: "Mobile" } as never]]);
const hero = (p: PlanMonth, thisMonth = true, onSetUp = vi.fn(), onBreakdown = vi.fn()) =>
  render(<LeftToSpendHero plan={p} categories={categories} thisMonth={thisMonth} label="January 2027" onSetUp={onSetUp} onBreakdown={onBreakdown} />);

describe("LeftToSpendHero", () => {
  it("says what can still be spent, how much a day, and how we got there", () => {
    const onSetUp = vi.fn();
    const onBreakdown = vi.fn();
    const { container } = hero(plan(), true, onSetUp, onBreakdown);
    expect(screen.getByText("You can still spend")).toBeTruthy();
    expect(container.textContent).toContain("About ₹653 a day for the 20 days left in January.");
    expect(container.querySelector("dl")?.textContent).toContain("Your pay");
    expect(container.querySelector("dl")?.textContent).toContain("minus − ₹12,000");
    fireEvent.click(screen.getByText("Change my plan"));
    fireEvent.click(screen.getByText("More detail"));
    expect(onSetUp).toHaveBeenCalled();
    expect(onBreakdown).toHaveBeenCalled();
  });
  it("shows how much over, and names another month", () => {
    const over = hero(plan({ leftToSpend: -200_000, perDay: null }));
    expect(screen.getByText("More than planned this month")).toBeTruthy();
    expect(over.container.textContent).toContain("Next month starts in 20 days.");
    cleanup();
    hero(plan({ month: "2026-12", perDay: null }), false);
    expect(screen.getByText("Left to spend in December")).toBeTruthy();
  });
  it("masks every figure while balances are hidden", () => {
    state.hidden = true;
    expect(hero(plan()).container.textContent).not.toMatch(/₹\d/);
  });
});

describe("PlanSummary", () => {
  it("says nothing was recorded for a month before the first payment, with no set-up button", () => {
    const empty = plan({ month: "2026-12", leftToSpend: null, split: null, spent: { needs: 0, wants: 0, savings: 0, unsorted: 0, today: 0 }, savings: { target: null, saved: 0, scheduled: 0, setAside: 0 } });
    render(<PlanSummary plan={empty} categories={categories} label="December 2026" dimmed={false} loading={false} today="2027-01-12" thisMonth={false} onSetUp={vi.fn()} onBreakdown={vi.fn()} />);
    expect(screen.getByText("Nothing recorded in December 2026")).toBeTruthy();
    expect(screen.getByText("Trace counts from your first payment.")).toBeTruthy();
    expect(screen.queryByRole("button")).toBeNull();
  });
});

describe("BillsCard", () => {
  it("lists five bills, naming one with no payee by its category", () => {
    render(<BillsCard plan={plan({ bills: { total: 0, items: [1, 2, 3, 4, 5, 6].map(bill) } })} categories={categories} today="2027-01-12" />);
    expect(screen.getAllByRole("listitem")).toHaveLength(5);
    expect(screen.getByText("Mobile")).toBeTruthy();
    expect(screen.getByText("Tomorrow, 13 Jan")).toBeTruthy();
    expect(screen.queryByText("Bill 6")).toBeNull();
  });
  it("says when none are left and offers Bills", () => {
    render(<BillsCard plan={plan()} categories={categories} today="2027-01-12" />);
    expect(screen.getByText("No bills left this month.")).toBeTruthy();
    expect(screen.getByText("Add a bill").closest("a")?.getAttribute("href")).toBe("/recurring?add=bill");
  });
});

describe("PayCard", () => {
  it("draws the three parts with Change and the money not sorted", () => {
    const onSetUp = vi.fn();
    render(<PayCard plan={plan()} thisMonth onSetUp={onSetUp} />);
    expect(screen.getAllByRole("meter").map((m) => m.getAttribute("aria-label"))).toEqual(["Needs", "Wants", "Savings"]);
    expect(screen.getByText("Sort these")).toBeTruthy();
    fireEvent.click(screen.getByText("Change"));
    expect(onSetUp).toHaveBeenCalled();
  });
  it("offers the split when it is off", () => {
    render(<PayCard plan={plan({ split: null })} thisMonth onSetUp={vi.fn()} />);
    expect(screen.getByRole("button", { name: "Set up the split" })).toBeTruthy();
  });
});
