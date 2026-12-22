import { describe, expect, it } from "vitest";
import { activityStatus, filterActivity, timeText } from "./activity";

type Row = { id: string; name: string; type: "expense" | "income" | "transfer"; reviewStatus: "unreviewed" | "confirmed" | null };
const rows: Row[] = [
  { id: "1", name: "Swiggy", type: "expense", reviewStatus: "unreviewed" },
  { id: "2", name: "BigBasket", type: "expense", reviewStatus: "confirmed" },
  { id: "3", name: "HDFC to Axis", type: "transfer", reviewStatus: null },
  { id: "4", name: "Salary", type: "income", reviewStatus: null },
];
const texts = (r: Row) => [r.name];

describe("activityStatus", () => {
  it("tells To review, Moved and Confirmed apart", () => {
    expect(rows.map(activityStatus)).toEqual(["review", "confirmed", "moved", "confirmed"]);
  });
});

describe("filterActivity", () => {
  it("shows everything on All", () => {
    expect(filterActivity(rows, "all", "", texts)).toHaveLength(4);
  });
  it("filters by tab", () => {
    expect(filterActivity(rows, "review", "", texts).map((r) => r.id)).toEqual(["1"]);
    expect(filterActivity(rows, "moved", "", texts).map((r) => r.id)).toEqual(["3"]);
    expect(filterActivity(rows, "confirmed", "", texts).map((r) => r.id)).toEqual(["2", "4"]);
  });
  it("searches any case, inside the tab", () => {
    expect(filterActivity(rows, "all", "  BASKET ", texts).map((r) => r.id)).toEqual(["2"]);
    expect(filterActivity(rows, "review", "basket", texts)).toEqual([]);
  });
});

describe("timeText", () => {
  const at = Date.UTC(2026, 11, 22, 8, 10);
  it("reads the clock in the person's time zone, not the device's", () => {
    expect(timeText(at, "Asia/Kolkata")).toBe("1:40 PM");
    expect(timeText(at, "America/New_York")).toBe("3:10 AM");
  });
  it("falls back to the device's zone for an unknown name", () => {
    expect(timeText(at, "Not/AZone")).toMatch(/^\d{1,2}:\d{2} (AM|PM)$/);
  });
});
