import { describe, expect, it } from "vitest";
import { weekTile } from "./week-tile";

describe("weekTile", () => {
  it("compares with the same point last week in words, with no percent chip", () => {
    expect(weekTile({ from: "2026-12-21", spent: 77_000, previousSpent: 100_000 })).toEqual({ figure: "₹770", note: "₹230 less than this time last week" });
    expect(weekTile({ from: "2026-12-21", spent: 150_000, previousSpent: 100_000 }).note).toBe("₹500 more than this time last week");
  });
  it("says so with nothing last week or no change", () => {
    expect(weekTile({ from: "2026-12-21", spent: 5_000, previousSpent: 0 }).note).toBe("Nothing was spent this time last week");
    expect(weekTile({ from: "2026-12-21", spent: 5_000, previousSpent: 5_000 }).note).toBe("Same as this time last week");
    expect(weekTile({ from: "2026-12-21", spent: 0, previousSpent: 0 }).note).toBe("Nothing spent yet this week");
  });
  it("compares with nothing when the first payment is from this week or there is none", () => {
    const week = { from: "2026-12-21", spent: 5_000, previousSpent: 0 };
    expect(weekTile(week, "2026-12-22").note).toBe("So far this week");
    expect(weekTile(week, null).note).toBe("So far this week");
    expect(weekTile(week, "2026-11-01").note).toBe("Nothing was spent this time last week");
  });
});
