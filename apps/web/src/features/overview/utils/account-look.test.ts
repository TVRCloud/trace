import { describe, expect, it } from "vitest";
import { cardLook, kindTag } from "./account-look";

describe("cardLook", () => {
  it("gives bank and savings the dark face, a credit card the ember and the rest the light one", () => {
    expect(cardLook("savings")).toBe("dark");
    expect(cardLook("bank")).toBe("dark");
    expect(cardLook("credit_card")).toBe("ember");
    expect(cardLook("cash")).toBe("light");
    expect(cardLook("wallet")).toBe("light");
    expect(cardLook("investment")).toBe("light");
  });
});

describe("kindTag", () => {
  it("says Owed for a card", () => {
    expect(kindTag("credit_card")).toBe("Owed");
    expect(kindTag("investment")).toBe("Invested");
  });
});
