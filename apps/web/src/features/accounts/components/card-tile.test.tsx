// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import type { Account } from "@trace/shared/accounts";
import { afterEach, describe, expect, it, vi } from "vitest";
import { CardTile } from "./card-tile";

const openNewEntry = vi.fn();
vi.mock("@/components/layout/shell-context", () => ({ useShell: () => ({ openNewEntry }) }));
vi.mock("@tanstack/react-router", () => ({ Link: ({ children }: { children: React.ReactNode }) => <a href="#">{children}</a> }));

const card = (balance: number): Account =>
  ({ id: "c1", name: "Regalia", type: "credit_card", balance, openingBalance: 0, color: null, institution: null, sortOrder: 0, archivedAt: null, createdAt: 0, updatedAt: 0, hasTransactions: false, matchDigits: [], card: { network: null, nameOnCard: null, lastFour: null, creditLimit: null, billDay: null, dueDay: null, creditLineId: "l1", billTogether: false } }) as Account;

afterEach(() => {
  cleanup();
  openNewEntry.mockClear();
});

describe("CardTile", () => {
  it("offers Pay bill outside the card's link when the card owes", () => {
    render(<CardTile account={card(-1_000)} today="2026-12-22" canPay />);
    const pay = screen.getByRole("button", { name: "Pay bill for Regalia" });
    expect(pay.closest("a")).toBeNull();
    fireEvent.click(pay);
    expect(openNewEntry).toHaveBeenCalledWith({ type: "transfer", toAccountId: "c1" });
  });
  it("has no button when nothing is owed, or there is no account to pay from", () => {
    render(<CardTile account={card(0)} today="2026-12-22" canPay />);
    render(<CardTile account={card(-1_000)} today="2026-12-22" />);
    expect(screen.queryByRole("button")).toBeNull();
  });
});
