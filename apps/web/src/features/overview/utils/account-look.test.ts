import { describe, expect, it } from "vitest";
import { cardLook, kindTag } from "./account-look";

describe("cardLook", () => {
  it("gives savings the dark face, a credit card the ember and the rest the light one", () => {
    expect(cardLook("savings")).toBe("dark");
    expect(cardLook("credit_card")).toBe("ember");
    expect(cardLook("bank")).toBe("light");
    expect(cardLook("cash")).toBe("light");
  });
});

describe("kindTag", () => {
  it("says Owed for a card", () => {
    expect(kindTag("credit_card")).toBe("Owed");
    expect(kindTag("investment")).toBe("Invested");
  });
});
