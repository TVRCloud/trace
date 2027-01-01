// @vitest-environment jsdom
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import type { Account } from "@trace/shared/accounts";
import { afterEach, describe, expect, it, vi } from "vitest";
import { accountsQuery } from "@/lib/accounts";
import { overviewQuery } from "@/lib/overview";
import { settingsQuery, FALLBACK_SETTINGS } from "@/lib/settings";
import { trendsQuery } from "@/lib/trends";
import { OverviewPage } from "./overview-page";

vi.mock("@tanstack/react-router", () => ({ Link: ({ children }: { children: React.ReactNode }) => <a href="#">{children}</a>, useNavigate: () => vi.fn() }));
vi.mock("@/components/layout/shell-context", () => ({ useShell: () => ({ user: { name: "Asha Rao", email: "a@b.c" }, reviewCount: 0, openNewEntry: vi.fn() }) }));
vi.mock("@/components/layout/dashboard-header", () => ({
  DashboardHeader: ({ summary, action }: { summary: string; action?: React.ReactNode }) => (
    <header>
      <p>{summary}</p>
      {action}
    </header>
  ),
}));

const account = { id: "a", name: "My bank", type: "bank", balance: 5_000_000, archivedAt: null, card: null, matchDigits: [] } as unknown as Account;

/** Home with the facts already loaded and nothing fetching: the panels' own requests never answer. */
function renderHome({ accounts, firstDate }: { accounts: Account[]; firstDate: string | null }) {
  vi.stubGlobal("fetch", vi.fn(() => new Promise(() => {})));
  const client = new QueryClient({ defaultOptions: { queries: { staleTime: Infinity, retry: false } } });
  client.setQueryData(overviewQuery.queryKey, { today: "2026-12-22", accounts, reviewCount: 0, week: { spent: 0, previousSpent: 0, income: 0, from: "2026-12-21", days: [] }, month: { spent: 0, income: 0, previousSpent: 0, days: [], from: "2026-12-01", usualDay: 0 }, limits: { daily: null, weekly: null }, plan: null } as never);
  client.setQueryData(accountsQuery.queryKey, accounts);
  client.setQueryData(settingsQuery.queryKey, FALLBACK_SETTINGS);
  client.setQueryData(trendsQuery(6).queryKey, { periods: [], categories: [], payees: [], firstDate } as never);
  render(
    <QueryClientProvider client={client}>
      <OverviewPage userId="u1" />
    </QueryClientProvider>,
  );
}

afterEach(() => {
  cleanup();
  localStorage.clear();
  vi.unstubAllGlobals();
});

describe("Home for someone new", () => {
  it("shows the steps and What is where in place of the panels, with New entry in the header", () => {
    renderHome({ accounts: [account], firstDate: null });
    expect(screen.getByText("Welcome to Trace.")).toBeTruthy();
    expect(screen.getByText("1 of 3 done")).toBeTruthy();
    expect(screen.getByRole("heading", { name: "What is where" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "New entry" })).toBeTruthy();
    expect(screen.queryByText("Spent this month")).toBeNull();
  });
  it("remembers Hide these steps for this person, and then shows the normal panels", () => {
    renderHome({ accounts: [account], firstDate: null });
    fireEvent.click(screen.getByRole("button", { name: "Hide these steps" }));
    expect(localStorage.getItem("trace.home.steps-hidden.u1")).toBe("1");
    expect(screen.queryByText("What is where")).toBeNull();
    expect(screen.getByRole("heading", { name: /Spent this month/ })).toBeTruthy();
  });
  it("keeps the panels under the steps once there is a payment", () => {
    renderHome({ accounts: [account], firstDate: "2026-12-20" });
    expect(screen.getByRole("heading", { name: "Find out what you can spend today" })).toBeTruthy();
    expect(screen.getByRole("heading", { name: /Spent this month/ })).toBeTruthy();
    expect(screen.queryByText("What is where")).toBeNull();
  });
  it("with no account and the steps hidden, keeps today's empty state", () => {
    localStorage.setItem("trace.home.steps-hidden.u1", "1");
    renderHome({ accounts: [], firstDate: null });
    expect(screen.getByRole("heading", { name: "Start with an account" })).toBeTruthy();
    expect(screen.queryByText("Find out what you can spend today")).toBeNull();
  });
});
