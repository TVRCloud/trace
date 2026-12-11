import { describe, expect, it } from "vitest";
import { cardStartPreview } from "./card-start-preview";

describe("cardStartPreview", () => {
  it("shows owed and what is left of the limit", () => {
    expect(cardStartPreview(0, 3_000_000)).toBe("₹0 owed · ₹30,000 available");
    expect(cardStartPreview(250_000, 3_000_000)).toBe("₹2,500 owed · ₹27,500 available");
  });
  it("never shows more available than the limit for a card in credit", () => {
    expect(cardStartPreview(-50_000, 3_000_000)).toBe("₹500 in credit · ₹30,000 available");
  });
  it("never shows available below zero, and leaves it out without a limit", () => {
    expect(cardStartPreview(3_500_000, 3_000_000)).toBe("₹35,000 owed · ₹0 available");
    expect(cardStartPreview(250_000, null)).toBe("₹2,500 owed");
  });
});
