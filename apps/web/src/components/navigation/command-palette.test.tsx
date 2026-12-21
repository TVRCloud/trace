// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeAll, describe, expect, it, vi } from "vitest";
import { CommandPalette } from "./command-palette";

const navigate = vi.fn();
const state = { isAdmin: false, hidden: false, live: { data: undefined as unknown, isError: false, isFetching: false } };

vi.mock("@tanstack/react-router", () => ({ useNavigate: () => navigate }));
vi.mock("@/components/layout/shell-context", () => ({
  useShell: () => ({ isAdmin: state.isAdmin, adminPermissions: undefined, openNewEntry: vi.fn(), signOut: vi.fn() }),
}));
vi.mock("@/hooks/use-theme", () => ({ useTheme: () => ({ choice: "system", resolved: "light", setTheme: vi.fn() }) }));
vi.mock("@/hooks/use-hide-balance", () => ({
  useHideBalance: () => ({ hidden: state.hidden, toggle: vi.fn(), mask: (t: string) => (state.hidden ? t.replace(/\d[\d,.]*/g, "••••") : t) }),
}));
vi.mock("@/hooks/use-debounced-value", () => ({ useDebouncedValue: <T,>(v: T) => v }));
vi.mock("@/hooks/use-today", () => ({ useToday: () => "2026-12-21" }));
vi.mock("@/lib/transactions", () => ({ transactionsQuery: () => ({}) }));
vi.mock("@/lib/accounts", () => ({ accountsQuery: { key: "accounts" } }));
vi.mock("@/lib/categories", () => ({ categoriesQuery: { key: "categories" } }));
vi.mock("@/lib/recurring", () => ({ recurringQuery: { key: "recurring" } }));
vi.mock("@tanstack/react-query", () => ({
  keepPreviousData: undefined,
  useInfiniteQuery: () => state.live,
  useQuery: (o: { key: string }) => ({
    data:
      o.key === "accounts"
        ? [{ id: "a1", name: "HDFC Savings", type: "bank", balance: 123456, archivedAt: null }]
        : o.key === "categories"
          ? [{ id: "c1", name: "Groceries", archivedAt: null }]
          : [],
  }),
}));

beforeAll(() => {
  // cmdk and Radix need these in jsdom.
  globalThis.ResizeObserver = class {
    observe() {}
    unobserve() {}
    disconnect() {}
  } as unknown as typeof ResizeObserver;
  Element.prototype.scrollIntoView = () => {};
});
afterEach(() => {
  cleanup();
  navigate.mockClear();
  state.isAdmin = false;
  state.hidden = false;
  state.live = { data: undefined, isError: false, isFetching: false };
});

const type = (text: string) => fireEvent.change(screen.getByPlaceholderText("Search pages, money and actions"), { target: { value: text } });

describe("CommandPalette", () => {
  it("shows Actions, pages and Settings when empty, with no admin pages for a non-admin", () => {
    render(<CommandPalette open onOpenChange={() => {}} />);
    expect(screen.getByText("New expense")).toBeTruthy();
    expect(screen.getByText("Transactions")).toBeTruthy();
    expect(screen.getByText("Currency and region")).toBeTruthy();
    expect(screen.queryByText("Users")).toBeNull();
    expect(screen.queryByText("Your accounts")).toBeNull();
  });

  it("with text lists the search entry, matching accounts and categories, and opens the transactions search", () => {
    render(<CommandPalette open onOpenChange={() => {}} />);
    type("gro");
    fireEvent.click(screen.getByText("Search transactions for “gro”"));
    expect(navigate).toHaveBeenCalledWith({ to: "/transactions", search: { q: "gro" } });
    expect(screen.getByText("Groceries")).toBeTruthy();
    expect(screen.queryByText("HDFC Savings")).toBeNull();
  });

  it("masks account balances while balances are hidden", () => {
    state.hidden = true;
    render(<CommandPalette open onOpenChange={() => {}} />);
    type("hdfc");
    expect(screen.getByText("HDFC Savings")).toBeTruthy();
    expect(screen.queryByText(/1,234/)).toBeNull();
  });

  it("shows live matches, and one quiet row when the search fails", () => {
    state.live = {
      data: { pages: [{ items: [{ id: "t1", type: "expense", amount: 25000, payee: "Big Bazaar", note: null, categoryId: null, localDate: "2026-12-15" }] }] },
      isError: false,
      isFetching: false,
    };
    render(<CommandPalette open onOpenChange={() => {}} />);
    type("big");
    fireEvent.click(screen.getByText("Big Bazaar"));
    expect(navigate).toHaveBeenCalledWith({ to: "/transactions", search: { open: "t1" } });
    cleanup();
    state.live = { data: undefined, isError: true, isFetching: false };
    render(<CommandPalette open onOpenChange={() => {}} />);
    type("big");
    expect(screen.getByText("Couldn't search transactions")).toBeTruthy();
  });
});
