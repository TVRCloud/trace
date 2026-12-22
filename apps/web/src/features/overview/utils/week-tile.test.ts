import { describe, expect, it } from "vitest";
import { weekTile } from "./week-tile";

describe("weekTile", () => {
  it("compares with the same point last week in words, with no percent chip", () => {
    expect(weekTile({ spent: 77_000, previousSpent: 100_000 })).toEqual({ figure: "₹770", note: "₹230 less than this time last week" });
    expect(weekTile({ spent: 150_000, previousSpent: 100_000 }).note).toBe("₹500 more than this time last week");
  });
  it("says so with nothing last week or no change", () => {
    expect(weekTile({ spent: 5_000, previousSpent: 0 }).note).toBe("Nothing was spent this time last week");
    expect(weekTile({ spent: 5_000, previousSpent: 5_000 }).note).toBe("Same as this time last week");
    expect(weekTile({ spent: 0, previousSpent: 0 }).note).toBe("Nothing spent yet this week");
  });
});
