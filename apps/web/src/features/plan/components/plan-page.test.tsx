// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { PlanPage } from "./plan-page";

const navigate = vi.fn();
const state = { plan: undefined as unknown };
vi.mock("@tanstack/react-router", () => ({ useNavigate: () => navigate }));
vi.mock("@tanstack/react-query", () => ({
  keepPreviousData: undefined,
  queryOptions: (o: unknown) => o,
  useQuery: (o: { queryKey?: string[] }) => (o.queryKey?.[0] === "plan" ? { data: state.plan, isPending: !state.plan, isPlaceholderData: false } : { data: undefined }),
}));
vi.mock("@/lib/money-plan", () => ({ planQuery: () => ({ queryKey: ["plan"] }) }));
vi.mock("@/lib/categories", () => ({ categoriesQuery: {} }));
vi.mock("@/hooks/use-today", () => ({ useToday: () => "2027-01-12" }));
vi.mock("@/hooks/use-pending-writes", () => ({ usePendingWrites: () => ({ creates: [], pendingIds: new Set() }) }));
vi.mock("@/components/layout/page-header", () => ({ PageHeader: () => null }));
vi.mock("@/components/feedback/unsent-draft-prompt", () => ({ UnsentDraftPrompt: () => null }));
vi.mock("@/components/layout/detail-dialog", () => ({
  DetailDialog: ({ open, onClose }: { open: boolean; onClose: () => void }) => (open ? <button onClick={onClose}>Close the form</button> : null),
}));
vi.mock("./budget-form", () => ({ BudgetForm: () => null, budgetHeading: () => ({ title: "New budget" }) }));
vi.mock("./plan-summary", () => ({ PlanSummary: () => null }));
vi.mock("./plan-budgets", () => ({ PlanBudgets: () => null }));
vi.mock("./bills-card", () => ({ BillsCard: () => <p>Bills card</p> }));
vi.mock("./pay-card", () => ({ PayCard: () => <p>Pay card</p> }));
vi.mock("./look-back-card", () => ({ LookBackCard: () => null }));

afterEach(() => {
  cleanup();
  navigate.mockClear();
  state.plan = undefined;
});

describe("PlanPage ?add=budget", () => {
  it("opens the new budget form once the month is in, and closing clears the link", () => {
    const page = render(<PlanPage openAdd />);
    expect(screen.queryByText("Close the form")).toBeNull();
    state.plan = { month: "2027-01", leftToSpend: null, budgets: { budgets: [] } };
    page.rerender(<PlanPage openAdd />);
    fireEvent.click(screen.getByText("Close the form"));
    expect(navigate).toHaveBeenCalledWith({ to: "/plan", search: {}, replace: true });
    expect(screen.queryByText("Close the form")).toBeNull();
  });
});

describe("PlanPage side cards", () => {
  it.each([
    ["2027-01", true],
    ["2027-02", true],
    ["2026-12", false],
  ])("shows the bills card for %s: %s", (month, shown) => {
    state.plan = { month, leftToSpend: null, budgets: { budgets: [] } };
    render(<PlanPage />);
    expect(!!screen.queryByText("Bills card")).toBe(shown);
    expect(screen.queryByText("Pay card")).toBeNull();
  });
});
