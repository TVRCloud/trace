// @vitest-environment jsdom
import { cleanup, render, screen } from "@testing-library/react";
import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import type { Overview } from "@trace/shared/overview";
import { afterEach, describe, expect, it, vi } from "vitest";
import { SpentMonthCard } from "./spent-month-card";
import { StatGrid } from "./stat-grid";

vi.mock("@tanstack/react-router", () => ({
  Link: ({ children, "aria-label": label }: { children: React.ReactNode; "aria-label"?: string }) => (
    <a href="#" aria-label={label}>
      {children}
    </a>
  ),
  useNavigate: () => vi.fn(),
}));
vi.mock("@/components/layout/shell-context", () => ({ useShell: () => ({ openNewEntry: vi.fn() }) }));

const plan: PlanSummary = { leftToSpend: 3_060_000, overBy: null, perDay: 185_000, leftToday: 124_000, daysLeft: 9, basis: "set", confidence: { level: "good", reasons: [], waitingCount: 0, waitingAmount: 0, unsorted: 0 }, wants: null, usesDailyLimit: false };
const days = Array.from({ length: 22 }, (_, i) => ({ date: `2026-12-${String(i + 1).padStart(2, "0")}`, spent: 279_000, future: false }));
const overview = (p: PlanSummary | null): Overview =>
  ({
    today: "2026-12-22",
    week: { spent: 77_000, previousSpent: 100_000, income: 0, from: "2026-12-21", days: [] },
    month: { spent: 6_138_000, income: 4_000_000, previousSpent: 0, days, from: "2026-12-01", usualDay: 0 },
    limits: { daily: null, weekly: null },
    plan: p,
  }) as unknown as Overview;

afterEach(cleanup);

describe("SpentMonthCard", () => {
  it("shows the spending, the plan it is of, the chip and the chart's tooltip", () => {
    render(<SpentMonthCard overview={overview(plan)} />);
    expect(screen.getByRole("heading", { name: /Spent this month/ })).toBeTruthy();
    expect(screen.getByText("₹61,380")).toBeTruthy();
    expect(screen.getByText("of ₹91,980")).toBeTruthy();
    expect(screen.getByText(/(Less|More|As) (than )?planned so far/)).toBeTruthy();
    expect(screen.getByText("Today, 22 Dec · ₹61,380 spent")).toBeTruthy();
    expect(screen.getByRole("img", { name: /Spent this month ₹61,380 of ₹91,980/ })).toBeTruthy();
    expect(screen.getByRole("button", { name: "New entry" })).toBeTruthy();
  });
  it("without a plan invites you to plan the month and has no chip", () => {
    render(<SpentMonthCard overview={overview(null)} />);
    expect(screen.getByText(/Plan your month/)).toBeTruthy();
    expect(screen.queryByText(/planned so far/)).toBeNull();
    expect(screen.queryByText(/^of ₹/)).toBeNull();
  });
});

describe("StatGrid", () => {
  it("shows Spent this week against last week in place of Spent this month", () => {
    render(<StatGrid overview={overview(plan)} plan={{ data: undefined, isPending: true, isError: false, isFetching: true, refetch: vi.fn() }} />);
    expect(screen.getByText("Spent this week")).toBeTruthy();
    expect(screen.queryByText("Spent this month")).toBeNull();
    expect(screen.getByText("₹770")).toBeTruthy();
    expect(screen.getByText("₹230 less than this time last week")).toBeTruthy();
    expect(screen.getByText("Received")).toBeTruthy();
  });
});
