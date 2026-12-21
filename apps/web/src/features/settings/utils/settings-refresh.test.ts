import { describe, expect, it } from "vitest";
import { settingsRefreshKeys } from "./settings-refresh";

describe("settingsRefreshKeys", () => {
  it("refreshes every period total when the week start changes", () => {
    expect(settingsRefreshKeys({ weekStartsOn: 1 })).toEqual([["overview"], ["budgets"], ["weekly-review"], ["accounts", "net-worth"], ["plan"], ["trends"]]);
  });

  it("refreshes only Overview for spend limits", () => {
    expect(settingsRefreshKeys({ dailyLimit: 50_000, weeklyLimit: null })).toEqual([["overview"]]);
  });

  it("lists Overview once when both kinds change", () => {
    expect(settingsRefreshKeys({ timezone: "Asia/Kolkata", dailyLimit: null }).filter((k) => k[0] === "overview")).toHaveLength(1);
  });

  it("refreshes the plan, Overview and the weekly review for take-home pay and split", () => {
    expect(settingsRefreshKeys({ monthlyIncome: 8_800_000, split: null })).toEqual([["plan"], ["overview"], ["weekly-review"]]);
  });
});
