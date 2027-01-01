import { formatWhole } from "@trace/shared/money";
import { describe, expect, it } from "vitest";
import { accountFigure } from "./account-figure";

describe("accountFigure", () => {
  it("shows a balance, and what a card owes without a minus", () => {
    expect(accountFigure({ type: "bank", balance: 5_000_000 }, formatWhole)).toBe("₹50,000");
    expect(accountFigure({ type: "credit_card", balance: -26_200 }, formatWhole)).toBe("₹262 owed");
    expect(accountFigure({ type: "credit_card", balance: 0 }, formatWhole)).toBe("₹0");
  });
});
