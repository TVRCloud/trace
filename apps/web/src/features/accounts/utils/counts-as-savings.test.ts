import { describe, expect, it } from "vitest";
import { savingsInput, savingsSwitchValue, showsSavingsSwitch } from "./counts-as-savings";

describe("counts as savings", () => {
  it("shows the switch for accounts that can hold savings", () => {
    expect(["bank", "savings", "investment"].every((t) => showsSavingsSwitch(t as never))).toBe(true);
    expect(["cash", "wallet", "credit_card"].some((t) => showsSavingsSwitch(t as never))).toBe(false);
  });

  it("shows the saved value, else a new account's default (investments only)", () => {
    expect(savingsSwitchValue(undefined, "savings", { countsAsSavings: true })).toBe(true);
    expect(savingsSwitchValue(undefined, "investment", null)).toBe(true);
    expect(savingsSwitchValue(undefined, "savings", null)).toBe(false);
    expect(savingsSwitchValue(false, "investment", null)).toBe(false);
  });

  it("sends it only when touched and changed", () => {
    expect(savingsInput(undefined, "savings", { countsAsSavings: false })).toBeNull();
    expect(savingsInput(false, "savings", { countsAsSavings: false })).toBeNull();
    expect(savingsInput(true, "savings", { countsAsSavings: false })).toEqual({ countsAsSavings: true });
    expect(savingsInput(true, "savings", null)).toEqual({ countsAsSavings: true });
    expect(savingsInput(true, "cash", null)).toBeNull();
  });
});
