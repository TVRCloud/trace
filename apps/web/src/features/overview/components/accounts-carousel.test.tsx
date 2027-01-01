// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import type { Account } from "@trace/shared/accounts";
import { afterEach, describe, expect, it, vi } from "vitest";
import { AccountsCarousel } from "./accounts-carousel";

vi.mock("@tanstack/react-router", () => ({ Link: ({ children, "aria-label": label, "data-front-card": front }: { children: React.ReactNode; "aria-label"?: string; "data-front-card"?: boolean }) => (
    <a href="#" aria-label={label} data-front-card={front}>
      {children}
    </a>
  ) }));
vi.mock("@/components/layout/shell-context", () => ({ useShell: () => ({ openNewEntry: openNewEntry }) }));
const openNewEntry = vi.fn();

const account = (id: string, name: string, type: Account["type"], balance: number): Account =>
  ({ id, name, type, balance, openingBalance: 0, color: null, institution: null, sortOrder: 0, archivedAt: null, createdAt: 0, updatedAt: 0, hasTransactions: true, card: null, matchDigits: ["6390"] }) as Account;
const accounts = [account("a", "HDFC", "savings", 36_800_000), account("b", "Regalia", "credit_card", -1_425_000), account("c", "Axis", "bank", 11_200_000)];

afterEach(() => {
  cleanup();
  openNewEntry.mockClear();
});

describe("AccountsCarousel", () => {
  it("shows the first account in front with its figure, and 1 of 3", () => {
    render(<AccountsCarousel accounts={accounts} dueDates={new Map()} today="2026-12-22" />);
    expect(screen.getByText("1 of 3")).toBeTruthy();
    expect(screen.getByRole("link", { name: /HDFC, Savings\. Balance ₹3,68,000/ })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Show Regalia, Credit card" })).toBeTruthy();
  });

  it("brings a back card forward when it is pressed", () => {
    render(<AccountsCarousel accounts={accounts} dueDates={new Map()} today="2026-12-22" />);
    fireEvent.click(screen.getByRole("button", { name: "Show Regalia, Credit card" }));
    expect(screen.getByText("2 of 3")).toBeTruthy();
    expect(screen.getByRole("link", { name: /Regalia, Credit card\. Owed now ₹14,250/ })).toBeTruthy();
  });

  it("keeps focus on the card that was brought forward", () => {
    render(<AccountsCarousel accounts={accounts} dueDates={new Map()} today="2026-12-22" />);
    fireEvent.click(screen.getByRole("button", { name: "Show Regalia, Credit card" }));
    expect(document.activeElement).toBe(screen.getByRole("link", { name: /Regalia, Credit card/ }));
  });

  it("steps with the arrows, wrapping both ways, and with the arrow keys", () => {
    render(<AccountsCarousel accounts={accounts} dueDates={new Map()} today="2026-12-22" />);
    fireEvent.click(screen.getByRole("button", { name: "Previous account" }));
    expect(screen.getByText("3 of 3")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Next account" }));
    expect(screen.getByText("1 of 3")).toBeTruthy();
    fireEvent.keyDown(screen.getByRole("group", { name: "Account cards" }), { key: "ArrowRight" });
    expect(screen.getByText("2 of 3")).toBeTruthy();
  });

  it("starts Move money from the card in front", () => {
    render(<AccountsCarousel accounts={accounts} dueDates={new Map()} today="2026-12-22" />);
    fireEvent.click(screen.getByRole("button", { name: "Next account" }));
    fireEvent.click(screen.getByRole("button", { name: "Move money" }));
    expect(openNewEntry).toHaveBeenCalledWith({ type: "transfer", accountId: "b" });
    // One New entry button on Home: the Spent this month panel has it.
    expect(screen.queryByRole("button", { name: "New entry" })).toBeNull();
  });

  it("has no arrows or dots for a single account", () => {
    render(<AccountsCarousel accounts={accounts.slice(0, 1)} dueDates={new Map()} today="2026-12-22" />);
    expect(screen.queryByRole("button", { name: "Next account" })).toBeNull();
  });
});
