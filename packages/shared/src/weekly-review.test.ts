import { describe, expect, it } from "vitest";
import { weekChange, weekEnd, weekStartOf } from "./weekly-review";

describe("weekly review helpers", () => {
  it("finds the week a date falls in, from the person's week start", () => {
    expect(weekStartOf("2026-12-09", 1)).toBe("2026-12-07");
    expect(weekStartOf("2026-12-09", 0)).toBe("2026-12-06");
    expect(weekStartOf("2026-12-07", 1)).toBe("2026-12-07");
  });
  it("ends the week six days after it starts", () => {
    expect(weekEnd("2026-12-07")).toBe("2026-12-13");
    expect(weekEnd("2026-12-28")).toBe("2027-01-03");
  });
  it("says whether the week was less, more, the same or empty", () => {
    expect(weekChange(500, 800)).toEqual({ direction: "less", amount: 300 });
    expect(weekChange(900, 800)).toEqual({ direction: "more", amount: 100 });
    expect(weekChange(800, 800)).toEqual({ direction: "same", amount: 0 });
    expect(weekChange(0, 0)).toEqual({ direction: "none", amount: 0 });
  });
});
