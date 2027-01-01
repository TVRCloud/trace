// @vitest-environment jsdom
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import type { Account } from "@trace/shared/accounts";
import { afterEach, describe, expect, it, vi } from "vitest";
import { useRadioKeys } from "@/hooks/use-radio-keys";
import { FirstAccountStep } from "./first-account-step";

const createAccount = vi.fn();
vi.mock("@/lib/accounts", () => ({
  accountsQuery: { queryKey: ["accounts"] },
  createAccount: (input: unknown) => createAccount(input),
  updateAccount: vi.fn(),
}));

function show(then: "payment" | "bill" = "payment") {
  const client = new QueryClient();
  client.setQueryData(["accounts"], []);
  render(
    <QueryClientProvider client={client}>
      <FirstAccountStep then={then} accounts={[]} />
    </QueryClientProvider>,
  );
  return client;
}

/** The app shell mounts the radio keyboard behaviour once for every group. */
function RadioKeys() {
  useRadioKeys();
  return null;
}

const field = (label: string) => screen.getByLabelText(label) as HTMLInputElement;

afterEach(() => {
  cleanup();
  createAccount.mockReset();
});

describe("FirstAccountStep", () => {
  it("starts on a bank account with a blank name, and names cash for you", () => {
    show();
    expect(screen.getByRole("radio", { name: /Bank account/ }).getAttribute("aria-checked")).toBe("true");
    expect(field("Name").value).toBe("");
    fireEvent.click(screen.getByRole("radio", { name: /^Cash/ }));
    expect(field("Name").value).toBe("Cash");
    fireEvent.click(screen.getByRole("radio", { name: /Credit card/ }));
    expect(field("Name").value).toBe("");
    expect(field("How much do you owe on it now?")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Next: add the payment" })).toBeTruthy();
  });

  it("is one tab stop, and the arrow keys move and choose", async () => {
    render(<RadioKeys />);
    show();
    const radio = (name: RegExp) => screen.getByRole("radio", { name });
    await waitFor(() => expect([radio(/Bank account/), radio(/^Cash/), radio(/Credit card/)].map((r) => r.tabIndex)).toEqual([0, -1, -1]));
    radio(/Bank account/).focus();
    fireEvent.keyDown(radio(/Bank account/), { key: "ArrowDown" });
    expect(document.activeElement).toBe(radio(/^Cash/));
    expect(radio(/^Cash/).getAttribute("aria-checked")).toBe("true");
    await waitFor(() => expect(radio(/^Cash/).tabIndex).toBe(0));
    expect(radio(/Bank account/).tabIndex).toBe(-1);
  });

  it("asks for a name at the field and moves focus there", async () => {
    show("bill");
    fireEvent.click(screen.getByRole("button", { name: "Next: add the bill" }));
    await waitFor(() => expect(document.activeElement).toBe(field("Name")));
    expect(screen.getByRole("alert").textContent).toBe("Give the account a name.");
    expect(createAccount).not.toHaveBeenCalled();
  });

  it("saves the account, empty amount as 0, and puts it in the accounts list", async () => {
    createAccount.mockImplementation(async (input: { id: string; name: string }) => ({ ...input, archivedAt: null }) as unknown as Account);
    const client = show();
    fireEvent.click(screen.getByRole("radio", { name: /^Cash/ }));
    fireEvent.click(screen.getByRole("button", { name: "Next: add the payment" }));
    await waitFor(() => expect(client.getQueryData<Account[]>(["accounts"])).toHaveLength(1));
    expect(createAccount).toHaveBeenCalledWith(expect.objectContaining({ name: "Cash", type: "cash", openingBalance: 0 }));
  });

  it("stores what a card owes below zero, and keeps what was typed when the save fails", async () => {
    createAccount.mockRejectedValue(new Error("down"));
    show();
    fireEvent.click(screen.getByRole("radio", { name: /Credit card/ }));
    fireEvent.change(field("Name"), { target: { value: "HDFC card" } });
    fireEvent.change(field("How much do you owe on it now?"), { target: { value: "1250" } });
    fireEvent.click(screen.getByRole("button", { name: "Next: add the payment" }));
    await waitFor(() => expect(screen.getByRole("alert")).toBeTruthy());
    expect(createAccount).toHaveBeenCalledWith(expect.objectContaining({ type: "credit_card", openingBalance: -125_000, institution: "hdfc" }));
    expect(field("Name").value).toBe("HDFC card");
  });
});
