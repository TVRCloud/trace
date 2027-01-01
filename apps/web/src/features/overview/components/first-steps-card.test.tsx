// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import type { Account } from "@trace/shared/accounts";
import { afterEach, describe, expect, it, vi } from "vitest";
import { FirstStepsCard } from "./first-steps-card";

vi.mock("@tanstack/react-router", () => ({
  Link: ({ children, to, search, ...props }: { children: React.ReactNode; to: string; search?: { add?: string } }) => (
    <a href={search?.add ? `${to}?add=${search.add}` : to} {...props}>
      {children}
    </a>
  ),
}));
const openNewEntry = vi.fn();
vi.mock("@/components/layout/shell-context", () => ({ useShell: () => ({ openNewEntry }) }));

const account = { id: "a", name: "My bank", type: "bank", balance: 5_000_000 } as Account;
const noop = () => {};

afterEach(() => {
  cleanup();
  openNewEntry.mockClear();
});

describe("FirstStepsCard", () => {
  it("starts with nothing done and the account as the next step", () => {
    render(<FirstStepsCard account={undefined} hasPay={false} hasPayment={false} onAddPay={noop} onHide={noop} />);
    expect(screen.getByRole("heading", { level: 2, name: "Find out what you can spend today" })).toBeTruthy();
    expect(screen.getByText("0 of 3 done")).toBeTruthy();
    expect(screen.getAllByRole("listitem")).toHaveLength(4);
    const add = screen.getByRole("link", { name: "Add an account" });
    expect(add.getAttribute("href")).toBe("/accounts?add=bank");
    expect(add.getAttribute("data-variant")).toBe("default");
    expect(screen.getByRole("button", { name: "Add my pay" }).getAttribute("data-variant")).toBe("secondary");
    expect(screen.getByRole("link", { name: "Get the Android app" }).getAttribute("href")).toBe("/get-app");
    expect(screen.queryByText("Done:")).toBeNull();
  });
  it("shows the account once done, and moves the strong button on", () => {
    const onAddPay = vi.fn();
    const onHide = vi.fn();
    render(<FirstStepsCard account={account} hasPay={false} hasPayment={false} onAddPay={onAddPay} onHide={onHide} />);
    expect(screen.getByText("1 of 3 done")).toBeTruthy();
    expect(screen.getByText("My bank, ₹50,000")).toBeTruthy();
    expect(screen.getByText("Done:")).toBeTruthy();
    expect(screen.getByRole("link", { name: "Add another" }).getAttribute("href")).toBe("/accounts?add=bank");
    const pay = screen.getByRole("button", { name: "Add my pay" });
    expect(pay.getAttribute("data-variant")).toBe("default");
    fireEvent.click(pay);
    expect(onAddPay).toHaveBeenCalled();
    fireEvent.click(screen.getByRole("button", { name: "Add a payment" }));
    expect(openNewEntry).toHaveBeenCalledWith({ type: "expense" });
    fireEvent.click(screen.getByRole("button", { name: "Hide these steps" }));
    expect(onHide).toHaveBeenCalled();
  });
  it("drops the actions of the steps done", () => {
    render(<FirstStepsCard account={account} hasPay hasPayment={false} onAddPay={noop} onHide={noop} />);
    expect(screen.queryByRole("button", { name: "Add my pay" })).toBeNull();
    expect(screen.getByRole("button", { name: "Add a payment" }).getAttribute("data-variant")).toBe("default");
  });
});
