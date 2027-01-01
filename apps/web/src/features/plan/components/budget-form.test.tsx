// @vitest-environment jsdom
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, render, screen } from "@testing-library/react";
import type { Budget } from "@trace/shared/budgets";
import { afterEach, describe, expect, it, vi } from "vitest";
import { BudgetForm, type BudgetDialogState } from "./budget-form";

vi.mock("../hooks/use-budget-actions", () => ({ useBudgetActions: () => ({ create: {}, update: {}, remove: {} }) }));
vi.mock("@/hooks/use-can-write", () => ({ useCanWrite: () => ({ canWrite: true }) }));

afterEach(cleanup);

const form = (state: NonNullable<BudgetDialogState>) =>
  render(
    <QueryClientProvider client={new QueryClient()}>
      <BudgetForm state={state} onClose={() => {}} />
    </QueryClientProvider>,
  );
const more = () => screen.getByRole("button", { name: "More options" });

describe("BudgetForm options", () => {
  it("are closed on a new budget, saying the warning level", () => {
    form({ mode: "create", month: "2026-12", taken: [] });
    expect(more().getAttribute("aria-expanded")).toBe("false");
    expect(screen.getByText("Trace warns you at 80%")).toBeTruthy();
  });

  it("are open when editing", () => {
    form({ mode: "edit", budget: { id: "b1", categoryId: "c1", month: "2026-12", amount: 500_000, alertPercent: 80, rollover: false, active: true, updatedAt: 1 } as Budget });
    expect(more().getAttribute("aria-expanded")).toBe("true");
  });
});
