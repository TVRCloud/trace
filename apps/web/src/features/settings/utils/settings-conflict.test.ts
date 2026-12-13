import { DEFAULT_SETTINGS, type Settings } from "@trace/shared/settings";
import { describe, expect, it } from "vitest";
import { CHANGED_ELSEWHERE_TEXT, CURRENCY_FIXED_TEXT, settingsConflictText } from "./settings-conflict";

const current = { ...DEFAULT_SETTINGS, dailyLimit: null, weeklyLimit: null, monthlyIncome: null, split: null, currencyLocked: true, updatedAt: 5 } as Settings;

describe("settingsConflictText", () => {
  it("says the currency is fixed when another currency is held now", () => {
    expect(settingsConflictText({ baseCurrency: "USD" }, current)).toBe(CURRENCY_FIXED_TEXT);
    expect(settingsConflictText({ baseCurrency: "USD" }, null)).toBe(CURRENCY_FIXED_TEXT);
  });
  it("says changed elsewhere for time zone, week start and limits", () => {
    expect(settingsConflictText({ timezone: "Asia/Dubai" }, current)).toBe(CHANGED_ELSEWHERE_TEXT);
    expect(settingsConflictText({ dailyLimit: 100 }, current)).toBe(CHANGED_ELSEWHERE_TEXT);
    expect(settingsConflictText({ baseCurrency: current.baseCurrency }, current)).toBe(CHANGED_ELSEWHERE_TEXT);
  });
});
