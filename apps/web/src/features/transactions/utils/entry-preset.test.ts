import { describe, expect, it } from "vitest";
import { defaultFromAccount, presetEntry } from "./entry-preset";

const live = [
  { id: "card", type: "credit_card" as const },
  { id: "other-card", type: "credit_card" as const },
  { id: "bank", type: "bank" as const },
];

describe("defaultFromAccount", () => {
  it("uses the last account, else the first", () => {
    expect(defaultFromAccount(live, "bank")).toBe("bank");
    expect(defaultFromAccount(live, null)).toBe("card");
  });
  it("pays a card's bill from a bank account, never from the card itself", () => {
    expect(defaultFromAccount(live, "card", "card")).toBe("bank");
    expect(defaultFromAccount(live, "other-card", "card")).toBe("bank");
    expect(defaultFromAccount(live.slice(0, 2), "card", "card")).toBe("other-card");
  });
});

describe("presetEntry", () => {
  it("presets a transfer into a card, leaving the from-account to the default", () => {
    expect(presetEntry({ type: "transfer", toAccountId: "card" }, "card")).toMatchObject({ type: "transfer", accountId: "", toAccountId: "card" });
  });
  it("presets a transfer out of an account", () => {
    expect(presetEntry({ type: "transfer", accountId: "bank" }, "card")).toMatchObject({ type: "transfer", accountId: "bank", toAccountId: "" });
  });
  it("fills the amount, as typed rupees (the month-end card's Record a transfer)", () => {
    expect(presetEntry({ type: "transfer", toAccountId: "ppf", amount: 620_000 }, "bank")).toMatchObject({ type: "transfer", toAccountId: "ppf", amount: "6200" });
  });
  it("is a blank expense with no preset", () => {
    expect(presetEntry({}, "bank")).toMatchObject({ type: "expense", accountId: "bank", toAccountId: "" });
  });
  it("fills what it was for and the category (Add again)", () => {
    expect(presetEntry({ type: "expense", accountId: "bank", amount: 25_000, categoryId: "food", payee: "Swiggy" }, "card")).toMatchObject({
      type: "expense",
      accountId: "bank",
      amount: "250",
      categoryId: "food",
      payee: "Swiggy",
    });
  });
});
