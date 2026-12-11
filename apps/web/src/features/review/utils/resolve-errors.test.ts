import { describe, expect, it } from "vitest";
import { billCard, billFromAccount, resolveErrors } from "./resolve-errors";

describe("resolveErrors", () => {
  it("puts each issue on its field, the rest under the row", () => {
    expect(
      resolveErrors([
        { path: "toAccountId", message: "Pick the card this paid." },
        { path: "toAccountId", message: "second" },
        { path: "amount", message: "Too much" },
        { path: "payee", message: "Too long" },
      ]),
    ).toEqual({ toAccountId: "Pick the card this paid.", amount: "Too much", form: "Too long" });
  });
});

describe("billFromAccount", () => {
  const live = [
    { id: "card", type: "credit_card" },
    { id: "wallet", type: "wallet" },
    { id: "bank", type: "bank" },
  ];
  it("uses the message's account unless it is a card", () => {
    expect(billFromAccount(live, "wallet")).toBe("wallet");
    expect(billFromAccount(live, "card")).toBe("bank");
    expect(billFromAccount(live, null)).toBe("bank");
  });
  it("never picks a card, so it is empty with only cards", () => {
    expect(billFromAccount([{ id: "card", type: "credit_card" }], "card")).toBe("");
  });
});

describe("billCard", () => {
  const cards = [{ id: "a" }, { id: "b" }];
  it("takes the person's pick, else the suggested card", () => {
    expect(billCard(cards, "b", "a")).toBe("a");
    expect(billCard(cards, "b", "")).toBe("b");
  });
  it("starts empty with no suggestion, or one that is not a live card", () => {
    expect(billCard(cards, null, "")).toBe("");
    expect(billCard(cards, "gone", "")).toBe("");
  });
});
