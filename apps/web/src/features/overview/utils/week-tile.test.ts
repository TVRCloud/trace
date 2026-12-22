import { describe, expect, it } from "vitest";
import { weekTile } from "./week-tile";

describe("weekTile", () => {
  it("compares with the same point last week, less spending being good news", () => {
    expect(weekTile({ spent: 77_000, previousSpent: 100_000 })).toEqual({ figure: "₹770", note: "₹230 less than this time last week", chip: { tone: "good", direction: "down", text: "23%" } });
  });
  it("is bad news and up when spending grew", () => {
    expect(weekTile({ spent: 150_000, previousSpent: 100_000 }).chip).toEqual({ tone: "bad", direction: "up", text: "50%" });
  });
  it("has no chip with nothing last week or no change", () => {
    expect(weekTile({ spent: 5_000, previousSpent: 0 })).toMatchObject({ note: "Nothing was spent this time last week", chip: null });
    expect(weekTile({ spent: 5_000, previousSpent: 5_000 })).toMatchObject({ note: "Same as this time last week", chip: null });
    expect(weekTile({ spent: 0, previousSpent: 0 }).note).toBe("Nothing spent yet this week");
  });
});
