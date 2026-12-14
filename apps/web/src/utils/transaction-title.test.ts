import { describe, expect, it } from "vitest";
import { transactionTitle } from "./transaction-title";

describe("transactionTitle", () => {
  it("prefers what it was for, then the category", () => {
    expect(transactionTitle({ payee: "Swiggy", type: "expense" }, { name: "Food" })).toBe("Swiggy");
    expect(transactionTitle({ payee: null, type: "expense" }, { name: "Food" })).toBe("Food");
  });

  it("names a transfer and falls back to Other", () => {
    expect(transactionTitle({ payee: null, type: "transfer" })).toBe("Transfer");
    expect(transactionTitle({ payee: null, type: "expense" })).toBe("Other");
  });
});
